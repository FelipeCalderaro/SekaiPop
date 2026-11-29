#!/usr/bin/env python3
"""Native messaging host for the SekaiPop Fill extension (docs/PASSWORDS.md, "In the browser").

The browser starts this for each fill request. It asks the shell to bring the password phone
up for the page's address and waits for your pick, then hands the login back to the extension,
which types it into the page. The same private-FIFO handshake askpass.sh uses:

  1. make a FIFO (mode 600) named sekaipop-fill.<random> in $XDG_RUNTIME_DIR
  2. qs -c sekaipop ipc call password fill <fifo> <url> <title>
  3. read "1{json}" (username + password) or "0" (cancelled) from it

Messages (native messaging: 4-byte length + JSON, both ways):
  {"type": "ping"}                      -> {"ok": true, "version": 1}
  {"type": "fill", "url", "title"}      -> {"ok": true, "username", "password"} | {"ok": false, "error"}

Stdlib only. Nothing is written to disk; the FIFO is removed when this exits.
"""
import json
import os
import secrets
import select
import struct
import subprocess
import sys
import time

VERSION = 1
WAIT_SECONDS = 180
CONFIG = os.environ.get("qsConfig") or "sekaipop"


def read_message():
    raw = sys.stdin.buffer.read(4)
    if len(raw) < 4:
        return None
    (n,) = struct.unpack("=I", raw)
    if n > 1 << 20:
        return None
    return json.loads(sys.stdin.buffer.read(n).decode("utf-8"))


def send(obj):
    data = json.dumps(obj).encode("utf-8")
    sys.stdout.buffer.write(struct.pack("=I", len(data)))
    sys.stdout.buffer.write(data)
    sys.stdout.buffer.flush()


def parse_reply(data):
    """None while incomplete; else the reply dict."""
    if not data:
        return None
    if data[:1] == b"0":
        return {"ok": False, "error": "cancelled"}
    if data[:1] != b"1":
        return {"ok": False, "error": "bad reply from the shell"}
    try:
        j = json.loads(data[1:].decode("utf-8"))
    except (ValueError, UnicodeDecodeError):
        return None  # not all of it yet
    return {"ok": True, "username": str(j.get("username", "")), "password": str(j.get("password", ""))}


def fill(url, title):
    if not isinstance(url, str) or not url.startswith(("https://", "http://")):
        return {"ok": False, "error": "only web pages"}
    rt = os.environ.get("XDG_RUNTIME_DIR") or "/run/user/%d" % os.getuid()
    path = os.path.join(rt, "sekaipop-fill." + secrets.token_hex(6))
    os.mkfifo(path, 0o600)
    try:
        try:
            r = subprocess.run(["qs", "-c", CONFIG, "ipc", "call", "password", "fill", path, url[:2000], str(title or "")[:300]],
                               capture_output=True, timeout=10)
        except (OSError, subprocess.TimeoutExpired):
            return {"ok": False, "error": "couldn't reach the shell"}
        if r.returncode != 0:
            return {"ok": False, "error": "the shell isn't running"}
        # Read end non-blocking, plus a write end of our own so the FIFO never reads as EOF
        # before the shell has written; the reply is complete once it parses.
        rfd = os.open(path, os.O_RDONLY | os.O_NONBLOCK)
        wfd = os.open(path, os.O_WRONLY | os.O_NONBLOCK)
        data = b""
        deadline = time.time() + WAIT_SECONDS
        try:
            while time.time() < deadline:
                ready, _, _ = select.select([rfd, sys.stdin], [], [], 1.0)
                if sys.stdin in ready and os.read(sys.stdin.fileno(), 1) == b"":
                    # the browser closed us (the tab went away): stop waiting
                    return {"ok": False, "error": "closed"}
                if rfd in ready:
                    chunk = os.read(rfd, 65536)
                    data += chunk
                    reply = parse_reply(data)
                    if reply is not None:
                        return reply
        finally:
            os.close(rfd)
            os.close(wfd)
        return {"ok": False, "error": "no answer"}
    finally:
        try:
            os.unlink(path)
        except OSError:
            pass


def main():
    msg = read_message()
    if not isinstance(msg, dict):
        return
    if msg.get("type") == "ping":
        send({"ok": True, "version": VERSION})
    elif msg.get("type") == "fill":
        send(fill(msg.get("url"), msg.get("title")))
    else:
        send({"ok": False, "error": "unknown request"})


if __name__ == "__main__":
    main()
