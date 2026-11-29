#!/usr/bin/env python3
"""Window layouts (the dock's Layouts tool, DockLayoutsCard.qml; docs/LAYOUTS.md). Hyprland, Lua config.

  app-presets.py save NAME [WS ...]   snapshot the open windows (only workspaces WS; none given:
                                      `layout.workspaces` decides, all or the current one)
  app-presets.py load NAME            open them again on their workspaces, in the same tiling
  app-presets.py list [--json]
  app-presets.py delete NAME

Terminals are recorded with what runs in them: the shell, its folder and the command in the
foreground (read from /proc). Restoring opens the terminal in that folder and, depending on
`layout.terminals`, runs the command again (a shell prompt is left when it ends), only opens
the folder, or just opens the terminal. A command whose program is in `layout.neverRun` (sudo,
rm, dd...) is never run again: that terminal only opens in its folder.

Options are read from the shell's settings (~/.config/sekaipop/settings.json), so a layout
restored from the app launcher behaves the same as one restored from the dock.

Presets are ~/.config/sekaipop/app-presets/NAME.json; "cmd" is guessed from the app's .desktop
entry (or its command line) and can be edited. Saving also writes a .desktop entry, so the preset
shows up in the app launcher as "Preset: NAME".

Tiling is rebuilt by cutting the saved rectangles into a dwindle split tree and replaying it with
`preselect` + `splitratio`. A window of the same class that is already open is moved instead of
launching another one (Discord, Spotify...).
"""
import configparser
import glob
import json
import os
import re
import shlex
import shutil
import subprocess
import sys
import time

CONFIG = os.path.join(os.environ.get("XDG_CONFIG_HOME") or os.path.expanduser("~/.config"), "sekaipop")
DIR = os.path.join(CONFIG, "app-presets")

# The shell's options (SettingsService.qml), with the same defaults.
DEFAULTS = {
    "layout.workspaces": "current",  # current | all
    "layout.terminals": "run",       # run | folder | plain
    "layout.neverRun": "sudo su doas pkexec rm dd mkfs shred wipefs shutdown reboot poweroff halt",
    "layout.reuseOpen": True,        # an app already open is moved into place instead of opened again
    "layout.floating": True,         # floating windows come back where they were
    "layout.launcher": True,         # each layout is also an app launcher entry ("Layout: NAME")
}


def option(key):
    try:
        with open(os.path.join(CONFIG, "settings.json")) as f:
            v = json.load(f).get(key)
    except (OSError, ValueError):
        v = None
    d = DEFAULTS[key]
    return v if isinstance(v, type(d)) else d
APPS = os.path.expanduser("~/.local/share/applications")
TOL = 40        # px: gaps between tiles
TIMEOUT = 60    # s: wait for one app's window (an AppImage with a backend to start takes a while)


def clients():
    out = subprocess.check_output(["hyprctl", "-j", "clients"])
    return [c for c in json.loads(out) if c["mapped"] and not c["hidden"] and c["workspace"]["id"] > 0]


def dispatch(lua):
    subprocess.run(["hyprctl", "dispatch", lua], stdout=subprocess.DEVNULL)


def addr(c):
    return f'window = "address:{c["address"]}"'


# ---------- terminals ----------

SHELLS = {"bash", "zsh", "fish", "sh", "dash", "ksh", "mksh", "tcsh", "csh", "nu", "elvish", "xonsh", "oil", "osh", "ysh"}

# class (lower case) -> how to open that terminal in a folder running `sh -c INNER`
TERMINALS = {
    "kitty": lambda cwd, inner: ["kitty", "--directory", cwd, "sh", "-c", inner],
    "foot": lambda cwd, inner: ["foot", "-D", cwd, "sh", "-c", inner],
    "alacritty": lambda cwd, inner: ["alacritty", "--working-directory", cwd, "-e", "sh", "-c", inner],
    "org.wezfurlong.wezterm": lambda cwd, inner: ["wezterm", "start", "--cwd", cwd, "--", "sh", "-c", inner],
    "com.mitchellh.ghostty": lambda cwd, inner: ["ghostty", "--working-directory=" + cwd, "-e", "sh", "-c", inner],
    "org.kde.konsole": lambda cwd, inner: ["konsole", "--workdir", cwd, "-e", "sh", "-c", inner],
    "konsole": lambda cwd, inner: ["konsole", "--workdir", cwd, "-e", "sh", "-c", inner],
    "xterm": lambda cwd, inner: ["xterm", "-e", "sh", "-c", inner],
    "kgx": lambda cwd, inner: ["kgx", "--working-directory", cwd, "-e", "sh", "-c", inner],
}


def proc_stat(pid):
    """(comm, ppid, pgid, tpgid) of a process, or None."""
    try:
        with open(f"/proc/{pid}/stat") as f:
            raw = f.read()
    except OSError:
        return None
    comm = raw[raw.index("(") + 1:raw.rindex(")")]
    rest = raw[raw.rindex(")") + 2:].split()
    return comm, int(rest[1]), int(rest[2]), int(rest[5])


def children_map():
    kids = {}
    for d in os.listdir("/proc"):
        if d.isdigit():
            st = proc_stat(int(d))
            if st:
                kids.setdefault(st[1], []).append(int(d))
    return kids


def cmdline(pid):
    try:
        with open(f"/proc/{pid}/cmdline", "rb") as f:
            return [a.decode(errors="replace") for a in f.read().split(b"\0") if a]
    except OSError:
        return []


def cwd_of(pid):
    try:
        return os.readlink(f"/proc/{pid}/cwd")
    except OSError:
        return ""


def foreground(shell, kids=None):
    """The command running in the foreground of a shell (one shell deep), or [] when it waits."""
    st = proc_stat(shell)
    if not st or st[3] <= 0:
        return [], shell
    fg = st[3]                                # the foreground process group's leader
    if fg == st[2]:
        # the shell's own group has the terminal: idle at its prompt, or running something
        # before job control is on (a command in .bashrc): a child in the shell's own group
        # is that command (background jobs get groups of their own)
        for c in (kids or {}).get(shell, []):
            cst = proc_stat(c)
            if cst and cst[2] == st[2] and cst[0] not in SHELLS:
                return cmdline(c), c
        return [], shell
    fst = proc_stat(fg)
    if fst and fst[0] in SHELLS:              # a shell started inside the shell: look in it
        inner, at = foreground(fg, kids)
        return (inner, at) if inner else ([], fg)
    return cmdline(fg), fg


def terminal_of(window, kids):
    """For a terminal window: { kind, shell, cwd, cmd }, or None when it isn't one we know or
    its shell can't be told apart (one server process for every window)."""
    kind = window["class"].lower()
    if kind not in TERMINALS:
        return None
    # the shells under the terminal's process; with tabs, the one running something (else the first)
    shells, todo = [], list(kids.get(window["pid"], []))
    while todo:
        p = todo.pop(0)
        st = proc_stat(p)
        if st and st[0] in SHELLS:
            shells.append(p)
        else:
            todo.extend(kids.get(p, []))
    if not shells:
        return None
    best = None
    for sh in shells:
        cmd, at = foreground(sh, kids)
        if cmd or best is None:
            best = (sh, cmd, at)
        if cmd:
            break
    sh, cmd, at = best
    argv = cmdline(sh)
    return {"kind": kind, "shell": argv[0].lstrip("-") if argv else "sh",
            "cwd": cwd_of(at) or cwd_of(sh), "cmd": shlex.join(cmd) if cmd else ""}


def terminal_cmd(t, mode, never):
    """The command line that opens a recorded terminal again, as `mode` says."""
    cwd = t.get("cwd") or os.path.expanduser("~")
    if not os.path.isdir(cwd):
        cwd = os.path.expanduser("~")
    shell = t.get("shell") or "sh"
    if shutil.which(shell) is None and not os.path.isabs(shell):
        shell = os.environ.get("SHELL", "sh")
    run = t.get("cmd", "")
    if run:
        try:
            prog = os.path.basename(shlex.split(run)[0])
        except (ValueError, IndexError):
            prog = ""
        if prog in never or prog in SHELLS:
            run = ""
    if mode == "run" and run:
        inner = "cd %s 2>/dev/null; %s; exec %s" % (shlex.quote(cwd), run, shlex.quote(shell))
    else:
        inner = "cd %s 2>/dev/null; exec %s" % (shlex.quote(cwd), shlex.quote(shell))
    return shlex.join(TERMINALS[t["kind"]](cwd, inner))


# ---------- save ----------

def desktop_cmd(cls):
    """Exec= of the .desktop entry for a window class, or None."""
    dirs = [APPS] + [os.path.join(d, "applications") for d in
                     os.environ.get("XDG_DATA_DIRS", "/usr/local/share:/usr/share").split(":")]
    low = cls.lower()
    for path in (p for d in dirs for p in glob.glob(os.path.join(d, "*.desktop"))):
        name = os.path.basename(path)[:-8].lower()
        if name.startswith("sekaipop-app-preset-"):
            continue
        cp = configparser.ConfigParser(interpolation=None, strict=False)
        try:
            cp.read(path, encoding="utf-8")
            e = cp["Desktop Entry"]
        except Exception:
            continue
        if low in (e.get("StartupWMClass", "").lower(), name, name.rsplit(".", 1)[-1]) and "Exec" in e:
            return re.sub(r"\s*(%[a-zA-Z]|@@[a-z]?)", "", e["Exec"]).strip()
    return None


def save(name, wss):
    if not wss and option("layout.workspaces") == "current":
        wss = {json.loads(subprocess.check_output(["hyprctl", "-j", "activeworkspace"]))["id"]}
    wins = [c for c in clients() if not wss or c["workspace"]["id"] in wss]
    if not wins:
        sys.exit("no windows to save")
    kids = children_map()
    entries = []
    for c in sorted(wins, key=lambda c: (c["workspace"]["id"], c["at"][1], c["at"][0])):
        cmd = desktop_cmd(c["class"])
        if not cmd:
            cmd = shlex.join(cmdline(c["pid"]))
        e = {"class": c["class"], "title": c.get("title", ""), "cmd": cmd, "workspace": c["workspace"]["id"],
             "floating": c["floating"], "at": c["at"], "size": c["size"]}
        t = terminal_of(c, kids)
        if t:
            e["terminal"] = t
        entries.append(e)
    os.makedirs(DIR, exist_ok=True)
    with open(os.path.join(DIR, name + ".json"), "w") as f:
        json.dump({"windows": entries}, f, indent=2)
    entry = os.path.join(APPS, f"sekaipop-app-preset-{name}.desktop")
    if option("layout.launcher"):
        os.makedirs(APPS, exist_ok=True)
        with open(entry, "w") as f:
            f.write("[Desktop Entry]\nType=Application\nName=Layout: " + name +
                    "\nIcon=preferences-desktop-workspaces\n"
                    f"Exec=python3 {shlex.quote(os.path.abspath(__file__))} load {shlex.quote(name)}\n")
    elif os.path.exists(entry):
        os.remove(entry)
    terms = sum(1 for e in entries if "terminal" in e)
    print(f"saved {len(entries)} windows ({terms} terminals) to {name}")


# ---------- load ----------

def split_tree(items):
    """Cut tiled rectangles into a binary tree: a leaf item, or (dir, ratio, first, second)."""
    if len(items) == 1:
        return items[0]
    for axis, d in ((0, "r"), (1, "d")):
        lo = min(i["at"][axis] for i in items)
        hi = max(i["at"][axis] + i["size"][axis] for i in items)
        for cut in sorted({i["at"][axis] for i in items} - {lo}):
            a = [i for i in items if i["at"][axis] + i["size"][axis] <= cut + TOL]
            b = [i for i in items if i["at"][axis] >= cut - TOL]
            if a and b and len(a) + len(b) == len(items):
                return (d, 2 * (cut - lo) / (hi - lo), split_tree(a), split_tree(b))
    # not a guillotine layout (should not happen with dwindle): just stack the rest
    return ("r", 1.0, items[0], split_tree(items[1:]))


def first_leaf(node):
    return node if isinstance(node, dict) else first_leaf(node[2])


def open_window(entry, claimed):
    """Move an already-open, unclaimed window of this class to its workspace, or launch the app.
    Returns the client, or None on timeout. A terminal is always opened anew (with its folder
    and command), never taken from one already open."""
    ws = entry["workspace"]
    low = entry["class"].lower()
    before = clients()
    reuse = option("layout.reuseOpen") and "terminal" not in entry
    for c in (before if reuse else []):
        if c["class"].lower() == low and c["address"] not in claimed:
            dispatch(f"hl.dsp.window.move({{ workspace = {ws}, follow = false, {addr(c)} }})")
            break
    else:
        known = {c["address"] for c in before}
        cmd = entry["cmd"]
        if "terminal" in entry and entry["terminal"].get("kind") in TERMINALS:
            cmd = terminal_cmd(entry["terminal"], option("layout.terminals"), set(option("layout.neverRun").split()))
        dispatch(f'hl.dsp.exec_cmd([==[{cmd}]==], {{ workspace = "{ws} silent" }})')
        c = None
        end = time.time() + TIMEOUT
        while time.time() < end and not c:   # class can arrive late (Spotify), so match on it
            time.sleep(0.25)
            c = next((n for n in clients() if n["address"] not in known
                      and low in (n["class"].lower(), n.get("initialClass", "").lower())), None)
        if not c:
            print(f"timed out waiting for {entry['class']}", file=sys.stderr)
            return None
        if c["workspace"]["id"] != ws:  # an app-workspace rule moved it
            dispatch(f"hl.dsp.window.move({{ workspace = {ws}, follow = false, {addr(c)} }})")
    # a tiled slot needs a tiled window: a rule may open it floating (a terminal, say),
    # and a floating window takes no part in the splits build() makes
    if not entry["floating"] and c.get("floating"):
        dispatch(f'hl.dsp.window.float({{ action = "disable", {addr(c)} }})')
    claimed.add(c["address"])
    time.sleep(0.15)
    return c


def build(node, anchor, claimed):
    """`anchor` already fills this node's area; split it until the node's leaves are all open."""
    if isinstance(node, dict):
        return
    d, ratio, a, b = node
    if anchor:
        dispatch(f"hl.dsp.focus({{ {addr(anchor)} }})")
        dispatch(f'hl.dsp.layout("preselect {d}")')
    other = open_window(first_leaf(b), claimed)
    if anchor and other and abs(ratio - 1) > 0.02:
        dispatch(f"hl.dsp.focus({{ {addr(anchor)} }})")
        dispatch(f'hl.dsp.layout("splitratio {min(max(ratio, 0.1), 1.9) - 1:+.3f}")')
    build(a, anchor, claimed)
    build(b, other, claimed)


def load(name):
    with open(os.path.join(DIR, name + ".json")) as f:
        entries = json.load(f)["windows"]
    home_ws = json.loads(subprocess.check_output(["hyprctl", "-j", "activeworkspace"]))["id"]
    claimed = set()
    for ws in sorted({e["workspace"] for e in entries}):
        tiled = [e for e in entries if e["workspace"] == ws and not e["floating"]]
        if tiled:
            tree = split_tree(tiled)
            build(tree, open_window(first_leaf(tree), claimed), claimed)
        for e in (e for e in entries if e["workspace"] == ws and e["floating"]):
            c = open_window(e, claimed)
            if c and option("layout.floating"):
                dispatch(f'hl.dsp.window.float({{ action = "enable", {addr(c)} }})')
                dispatch(f"hl.dsp.window.resize({{ x = {e['size'][0]}, y = {e['size'][1]}, exact = true, {addr(c)} }})")
                dispatch(f"hl.dsp.window.move({{ x = {e['at'][0]}, y = {e['at'][1]}, {addr(c)} }})")
    dispatch(f"hl.dsp.focus({{ workspace = {home_ws} }})")


def main(argv):
    cmd, args = (argv[0], argv[1:]) if argv else ("", [])
    if args and not args[0].startswith("--") and not re.fullmatch(r"[\w-]+", args[0]):
        sys.exit("preset names are letters, digits, _ and -")
    if cmd == "save" and args:
        save(args[0], {int(w) for w in args[1:]})
    elif cmd == "load" and args:
        load(args[0])
    elif cmd == "list":
        paths = sorted(glob.glob(os.path.join(DIR, "*.json")), key=os.path.getmtime, reverse=True)
        if args and args[0] == "--json":
            out = []
            for p in paths:
                try:
                    with open(p) as f:
                        w = json.load(f)["windows"]
                except (OSError, ValueError, KeyError):
                    continue
                out.append({"name": os.path.basename(p)[:-5], "saved": int(os.path.getmtime(p)), "windows": len(w),
                            "terminals": sum(1 for e in w if "terminal" in e),
                            "workspaces": sorted({e["workspace"] for e in w}),
                            "apps": [e["class"] for e in w][:12]})
            print(json.dumps(out))
        else:
            for p in paths:
                print(os.path.basename(p)[:-5])
    elif cmd == "test":  # two stacked windows left of a tall one
        k1, k2 = {"at": [0, 0], "size": [700, 500]}, {"at": [0, 510], "size": [700, 500]}
        z = {"at": [710, 0], "size": [1300, 1010]}
        t = split_tree([z, k2, k1])
        assert t[0] == "r" and t[3] is z and t[2][:1] == ("d",) and t[2][2] is k1 and t[2][3] is k2, t
        print("ok")
    elif cmd == "delete" and args:
        for p in (os.path.join(DIR, args[0] + ".json"),
                  os.path.join(APPS, f"sekaipop-app-preset-{args[0]}.desktop")):
            if os.path.exists(p):
                os.remove(p)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main(sys.argv[1:])
