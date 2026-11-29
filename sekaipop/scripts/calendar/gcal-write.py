#!/usr/bin/env python3
"""Writes the calendar card's own events to ONE Google Calendar (the primary calendar of the
account you connect) through the Google Calendar API, so an event added on the card is in your
agenda (and on your phone) too. Reading stays with ics-sync.py.

    gcal-write.py status          {"email": "..."} when connected, {} when not
    gcal-write.py connect         stdin: the OAuth client id, then the client secret (one per line).
                                  Opens the browser to sign in, waits up to 5 min, prints the email
    gcal-write.py forget          disconnect (deletes the saved token)
    gcal-write.py insert          stdin: an event JSON (title, date, time, note, remind) -> {"id": ...}
    gcal-write.py update <id>     stdin: an event JSON, changes that Google event
    gcal-write.py delete <id>     deletes that Google event (already gone counts as done)

The client is yours: Google Cloud Console > APIs & Services > enable "Google Calendar API",
then Credentials > Create OAuth client ID > Desktop app. Only the calendar.events scope is
asked. The client and the refresh token are kept in
${XDG_CONFIG_HOME:-~/.config}/sekaipop/google-calendar.json, readable by you only, and are
never printed. Every command answers with one JSON line on stdout; a failure is
{"error": "<one short line>"} (exit 1).
"""

import base64
import datetime as dt
import hashlib
import http.server
import json
import os
import secrets
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request

CFG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "sekaipop")
TOKEN_FILE = os.path.join(CFG, "google-calendar.json")
SCOPE = "https://www.googleapis.com/auth/calendar.events"
AUTH_URL = "https://accounts.google.com/o/oauth2/v2/auth"
TOKEN_URL = "https://oauth2.googleapis.com/token"
API = "https://www.googleapis.com/calendar/v3/calendars/primary"
TIMEOUT = 20


class Fail(Exception):
    pass


def write_private(path, data):
    os.makedirs(os.path.dirname(path), mode=0o700, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".tmp-")
    try:
        os.fchmod(fd, 0o600)
        with os.fdopen(fd, "w", encoding="utf-8") as fh:
            json.dump(data, fh)
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def load():
    try:
        with open(TOKEN_FILE, encoding="utf-8") as fh:
            d = json.load(fh)
        return d if isinstance(d, dict) and d.get("refresh_token") else None
    except (OSError, ValueError):
        return None


def request(url, data=None, method=None, token=None, body=None):
    headers = {"User-Agent": "sekaipop-calendar/1.0"}
    payload = None
    if data is not None:
        payload = urllib.parse.urlencode(data).encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    elif body is not None:
        payload = json.dumps(body).encode()
        headers["Content-Type"] = "application/json"
    if token:
        headers["Authorization"] = "Bearer " + token
    req = urllib.request.Request(url, data=payload, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=TIMEOUT) as resp:
            raw = resp.read()
            return resp.status, json.loads(raw) if raw else {}
    except urllib.error.HTTPError as e:
        try:
            detail = json.loads(e.read() or b"{}")
        except ValueError:
            detail = {}
        return e.code, detail
    except (urllib.error.URLError, TimeoutError):
        raise Fail("couldn't reach Google")


def access_token(cfg):
    code, r = request(TOKEN_URL, data={
        "client_id": cfg["client_id"], "client_secret": cfg["client_secret"],
        "refresh_token": cfg["refresh_token"], "grant_type": "refresh_token"})
    if code != 200 or "access_token" not in r:
        raise Fail("Google signed you out: connect the account again")
    return r["access_token"]


# ===== connect =====
def connect():
    client_id = sys.stdin.readline().strip()
    client_secret = sys.stdin.readline().strip()
    if not client_id.endswith(".apps.googleusercontent.com") or not client_secret:
        raise Fail("paste the Desktop app client ID (…apps.googleusercontent.com) and its secret")

    verifier = secrets.token_urlsafe(64)
    challenge = base64.urlsafe_b64encode(hashlib.sha256(verifier.encode()).digest()).rstrip(b"=").decode()
    state = secrets.token_urlsafe(24)
    got = {}

    class Handler(http.server.BaseHTTPRequestHandler):
        def do_GET(self):
            q = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
            if q.get("state", [""])[0] == state:
                got["code"] = q.get("code", [""])[0]
                got["error"] = q.get("error", [""])[0]
            self.send_response(200)
            self.send_header("Content-Type", "text/html; charset=utf-8")
            self.end_headers()
            ok = got.get("code")
            self.wfile.write(("<h2>%s</h2><p>You can close this tab.</p>" %
                              ("Calendar connected" if ok else "Not connected")).encode())

        def log_message(self, *a):
            pass

    server = http.server.HTTPServer(("127.0.0.1", 0), Handler)
    server.timeout = 1
    redirect = "http://127.0.0.1:%d/" % server.server_port
    url = AUTH_URL + "?" + urllib.parse.urlencode({
        "client_id": client_id, "redirect_uri": redirect, "response_type": "code", "scope": SCOPE,
        "access_type": "offline", "prompt": "consent", "state": state,
        "code_challenge": challenge, "code_challenge_method": "S256"})
    subprocess.Popen(["xdg-open", url], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

    deadline = time.monotonic() + 300
    while "code" not in got and time.monotonic() < deadline:
        server.handle_request()
    server.server_close()
    if not got.get("code"):
        raise Fail("sign-in cancelled" if got.get("error") else "sign-in timed out")

    code, r = request(TOKEN_URL, data={
        "client_id": client_id, "client_secret": client_secret, "code": got["code"],
        "redirect_uri": redirect, "grant_type": "authorization_code", "code_verifier": verifier})
    if code != 200 or not r.get("refresh_token"):
        raise Fail("Google refused the sign-in (is the Calendar API enabled for that client?)")
    code, cal = request(API, token=r["access_token"])
    if code != 200:
        raise Fail("signed in, but Google Calendar answered %d" % code)
    email = cal.get("id", "")
    write_private(TOKEN_FILE, {"client_id": client_id, "client_secret": client_secret,
                               "refresh_token": r["refresh_token"], "email": email})
    return email


# ===== events =====
def event_body(ev):
    """The card's event -> a Google event. A timed event lasts an hour (the card has no end)."""
    title = str(ev.get("title", "")).strip()[:200]
    date = str(ev.get("date", ""))
    t = str(ev.get("time", "") or "")
    try:
        day = dt.date.fromisoformat(date)
    except ValueError:
        raise Fail("not a day: " + date)
    if t:
        start = dt.datetime.combine(day, dt.time.fromisoformat(t)).astimezone()
        when = {"start": {"dateTime": start.isoformat()},
                "end": {"dateTime": (start + dt.timedelta(hours=1)).isoformat()}}
    else:
        when = {"start": {"date": day.isoformat()}, "end": {"date": (day + dt.timedelta(days=1)).isoformat()}}
    remind = [int(m) for m in (ev.get("remind") or []) if isinstance(m, (int, float)) and 0 <= m <= 40320][:5]
    body = dict(when, summary=title, location=str(ev.get("note", "") or "")[:240])
    body["reminders"] = {"useDefault": False, "overrides": [{"method": "popup", "minutes": m} for m in remind]} \
        if remind else {"useDefault": True}
    return body


def api(method, path, body=None):
    cfg = load()
    if not cfg:
        raise Fail("no Google account connected")
    code, r = request(API + path, method=method, token=access_token(cfg), body=body)
    return code, r


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    if cmd == "status":
        cfg = load()
        print(json.dumps({"email": cfg.get("email", "")} if cfg else {}))
    elif cmd == "connect":
        print(json.dumps({"email": connect()}))
    elif cmd == "forget":
        try:
            os.unlink(TOKEN_FILE)
        except FileNotFoundError:
            pass
        print("{}")
    elif cmd == "insert":
        code, r = api("POST", "/events", event_body(json.loads(sys.stdin.read())))
        if code not in (200, 201) or not r.get("id"):
            raise Fail("Google answered %d" % code)
        print(json.dumps({"id": r["id"]}))
    elif cmd == "update" and len(argv) > 2:
        code, _ = api("PATCH", "/events/" + urllib.parse.quote(argv[2]), event_body(json.loads(sys.stdin.read())))
        if code != 200:
            raise Fail("Google answered %d" % code)
        print("{}")
    elif cmd == "delete" and len(argv) > 2:
        code, _ = api("DELETE", "/events/" + urllib.parse.quote(argv[2]))
        if code not in (200, 204, 404, 410):
            raise Fail("Google answered %d" % code)
        print("{}")
    elif cmd == "selftest":
        b = event_body({"title": "A", "date": "2026-12-01", "time": "14:00", "remind": [10, 99999]})
        assert b["reminders"]["overrides"] == [{"method": "popup", "minutes": 10}]
        assert b["end"]["dateTime"][11:16] == "15:00"
        b = event_body({"title": "B", "date": "2026-12-31", "time": ""})
        assert b["end"] == {"date": "2027-01-01"} and b["reminders"] == {"useDefault": True}
        print("ok")
    else:
        print(__doc__, file=sys.stderr)
        return 2
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv))
    except Fail as f:
        print(json.dumps({"error": str(f)}))
        sys.exit(1)
    except (ValueError, KeyError) as e:
        print(json.dumps({"error": "bad event: %s" % e}))
        sys.exit(1)
