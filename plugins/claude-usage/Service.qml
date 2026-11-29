import QtQuick
import Quickshell
import Quickshell.Io
import "Usage.js" as U

// Claude Usage's one poller (docs/PLUGINS.md, "A service"): asks Anthropic's usage endpoint (the
// numbers Claude Code's /usage shows) every `minutes`, only while the widget is on screen.
//
// The token is Claude Code's own sign-in, read from ~/.claude/.credentials.json (or
// $CLAUDE_CONFIG_DIR) at each check and handed to curl on stdin (-H @-), so it is never in a
// command line or in QML. It goes only to api.anthropic.com. This never refreshes the token: when
// it runs out, running `claude` once does that.
QtObject {
    id: svc
    required property var host

    property var reply: null      // U.parseReply(...)
    property var lastGood: null   // the last reply with numbers, kept on screen through a failed check
    property var at: 0
    readonly property bool busy: fetch.running

    function refresh() {
        if (!fetch.running)
            fetch.running = true
    }

    property Timer timer: Timer {
        interval: Math.max(1, svc.host.settings.minutes) * 60000
        repeat: true
        running: svc.host.working
        triggeredOnStart: true
        onTriggered: svc.refresh()
    }

    // "Alert me when it resets": checks each minute against the last numbers, so a reset is caught
    // even while the widget is off screen or the machine slept through it. done[key] = the reset
    // already alerted, so each one is said once.
    property var done: ({})
    property Timer alarm: Timer {
        interval: 60000
        repeat: true
        running: svc.host.settings.alertOnReset === true && svc.lastGood !== null
        triggeredOnStart: true
        onTriggered: {
            for (const l of U.dueResets(svc.lastGood.limits, Date.now(), svc.done)) {
                svc.done[l.key] = l.resetsAt
                svc.notify(l.label + " has reset", "Your Claude Code limit is back to 100%.")
            }
        }
    }

    // The shell's notifications are the system's own: notify-send, and where that isn't installed
    // the same Notify call made straight over D-Bus with gdbus.
    function notify(title, body) {
        Quickshell.execDetached(["sh", "-c",
            'if command -v notify-send >/dev/null; then notify-send -a "Claude Usage" -i material:data_usage "$1" "$2"; ' +
            'else gdbus call --session --dest org.freedesktop.Notifications --object-path /org/freedesktop/Notifications ' +
            '--method org.freedesktop.Notifications.Notify "Claude Usage" 0 "" "$1" "$2" "[]" "{}" "int32 -1" >/dev/null; fi',
            "sh", title, body])
    }

    property Process fetch: Process {
        command: ["sh", "-c",
            'command -v jq >/dev/null && command -v curl >/dev/null || { echo "error nojq"; exit 0; }; ' +
            'f="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json"; ' +
            'tok=$(jq -r ".claudeAiOauth.accessToken // empty" "$f" 2>/dev/null); ' +
            '[ -n "$tok" ] || { echo "error nocreds"; exit 0; }; ' +
            'plan=$(jq -r ".claudeAiOauth.subscriptionType // empty" "$f" 2>/dev/null); ' +
            'body=$(printf "Authorization: Bearer %s\\nanthropic-beta: oauth-2025-04-20\\n" "$tok" | ' +
            'curl -s --max-time 20 -H @- -w "\\n%{http_code}" https://api.anthropic.com/api/oauth/usage) || { echo "error offline"; exit 0; }; ' +
            'echo "ok $plan"; printf "%s\\n" "$body"']
        stdout: StdioCollector {
            onStreamFinished: {
                const r = U.parseReply(text)
                svc.reply = r
                if (r.ok) {
                    svc.lastGood = r
                    svc.at = Date.now()
                }
            }
        }
    }
}
