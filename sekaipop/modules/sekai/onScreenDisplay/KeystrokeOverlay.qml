import Quickshell
import Quickshell.Wayland
import QtQuick
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The keystroke overlay (services/KeystrokeService.qml): the keys and key combinations you press
// as key caps, "SUPER + Q", newest on the right, each gone ~2 s later; the same one again counts
// up ("×3"). Mouse buttons too when that's on.
//
// `keystrokes.style` "keyboard" shows a small 2.5D 60% board instead (KeystrokeKeyboard.qml):
// the held keys sink and light up. Its width is set in setup (− / + or drag its corner), and
// its lean with "Tilt" (0 = flat).
//
// It never takes the pointer, except in setup (right-click the Quick Panel's "Keystrokes"
// button): then it shows on every monitor with a sample and a small toolbar, and you drag it
// where you want it, on whichever monitor; opacity and "show mouse" are on the toolbar too.
Variants {
    model: Quickshell.screens

    PanelWindow {
        id: win

        required property var modelData
        screen: modelData

        readonly property var mt: Theme.of(win.screen)
        readonly property real uiScale: ShellScale.forScreen(win.screen)
        readonly property string name: win.screen ? win.screen.name : ""
        readonly property bool home: KeystrokeService.screenName !== ""
            ? KeystrokeService.screenName === win.name
            : Quickshell.screens.length > 0 && Quickshell.screens[0].name === win.name
        readonly property bool setup: KeystrokeService.setup
        readonly property bool keyboard: KeystrokeService.style === "keyboard"
        // The board's width: the setting, or what the corner is being dragged to.
        property real dragW: -1
        readonly property real boardW: win.dragW > 0 ? win.dragW : SettingsService.get("keystrokes.keyboardWidth")
        function setBoard(w) {
            SettingsService.set("keystrokes.keyboardWidth", Math.round(Math.max(240, Math.min(1000, w))))
        }

        visible: win.setup || (KeystrokeService.on && win.home)
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "sekaipop-keystrokes"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
        anchors { top: true; bottom: true; left: true; right: true }

        // Clicks go straight through, except on the card while it is being set up.
        mask: Region { item: win.setup ? card : null }

        ScaleHost {
            id: host
            anchors.fill: parent
            factor: win.uiScale

            Item {
                id: card

                readonly property real fx: SettingsService.get("keystrokes.x")
                readonly property real fy: SettingsService.get("keystrokes.y")
                readonly property bool sample: win.setup && KeystrokeService.entries.length === 0
                readonly property var shown: card.sample
                    ? [{ id: -1, keys: ["SUPER", "Q"], mouse: false, count: 1, at: 0 }]
                    : (win.home ? KeystrokeService.entries : [])

                width: Math.max(col.implicitWidth, 120) + 24
                height: col.implicitHeight + 24

                function place() {
                    card.x = Qt.binding(() => Math.max(0, Math.min(host.width / host.f - card.width, card.fx * host.width / host.f - card.width / 2)))
                    card.y = Qt.binding(() => Math.max(0, Math.min(host.height / host.f - card.height, card.fy * host.height / host.f - card.height / 2)))
                }
                Component.onCompleted: card.place()

                // Setup: a dashed-looking frame so there is something to grab.
                Rectangle {
                    anchors.fill: parent
                    visible: win.setup
                    radius: 16
                    color: Qt.alpha(win.mt.pSurface, 0.85)
                    border.width: 2
                    border.color: drag.containsMouse || drag.drag.active ? win.mt.accentCyan : win.mt.colBorder
                }

                MouseArea {
                    id: drag
                    anchors.fill: parent
                    enabled: win.setup
                    hoverEnabled: true
                    cursorShape: drag.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    drag.target: card
                    drag.minimumX: 0
                    drag.minimumY: 0
                    drag.maximumX: host.width / host.f - card.width
                    drag.maximumY: host.height / host.f - card.height
                    onReleased: {
                        const w = host.width / host.f, h = host.height / host.f
                        SettingsService.set("keystrokes.x", (card.x + card.width / 2) / w)
                        SettingsService.set("keystrokes.y", (card.y + card.height / 2) / h)
                        SettingsService.set("keystrokes.screen", win.name)
                        card.place()
                    }
                }

                Column {
                    id: col
                    anchors.centerIn: parent
                    spacing: 10

                    Text {
                        visible: win.setup
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: "Drag to move"
                        color: win.mt.pInk
                        font.family: win.mt.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.ExtraBold
                        font.styleName: win.mt.fontStyleBold
                    }

                    KeystrokeKeyboard {
                        visible: win.keyboard
                        anchors.horizontalCenter: parent.horizontalCenter
                        opacity: KeystrokeService.opacity
                        mt: win.mt
                        boardWidth: win.boardW
                        tilt: SettingsService.get("keystrokes.tilt")
                        down: win.home || win.setup ? KeystrokeService.down : ({})
                    }

                    Row {
                        visible: !win.keyboard
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 10
                        opacity: KeystrokeService.opacity

                        Repeater {
                            model: card.shown

                            delegate: Row {
                                id: chip
                                required property var modelData
                                spacing: 4
                                // The newest one pops in (and again when it counts up).
                                scale: 1
                                Component.onCompleted: if (Date.now() - chip.modelData.at < 120) popIn.start()
                                NumberAnimation on scale {
                                    id: popIn
                                    running: false
                                    from: 1.18
                                    to: 1
                                    duration: 180
                                    easing.type: Easing.OutBack
                                }

                                Repeater {
                                    model: chip.modelData.keys

                                    delegate: Row {
                                        required property string modelData
                                        required property int index
                                        spacing: 4

                                        Text {
                                            visible: index > 0
                                            anchors.verticalCenter: parent.verticalCenter
                                            text: "+"
                                            color: win.mt.colBorder
                                            style: Text.Outline
                                            styleColor: "white"
                                            font.family: win.mt.fontFamily
                                            font.pixelSize: 18
                                            font.weight: Font.Black
                                        }

                                        KeyCap {
                                            label: modelData
                                            fill: chip.modelData.mouse && index === chip.modelData.keys.length - 1
                                                ? win.mt.attributeColors[1]
                                                : index < chip.modelData.keys.length - 1 || ["SUPER", "CTRL", "ALT", "SHIFT"].indexOf(modelData) >= 0
                                                    ? win.mt.attributeColors[0] : "#ffffff"
                                        }
                                    }
                                }

                                Text {
                                    visible: chip.modelData.count > 1
                                    anchors.verticalCenter: parent.verticalCenter
                                    text: "×" + chip.modelData.count
                                    color: win.mt.colBorder
                                    style: Text.Outline
                                    styleColor: "white"
                                    font.family: win.mt.fontFamily
                                    font.pixelSize: 16
                                    font.weight: Font.Black
                                }
                            }
                        }
                    }

                    // Setup toolbar: opacity, mouse buttons, done.
                    Row {
                        visible: win.setup
                        anchors.horizontalCenter: parent.horizontalCenter
                        spacing: 6

                        ToolKey {
                            text: "−"
                            onClicked: SettingsService.set("keystrokes.opacity", Math.max(0.2, Math.round((KeystrokeService.opacity - 0.1) * 10) / 10))
                        }
                        ToolKey {
                            text: Math.round(KeystrokeService.opacity * 100) + "%"
                            plain: true
                        }
                        ToolKey {
                            text: "+"
                            onClicked: SettingsService.set("keystrokes.opacity", Math.min(1, Math.round((KeystrokeService.opacity + 0.1) * 10) / 10))
                        }
                        ToolKey {
                            text: win.keyboard ? "Keyboard" : "Chips"
                            lit: win.keyboard
                            onClicked: SettingsService.set("keystrokes.style", win.keyboard ? "chips" : "keyboard")
                        }
                        ToolKey {
                            visible: win.keyboard
                            text: "Size −"
                            onClicked: win.setBoard(win.boardW - 40)
                        }
                        ToolKey {
                            visible: win.keyboard
                            text: "Size +"
                            onClicked: win.setBoard(win.boardW + 40)
                        }
                        ToolKey {
                            visible: win.keyboard
                            readonly property int tilt: SettingsService.get("keystrokes.tilt")
                            text: tilt > 0 ? "Tilt " + tilt + "°" : "Flat"
                            onClicked: SettingsService.set("keystrokes.tilt", tilt >= 45 ? 0 : tilt + 15)
                        }
                        ToolKey {
                            visible: !win.keyboard
                            text: "Mouse " + (KeystrokeService.mouse ? "ON" : "OFF")
                            lit: KeystrokeService.mouse
                            onClicked: SettingsService.toggle("keystrokes.mouse")
                        }
                        ToolKey {
                            text: "Done"
                            lit: true
                            onClicked: KeystrokeService.setup = false
                        }
                    }
                }

                // Setup, keyboard look: drag this corner to resize the board.
                Rectangle {
                    visible: win.setup && win.keyboard
                    anchors.right: parent.right
                    anchors.bottom: parent.bottom
                    width: 22; height: 22
                    radius: 6
                    color: corner.containsMouse || corner.pressed ? win.mt.accentCyan : win.mt.pSurface
                    border.width: 2
                    border.color: win.mt.colBorder
                    Text {
                        anchors.centerIn: parent
                        text: "⤡"
                        color: win.mt.colBorder
                        font.pixelSize: 14
                        font.weight: Font.Black
                    }
                    MouseArea {
                        id: corner
                        anchors.fill: parent
                        anchors.margins: -6
                        hoverEnabled: true
                        cursorShape: Qt.SizeFDiagCursor
                        property real startX: 0
                        property real startW: 0
                        onPressed: m => {
                            corner.startX = corner.mapToItem(host, m.x, 0).x
                            corner.startW = win.boardW
                        }
                        // the card stays centred, so its corner moves half as far as the width grows
                        onPositionChanged: m => {
                            if (corner.pressed)
                                win.dragW = Math.max(240, Math.min(1000, corner.startW + 2 * (corner.mapToItem(host, m.x, 0).x - corner.startX) / host.f))
                        }
                        onReleased: {
                            win.setBoard(win.dragW > 0 ? win.dragW : win.boardW)
                            win.dragW = -1
                        }
                    }
                }
            }
        }

        // A key cap: rounded, outlined, with a hard shadow under it.
        component KeyCap: Item {
            property string label: ""
            property color fill: "#ffffff"
            width: Math.max(38, capText.implicitWidth + 20)
            height: 40

            Rectangle {
                y: 4
                width: parent.width
                height: parent.height - 4
                radius: 9
                color: win.mt.colBorder
            }
            Rectangle {
                width: parent.width
                height: parent.height - 4
                radius: 9
                color: parent.fill
                border.width: 2.5
                border.color: win.mt.colBorder

                Text {
                    id: capText
                    anchors.centerIn: parent
                    text: parent.parent.label
                    color: win.mt.colBorder
                    font.family: win.mt.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.ExtraBold
                    font.styleName: win.mt.fontStyleBold
                }
            }
        }

        component ToolKey: Rectangle {
            id: tk
            property string text: ""
            property bool lit: false
            property bool plain: false
            signal clicked()
            width: Math.max(30, tkText.implicitWidth + 16)
            height: 28
            radius: 14
            color: tk.plain ? "transparent" : (tk.lit ? win.mt.accentCyan : win.mt.pSurface)
            border.width: tk.plain ? 0 : 2
            border.color: win.mt.colBorder
            scale: tkArea.pressed ? 0.92 : 1

            Text {
                id: tkText
                anchors.centerIn: parent
                text: tk.text
                color: tk.lit ? win.mt.colBorder : win.mt.pInk
                font.family: win.mt.fontFamily
                font.pixelSize: 12
                font.weight: Font.ExtraBold
                font.styleName: win.mt.fontStyleBold
            }
            MouseArea {
                id: tkArea
                anchors.fill: parent
                enabled: !tk.plain
                cursorShape: Qt.PointingHandCursor
                onClicked: tk.clicked()
            }
        }
    }
}
