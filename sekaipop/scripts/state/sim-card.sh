#!/bin/sh

# Helper for SimCardService.qml: the Settings phone's SIM tray. A SIM card is the whole
# look of this desktop in one file: settings, theme, presets, layouts, plugins and their
# settings. Pop it out to keep or share it, slot one in to wear someone else's setup.
#
#   sim-card.sh export [file]   write a card (no file: ask with a save dialog, else
#                               ~/SekaiPop-<date>.sekaisim); prints the path
#   sim-card.sh import [file]   read a card (no file: ask with an open dialog); the
#                               current files go to a backup first; prints the backup
#   sim-card.sh list <file>     what a card holds
#   sim-card.sh choose          ask for a card with an open dialog; prints its path
#   sim-card.sh peek <file>     what a card is, as JSON (theme, when, what it holds) and its
#                               preview picture unpacked to a temp file ("preview": path or "")
#
# A card carries a small screenshot of the desktop it was made on (preview.png), taken as it
# is popped out, so whoever gets it can see the look before wearing it.
#
# A card is a gzipped tar of two folders, config/ (~/.config/sekaipop) and state/
# (~/.local/state/sekaipop). What is yours rather than the look stays out of it, so a card
# is safe to hand to someone: calendar links and tokens, notifications, notes, to-dos,
# clipboard pins, app usage, lyrics cache, the user card, plugin secrets and old backups.
# Importing merges: a file the card doesn't carry is left as it is.

mode="$1"
file="$2"
cfg="${XDG_CONFIG_HOME:-$HOME/.config}/sekaipop"
st="${XDG_STATE_HOME:-$HOME/.local/state}/sekaipop"

# The private part. Patterns for tar --exclude, relative to the card's root.
excludes="
config/calendars.json
config/*backup*
config/*.sim-backup-*
config/plugins/*/secret*
config/plugins/*/*.secret
config/plugins/*/*token*
state/notifications.json
state/app-usage.json
state/notes.json
state/todo.json
state/calendarcard.json
state/clip-pins*
state/lyrics*
state/usercard.json
state/sound-theme-before
state/terminal
state/welcome
"

die() { echo "sim-card: $*" >&2; exit 1; }

chooser() {
    for c in ${SEKAIPOP_CHOOSER:-} kdialog zenity yad; do
        case "$c" in zenity|kdialog|yad) ;; *) continue ;; esac
        command -v "$c" >/dev/null 2>&1 && { echo "$c"; return; }
    done
}

# ask save|open <start>
ask() {
    title="SekaiPop SIM card"
    case "$(chooser)" in
        kdialog) [ "$1" = save ] && kdialog --title "$title" --getsavefilename "$2" "*.sekaisim" 2>/dev/null \
                                 || { [ "$1" = open ] && kdialog --title "$title" --getopenfilename "$2" "*.sekaisim" 2>/dev/null; } ;;
        zenity)  if [ "$1" = save ]; then zenity --file-selection --save --confirm-overwrite --title="$title" --filename="$2" 2>/dev/null
                 else zenity --file-selection --title="$title" --filename="$2" --file-filter="*.sekaisim" 2>/dev/null; fi ;;
        yad)     if [ "$1" = save ]; then yad --file --save --title="$title" --filename="$2" 2>/dev/null
                 else yad --file --title="$title" --filename="$2" 2>/dev/null; fi ;;
        *) return 1 ;;
    esac
}

# Builds the two-folder tree in $1 (symlinks to the real folders: tar follows them with -h).
tree() {
    mkdir -p "$1"
    [ -d "$cfg" ] && ln -s "$cfg" "$1/config"
    [ -d "$st" ] && ln -s "$st" "$1/state"
}

ex_args() {
    for p in $excludes; do printf -- "--exclude=%s\n" "$p"; done
}

case "$mode" in
    export)
        [ -d "$cfg" ] || [ -d "$st" ] || die "nothing to put on a card yet"
        if [ -z "$file" ]; then
            def="$HOME/SekaiPop-$(date +%Y%m%d).sekaisim"
            file=$(ask save "$def") || file="$def"
            [ -n "$file" ] || exit 1
        fi
        case "$file" in *.sekaisim) ;; *) file="$file.sekaisim" ;; esac
        tmp=$(mktemp -d) || die "no temp folder"
        trap 'rm -rf "$tmp"' EXIT
        tree "$tmp/card"
        printf 'sekaipop-sim 1\n%s\n' "$(date -Iseconds)" > "$tmp/card/SIM"
        # the look, as a small picture of the focused monitor (no grim, no picture: the card still works)
        if command -v grim >/dev/null 2>&1; then
            mon=$(hyprctl -j monitors 2>/dev/null | python3 -c 'import json,sys
try: print(next(m["name"] for m in json.load(sys.stdin) if m.get("focused")))
except Exception: pass' 2>/dev/null)
            grim -s 0.3 ${mon:+-o "$mon"} "$tmp/card/preview.png" 2>/dev/null || rm -f "$tmp/card/preview.png"
        fi
        # shellcheck disable=SC2046
        (cd "$tmp/card" && tar -czhf "$tmp/out" $(ex_args) SIM $( [ -f preview.png ] && echo preview.png ) $( [ -d config ] && echo config ) $( [ -d state ] && echo state )) \
            || die "couldn't write the card"
        mv -f "$tmp/out" "$file" || die "couldn't save to $file"
        echo "$file"
        ;;
    import)
        if [ -z "$file" ]; then
            file=$(ask open "$HOME/") || die "install zenity (or kdialog / yad) to choose a card, or give its path"
            [ -n "$file" ] || exit 1
        fi
        [ -f "$file" ] || die "no such card: $file"
        tar -tzf "$file" 2>/dev/null | grep -qx 'SIM' || die "that isn't a SekaiPop SIM card"
        # Nothing may land outside the two folders.
        tar -tzf "$file" | grep -Ev '^(SIM|preview\.png|config(/.*)?|state(/.*)?)$' | grep -q . && die "the card has files outside its folders"
        tar -tzf "$file" | grep -q '\.\./' && die "the card has files outside its folders"
        tmp=$(mktemp -d) || die "no temp folder"
        trap 'rm -rf "$tmp"' EXIT
        tar -xzf "$file" -C "$tmp" --no-same-owner --no-same-permissions || die "couldn't read the card"
        stamp=$(date +%Y%m%d-%H%M%S)
        back="$HOME/.local/share/sekaipop/sim-backups/$stamp"
        mkdir -p "$back"
        [ -d "$cfg" ] && cp -a "$cfg" "$back/config"
        [ -d "$st" ] && cp -a "$st" "$back/state"
        [ -d "$tmp/config" ] && { mkdir -p "$cfg" && cp -a "$tmp/config/." "$cfg/"; }
        [ -d "$tmp/state" ] && { mkdir -p "$st" && cp -a "$tmp/state/." "$st/"; }
        echo "$back"
        ;;
    list)
        [ -f "$file" ] || die "no such card: $file"
        tar -tzf "$file"
        ;;
    choose)
        file=$(ask open "$HOME/") || die "install zenity (or kdialog / yad) to choose a card, or give its path"
        [ -n "$file" ] || exit 1
        echo "$file"
        ;;
    peek)
        [ -f "$file" ] || die "no such card: $file"
        names=$(tar -tzf "$file" 2>/dev/null) || die "that isn't a SekaiPop SIM card"
        printf '%s\n' "$names" | grep -qx 'SIM' || die "that isn't a SekaiPop SIM card"
        prev=""
        if printf '%s\n' "$names" | grep -qx 'preview.png'; then
            prev="${XDG_RUNTIME_DIR:-/tmp}/sekaipop-sim-preview-$$.png"
            tar -xzOf "$file" preview.png > "$prev" 2>/dev/null || prev=""
        fi
        made=$(tar -xzOf "$file" SIM 2>/dev/null | sed -n 2p)
        theme=$(tar -xzOf "$file" state/theme 2>/dev/null | head -1)
        mode=$( { tar -xzOf "$file" state/darker 2>/dev/null | grep -q 1 && echo darker; } || { tar -xzOf "$file" state/dark 2>/dev/null | grep -q 1 && echo dark; } || echo light)
        presets=$(printf '%s\n' "$names" | grep -c '^config/presets/[^/]*/$')
        plugins=$(printf '%s\n' "$names" | grep -c '^config/plugins/[^/]*/$')
        layouts=$(printf '%s\n' "$names" | grep -c '^config/app-presets/.*\.json$')
        python3 -c 'import json,sys; print(json.dumps({"file": sys.argv[1], "made": sys.argv[2], "theme": sys.argv[3], "mode": sys.argv[4],
            "presets": int(sys.argv[5]), "plugins": int(sys.argv[6]), "layouts": int(sys.argv[7]), "preview": sys.argv[8]}))' \
            "$file" "$made" "$theme" "$mode" "$presets" "$plugins" "$layouts" "$prev"
        ;;
    *)
        echo "usage: $0 export [file]|import [file]|list <file>|choose|peek <file>" >&2
        exit 2
        ;;
esac
