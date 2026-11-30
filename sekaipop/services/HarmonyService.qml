pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common
import "../modules/common/functions/HarmonyMath.js" as HM

// The dock's Harmony tool (DockHarmonyCard.qml): one colour, picked off the screen (hyprpicker)
// or typed, and the colours that go with it by colour theory (HarmonyMath.js): complementary,
// analogous, triadic, split complementary, square, monochrome. A click copies a colour's HEX.
//
//   qs -c sekaipop ipc call harmony pick
//   qs -c sekaipop ipc call harmony set "#39c5bb"
Singleton {
    id: root

    readonly property string base: HM.norm(SettingsService.get("harmony.base")) || "#39c5bb"
    readonly property var harmonies: HM.harmonies(root.base)
    property string copied: ""          // the HEX just copied (for a moment)
    property string message: ""
    readonly property bool picking: picker.running

    signal picked(string hex)

    function setBase(hex) {
        const n = HM.norm(hex)
        if (n !== "")
            SettingsService.set("harmony.base", n)
        return n !== ""
    }
    function pick() {
        root.message = ""
        picker.running = true
    }
    function copy(hex) {
        Quickshell.execDetached(["wl-copy", "--", hex])
        root.copied = hex
        forget.restart()
    }
    function ink(hex) { return HM.ink(hex) }

    Timer { id: forget; interval: 1500; onTriggered: root.copied = "" }

    Process {
        id: picker
        command: ["hyprpicker", "-f", "hex"]
        stdout: StdioCollector { id: out }
        onExited: code => {
            const hex = HM.norm(out.text.trim())
            if (hex !== "") {
                root.setBase(hex)
                root.picked(hex)
            } else if (code === 127) {
                root.message = "Install hyprpicker to pick from the screen"
            }
        }
    }

    IpcHandler {
        target: "harmony"
        function pick(): void { root.pick() }
        function set(hex: string): void { root.setBase(hex) }
        function get(): string { return root.harmonies.map(h => h.name + ": " + h.colors.join(" ")).join("\n") }
    }
}
