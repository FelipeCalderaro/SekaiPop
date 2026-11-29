pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The keystroke overlay (modules/sekai/onScreenDisplay/KeystrokeOverlay.qml): shows the keys and
// key combinations you press, and the mouse buttons when "keystrokes.mouse" is on. Switched on
// from the Quick Panel's "Keystrokes" button (not remembered across restarts, so a restart never
// asks for a password by itself); right-clicking that button, or `setup`, lets you drag it and
// set its opacity.
//
// The keys come from scripts/keystrokes/keystrokes.py, which reads /dev/input. Without the
// `input` group it is started through pkexec (the shell's own polkit prompt).
//   qs -c sekaipop ipc call keystrokes toggle | setup
Singleton {
    id: root

    property bool on: false
    property bool setup: false
    property string error: ""

    // What is on screen, newest last: { id, keys: ["SUPER", "Q"], mouse, count, at }
    property var entries: []
    property int nextId: 0
    readonly property int maxEntries: 5
    readonly property int lifeMs: 2200

    // The keyboard look: the keys held right now, by evdev name ({ LEFTSHIFT: true, Q: true }).
    property var down: ({})
    readonly property string style: SettingsService.get("keystrokes.style") || "chips"   // chips | keyboard

    readonly property bool mouse: SettingsService.flag("keystrokes.mouse")
    readonly property real opacity: SettingsService.get("keystrokes.opacity")
    readonly property string screenName: SettingsService.get("keystrokes.screen")

    function toggle() { root.setOn(!root.on) }

    function setOn(value) {
        root.error = ""
        if (value === root.on)
            return
        root.on = value
        if (value) {
            helper.running = true
        } else {
            root.setup = false
            root.entries = []
            root.down = ({})
            // A pkexec'd helper runs as root and can't be signalled: "q" stops it.
            if (helper.running)
                helper.write("q\n")
            helper.running = false
        }
    }

    function toggleSetup() {
        if (!root.setup)
            root.setOn(true)
        root.setup = !root.setup
    }

    // A pressed thing from the helper (one JSON line).
    function add(ev) {
        if (LockState.locked) {   // never show what is typed into the lockscreen
            if (Object.keys(root.down).length)
                root.down = ({})
            return
        }
        if (ev.d !== undefined) {
            const d = Object.assign({}, root.down)
            if (ev.v)
                d[ev.d] = true
            else
                delete d[ev.d]
            root.down = d
            return
        }
        if (ev.b && !root.mouse)
            return
        const keys = (ev.m || []).concat([ev.k || ev.b])
        const label = keys.join("+")
        const now = Date.now()
        const list = root.entries.filter(x => now - x.at < root.lifeMs)
        const last = list.length ? list[list.length - 1] : null
        // The same key again (held, or pressed in a row) counts up instead of adding a chip.
        if (last && last.label === label) {
            list[list.length - 1] = Object.assign({}, last, { count: last.count + (ev.r ? 0 : 1), at: now })
        } else {
            list.push({ id: root.nextId++, keys: keys, label: label, mouse: !!ev.b, count: 1, at: now })
            while (list.length > root.maxEntries)
                list.shift()
        }
        root.entries = list
        expiry.restart()
    }

    Timer {
        id: expiry
        interval: 250
        repeat: true
        running: root.entries.length > 0
        onTriggered: {
            const now = Date.now()
            const keep = root.entries.filter(x => now - x.at < root.lifeMs)
            if (keep.length !== root.entries.length)
                root.entries = keep
        }
    }

    readonly property string script: Directories.script("keystrokes/keystrokes.py")

    Process {
        id: helper
        stdinEnabled: true
        // Straight in when /dev/input can be read, through pkexec when it can't.
        command: ["sh", "-c",
            'if /usr/bin/python3 "$1" --probe; then exec /usr/bin/python3 "$1"; else exec pkexec /usr/bin/python3 "$1"; fi',
            "sh", root.script]
        stdout: SplitParser {
            onRead: line => {
                try { root.add(JSON.parse(line)) } catch (e) {}
            }
        }
        onExited: code => {
            // 126 / 127: the password prompt was cancelled or pkexec is missing.
            if (root.on) {
                root.error = code === 126 || code === 127 ? "Denied" : "Stopped"
                root.on = false
                root.setup = false
            }
        }
    }

    IpcHandler {
        target: "keystrokes"
        function toggle(): void { root.toggle() }
        function setup(): void { root.toggleSetup() }
        function get(): string { return root.on ? "on" : "off" }
    }
}
