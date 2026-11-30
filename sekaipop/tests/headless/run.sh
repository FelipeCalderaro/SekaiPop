#!/bin/sh
# Draw one shell component in a throwaway Hyprland and take a screenshot, without touching
# your session: a headless Hyprland of its own, a copy of the shell, and a scratch HOME (so
# no setting, theme file or state of yours is read or written).
#
#   sh sekaipop/tests/headless/run.sh MODULE COMPONENT [options]
#
#   MODULE      the import, e.g. qs.modules.sekai.dock
#   COMPONENT   e.g. DockLayoutsCard (an item: it is put in a full-screen window), or with
#               --window a component that is a window itself (TodoWidget, PolkitPrompt)
#   --props 'a: 1; b: "x"'   properties for the component
#   --setup 'js'             JavaScript run 1 s after start (services are reachable: PasswordService...)
#   --then 'js'              JavaScript run 5 s after start (after what --setup started has loaded)
#   --then-at MS             when --then runs instead (ms after start: to catch an animation mid-way)
#   --late 'js'              JavaScript run 1 s before the screenshot (to log what happened: console.log)
#   --settings '{"k": v}'    settings.json for the scratch HOME (system-theme sync is off anyway)
#   --plugin DIR             link a plugin folder into the scratch HOME's plugins (repeatable)
#   --my-theme               use your theme (copies only ~/.local/state/sekaipop/{theme,custom-palette,dark,darker})
#   --hover X,Y              put the pointer there before the screenshot
#   --type TEXT              type TEXT (wtype) before the screenshot
#   --wait S                 seconds before the screenshot (default 6)
#   --out FILE               the screenshot (default: printed path in the scratch folder)
#
# Exit 1 when the shell logs a QML error (a type that isn't one, a property that doesn't
# exist, a TypeError / ReferenceError). Needs Hyprland, qs, grim (wtype for --type).

set -u
[ $# -ge 2 ] || { sed -n '2,28p' "$0"; exit 2; }
MODULE="$1"; COMP="$2"; shift 2
PLUGINS=""; PROPS=""; SETUP=""; THEN=""; THENAT=5000; LATE=""; SETTINGS="{}"; MYTHEME=0; HOVER=""; TYPE=""; WAIT=6; OUT=""; WINDOW=0
while [ $# -gt 0 ]; do
    case "$1" in
        --props) PROPS="$2"; shift ;;
        --setup) SETUP="$2"; shift ;;
        --then) THEN="$2"; shift ;;
        --then-at) THENAT="$2"; shift ;;
        --late) LATE="$2"; shift ;;
        --settings) SETTINGS="$2"; shift ;;
        --plugin) PLUGINS="$PLUGINS $(cd "$2" && pwd)"; shift ;;
        --my-theme) MYTHEME=1 ;;
        --hover) HOVER="$2"; shift ;;
        --type) TYPE="$2"; shift ;;
        --wait) WAIT="$2"; shift ;;
        --out) OUT="$2"; shift ;;
        --window) WINDOW=1 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
    shift
done
for t in Hyprland qs grim; do command -v "$t" >/dev/null || { echo "needs $t" >&2; exit 77; }; done

here=$(cd "$(dirname "$0")/../.." && pwd)            # the sekaipop folder
S=$(mktemp -d "${TMPDIR:-/tmp}/sekaipop-headless.XXXXXX")
trap 'pkill -f "qs -p $S/shell" 2>/dev/null; pkill -f "Hyprland --config $S/hyprland.lua" 2>/dev/null' EXIT
[ -n "$OUT" ] || OUT="$S/shot.png"

# the shell, without its tests; the scratch HOME
cp -a "$here" "$S/shell" && rm -rf "$S/shell/tests" "$S/shell/.git"
H="$S/home"; mkdir -p "$H/.config/sekaipop" "$H/.local/state/sekaipop" "$H/.cache" "$H/.local/share"
python3 -c 'import json,sys; d=json.loads(sys.argv[1]); d.setdefault("systemTheme.sync", False); d.setdefault("appTheme.hyprland", False); json.dump(d, open(sys.argv[2], "w"))' \
    "$SETTINGS" "$H/.config/sekaipop/settings.json" || exit 2
for p in $PLUGINS; do mkdir -p "$H/.config/sekaipop/plugins" && ln -s "$p" "$H/.config/sekaipop/plugins/$(basename "$p")"; done
if [ "$MYTHEME" = 1 ]; then
    for f in theme custom-palette dark darker; do
        [ -f "$HOME/.local/state/sekaipop/$f" ] && cp "$HOME/.local/state/sekaipop/$f" "$H/.local/state/sekaipop/"
    done
fi

if [ "$WINDOW" = 1 ]; then
    BODY="$COMP { $PROPS }"
else
    BODY="PanelWindow {
        anchors { top: true; left: true; right: true; bottom: true }
        color: \"#556677\"
        WlrLayershell.layer: WlrLayer.Overlay
        $COMP { x: 40; y: 40; $PROPS }
    }"
fi
cat > "$S/shell/shell.qml" <<QML
//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services
import $MODULE
ShellRoot {
    $BODY
    Timer { running: true; interval: 1000; onTriggered: { $SETUP } }
    Timer { running: true; interval: $THENAT; onTriggered: { $THEN } }
    Timer { running: true; interval: $(( (WAIT - 1) * 1000 )); onTriggered: { $LATE } }
}
QML

printf 'hl.monitor({ output = "", mode = "1920x1080@60", position = "0x0", scale = 1 })\n' > "$S/hyprland.lua"
(cd "$S" && HYPRLAND_HEADLESS_ONLY=1 timeout $((WAIT + 30)) Hyprland --config "$S/hyprland.lua" > "$S/hyprland.log" 2>&1 &)
sleep 4
HPID=$(pgrep -n -f "Hyprland --config $S/hyprland.lua")
[ -n "$HPID" ] || { echo "Hyprland didn't start (see $S/hyprland.log)" >&2; exit 1; }
set -- $(hyprctl instances -j | python3 -c "import json,sys;[print(i['instance'],i['wl_socket']) for i in json.load(sys.stdin) if i['pid']==$HPID]")
export HYPRLAND_INSTANCE_SIGNATURE="$1" WAYLAND_DISPLAY="$2"
(cd "$S" && HOME="$H" XDG_CONFIG_HOME="$H/.config" XDG_STATE_HOME="$H/.local/state" XDG_CACHE_HOME="$H/.cache" \
    XDG_DATA_HOME="$H/.local/share" timeout $((WAIT + 20)) qs -p "$S/shell" > "$S/qs.log" 2>&1 &) 2>/dev/null
sleep "$WAIT"
if [ -n "$HOVER" ]; then
    x=${HOVER%,*}; y=${HOVER#*,}
    for d in 0 3 6; do hyprctl eval "hl.dispatch(hl.dsp.cursor.move({ x = $((x + d)), y = $y }))" >/dev/null; sleep 0.3; done
fi
[ -n "$TYPE" ] && { wtype "$TYPE"; sleep 1; }
grim "$OUT" && echo "screenshot: $OUT"

errs=$(grep -E "ERROR|caused by|is not a type|Expected token|did not load|Cannot assign to non-existent|TypeError|ReferenceError|Cannot override FINAL" "$S/qs.log")
if [ -n "$errs" ]; then
    echo "$errs" | head -20
    echo "QML errors (whole log: $S/qs.log)" >&2
    exit 1
fi
grep -a ": LOG " "$S/qs.log" | sed 's/.*: LOG /log: /'
echo "no QML errors"
# the copy is 40 MB: gone after a clean run, unless the screenshot lives in it
case "$OUT" in "$S"/*) ;; *) pkill -f "qs -p $S/shell" 2>/dev/null; sleep 0.3; rm -rf "$S" ;; esac
