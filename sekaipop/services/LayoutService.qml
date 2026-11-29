pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common

// Window layouts: the dock's Layouts tool (DockLayoutsCard.qml; docs/LAYOUTS.md). Record takes
// the open windows (all workspaces or the current one), where they are tiled or float, and
// what each terminal is running and where; Restore opens them again the same way. The work is
// scripts/layouts/app-presets.py, which reads the `layout.*` options itself, so a layout
// restored from the app launcher ("Layout: NAME") behaves the same.
//
//   qs -c sekaipop ipc call layouts record Work
//   qs -c sekaipop ipc call layouts restore Work
Singleton {
    id: root

    readonly property string script: Directories.script("layouts/app-presets.py")
    property var layouts: []         // [{ name, saved, windows, terminals, workspaces, apps }], newest first
    property bool busy: proc.running
    property string doing: ""        // "record" | "restore" | "delete" | ""
    property string message: ""

    // Names are letters, digits, _ and - (they are file names): what you type is made one.
    function clean(name) {
        return String(name || "").trim().replace(/\s+/g, "-").replace(/[^\w-]/g, "").slice(0, 40)
    }
    function nextName() {
        let n = root.layouts.length + 1
        while (root.layouts.some(l => l.name === "Layout-" + n)) n++
        return "Layout-" + n
    }
    function label(name) { return String(name).replace(/-/g, " ") }

    function refresh() { lister.running = false; lister.running = true }

    function record(name) {
        const n = root.clean(name) || root.nextName()
        root.run("record", ["python3", root.script, "save", n])
    }
    function restore(name) { root.run("restore", ["python3", root.script, "load", name]) }
    function remove(name) { root.run("delete", ["python3", root.script, "delete", name]) }

    function run(what, cmd) {
        if (proc.running)
            return
        root.message = ""
        root.doing = what
        proc.exec(cmd)
    }

    Process {
        id: proc
        stdout: StdioCollector { id: out }
        stderr: StdioCollector { id: err }
        onExited: code => {
            const said = out.text.trim(), why = err.text.trim()
            root.message = code === 0 ? (root.doing === "record" ? said.replace(/^saved /, "Saved ")
                                       : root.doing === "restore" ? "Restored" : "")
                                     : (why.split("\n").pop() || "Something went wrong")
            root.doing = ""
            root.refresh()
        }
    }

    Process {
        id: lister
        command: ["python3", root.script, "list", "--json"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.layouts = JSON.parse(text) } catch (e) { root.layouts = [] }
            }
        }
    }
    Component.onCompleted: root.refresh()

    IpcHandler {
        target: "layouts"
        function record(name: string): void { root.record(name) }
        function restore(name: string): void { root.restore(name) }
        function list(): string { return root.layouts.map(l => l.name).join("\n") }
    }
}
