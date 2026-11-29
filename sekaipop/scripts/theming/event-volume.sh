#!/bin/sh

# The volume of notification sounds (the "event" / Notification role: notification popups'
# sounds, the bell, other apps' alerts), kept by WirePlumber per role and applied to every
# such sound. Settings > General > Sounds > Notification sounds (SoundService.qml). The shell's
# own click sounds are NOT on this role (UiSounds.qml plays them as "SekaiPop clicks"), so the
# two have their own volumes.
#
#   event-volume.sh get        prints 0-100 (the mixer's percent), or nothing when never set
#   event-volume.sh set <pct>  sets it: a second of silence is played on that role and its
#                              volume set, which WirePlumber saves for the role

state="${XDG_STATE_HOME:-$HOME/.local/state}/wireplumber/stream-properties"
silence="$(dirname "$0")/../../assets/sounds/ui/silence.wav"

case "$1" in
    get)
        [ -f "$state" ] || exit 0
        # effective level = volume x channel volume (linear); the mixer's percent is its cube root
        grep -o 'media.role:Notification={[^}]*}' "$state" | python3 -c '
import json, re, sys
t = sys.stdin.read()
if t:
    d = json.loads(t[t.index("{"):])
    ch = d.get("channelVolumes") or [1.0]
    lin = d.get("volume", 1.0) * (sum(ch) / len(ch))
    print(round(max(0.0, lin) ** (1 / 3) * 100))'
        ;;
    set)
        pct="$2"
        case "$pct" in ''|*[!0-9]*) echo "event-volume: give a percent, 0-100" >&2; exit 2 ;; esac
        [ "$pct" -gt 100 ] && pct=100
        command -v pw-play >/dev/null && command -v pactl >/dev/null || { echo "event-volume: needs pw-play and pactl (pipewire-pulse)" >&2; exit 1; }
        tag="sekaipop-event-volume-$$"
        pw-play --media-role=Notification --volume=1.0 -P "{ application.name = \"$tag\" }" "$silence" &
        pid=$!
        id=""
        for _ in 1 2 3 4 5 6 7 8 9 10; do
            sleep 0.05
            id=$(pactl list sink-inputs | awk -v t="\"$tag\"" '/^Sink Input #/{i=substr($3,2)} /application.name = /{if ($3==t) print i}')
            [ -n "$id" ] && break
        done
        [ -n "$id" ] && pactl set-sink-input-volume "$id" "${pct}%"
        wait "$pid" 2>/dev/null
        [ -n "$id" ] || { echo "event-volume: the stream didn't show up" >&2; exit 1; }
        ;;
    *) echo "usage: $0 get|set <0-100>" >&2; exit 2 ;;
esac
