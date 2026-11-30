#!/usr/bin/env python3
"""sekaipop-mcp: the desktop shell as MCP tools (stdio), for any MCP client (an assistant, Claude Code, ...).

    {"command": "python3", "args": ["<sekaipop>/scripts/mcp/sekaipop-mcp.py"]}

Each tool is one `qs -c sekaipop ipc call ...` (or a hyprctl read). What is never offered: the password vault,
clipboard history, the lock screen, SDDM, power. Tools marked "write" change something you can undo; the client
decides whether to ask first. A screenshot is saved to a file and its path returned.

Self-check: python3 sekaipop-mcp.py --check   (every tool maps to an ipc function the running shell has)
"""
import json
import os
import subprocess
import sys
import time

QS = os.environ.get("SEKAIPOP_QS", "qs")

# name: (description, {arg: (type, description)}, risk, ipc target, ipc function, [arg names in order])
TOOLS = {
    "theme_get": ("The desktop theme in use.", {}, "read", "theme", "get", []),
    "theme_list": ("The desktop themes there are.", {}, "read", "theme", "list", []),
    "theme_set": ("Switch the desktop's colour theme (an id from theme_list). For a persona's look ('your theme', 'your desktop'), use preset_apply with her preset instead.", {"id": ("string", "theme id")}, "write", "theme", "set", ["id"]),
    "theme_mode": ("Light, dark or darker.", {"mode": ("string", "light | dark | darker")}, "write", "theme", "modeSet", ["mode"]),
    "wallpaper_get": ("The wallpaper's file.", {}, "read", "wallpaper", "get", []),
    "wallpaper_set": ("Set the wallpaper to an image or video file.", {"path": ("string", "absolute path")}, "write", "wallpaper", "set", ["path"]),
    "presets_list": ("The saved desktop presets: a whole look (theme, wallpaper, widgets). Personas usually have one named after them.", {}, "read", "presets", "list", []),
    "preset_apply": ("Put on a saved desktop preset (a name from presets_list, e.g. a persona's own preset: the whole look, theme and wallpaper included).", {"name": ("string", "preset name")}, "write", "presets", "apply", ["name"]),
    "layouts_list": ("The saved window layouts.", {}, "read", "layouts", "list", []),
    "layout_restore": ("Open and place the windows of a saved layout.", {"name": ("string", "layout name")}, "write", "layouts", "restore", ["name"]),
    "harmony": ("Colours that go with a HEX colour (sets the dock's Harmony tool).", {"hex": ("string", "#rrggbb")}, "write", "harmony", "set", ["hex"]),
    "focus_mode": ("Focus Mode on, off or toggled (hides notifications and distractions).", {"action": ("string", "enable | disable | toggle")}, "write", "focus", None, ["action"]),
    "focus_status": ("Whether Focus Mode is on.", {}, "read", "focus", "status", []),
    "game_mode": ("Game mode on, off or toggled.", {"action": ("string", "enable | disable | toggle")}, "write", "gamemode", None, ["action"]),
    "volume": ("Change the volume or mute.", {"action": ("string", "volumeUp | volumeDown | toggleMute | toggleMicMute")}, "write", "osd", None, ["action"]),
    "note_new": ("Put a new sticky note on the desktop.", {}, "write", "notes", "create", []),
    "todo_show": ("Show or hide the to-do card.", {"action": ("string", "show | hide | toggle")}, "write", "todo", None, ["action"]),
    "updates": ("Package updates waiting.", {}, "read", "updates", "get", []),
    "battery": ("Battery state.", {}, "read", "battery", "status", []),
    "idle_status": ("Idle and lock timers.", {}, "read", "idle", "status", []),
    "option_get": ("A shell setting by key (e.g. bar.weather).", {"key": ("string", "setting key")}, "read", "options", "get", ["key"]),
    "settings_open": ("Open the shell's Settings phone.", {}, "write", "settings", "toggle", []),
}
CHOICES = {"focus_mode": ("enable", "disable", "toggle"), "game_mode": ("enable", "disable", "toggle"),
           "volume": ("volumeUp", "volumeDown", "toggleMute", "toggleMicMute"), "todo_show": ("show", "hide", "toggle"),
           "theme_mode": ("light", "dark", "darker")}


def ipc(target, fn, args):
    r = subprocess.run([QS, "-c", "sekaipop", "ipc", "call", target, fn, *args], capture_output=True, text=True, timeout=15)
    if r.returncode:
        raise RuntimeError((r.stderr or r.stdout).strip() or f"ipc {target} {fn} failed")
    return r.stdout.strip() or "done"


def hypr(*args):
    return subprocess.run(["hyprctl", *args, "-j"], capture_output=True, text=True, timeout=5).stdout


def run(name, a):
    if name == "windows":
        ws = json.loads(hypr("clients") or "[]")
        return json.dumps([{"class": w["class"], "title": w["title"][:80], "workspace": w["workspace"]["name"],
                            "focused": w["focusHistoryID"] == 0} for w in ws])
    if name == "screenshot":
        out = os.path.join(os.environ.get("XDG_RUNTIME_DIR", "/tmp"), f"sekaipop-shot-{int(time.time())}.png")
        geo = a.get("region", "")
        subprocess.run(["grim", *(["-g", geo] if geo else []), out], check=True, timeout=15)
        return out
    desc, params, risk, target, fn, order = TOOLS[name]
    vals = [str(a.get(k, "")) for k in order]
    # The shell takes an unknown name silently: check it against the real list, and say which ones there are.
    known = {"theme_set": ("theme", "list", str.split), "preset_apply": ("presets", "list", str.splitlines)}.get(name)
    if known:
        names = [n.strip() for n in known[2](ipc(known[0], known[1], [])) if n.strip()]
        match = next((n for n in names if n.lower() == vals[0].strip().lower()), None)
        if not match:
            raise ValueError(f"no {target} called {vals[0]!r}; there are: {', '.join(names)}")
        vals[0] = match
    if name in CHOICES and vals[0] not in CHOICES[name]:
        raise ValueError(f"{order[0]} must be one of {', '.join(CHOICES[name])}")
    if fn is None:  # the action is the function
        fn, vals = vals[0], []
    return ipc(target, fn, vals)


EXTRA = {
    "windows": ("The open windows: class, title, workspace, which has the focus.", {}, "read"),
    "screenshot": ("A screenshot (the whole screen, or a region 'X,Y WxH'), saved to a file; returns its path.",
                   {"region": ("string", "optional 'X,Y WxH'")}, "read"),
}


def tool_list():
    out = []
    for name, (desc, params, risk, *_rest) in list(TOOLS.items()) + [(k, v) for k, v in EXTRA.items()]:
        props = {k: {"type": t, "description": d} for k, (t, d) in params.items()}
        if name in CHOICES:
            props[next(iter(params))]["enum"] = list(CHOICES[name])
        out.append({"name": name, "description": desc + f" [{risk}]",
                    "inputSchema": {"type": "object", "properties": props,
                                    "required": [k for k in params if not params[k][1].startswith("optional")]},
                    "annotations": {"readOnlyHint": risk == "read"}})
    return out


def handle(msg):
    m, mid = msg.get("method"), msg.get("id")
    if m == "initialize":
        res = {"protocolVersion": msg.get("params", {}).get("protocolVersion", "2025-06-18"),
               "capabilities": {"tools": {}}, "serverInfo": {"name": "sekaipop", "version": "1.0.0"}}
    elif m == "tools/list":
        res = {"tools": tool_list()}
    elif m == "tools/call":
        p = msg.get("params", {})
        try:
            if p.get("name") not in TOOLS and p.get("name") not in EXTRA:
                raise ValueError(f"no tool {p.get('name')}")
            res = {"content": [{"type": "text", "text": run(p["name"], p.get("arguments") or {})}]}
        except Exception as e:  # noqa: BLE001 (a tool's failure is the model's to read)
            res = {"content": [{"type": "text", "text": f"error: {e}"}], "isError": True}
    elif m == "ping":
        res = {}
    else:
        return None if mid is None else {"jsonrpc": "2.0", "id": mid, "error": {"code": -32601, "message": f"no method {m}"}}
    return None if mid is None else {"jsonrpc": "2.0", "id": mid, "result": res}


def check():
    """Every ipc-backed tool names a function the running shell offers (qs ipc show)."""
    shown = subprocess.run([QS, "-c", "sekaipop", "ipc", "show"], capture_output=True, text=True, timeout=15).stdout
    have, target = set(), None
    for line in shown.splitlines():
        if line.startswith("target "):
            target = line.split()[1]
        elif "function " in line and target:
            have.add((target, line.split("function ")[1].split("(")[0]))
    bad = []
    for name, (_d, _p, _r, target, fn, _o) in TOOLS.items():
        for f in ([fn] if fn else list(CHOICES[name])):
            if name == "theme_mode":
                f = "modeSet"
            if (target, f) not in have:
                bad.append(f"{name}: {target} {f}")
    assert not bad, "missing ipc functions: " + ", ".join(bad)
    assert len(tool_list()) == len(TOOLS) + len(EXTRA)
    assert handle({"jsonrpc": "2.0", "id": 1, "method": "tools/call", "params": {"name": "nope"}})["result"]["isError"]
    print(f"sekaipop-mcp: {len(TOOLS) + len(EXTRA)} tools, all mapped")


def main():
    if "--check" in sys.argv:
        return check()
    for line in sys.stdin:
        try:
            msg = json.loads(line)
        except ValueError:
            continue
        out = handle(msg)
        if out is not None:
            sys.stdout.write(json.dumps(out) + "\n")
            sys.stdout.flush()


if __name__ == "__main__":
    main()
