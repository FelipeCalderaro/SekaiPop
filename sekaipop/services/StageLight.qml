pragma Singleton
import QtQuick
import Quickshell
import "../modules/common/functions/StageLightMath.js" as SL

// The stage light the header plates' bands wear right now (SekaiPlate, the notification
// card). `stage.timeOfDay` off (or strength 0) gives the fixed look: white, no lean, no shift.
//
//   color: StageLight.band(0.22)          the band's colour at the plate's own alpha
//   skew: 0.22 + StageLight.skew          lean added to the plate's own
//   x: width * (0.56 + StageLight.shift)  where the bands cross
Singleton {
    id: root

    readonly property bool on: SettingsService.flag("stage.timeOfDay")
    property real hour: 12
    readonly property var light: SL.at(root.hour, root.on ? SettingsService.get("stage.strength") : 0)
    readonly property real skew: root.light.skew
    readonly property real shift: root.light.shift

    function band(alpha) {
        return Qt.rgba(root.light.r, root.light.g, root.light.b, Math.min(1, alpha * root.light.alpha))
    }

    function tick() {
        const d = new Date()
        root.hour = d.getHours() + d.getMinutes() / 60
    }
    Component.onCompleted: root.tick()
    // The light moves slowly: once a minute is plenty, and nothing redraws in between.
    Timer { running: root.on; repeat: true; interval: 60000; onTriggered: root.tick() }
}
