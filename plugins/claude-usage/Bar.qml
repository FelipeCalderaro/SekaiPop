import QtQuick
import "Usage.js" as U

// Claude Usage in the bar (docs/PLUGINS.md, "A bar entry"): a ring filling with the session
// (5 h) limit and how much of it is used, "38%". Amber from 80 % used. The tip lists every limit.
// Right click checks again.
Item {
    id: root
    required property var host

    readonly property var svc: root.host.service
    readonly property var info: root.svc ? root.svc.lastGood : null
    readonly property var lim: root.info && root.info.limits.length ? root.info.limits[0] : null
    readonly property int used: root.lim ? root.lim.used : 0
    readonly property bool warn: root.lim !== null && U.verdict(root.used).warn

    property string tip: {
        if (!root.info)
            return root.svc && root.svc.reply && !root.svc.reply.ok ? root.svc.reply.word : "Claude usage: checking…"
        const now = Date.now()
        const rows = root.info.limits.map(l => l.label + ": " + U.verdict(l.used).word
            + (l.resetsAt ? " · resets in " + U.untilText(l.resetsAt, now) : ""))
        return rows.join("\n") + "\nRight-click: refresh"
    }

    implicitWidth: root.host.bar.vertical ? col.implicitWidth : row.implicitWidth
    implicitHeight: root.host.bar.vertical ? col.implicitHeight : row.implicitHeight

    component Ring: Canvas {
        width: 18
        height: 18
        property real frac: root.used / 100
        property color ink: root.warn ? root.host.theme.warnFill : root.host.bar.ink
        onFracChanged: requestPaint()
        onInkChanged: requestPaint()
        onPaint: {
            const c = getContext("2d"), r = width / 2 - 2
            c.reset()
            c.lineWidth = 3
            c.strokeStyle = Qt.rgba(ink.r, ink.g, ink.b, 0.25)
            c.beginPath(); c.arc(width / 2, height / 2, r, 0, 2 * Math.PI); c.stroke()
            c.strokeStyle = ink
            c.lineCap = "round"
            c.beginPath(); c.arc(width / 2, height / 2, r, -Math.PI / 2, -Math.PI / 2 + 2 * Math.PI * frac); c.stroke()
        }
    }

    component Label: Text {
        text: root.lim ? root.used + "%" : "--"
        color: root.host.bar.ink
        font.family: root.host.theme.fontFamily
        font.pixelSize: 12
        font.weight: Font.ExtraBold
        font.styleName: root.host.theme.fontStyleBold
    }

    Row {
        id: row
        visible: !root.host.bar.vertical
        spacing: 6
        Ring { anchors.verticalCenter: parent.verticalCenter }
        Label { anchors.verticalCenter: parent.verticalCenter }
    }

    Column {
        id: col
        visible: root.host.bar.vertical
        spacing: 2
        Ring { anchors.horizontalCenter: parent.horizontalCenter }
        Label { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 10 }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -8
        acceptedButtons: Qt.RightButton
        onClicked: if (root.svc) root.svc.refresh()
    }
}
