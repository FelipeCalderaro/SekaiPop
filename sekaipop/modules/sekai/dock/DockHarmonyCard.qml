import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The dock's Harmony tool (HarmonyService.qml): one colour and the colours that go with it.
//
//   ◆ Harmony                                   Copied #e05a8f
//   [■] ( #39c5bb                     ) ( ⊙ Pick )
//   Complementary        [■][■]
//   Analogous            [■][■][■]
//   Triadic              [■][■][■]
//   Split complementary  [■][■][■]
//   Square               [■][■][■][■]
//   Monochrome           [■][■][■][■][■]
//   Click copies the HEX · right-click builds on it
//
// Pick hides the card while hyprpicker is up (a click on the screen would close it anyway) and
// the dock opens it again with the colour (Dock.qml, HarmonyService.picked).
DockCard {
    id: root

    signal closeRequested()

    readonly property real listW: 400
    readonly property real rowH: 40
    readonly property real labelW: 150

    contentWidth: root.listW
    contentHeight: header.height + 12 + baseRow.height + 12 + HarmonyService.harmonies.length * (root.rowH + 6) + 4 + hint.height

    onOpenChanged: if (root.open) hexField.text = HarmonyService.base

    Connections {
        target: HarmonyService
        function onBaseChanged() { if (!hexField.activeFocus) hexField.text = HarmonyService.base }
    }

    // ----- header -----
    Row {
        id: header
        x: root.pad
        y: root.pad
        spacing: 9

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            radius: 4
            rotation: 45
            color: HarmonyService.base
            border.width: 2
            border.color: mt.line
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Harmony"
            color: mt.ink
            font.family: mt.fontFamily
            font.pixelSize: 17
            font.weight: Font.ExtraBold
            font.styleName: mt.fontStyleBold
        }
    }
    Text {
        x: root.pad + root.listW - width
        y: root.pad + 3
        width: Math.min(implicitWidth, root.listW - header.width - 16)
        elide: Text.ElideRight
        text: HarmonyService.copied !== "" ? "Copied " + HarmonyService.copied : HarmonyService.message
        color: mt.inkSub
        font.family: mt.fontFamily
        font.pixelSize: 13
        font.weight: Font.Bold
    }

    // ----- the base colour: a swatch, its HEX (type one), Pick -----
    Row {
        id: baseRow
        x: root.pad
        y: root.pad + header.height + 12
        spacing: 8
        height: 40

        Rectangle {
            width: 40
            height: 40
            radius: 12
            color: HarmonyService.base
            border.width: 2.5
            border.color: mt.line
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: HarmonyService.copy(HarmonyService.base)
            }
        }
        Pill {
            width: root.listW - 48 - pickKey.width - 8
            height: 40
            ringWidth: 4
            shadowDy: 3
            cornerRadius: 14
            fillColor: mt.surface
            clicks: false

            TextInput {
                id: hexField
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28
                clip: true
                maximumLength: 9
                color: mt.ink
                font.family: mt.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                selectionColor: mt.accentCyan
                cursorDelegate: Rectangle { width: 2; color: mt.line }
                // a whole HEX typed is used at once; Enter puts back a half-typed one
                onTextEdited: HarmonyService.setBase(text)
                onAccepted: text = HarmonyService.base
                Keys.onEscapePressed: root.closeRequested()
            }
        }
        DockButton {
            id: pickKey
            height: 40
            accent: true
            icon: HarmonyService.picking ? "progress_activity" : "colorize"
            label: "Pick"
            fontSize: 14
            iconSize: 18
            enabled: !HarmonyService.picking
            onClicked: {
                root.closeRequested()
                HarmonyService.pick()
            }
        }
    }

    // ----- the harmonies -----
    Column {
        x: root.pad
        y: baseRow.y + baseRow.height + 12
        spacing: 6

        Repeater {
            model: HarmonyService.harmonies

            delegate: Row {
                id: row
                required property var modelData
                height: root.rowH
                spacing: 6

                Text {
                    width: root.labelW
                    anchors.verticalCenter: parent.verticalCenter
                    text: row.modelData.name
                    elide: Text.ElideRight
                    color: mt.ink
                    font.family: mt.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.ExtraBold
                    font.styleName: mt.fontStyleBold
                }
                Repeater {
                    model: row.modelData.colors

                    delegate: Rectangle {
                        id: sw
                        required property string modelData
                        readonly property bool isBase: sw.modelData === HarmonyService.base
                        width: (root.listW - root.labelW - 6 * 5) / 5
                        height: root.rowH - 4
                        radius: 10
                        color: sw.modelData
                        border.width: swArea.containsMouse || sw.isBase ? 3 : 2
                        border.color: mt.line
                        y: swArea.pressed ? 2 : 0

                        Text {
                            anchors.centerIn: parent
                            visible: swArea.containsMouse || HarmonyService.copied === sw.modelData
                            text: HarmonyService.copied === sw.modelData ? "Copied" : sw.modelData.slice(1).toUpperCase()
                            color: HarmonyService.ink(sw.modelData)
                            font.family: mt.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.ExtraBold
                        }
                        MouseArea {
                            id: swArea
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => {
                                if (m.button === Qt.RightButton)
                                    HarmonyService.setBase(sw.modelData)
                                else
                                    HarmonyService.copy(sw.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    Text {
        id: hint
        x: root.pad + 2
        y: root.contentHeight + root.pad - height
        text: "Click copies the HEX · right-click builds on it"
        color: mt.inkSub
        font.family: mt.fontFamily
        font.pixelSize: 12
        font.weight: Font.Bold
    }
}
