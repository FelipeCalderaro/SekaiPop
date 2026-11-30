import QtQuick
import Quickshell.Io
import "Harmony.js" as H

// Color Harmony's service: picks a colour off the screen (hyprpicker) and copies HEX codes
// (wl-copy, the code as an argument). Nothing else runs.
QtObject {
    id: svc
    required property var host

    property string copied: ""      // the HEX just copied, for a moment
    property string message: ""
    readonly property bool picking: picker.running

    function pick() {
        svc.message = ""
        picker.running = true
    }
    function copy(hex) {
        copier.command = ["wl-copy", "--", hex]
        copier.running = true
        svc.copied = hex
        forget.restart()
    }

    property Timer forget: Timer { interval: 1500; onTriggered: svc.copied = "" }

    property Process copier: Process {}

    property Process picker: Process {
        command: ["hyprpicker", "-f", "hex"]
        stdout: StdioCollector { id: out }
        onExited: code => {
            const hex = H.norm(out.text.trim())
            if (hex !== "")
                svc.host.setSetting("base", hex)
            else if (code === 127)
                svc.message = "Install hyprpicker to pick from the screen"
        }
    }
}
