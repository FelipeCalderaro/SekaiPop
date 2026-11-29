import QtQuick
import Quickshell.Hyprland
import "Combo.js" as C

// The one combo, shared by the entry on every monitor (docs/PLUGINS.md, "A service"). Counts
// Hyprland's own events (never your keystrokes) while an entry is on a bar.
QtObject {
    id: svc
    required property var host

    property int combo: 0
    property int best: 0
    property string judgment: ""   // shown for a moment after a combo breaks
    property int hits: 0           // goes up on every hit, for the entry's pop
    property double lastHit: 0

    function hit() {
        svc.combo++
        svc.best = Math.max(svc.best, svc.combo)
        svc.hits++
        svc.judgment = ""
        breaker.restart()
    }

    property Connections events: Connections {
        target: svc.host.working ? Hyprland : null
        function onRawEvent(e) {
            const now = Date.now()
            if (!C.counts(e.name, now, svc.lastHit))
                return
            svc.lastHit = now
            svc.hit()
        }
    }

    property Timer breaker: Timer {
        id: breaker
        interval: Math.max(1, svc.host.settings.windowSeconds) * 1000
        onTriggered: {
            svc.judgment = C.judge(svc.combo)
            svc.combo = 0
            if (svc.judgment)
                clear.restart()
        }
    }

    property Timer clear: Timer {
        id: clear
        interval: 2500
        onTriggered: svc.judgment = ""
    }
}
