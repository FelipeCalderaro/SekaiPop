#!/usr/bin/env python3
"""Steam's notifications on the shell's phone (services/SteamNotifyService.qml).

Steam on Linux draws its own toasts (a "notificationtoasts" window) instead of sending them to
the desktop's notification server, so the phone never saw them. This connects to the Steam
client's own UI over its local debugging port (the way Decky / Millennium do), wraps
SteamClient.ClientNotifications.DisplayClientNotification, and re-sends each notification with
notify-send: the shell shows it on the phone, with the friend's avatar, and a click opens the
chat in Steam as Steam's toast would. Steam's own toast is held back so it isn't shown twice.

    steam-notify.py           run until Steam closes (exit 0), or exit 3 when Steam's debugging
                              port isn't open (Steam started without
                              ~/.local/share/Steam/.cef-enable-remote-debugging)
    steam-notify.py selftest  check the websocket framing and the notification parsing

Safety: if this stops (killed, crashed), the hook in Steam notices within ~15 s (no heartbeat)
and gives the toasts back to Steam. Nothing leaves this machine; avatars are fetched from
Steam's CDN into ~/.cache/sekaipop/steam-avatars.
"""

import base64
import hashlib
import json
import os
import socket
import struct
import subprocess
import sys
import threading
import time
import urllib.parse
import urllib.request

PORT = 8080
TARGET = "SharedJSContext"     # Steam's main UI context, where SteamClient lives
MARK = "__sekaipop_steam__"
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache"), "sekaipop", "steam-avatars")

# Runs inside Steam. Idempotent: run again on every heartbeat, so a reload of Steam's UI is
# hooked again within one beat. Holds Steam's toast back only while the heartbeat is fresh.
HOOK = r"""
(() => {
  const S = window.__sekaipopSteam || (window.__sekaipopSteam = { seen: 0, cbs: {}, n: 0 });
  S.seen = Date.now();
  const cn = SteamClient && SteamClient.ClientNotifications;
  if (!cn) return "nosteamclient";
  if (cn.DisplayClientNotification.__sekaipop) return "ok";
  const orig = cn.DisplayClientNotification.bind(cn);
  const wrapped = function (type, json, cb) {
    if (Date.now() - S.seen > 15000) return orig(type, json, cb);
    const id = String(++S.n);
    if (typeof cb === "function") S.cbs[id] = cb;
    const keys = Object.keys(S.cbs);
    if (keys.length > 50) delete S.cbs[keys[0]];
    console.log("__sekaipop_steam__" + JSON.stringify({ id: id, type: type, payload: json }));
  };
  wrapped.__sekaipop = true;
  cn.DisplayClientNotification = wrapped;
  return cn.DisplayClientNotification === wrapped ? "hooked" : "readonly";
})()
"""

UNHOOK = "window.__sekaipopSteam && (window.__sekaipopSteam.seen = 0)"


# ===== a minimal websocket client (RFC 6455: text frames, client masking) =====
class WS:
    def __init__(self, url):
        u = urllib.parse.urlparse(url)
        self.sock = socket.create_connection((u.hostname, u.port or 80), timeout=10)
        key = base64.b64encode(os.urandom(16)).decode()
        self.sock.sendall((
            "GET %s HTTP/1.1\r\nHost: %s:%d\r\nUpgrade: websocket\r\nConnection: Upgrade\r\n"
            "Sec-WebSocket-Key: %s\r\nSec-WebSocket-Version: 13\r\n\r\n"
            % (u.path or "/", u.hostname, u.port or 80, key)).encode())
        head = b""
        while b"\r\n\r\n" not in head:
            chunk = self.sock.recv(1)
            if not chunk:
                raise ConnectionError("closed during handshake")
            head += chunk
        if b" 101 " not in head.split(b"\r\n")[0]:
            raise ConnectionError("no websocket upgrade")
        self.sock.settimeout(None)
        self.lock = threading.Lock()

    def send(self, text):
        self.sock.sendall(frame(text.encode(), os.urandom(4)))

    def _exact(self, n):
        buf = b""
        while len(buf) < n:
            chunk = self.sock.recv(n - len(buf))
            if not chunk:
                raise ConnectionError("closed")
            buf += chunk
        return buf

    def recv(self):
        """The next text message (fragments joined); answers pings; None on close."""
        parts = []
        while True:
            b1, b2 = self._exact(2)
            op, n = b1 & 0x0F, b2 & 0x7F
            if n == 126:
                n = struct.unpack(">H", self._exact(2))[0]
            elif n == 127:
                n = struct.unpack(">Q", self._exact(8))[0]
            mask = self._exact(4) if b2 & 0x80 else None
            data = self._exact(n)
            if mask:
                data = bytes(c ^ mask[i % 4] for i, c in enumerate(data))
            if op == 0x8:
                return None
            if op == 0x9:
                with self.lock:
                    self.sock.sendall(frame(data, os.urandom(4), 0xA))
                continue
            if op in (0x0, 0x1, 0x2):
                parts.append(data)
                if b1 & 0x80:
                    return b"".join(parts).decode("utf-8", "replace")


def frame(data, mask, op=0x1):
    n = len(data)
    head = bytes([0x80 | op])
    if n < 126:
        head += bytes([0x80 | n])
    elif n < 65536:
        head += bytes([0x80 | 126]) + struct.pack(">H", n)
    else:
        head += bytes([0x80 | 127]) + struct.pack(">Q", n)
    return head + mask + bytes(c ^ mask[i % 4] for i, c in enumerate(data))


# ===== notifications =====
def parse(console_args):
    """A Runtime.consoleAPICalled event's args -> { id, title, body, icon } or None."""
    if not console_args:
        return None
    first = console_args[0].get("value")
    if not isinstance(first, str) or not first.startswith(MARK):
        return None
    try:
        msg = json.loads(first[len(MARK):])
        p = msg.get("payload")
        p = json.loads(p) if isinstance(p, str) else (p or {})
    except ValueError:
        return None
    title = str(p.get("title") or "Steam").strip()[:120]
    body = str(p.get("body") or "").strip()[:500]
    icon = p.get("icon") if isinstance(p.get("icon"), str) else ""
    return {"id": str(msg.get("id", "")), "title": title, "body": body, "icon": icon}


def avatar(url):
    """Steam's avatar URL -> a cached local file (notify-send wants a path), or ""."""
    if not url.startswith("https://"):
        return ""
    path = os.path.join(CACHE, hashlib.sha1(url.encode()).hexdigest() + ".jpg")
    if os.path.exists(path):
        return path
    try:
        os.makedirs(CACHE, exist_ok=True)
        req = urllib.request.Request(url, headers={"User-Agent": "sekaipop-steam/1.0"})
        with urllib.request.urlopen(req, timeout=5) as r:
            data = r.read(2 * 1024 * 1024)
        with open(path + ".tmp", "wb") as fh:
            fh.write(data)
        os.replace(path + ".tmp", path)
        return path
    except Exception:
        return ""


class Bridge:
    def __init__(self, ws):
        self.ws = ws
        self.next_id = 0
        self.alive = True

    def call(self, method, params=None):
        with self.ws.lock:
            self.next_id += 1
            self.ws.send(json.dumps({"id": self.next_id, "method": method, "params": params or {}}))

    def evaluate(self, expr):
        self.call("Runtime.evaluate", {"expression": expr})

    def show(self, n):
        icon = avatar(n["icon"]) or "material:sports_esports"
        cmd = ["notify-send", "-a", "Steam", "-i", icon, "-A", "default=Open", "--wait", n["title"], n["body"]]
        try:
            out = subprocess.run(cmd, capture_output=True, text=True, timeout=600).stdout.strip()
        except (OSError, subprocess.TimeoutExpired):
            return
        # Clicked: what Steam's own toast does (opens the chat).
        if out == "default" and self.alive and n["id"]:
            self.evaluate("(() => { const S = window.__sekaipopSteam; const f = S && S.cbs[%s]; "
                          "if (f) { delete S.cbs[%s]; f(); } })()" % (json.dumps(n["id"]), json.dumps(n["id"])))

    def heartbeat(self):
        while self.alive:
            try:
                self.evaluate(HOOK)
            except OSError:
                return
            time.sleep(5)

    def run(self):
        self.call("Runtime.enable")
        self.evaluate(HOOK)
        threading.Thread(target=self.heartbeat, daemon=True).start()
        while True:
            text = self.ws.recv()
            if text is None:
                break
            try:
                msg = json.loads(text)
            except ValueError:
                continue
            if msg.get("method") == "Runtime.consoleAPICalled":
                n = parse(msg.get("params", {}).get("args"))
                if n:
                    threading.Thread(target=self.show, args=(n,), daemon=True).start()
        self.alive = False


def target_url():
    with urllib.request.urlopen("http://127.0.0.1:%d/json" % PORT, timeout=3) as r:
        tabs = json.load(r)
    for t in tabs:
        if t.get("title") == TARGET and t.get("webSocketDebuggerUrl"):
            return t["webSocketDebuggerUrl"]
    return ""


def main():
    # Steam's UI takes a moment after the process starts: wait for the port and the context.
    url = ""
    for _ in range(60):
        try:
            url = target_url()
        except OSError:
            url = None
        if url:
            break
        time.sleep(2)
    if url is None:
        print("Steam's debugging port is closed: start Steam again after enabling it", file=sys.stderr)
        return 3
    if not url:
        print("Steam's UI context wasn't found", file=sys.stderr)
        return 1
    ws = WS(url)
    print("connected", flush=True)     # SteamNotifyService shows "On" from here
    bridge = Bridge(ws)
    try:
        bridge.run()
    except (ConnectionError, OSError):
        pass
    finally:
        bridge.alive = False
        try:
            bridge.evaluate(UNHOOK)
        except OSError:
            pass
    return 0


def selftest():
    f = frame(b"hi", b"\x00\x00\x00\x00")
    assert f == b"\x81\x82\x00\x00\x00\x00hi", f
    assert len(frame(b"x" * 200, b"abcd")) == 2 + 2 + 4 + 200
    payload = json.dumps({"title": "Alice", "body": "gg", "icon": "https://avatars.example/a.jpg", "tag": "message_1"})
    n = parse([{"value": MARK + json.dumps({"id": "3", "type": 2, "payload": payload})}])
    assert n == {"id": "3", "title": "Alice", "body": "gg", "icon": "https://avatars.example/a.jpg"}, n
    assert parse([{"value": "some other log"}]) is None
    assert parse([{"value": MARK + "{bad"}]) is None
    print("ok")


if __name__ == "__main__":
    if sys.argv[1:] == ["selftest"]:
        selftest()
        sys.exit(0)
    try:
        sys.exit(main())
    except KeyboardInterrupt:
        sys.exit(0)
