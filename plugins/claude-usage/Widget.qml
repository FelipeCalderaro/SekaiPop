import QtQuick
import "kit"
import "Usage.js" as U

// Claude Usage: how much of each Claude Code limit is used, as a meter with the words for it and
// when it resets; the session (5 h) one as a big sticker. Extra usage when it's
// on. The asking is Service.qml; this only draws host.service.
Item {
    id: root
    required property var host

    readonly property var t: root.host.theme
    readonly property var svc: root.host.service
    // keep the last numbers through a failed check; the failure is said in words under them
    readonly property var info: root.svc ? root.svc.lastGood : null
    readonly property var reply: root.svc ? root.svc.reply : null
    readonly property var limits: root.info ? root.info.limits : []
    readonly property var hero: root.limits.length ? root.limits[0] : null
    property real now: Date.now()
    readonly property bool lightCard: Qt.color(root.t.pSurface).hslLightness > 0.6

    implicitWidth: 320
    implicitHeight: col.implicitHeight

    Timer {
        interval: 30000
        repeat: true
        running: root.host.working
        onTriggered: root.now = Date.now()
    }

    component Words: Text {
        property bool strong: false
        color: strong ? root.t.pInk : root.t.pInkSub
        elide: Text.ElideRight
        textFormat: Text.PlainText
        font.family: root.t.fontFamily
        font.pixelSize: strong ? 13 : 11
        font.weight: strong ? Font.ExtraBold : Font.DemiBold
        font.styleName: strong ? root.t.fontStyleBold : ""
    }

    component Chip: Rectangle {
        property string word: ""
        property bool warn: false
        width: Math.max(40, chipText.implicitWidth + 14)
        height: 22
        radius: 7
        color: warn ? root.t.warnFill : root.t.chipFill
        Text {
            id: chipText
            anchors.centerIn: parent
            text: parent.word
            color: parent.warn ? root.t.colBorder : root.t.chipInk
            font.family: root.t.fontFamily
            font.pixelSize: 11
            font.weight: Font.ExtraBold
            font.styleName: root.t.fontStyleBold
        }
    }

    // what's used, filled from the left; amber with an outline from 80 %, so it reads without colour too
    component Meter: Rectangle {
        property int used: 0
        height: 10
        radius: 5
        color: root.t.pSurfaceDivider
        Rectangle {
            width: Math.max(parent.used > 0 ? parent.height : 0, parent.width * parent.used / 100)
            height: parent.height
            radius: parent.radius
            color: parent.used >= 80 ? root.t.warnFill : (root.lightCard ? root.t.colBorder : root.t.accentCyan)
            border.width: parent.used >= 80 ? 1 : 0
            border.color: root.t.colBorder
            Behavior on width { NumberAnimation { duration: 420; easing.type: Easing.OutBack; easing.overshoot: 1.4 } }
        }
    }

    function resetLine(l) {
        const u = U.untilText(l.resetsAt, root.now)
        return u === "" ? "No reset time" : u === "now" ? "Resetting now" : "Resets in " + u + " · " + U.atText(l.resetsAt, root.now)
    }

    Column {
        id: col
        width: parent.width
        spacing: 8

        Item {
            width: parent.width
            height: 22
            Tag { t: root.t; text: "Claude Code" }
            Chip {
                visible: root.info !== null && root.info.plan !== ""
                anchors.right: parent.right
                word: root.info ? root.info.plan : ""
            }
        }

        // ----- the session: big sticker of what's used
        Block {
            visible: root.hero !== null
            t: root.t
            width: col.width
            height: 84 + drop
            radius: 12
            Sticker {
                id: big
                t: root.t
                x: 10
                anchors.verticalCenter: parent.verticalCenter
                text: root.hero ? root.hero.used + "%" : ""
                size: 34
                fill: root.hero && root.hero.used >= 80 ? root.t.warnFill : root.t.accentCyan
            }
            Column {
                anchors.left: big.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 12
                anchors.verticalCenter: parent.verticalCenter
                spacing: 5
                Words { width: parent.width; strong: true; text: root.hero ? "Used · " + root.hero.label : "" }
                Meter { width: parent.width; used: root.hero ? root.hero.used : 0 }
                Words { width: parent.width; text: root.hero ? root.resetLine(root.hero) : "" }
            }
        }

        // ----- the others: one row each
        Repeater {
            model: root.limits.slice(1)
            delegate: Block {
                id: row
                required property var modelData
                readonly property var v: U.verdict(modelData.used)
                t: root.t
                width: col.width
                height: 66 + drop
                radius: 10
                drop: 3
                ringWidth: root.t.borderWidth
                Column {
                    anchors.fill: parent
                    anchors.margins: 10
                    spacing: 5
                    Item {
                        width: parent.width
                        height: 18
                        Words { anchors.verticalCenter: parent.verticalCenter; width: parent.width - chip.width - 8; strong: true; text: row.modelData.label }
                        Chip { id: chip; anchors.right: parent.right; anchors.verticalCenter: parent.verticalCenter; height: 18; word: row.v.word; warn: row.v.warn }
                    }
                    Meter { width: parent.width; height: 8; used: row.modelData.used }
                    Words { width: parent.width; text: root.resetLine(row.modelData) }
                }
            }
        }

        // ----- extra usage, only when it's turned on
        Block {
            visible: root.info !== null && root.info.extra !== null
            t: root.t
            width: col.width
            height: 46 + drop
            radius: 10
            drop: 3
            ringWidth: root.t.borderWidth
            Words {
                anchors.left: parent.left
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.rightMargin: 10
                anchors.verticalCenter: parent.verticalCenter
                strong: true
                text: {
                    const x = root.info ? root.info.extra : null
                    if (!x) return ""
                    return "Extra usage · " + U.money(x.used) + (x.limit > 0 ? " of " + U.money(x.limit) : "")
                         + (x.pct !== null ? " · " + x.pct + "%" : "")
                }
            }
        }

        Words {
            visible: root.info !== null && root.limits.length === 0
            width: parent.width
            wrapMode: Text.WordWrap
            text: "No limits reported for this account."
        }

        // ----- refresh, and how fresh it is (or what went wrong, in words)
        Item {
            width: parent.width
            height: key.height
            Key {
                id: key
                t: root.t
                icon: "refresh"
                label: root.svc && root.svc.busy ? "Checking…" : "Refresh"
                busy: root.svc !== null && root.svc.busy
                enabled: root.svc !== null
                onClicked: root.svc.refresh()
            }
            Words {
                anchors.left: key.right
                anchors.leftMargin: 10
                anchors.right: parent.right
                anchors.verticalCenter: key.verticalCenter
                anchors.verticalCenterOffset: -root.t.shadowOffset / 2
                wrapMode: Text.WordWrap
                maximumLineCount: 2
                strong: root.reply !== null && !root.reply.ok
                text: !root.svc ? ""
                    : root.reply && !root.reply.ok ? root.reply.word
                    : root.svc.at ? "Updated " + U.ago(root.svc.at, root.now)
                    : "Checking…"
            }
        }
    }
}
