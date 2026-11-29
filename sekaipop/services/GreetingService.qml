pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import "../modules/common/functions/UnitGreetings.js" as UG

// The unit greeting (`greet.enabled`): once per shell start, a sticker pops out of the
// desktop clock's corner with a line in the theme's voice (UnitGreetings.js) and is
// swallowed back a few seconds later. ClockWidget draws it from `showing` / `text`.
//
//   qs -c sekaipop ipc call greet show      (say it again)
Singleton {
    id: root

    property bool showing: false
    property string text: ""
    property bool done: false

    // The clock calls this once it has popped in.
    function ready() {
        if (root.done || !SettingsService.flag("greet.enabled"))
            return
        root.done = true
        root.show()
    }
    function show() {
        root.text = UG.line(ThemeService.current, new Date().getHours())
        root.showing = true
        hide.restart()
    }
    Timer { id: hide; interval: 4800; onTriggered: root.showing = false }

    IpcHandler {
        target: "greet"
        function show(): void { root.show() }
    }
}
