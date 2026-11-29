import QtQuick
import "kit"
import "Stamps.js" as S

// Stamp Card: the login bonus. The first time the widget is on screen each day it stamps
// the next slot (a stamp thunks down with an overshoot); a full card unlocks the next
// stamp design for the card after it. The record is the `stamps` setting; the rules are
// Stamps.js. Copies on other monitors only show the card, the main one stamps.
Item {
    id: root
    required property var host

    readonly property var t: root.host.theme
    readonly property var s: root.host.settings
    property date now: new Date()

    readonly property var list: S.parse(root.s.stamps)
    readonly property var c: S.card(root.list, root.now, root.s.size)
    readonly property int streak: S.streak(root.list, root.now)
    // The slot that was just stamped, for its thunk (-1 = none this session).
    property int fresh: -1

    readonly property int cols: root.c.size <= 7 ? root.c.size : Math.ceil(root.c.size / 2)
    readonly property real slot: Math.min(40, (root.width - 24 - (root.cols - 1) * 6) / root.cols)

    implicitWidth: 300
    implicitHeight: col.implicitHeight

    function stampToday() {
        if (root.host.clone || root.host.editing || root.c.stampedToday)
            return
        root.host.setSetting("stamps", S.stamp(root.s.stamps, root.now))
        root.fresh = S.card(S.parse(root.host.settings.stamps), root.now, root.s.size).filled - 1
    }

    // Once a day: on show, and when the date turns over while it is up.
    Timer {
        interval: 600000
        repeat: true
        running: root.host.working
        triggeredOnStart: true
        onTriggered: {
            root.now = new Date()
            root.stampToday()
        }
    }

    Column {
        id: col
        width: parent.width
        spacing: 10

        Tag { t: root.t; text: root.s.title || "Login bonus" }

        Block {
            id: board
            t: root.t
            width: parent.width
            height: body.implicitHeight + 2 * board.ringWidth + board.drop + 20
            radius: 14
            fill: root.t.pSurfaceDivider

            Column {
                id: body
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 10
                spacing: 10

                Row {
                    spacing: 10
                    Sticker {
                        t: root.t
                        text: String(root.streak)
                        size: 34
                        anchors.verticalCenter: parent.verticalCenter
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            text: root.streak === 1 ? "DAY IN A ROW" : "DAYS IN A ROW"
                            color: root.t.pInkSub
                            font.family: root.t.fontFamily
                            font.pixelSize: 11
                            font.weight: Font.ExtraBold
                            font.styleName: root.t.fontStyleBold
                            font.letterSpacing: 0.6
                        }
                        Text {
                            text: "Card " + (root.c.index + 1) + " · " + root.c.design.name + " stamps"
                            color: root.t.pInk
                            font.family: root.t.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.ExtraBold
                            font.styleName: root.t.fontStyleBold
                        }
                    }
                }

                Grid {
                    columns: root.cols
                    spacing: 6

                    Repeater {
                        model: root.c.size

                        delegate: Item {
                            id: cell
                            required property int index
                            readonly property bool stamped: index < root.c.filled
                            readonly property string day: stamped ? root.c.days[index] : ""
                            width: root.slot
                            height: root.slot

                            // the empty slot: a dashed ring printed on the card
                            Rectangle {
                                anchors.fill: parent
                                radius: width / 2
                                color: "transparent"
                                border.width: 2
                                border.color: Qt.rgba(root.t.pLine.r, root.t.pLine.g, root.t.pLine.b, 0.35)
                            }
                            Text {
                                visible: !cell.stamped
                                anchors.centerIn: parent
                                text: String(cell.index + 1)
                                color: root.t.pInkSub
                                font.family: root.t.fontFamily
                                font.pixelSize: 12
                                font.weight: Font.Bold
                            }

                            // the stamp: an inked disc, tilted the same way every time
                            Rectangle {
                                id: ink
                                visible: cell.stamped
                                anchors.fill: parent
                                anchors.margins: 1
                                radius: width / 2
                                color: root.t.accentCyan
                                border.width: 2.5
                                border.color: root.t.colBorder
                                rotation: cell.stamped ? S.tilt(cell.day) : 0
                                property real thunk: 1
                                scale: thunk
                                opacity: Math.min(1, 2.4 - thunk)

                                Icon {
                                    t: root.t
                                    anchors.centerIn: parent
                                    name: root.c.design.icon
                                    size: root.slot * 0.5
                                }

                                SequentialAnimation {
                                    id: thunkAnim
                                    PauseAnimation { duration: 450 }
                                    NumberAnimation { target: ink; property: "thunk"; from: 2.2; to: 1; duration: 380; easing.type: Easing.OutBack; easing.overshoot: 2.4 }
                                }
                                Component.onCompleted: if (cell.index === root.fresh) thunkAnim.restart()
                                Connections {
                                    target: root
                                    function onFreshChanged() { if (cell.index === root.fresh) thunkAnim.restart() }
                                }
                            }
                        }
                    }
                }

                Text {
                    width: parent.width
                    wrapMode: Text.WordWrap
                    text: root.c.full ? "Card complete! Next card: " + root.c.reward.name + " stamps"
                        : root.c.stampedToday ? (root.c.size - root.c.filled) + " to go. See you tomorrow"
                        : "Today's stamp is waiting"
                    color: root.c.full ? root.t.pInk : root.t.pInkSub
                    font.family: root.t.fontFamily
                    font.pixelSize: 12
                    font.weight: root.c.full ? Font.ExtraBold : Font.DemiBold
                }
            }
        }
    }
}
