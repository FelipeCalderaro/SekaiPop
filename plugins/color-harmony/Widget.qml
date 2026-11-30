import QtQuick
import "kit"
import "Harmony.js" as H

// Color Harmony: the colour (swatch, HEX, Pick), the harmony's name (click for the next one),
// and its colours as a strip. Click a colour to copy its HEX; right-click builds on it.
// Picking and copying are Service.qml; this only draws.
Item {
    id: root
    required property var host

    readonly property var t: root.host.theme
    readonly property var s: root.host.settings
    readonly property var svc: root.host.service
    readonly property string base: H.norm(root.s.base) || "#39c5bb"
    readonly property int index: Math.max(0, H.SCHEMES.findIndex(x => x.id === root.s.scheme))
    readonly property var scheme: H.SCHEMES[root.index]
    readonly property var colors: H.scheme(root.base, root.scheme.id)

    implicitWidth: Math.max(220, root.s.width)
    implicitHeight: block.height

    Block {
        id: block
        t: root.t
        width: parent.width
        height: col.implicitHeight + 28 + root.t.shadowOffset
        radius: 16

        Column {
            id: col
            x: 14
            y: 14
            width: parent.width - 28
            spacing: 10

            Row {
                width: parent.width
                spacing: 8
                Tag { t: root.t; text: "Harmony"; anchors.verticalCenter: parent.verticalCenter }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 110
                    elide: Text.ElideRight
                    horizontalAlignment: Text.AlignRight
                    text: root.svc && root.svc.copied !== "" ? "Copied " + root.svc.copied
                        : (root.svc ? root.svc.message : "")
                    color: root.t.pInkSub
                    font.family: root.t.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.Bold
                }
            }

            // the colour
            Row {
                width: parent.width
                spacing: 8
                Rectangle {
                    width: 34; height: 34; radius: 10
                    anchors.verticalCenter: parent.verticalCenter
                    color: root.base
                    border.width: 2.5
                    border.color: root.t.colBorder
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: if (root.svc) root.svc.copy(root.base)
                    }
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 34 - pick.width - 16
                    text: root.base.toUpperCase()
                    color: root.t.pInk
                    font.family: root.t.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.ExtraBold
                }
                Key {
                    id: pick
                    t: root.t
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "colorize"
                    label: "Pick"
                    busy: root.svc !== null && root.svc.picking
                    enabled: root.svc !== null && !root.svc.picking
                    onClicked: root.svc.pick()
                }
            }

            // the harmony: click for the next
            Key {
                t: root.t
                width: parent.width
                icon: "palette"
                label: root.scheme.name + "  ›"
                onClicked: root.host.setSetting("scheme", H.SCHEMES[(root.index + 1) % H.SCHEMES.length].id)
            }

            Row {
                id: strip
                width: parent.width
                spacing: 6
                Repeater {
                    model: root.colors
                    delegate: Rectangle {
                        id: sw
                        required property string modelData
                        width: (strip.width - strip.spacing * (root.colors.length - 1)) / root.colors.length
                        height: 56
                        radius: 10
                        color: sw.modelData
                        border.width: area.containsMouse || sw.modelData === root.base ? 3 : 2
                        border.color: root.t.colBorder
                        y: area.pressed ? 2 : 0

                        Text {
                            anchors.horizontalCenter: parent.horizontalCenter
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 6
                            text: root.svc && root.svc.copied === sw.modelData ? "Copied" : sw.modelData.slice(1).toUpperCase()
                            color: H.ink(sw.modelData)
                            font.family: root.t.fontFamily
                            font.pixelSize: sw.width < 50 ? 9 : 11
                            font.weight: Font.ExtraBold
                        }
                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: m => {
                                if (m.button === Qt.RightButton)
                                    root.host.setSetting("base", sw.modelData)
                                else if (root.svc)
                                    root.svc.copy(sw.modelData)
                            }
                        }
                    }
                }
            }
        }
    }
}
