pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// The SIM tray (Settings > About > SIM card; scripts/state/sim-card.sh).
//
// Pop the card out: the whole look in one .sekaisim file (private things left out) with a small
// picture of the desktop in it, and the file is put on the clipboard, ready to paste into a chat
// or a folder. Slot one in: pick a card, see what it is (its picture, theme, presets, plugins,
// layouts), then Wear it: the current files go to ~/.local/share/sekaipop/sim-backups/<time>
// and the shell reloads wearing it.
//
//   qs -c sekaipop ipc call sim eject ~/my-setup.sekaisim
//   qs -c sekaipop ipc call sim insert ~/their-setup.sekaisim     (no preview step)
Singleton {
    id: root

    readonly property string script: Directories.script("state/sim-card.sh")
    property bool busy: proc.running
    property string message: ""       // what the last eject / insert did, in words
    property var card: null           // the card being looked at before wearing it (peek's JSON)
    // The tray on the Settings phone plays these (SimTray.qml): "eject" the card slides out and
    // flies off, "insert" one slides in. A .sekaisim dropped on the phone comes in via drop().
    signal motion(string kind)

    function drop(url) {
        const path = decodeURIComponent(String(url).replace(/^file:\/\//, ""))
        if (!/\.sekaisim$/i.test(path))
            return false
        root.message = ""
        root.forget()
        root.peek(path)
        return true
    }

    function eject(path) {
        root.message = ""
        proc.kind = "eject"
        proc.exec(["sh", root.script, "export"].concat(path ? [path] : []))
    }
    // Slot in, step 1: pick a card and look at it.
    function choose() {
        root.message = ""
        root.forget()
        proc.kind = "choose"
        proc.exec(["sh", root.script, "choose"])
    }
    function peek(path) {
        proc.kind = "peek"
        proc.exec(["sh", root.script, "peek", path])
    }
    // Step 2: wear the card looked at (or a path given straight, from IPC).
    function insert(path) {
        const file = path || (root.card ? root.card.file : "")
        if (!file)
            return
        root.message = ""
        root.forget()
        proc.kind = "insert"
        proc.exec(["sh", root.script, "import", file])
    }
    function forget() {
        if (root.card && root.card.preview)
            Quickshell.execDetached(["rm", "-f", root.card.preview])
        root.card = null
    }

    Process {
        id: proc
        property string kind: ""
        environment: ({ SEKAIPOP_CHOOSER: SettingsService.get("files.chooser") === "auto" ? "" : SettingsService.get("files.chooser") })
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: code => {
            const said = out.text.trim(), why = err.text.trim().replace(/^sim-card: /, "")
            const home = Quickshell.env("HOME")
            if (code !== 0) {
                root.message = why !== "" ? why : ""      // a cancelled dialog says nothing
                return
            }
            if (proc.kind === "eject") {
                // on the clipboard as a file: paste it into a chat, a mail or a folder
                Quickshell.execDetached(["sh", "-c", 'printf "file://%s\\n" "$1" | wl-copy --type text/uri-list', "sh", said])
                root.message = "Popped out and copied: paste it in a chat. " + said.replace(home, "~")
                root.motion("eject")
            } else if (proc.kind === "choose") {
                root.peek(said)
            } else if (proc.kind === "peek") {
                try { root.card = JSON.parse(said); root.motion("insert") } catch (e) { root.message = "Couldn't read that card" }
            } else if (proc.kind === "insert") {
                root.message = "Slotted in. Your old setup is in " + said.replace(home, "~")
                reloadSoon.restart()
            }
        }
    }
    // A breath so the message is seen, then every service reads the new files.
    Timer { id: reloadSoon; interval: 900; onTriggered: Quickshell.reload(true) }

    IpcHandler {
        target: "sim"
        function eject(path: string): void { root.eject(path) }
        function insert(path: string): void { root.insert(path) }
    }
}
