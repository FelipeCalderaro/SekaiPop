pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Steam's notifications on the phone (scripts/steam/steam-notify.py): Steam draws its own toasts
// instead of using the desktop's notification server, so the bridge hooks Steam's UI through its
// local debugging port and re-sends them with notify-send.
//
// It runs only while Steam does: every few seconds `pgrep -x steam`; Steam up -> the bridge
// starts, Steam gone -> the bridge has already ended (its connection closes) or is stopped.
//
// "steam.notify" on creates ~/.local/share/Steam/.cef-enable-remote-debugging, which Steam reads
// when it starts (so Steam has to be started once more after switching it on); off removes it.
// That port lets any program on this computer drive the Steam client, which is why it is a
// switch (Settings -> General) and not always on.
Singleton {
    id: root

    readonly property bool enabled: SettingsService.flag("steam.notify")
    property bool steamUp: false
    // The bridge said Steam's port is closed: Steam was started before the switch was on.
    property bool needsRestart: false
    readonly property bool running: bridge.running
    property bool connected: false
    readonly property string flagFile: Quickshell.env("HOME") + "/.local/share/Steam/.cef-enable-remote-debugging"
    readonly property string script: Directories.script("steam/steam-notify.py")

    readonly property string status: !root.enabled ? "Off"
        : !root.steamUp ? "Starts with Steam"
        : root.needsRestart ? "Restart Steam once to turn it on"
        : root.connected ? "On" : "Starting…"

    onEnabledChanged: root.syncFlag()
    Component.onCompleted: root.syncFlag()

    function syncFlag() {
        if (!SettingsService.loaded)
            return
        if (root.enabled)
            Quickshell.execDetached(["sh", "-c", 'd="$(dirname "$1")"; [ -d "$d" ] && touch "$1"', "sh", root.flagFile])
        else {
            Quickshell.execDetached(["rm", "-f", root.flagFile])
            bridge.running = false
        }
    }

    Connections {
        target: SettingsService
        function onLoadedChanged() { root.syncFlag() }
    }

    Process {
        id: probe
        command: ["pgrep", "-x", "steam"]
        onExited: code => {
            root.steamUp = code === 0
            if (!root.steamUp) {
                root.needsRestart = false
                bridge.running = false
            } else if (root.enabled && !root.needsRestart && !bridge.running) {
                bridge.running = true
            }
        }
    }

    Timer {
        interval: 4000
        repeat: true
        running: root.enabled || bridge.running
        triggeredOnStart: true
        onTriggered: if (!probe.running) probe.running = true
    }

    Process {
        id: bridge
        command: ["python3", "-I", root.script]
        stdout: SplitParser {
            onRead: line => { if (line.trim() === "connected") root.connected = true }
        }
        stderr: StdioCollector { id: bridgeErr }
        onExited: code => {
            root.connected = false
            if (code === 3)
                root.needsRestart = true
            else if (code !== 0 && code !== 15 && bridgeErr.text.trim() !== "")
                console.warn("SteamNotifyService: " + bridgeErr.text.trim())
        }
    }

    IpcHandler {
        target: "steamnotify"
        function status(): string { return root.status }
    }
}
