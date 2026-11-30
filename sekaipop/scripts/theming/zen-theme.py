#!/usr/bin/env python3
"""Zen Browser target of app-theme.sh: the shell's colours and sticker look on Zen's own UI.

    zen-theme.py apply key=#rrggbb ...   write the theme into every Zen profile
    zen-theme.py revert                  take out everything apply added
    zen-theme.py status                  on | off | missing

Keys are the ones AppThemeService.colours() sends (bg fg surface hover muted accent accent2
ptLine shadow ...); missing ones fall back to Virtual Singer, Dark.

Every profile listed in profiles.ini under ~/.config/zen (and the older ~/.zen) gets:
  chrome/sekaipop-zen.css   ours, rewritten with the theme
  chrome/userChrome.css     one managed block at the top: `@import url("sekaipop-zen.css");`
  user.js                   one managed block: the pref that makes Zen read userChrome.css
Revert deletes those two blocks and our file, nothing else (the pref stays in prefs.js,
harmless). Zen reads userChrome.css only at start: a running Zen shows it after a restart.

Tests: SEKAIPOP_ZEN_ROOTS (":"-separated) replaces the profile roots.
"""
import configparser
import os
import shutil
import sys

MARK = "sekaipop: managed block, removed by Settings -> Desktop -> App colours (revert)"
CSS = "sekaipop-zen.css"
PREF = 'user_pref("toolkit.legacyUserProfileCustomizations.stylesheets", true);'
DEFAULTS = {
    "bg": "#232235", "fg": "#e4e4ec", "surface": "#2c2b42", "hover": "#383755",
    "muted": "#8f8f9f", "accent": "#04feee", "accent2": "#00ffcb", "ptLine": "#e4e4ec",
    "shadow": "#403f59", "selbg": "#235f6f",
}


def roots():
    env = os.environ.get("SEKAIPOP_ZEN_ROOTS")
    if env is not None:
        return [r for r in env.split(":") if r]
    home = os.path.expanduser("~")
    cfg = os.environ.get("XDG_CONFIG_HOME") or os.path.join(home, ".config")
    return [os.path.join(cfg, "zen"), os.path.join(home, ".zen")]


def profiles():
    out = []
    for root in roots():
        ini = configparser.ConfigParser(interpolation=None)
        ini.optionxform = str
        try:
            ini.read(os.path.join(root, "profiles.ini"), encoding="utf-8")
        except configparser.Error:
            continue
        for sec in ini.sections():
            p = ini[sec].get("Path")
            if not sec.startswith("Profile") or not p:
                continue
            path = os.path.join(root, p) if ini[sec].get("IsRelative", "1") == "1" else p
            if os.path.isdir(path):
                out.append(path)
    return out


# ===== the managed block: the MARK comment line and the one line after it =====
def read(path):
    try:
        with open(path, encoding="utf-8") as f:
            return f.read()
    except FileNotFoundError:
        return ""


def without_block(text):
    lines, out, skip = text.splitlines(True), [], 0
    for line in lines:
        if skip:
            skip -= 1
        elif MARK in line:
            skip = 1
        else:
            out.append(line)
    return "".join(out)


def set_block(path, comment, line, top):
    rest = without_block(read(path))
    block = comment % MARK + "\n" + line + "\n"
    if not top and rest and not rest.endswith("\n"):
        rest += "\n"
    with open(path, "w", encoding="utf-8") as f:
        f.write(block + rest if top else rest + block)


def drop_block(path):
    text = read(path)
    if MARK not in text:
        return
    rest = without_block(text)
    if rest.strip():
        with open(path, "w", encoding="utf-8") as f:
            f.write(rest)
    else:
        os.remove(path)


# ===== the stylesheet =====
def luminance(h):
    def lin(v):
        return v / 12.92 if v <= 0.03928 else ((v + 0.055) / 1.055) ** 2.4
    r, g, b = (lin(int(h.lstrip("#")[i:i + 2], 16) / 255) for i in (0, 2, 4))
    return 0.2126 * r + 0.7152 * g + 0.0722 * b


def ink(fill, a, b):
    """whichever of a and b reads better on fill"""
    lf = luminance(fill)
    con = lambda c: (max(lf, luminance(c)) + 0.05) / (min(lf, luminance(c)) + 0.05)
    return a if con(a) >= con(b) else b


def css(c):
    on_accent = ink(c["accent"], c["bg"], c["fg"])
    v = dict(c, onAccent=on_accent)
    return """/* Written by sekaipop (zen-theme.py). Do not edit: it is rewritten with the theme. */
:root, :root:is([lwtheme], [zen-workspace-id]) {
  --zen-primary-color: %(accent)s !important;
  --zen-colors-primary: %(surface)s !important;
  --zen-colors-secondary: %(hover)s !important;
  --zen-colors-tertiary: %(bg)s !important;
  --zen-colors-hover-bg: %(hover)s !important;
  --zen-colors-primary-foreground: %(fg)s !important;
  --zen-colors-border: %(ptLine)s !important;
  --zen-colors-border-contrast: %(muted)s !important;
  --zen-colors-input-bg: %(surface)s !important;
  --zen-dialog-background: %(surface)s !important;
  --zen-urlbar-background: %(surface)s !important;
  --zen-main-browser-background: %(bg)s !important;
  --zen-main-browser-background-toolbar: %(bg)s !important;
  --zen-themed-toolbar-bg-transparent: %(bg)s !important;
  --zen-toolbar-element-bg: %(surface)s !important;
  --zen-toolbar-element-bg-hover: %(hover)s !important;
  --zen-branding-bg: %(bg)s !important;
  --zen-branding-bg-reverse: %(fg)s !important;
  --toolbar-bg: %(bg)s !important;
  --toolbar-color: %(fg)s !important;
  --toolbar-field-background-color: %(surface)s !important;
  --toolbar-field-focus-background-color: %(surface)s !important;
  --toolbar-field-color: %(fg)s !important;
  --toolbar-field-focus-color: %(fg)s !important;
  --toolbarbutton-hover-background: %(hover)s !important;
  --arrowpanel-background: %(surface)s !important;
  --arrowpanel-color: %(fg)s !important;
  --arrowpanel-border-color: %(ptLine)s !important;
  --panel-separator-color: %(muted)s !important;
  --sidebar-background-color: %(bg)s !important;
  --sidebar-text-color: %(fg)s !important;
  --tab-selected-bgcolor: %(accent)s !important;
  --tab-selected-textcolor: %(onAccent)s !important;
  --link-color: %(accent)s !important;
  --focus-outline-color: %(accent)s !important;
  --in-content-page-background: %(bg)s !important;
  --in-content-primary-button-background: %(accent)s !important;
  --in-content-primary-button-text-color: %(onAccent)s !important;
  color: %(fg)s;
}

/* the window behind everything: Zen paints its workspace gradient on these (set from script) */
.zen-browser-generic-background::before,
.zen-browser-generic-background::after {
  background: %(bg)s !important;
}

/* the sticker look: an outline and a hard shadow on the selected tab and the address bar */
.tabbrowser-tab[selected] .tab-background,
.tabbrowser-tab[multiselected] .tab-background {
  background: %(accent)s !important;
  outline: 2px solid %(ptLine)s !important;
  outline-offset: -2px !important;
  box-shadow: 3px 3px 0 %(shadow)s !important;
}
.tabbrowser-tab:is([selected], [multiselected]) :is(.tab-label, .tab-close-button, .tab-icon-overlay) {
  color: %(onAccent)s !important;
  fill: %(onAccent)s !important;
}
.tabbrowser-tab:not([selected]):hover .tab-background {
  background: %(hover)s !important;
}
#urlbar .urlbar-background, #urlbar-background {
  background: %(surface)s !important;
  border: 2px solid %(ptLine)s !important;
  box-shadow: 3px 3px 0 %(shadow)s !important;
}
#urlbar[focused] .urlbar-background, #urlbar[focused] #urlbar-background {
  border-color: %(accent)s !important;
}
::selection { background: %(selbg)s !important; color: %(fg)s !important; }
""" % v


# ===== the commands =====
def apply(args):
    c = dict(DEFAULTS)
    for kv in args:
        k, _, val = kv.partition("=")
        if len(val) == 7 and val.startswith("#"):
            c[k] = val
    found = profiles()
    if not found:
        print("Zen Browser has no profile yet", file=sys.stderr)
        return 3
    for p in found:
        chrome = os.path.join(p, "chrome")
        os.makedirs(chrome, exist_ok=True)
        with open(os.path.join(chrome, CSS), "w", encoding="utf-8") as f:
            f.write(css(c))
        set_block(os.path.join(chrome, "userChrome.css"), "/* %s */", '@import url("%s");' % CSS, top=True)
        set_block(os.path.join(p, "user.js"), "// %s", PREF, top=False)
    return 0


def revert():
    for p in profiles():
        drop_block(os.path.join(p, "chrome", "userChrome.css"))
        drop_block(os.path.join(p, "user.js"))
        try:
            os.remove(os.path.join(p, "chrome", CSS))
        except FileNotFoundError:
            pass
    return 0


def status():
    found = profiles()
    if any(MARK in read(os.path.join(p, "chrome", "userChrome.css")) for p in found):
        return "on"
    if found or shutil.which("zen-browser") or shutil.which("zen"):
        return "off"
    return "missing"


def main(argv):
    cmd = argv[0] if argv else ""
    if cmd in ("apply", "sync"):
        return apply(argv[1:])
    if cmd == "revert":
        return revert()
    if cmd == "status":
        print(status())
        return 0
    print("usage: zen-theme.py apply k=#rrggbb ...|revert|status", file=sys.stderr)
    return 2


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
