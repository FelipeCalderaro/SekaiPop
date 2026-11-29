#!/usr/bin/env python3
# The keystroke overlay's feed (services/KeystrokeService.qml): reads every keyboard and mouse
# from /dev/input with python-evdev and prints one JSON line per thing pressed:
#   {"k": "Q", "m": ["SUPER"]}          a key, with the modifiers held
#   {"k": "SUPER", "m": []}             a modifier tapped on its own
#   {"k": "Q", "m": ["SUPER"], "r": 1}  the key held down (auto-repeat)
#   {"b": "Left Click", "m": ["CTRL"]}  a mouse button
#   {"d": "LEFTSHIFT", "v": 1}          a key going down (1) or up (0), by its evdev name: for the
#                                       keyboard look, which shows what is held
# Nothing is stored or sent anywhere: stdout only.
#
# Needs read access to /dev/input/event* (the `input` group); the service runs it through pkexec
# otherwise. Since a root process can't be signalled by the shell, it stops by itself on "q" or
# end of file on stdin, or when the shell that started it is gone.
#   --probe   exit 0 if at least one input device can be opened, 1 if not
import json
import os
import select
import sys
import time

import evdev
from evdev import ecodes as e

MODS = {
    e.KEY_LEFTMETA: "SUPER", e.KEY_RIGHTMETA: "SUPER",
    e.KEY_LEFTCTRL: "CTRL", e.KEY_RIGHTCTRL: "CTRL",
    e.KEY_LEFTALT: "ALT", e.KEY_RIGHTALT: "ALT",
    e.KEY_LEFTSHIFT: "SHIFT", e.KEY_RIGHTSHIFT: "SHIFT",
}
ORDER = ["SUPER", "CTRL", "ALT", "SHIFT"]
BUTTONS = {
    e.BTN_LEFT: "Left Click", e.BTN_RIGHT: "Right Click", e.BTN_MIDDLE: "Middle Click",
    e.BTN_SIDE: "Mouse 4", e.BTN_EXTRA: "Mouse 5",
}
NAMES = {
    "SPACE": "Space", "ENTER": "Enter", "KPENTER": "Enter", "ESC": "Esc", "BACKSPACE": "Backspace",
    "TAB": "Tab", "DELETE": "Del", "INSERT": "Ins", "HOME": "Home", "END": "End",
    "PAGEUP": "PgUp", "PAGEDOWN": "PgDn", "CAPSLOCK": "Caps",
    "LEFT": "←", "RIGHT": "→", "UP": "↑", "DOWN": "↓",
    "MINUS": "-", "EQUAL": "=", "LEFTBRACE": "[", "RIGHTBRACE": "]", "SEMICOLON": ";",
    "APOSTROPHE": "'", "GRAVE": "`", "BACKSLASH": "\\", "COMMA": ",", "DOT": ".", "SLASH": "/",
    "SYSRQ": "Print", "PRINT": "Print", "COMPOSE": "Menu",
    "VOLUMEUP": "Vol+", "VOLUMEDOWN": "Vol-", "MUTE": "Mute",
    "PLAYPAUSE": "Play", "NEXTSONG": "Next", "PREVIOUSSONG": "Prev",
    "BRIGHTNESSUP": "Bright+", "BRIGHTNESSDOWN": "Bright-",
}


def key_name(code):
    raw = e.KEY.get(code, "KEY_%d" % code)
    if isinstance(raw, (list, tuple)):
        raw = raw[0]
    s = raw[4:] if raw.startswith("KEY_") else raw
    if s in NAMES:
        return NAMES[s]
    if s.startswith("KP") and len(s) > 2:
        return "Num " + s[2:].title()
    return s if len(s) <= 1 or s[0] == "F" and s[1:].isdigit() else s.title()


def open_devices(known):
    """Opens keyboards and mice not already open (a device plugged in later is picked up)."""
    for path in evdev.list_devices():
        if path in known:
            continue
        try:
            d = evdev.InputDevice(path)
        except OSError:
            continue
        keys = d.capabilities().get(e.EV_KEY, [])
        if e.KEY_A in keys or e.BTN_LEFT in keys:
            known[path] = d
        else:
            d.close()


class State:
    """Turns raw key / button events into what the overlay shows."""

    def __init__(self):
        self.held = {}      # modifier code -> name, while held
        self.lone = None    # a modifier pressed with nothing else since: tapped alone if released so

    def mods(self):
        return [m for m in ORDER if m in self.held.values()]

    def handle(self, code, value):
        if code in MODS:
            if value == 1:
                self.held[code] = MODS[code]
                self.lone = code
            elif value == 0:
                self.held.pop(code, None)
                tapped = self.lone == code
                self.lone = None
                if tapped:
                    return [{"k": MODS[code], "m": self.mods()}]
            return []
        if code in BUTTONS:
            if value != 1:
                return []
            self.lone = None
            return [{"b": BUTTONS[code], "m": self.mods()}]
        # keyboard keys only (not joystick / tablet buttons)
        if value not in (1, 2) or e.BTN_MISC <= code < e.KEY_OK:
            return []
        self.lone = None
        out = {"k": key_name(code), "m": self.mods()}
        if value == 2:
            out["r"] = 1
        return [out]


def down_event(code, value):
    """A keyboard key going down or up (not repeats, not mouse buttons), or None."""
    if value not in (0, 1) or code in BUTTONS or e.BTN_MISC <= code < e.KEY_OK:
        return None
    raw = e.KEY.get(code, "KEY_%d" % code)
    if isinstance(raw, (list, tuple)):
        raw = raw[0]
    return {"d": raw[4:] if raw.startswith("KEY_") else raw, "v": value}


def emit(obj):
    sys.stdout.write(json.dumps(obj) + "\n")
    sys.stdout.flush()


def main():
    devices = {}
    open_devices(devices)
    if "--probe" in sys.argv:
        sys.exit(0 if devices else 1)
    if not devices:
        print("error noaccess", file=sys.stderr)
        sys.exit(1)

    parent = os.getppid()
    state = State()
    rescan = time.monotonic() + 5

    while True:
        fds = {d.fd: d for d in devices.values()}
        try:
            ready, _, _ = select.select(list(fds) + [sys.stdin], [], [], 1.0)
        except (OSError, ValueError):
            ready = []
        if os.getppid() != parent:
            return
        if sys.stdin in ready:
            line = sys.stdin.readline()
            if line == "" or line.strip() == "q":
                return
        for fd in ready:
            d = fds.get(fd)
            if d is None:
                continue
            try:
                events = list(d.read())
            except OSError:                     # unplugged
                devices.pop(d.path, None)
                continue
            for ev in events:
                if ev.type == e.EV_KEY:
                    raw = down_event(ev.code, ev.value)
                    if raw:
                        emit(raw)
                    for out in state.handle(ev.code, ev.value):
                        emit(out)
        if time.monotonic() > rescan:
            open_devices(devices)
            rescan = time.monotonic() + 5


def demo():
    """python3 keystrokes.py --test"""
    s = State()
    assert s.handle(e.KEY_LEFTMETA, 1) == []
    assert s.handle(e.KEY_Q, 1) == [{"k": "Q", "m": ["SUPER"]}]
    assert s.handle(e.KEY_Q, 0) == []
    assert s.handle(e.KEY_LEFTMETA, 0) == [], "SUPER+Q is not also a lone SUPER"
    assert s.handle(e.KEY_LEFTMETA, 1) == []
    assert s.handle(e.KEY_LEFTMETA, 0) == [{"k": "SUPER", "m": []}]
    s.handle(e.KEY_LEFTSHIFT, 1); s.handle(e.KEY_LEFTCTRL, 1)
    assert s.handle(e.KEY_T, 1) == [{"k": "T", "m": ["CTRL", "SHIFT"]}], "mods in fixed order"
    assert s.handle(e.KEY_T, 2) == [{"k": "T", "m": ["CTRL", "SHIFT"], "r": 1}]
    s.handle(e.KEY_LEFTSHIFT, 0); s.handle(e.KEY_LEFTCTRL, 0)
    assert s.handle(e.BTN_LEFT, 1) == [{"b": "Left Click", "m": []}]
    assert s.handle(e.BTN_LEFT, 0) == []
    s.handle(e.KEY_LEFTALT, 1)
    assert s.handle(e.BTN_LEFT, 1) == [{"b": "Left Click", "m": ["ALT"]}]
    assert s.handle(e.KEY_LEFTALT, 0) == [], "ALT+drag is not a lone ALT"
    assert down_event(e.KEY_LEFTSHIFT, 1) == {"d": "LEFTSHIFT", "v": 1}
    assert down_event(e.KEY_Q, 0) == {"d": "Q", "v": 0}
    assert down_event(e.KEY_Q, 2) is None and down_event(e.BTN_LEFT, 1) is None
    assert key_name(e.KEY_SPACE) == "Space" and key_name(e.KEY_F5) == "F5" and key_name(e.KEY_LEFT) == "←"
    print("ok")


if __name__ == "__main__":
    if "--test" in sys.argv:
        demo()
        sys.exit(0)
    try:
        main()
    except (KeyboardInterrupt, BrokenPipeError):
        pass
