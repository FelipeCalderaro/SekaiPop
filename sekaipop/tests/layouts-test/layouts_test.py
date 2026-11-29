# python3 -B tests/layouts-test/layouts_test.py   (run from the sekaipop folder)
# The dock's Layouts (scripts/layouts/app-presets.py): how a recorded terminal comes back in each
# mode, the never-run list, options read from settings.json, and the tiling tree.
import importlib.util, json, os, shlex, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("ap", os.path.join(here, "..", "..", "scripts", "layouts", "app-presets.py"))
ap = importlib.util.module_from_spec(spec)
spec.loader.exec_module(ap)

t = {"kind": "kitty", "shell": "/usr/bin/fish", "cwd": "/tmp", "cmd": "nvim 'my notes.md'"}
never = {"sudo", "rm"}

run = shlex.split(ap.terminal_cmd(t, "run", never))
assert run[:3] == ["kitty", "--directory", "/tmp"], run
assert run[3:5] == ["sh", "-c"]
assert "nvim 'my notes.md'; exec /usr/bin/fish" in run[5], run[5]
print("ok  run: in its folder, the command, then the shell")

folder = shlex.split(ap.terminal_cmd(t, "folder", never))[5]
assert "nvim" not in folder and folder.endswith("exec /usr/bin/fish"), folder
print("ok  folder: only the folder")

for cmd in ("sudo pacman -Syu", "rm -rf build", "/usr/bin/sudo -i", "bash"):
    inner = shlex.split(ap.terminal_cmd(dict(t, cmd=cmd), "run", never | {"bash"}))[5]
    assert cmd.split()[0].split("/")[-1] not in inner.split("exec")[0], (cmd, inner)
print("ok  never-run programs (and a bare shell) are not run again")

gone = shlex.split(ap.terminal_cmd(dict(t, cwd="/does/not/exist"), "folder", never))
assert gone[2] == os.path.expanduser("~"), gone
print("ok  a folder that is gone: home")

for kind in ("foot", "alacritty", "org.wezfurlong.wezterm", "com.mitchellh.ghostty", "konsole", "xterm"):
    line = ap.terminal_cmd(dict(t, kind=kind), "run", never)
    assert "nvim" in line and "sh -c" in line, (kind, line)
print("ok  every known terminal gets its own open-in-folder form")

with tempfile.TemporaryDirectory() as d:
    os.makedirs(os.path.join(d, "sekaipop"))
    ap.CONFIG = os.path.join(d, "sekaipop")
    assert ap.option("layout.terminals") == "run", "default without a settings file"
    with open(os.path.join(ap.CONFIG, "settings.json"), "w") as f:
        json.dump({"layout.terminals": "folder", "layout.reuseOpen": "yes"}, f)
    assert ap.option("layout.terminals") == "folder", "read from settings.json"
    assert ap.option("layout.reuseOpen") is True, "a value of the wrong type falls back to the default"
print("ok  options come from the shell's settings, with its defaults")

k1, k2 = {"at": [0, 0], "size": [700, 500]}, {"at": [0, 510], "size": [700, 500]}
z = {"at": [710, 0], "size": [1300, 1010]}
tree = ap.split_tree([z, k2, k1])
assert tree[0] == "r" and tree[3] is z and tree[2][0] == "d"
print("ok  tiling tree")
print("layouts_test: all passed")
