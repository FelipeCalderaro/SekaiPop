import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.sekai.phone

// The password phone: when the system asks for a password (PasswordService.qml), the shell's
// phone comes up from the bottom of the screen standing upright, as the Quick Panel's does,
// and turns onto its side as it lands, like the Settings phone. Its screen is PasswordFace.qml.
// When the request ends it turns back and drops away. Same body, pose and 2D look as the
// Settings phone (Theme.quickFlat: flat, straight on, plain rim).
//
// Fills its window; the phone sits in the middle at `fit` of its design size.
Item {
    id: root

    readonly property var mt: Theme.of(QsWindow.window)
    property real pixelRatio: 1

    readonly property bool flatLook: mt.quickFlat
    // Super + Shift + P on a manager that can be browsed: the vault's main screen, as big
    // as the Settings phone. Everything else: the password screen.
    readonly property bool vaultScreen: PasswordService.source === "browse" && VaultService.browses
    readonly property real faceW: root.vaultScreen ? PhoneMetrics.faceWidth : 1180
    readonly property real faceH: root.vaultScreen ? PhoneMetrics.faceHeight : 620
    // The Settings phone's own scale (PhoneMetrics, from QuickPanel.qml), so this phone and the
    // Settings one are the same size and a key is the same size on both. Before the Quick Panel
    // has worked it out: the same rule it uses (fits the monitor with room to spare).
    // Either way never wider or taller than the monitor allows (the Settings phone's own cap: the
    // tilted body is ~1.25x its face).
    readonly property real cap: Math.min((root.width - 24) / (root.faceW * 1.25), (root.height - 24) / (root.faceH * 1.25))
    readonly property real fit: Math.max(0.3, Math.min(root.cap, PhoneMetrics.settingsFit > 0
        ? PhoneMetrics.settingsFit
        : Math.min(1, (root.height - 135) / 1300)))   // ponytail: the Quick Panel's fit, approximated (bar, margins and headroom ~135 px, the portrait phone ~1300 tall); only until QuickPanel publishes the real one

    // 0 = below the screen, standing; 1 = up, on its side.
    property real rise: 0
    property real turn: 0
    readonly property bool moving: inAnim.running || outAnim.running

    Component.onCompleted: inAnim.restart()
    Connections {
        target: PasswordService
        function onActiveChanged() {
            if (PasswordService.active) {
                outAnim.stop()
                inAnim.restart()
            } else {
                inAnim.stop()
                outAnim.restart()
            }
        }
    }

    // Up: it rises with a soft overshoot while it turns from standing to lying, the turn
    // trailing the rise a little so it reads as "pulled up, then turned sideways".
    ParallelAnimation {
        id: inAnim
        NumberAnimation { target: root; property: "rise"; to: 1; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 0.9 }
        SequentialAnimation {
            PauseAnimation { duration: 90 }
            NumberAnimation { target: root; property: "turn"; to: 1; duration: 560; easing.type: Easing.OutBack; easing.overshoot: 1.25 }
        }
        onFinished: root.vaultScreen && vaultLoader.item ? vaultLoader.item.focusField() : face.focusField()
    }
    // Away: turns back upright and drops, picking up speed (half as long as coming in).
    ParallelAnimation {
        id: outAnim
        NumberAnimation { target: root; property: "turn"; to: 0; duration: 240; easing.type: Easing.InCubic }
        NumberAnimation { target: root; property: "rise"; to: 0; duration: 280; easing.type: Easing.InCubic }
    }

    // A click beside the phone closes it (cancels the request), as with the Quick Panel and the
    // Settings phone (docs/PHONE-CLICK-AWAY.md); the click is used up, nothing under it gets it.
    // Under the phone: a press on the phone's own keys never gets here, and one on the phone's
    // face (inside its outline, with a little slack for the tilt) is left alone.
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onPressed: mouse => {
            if (root.moving)
                return
            const halfW = root.faceW * root.fit * pivot.scale / 2 + 28
            const halfH = root.faceH * root.fit * pivot.scale / 2 + 28
            if (Math.abs(mouse.x - pivot.x) > halfW || Math.abs(mouse.y - pivot.y) > halfH)
                PasswordService.cancel()
        }
    }

    Item {
        id: pivot
        x: root.width / 2
        y: root.height / 2 + (1 - root.rise) * root.height * 0.75
        scale: 0.72 + 0.28 * Math.min(1.05, root.turn)

        PhoneBody {
            id: phone

            landscape: true
            faceWidth: root.faceW
            faceHeight: root.faceH
            cornerRadius: root.vaultScreen ? PhoneMetrics.cornerRadius : 80
            thickness: root.vaultScreen ? PhoneMetrics.thickness : 118
            perspective: PhoneMetrics.perspective
            yaw: root.flatLook ? 0 : PhoneMetrics.yaw
            pitch: root.flatLook ? 0 : PhoneMetrics.pitch
            flat: root.flatLook && root.turn >= 1
            plain: root.flatLook

            // A quarter turn from standing to lying; the picture is made big enough for it.
            rollOffset: 90 * (1 - root.turn)
            turnRoll: root.turn < 1 ? 90 : 0
            swingRoll: 8

            windowShown: true
            moving: root.moving
            renderScale: root.fit * root.pixelRatio

            transformOrigin: Item.TopLeft
            scale: root.fit
            x: -phone.screenCenterX * root.fit
            y: -phone.screenCenterY * root.fit

            PasswordFace {
                id: face
                visible: !root.vaultScreen
                width: root.faceW
                height: root.faceH
                screenInset: phone.screenInset
                cornerRadius: phone.cornerRadius
                renderScale: phone.renderScale
                enabled: PasswordService.active && !outAnim.running && !root.vaultScreen
            }
            Loader {
                id: vaultLoader
                active: root.vaultScreen
                width: root.faceW
                height: root.faceH
                enabled: PasswordService.active && !outAnim.running
                sourceComponent: VaultFace {
                    width: root.faceW
                    height: root.faceH
                    screenInset: phone.screenInset
                    cornerRadius: phone.cornerRadius
                    renderScale: phone.renderScale
                }
            }
        }
    }
}
