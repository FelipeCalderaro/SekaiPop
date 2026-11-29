import QtQuick

// Combo Counter in the bar (docs/PLUGINS.md, "A bar entry"):
//   in a combo     [bolt] 23 COMBO    (the number pops on every hit, the colour walks the attributes)
//   just broke     PERFECT            (2.5 s)
//   idle           [bolt] BEST 42
// Right click sets the best back to 0.
Item {
    id: root
    required property var host

    readonly property var svc: root.host.service
    readonly property int combo: root.svc ? root.svc.combo : 0
    readonly property string judgment: root.svc ? root.svc.judgment : ""
    readonly property var colors: root.host.theme.attributeColors

    property string tip: "Combo: workspace switches, focus changes and window moves in a row\nBest this session: "
        + (root.svc ? root.svc.best : 0) + "\nRight-click: reset best"

    readonly property string big: root.judgment !== "" ? root.judgment
        : root.combo > 0 ? String(root.combo) : "BEST " + (root.svc ? root.svc.best : 0)
    readonly property string small: root.judgment === "" && root.combo > 0 ? "COMBO" : ""

    implicitWidth: root.host.bar.vertical ? col.implicitWidth : Math.max(row.implicitWidth, 56)
    implicitHeight: root.host.bar.vertical ? col.implicitHeight : row.implicitHeight

    // Pop on every hit.
    property real pop: 1
    Connections {
        target: root.svc
        function onHitsChanged() { popAnim.restart() }
        function onJudgmentChanged() { if (root.judgment) popAnim.restart() }
    }
    SequentialAnimation {
        id: popAnim
        NumberAnimation { target: root; property: "pop"; to: 1.3; duration: 50 }
        NumberAnimation { target: root; property: "pop"; to: 1; duration: 200; easing.type: Easing.OutBack }
    }

    component Big: Text {
        text: root.big
        // The live number walks the attribute colours; the outline-coloured ink otherwise.
        color: root.combo > 0 && root.judgment === "" && !root.host.bar.capsule
            ? root.colors[root.combo % root.colors.length] : root.host.bar.ink
        style: root.combo > 0 && root.judgment === "" && !root.host.bar.capsule ? Text.Outline : Text.Normal
        styleColor: root.host.theme.colBorder
        font.family: root.host.theme.fontFamily
        font.pixelSize: 14
        font.weight: Font.Black
        font.styleName: root.host.theme.fontStyleBold
        scale: root.pop
    }

    component Small: Text {
        visible: text !== ""
        text: root.small
        color: root.host.bar.inkSub
        font.family: root.host.theme.fontFamily
        font.pixelSize: 9
        font.weight: Font.ExtraBold
        font.styleName: root.host.theme.fontStyleBold
    }

    Row {
        id: row
        visible: !root.host.bar.vertical
        spacing: 4
        anchors.horizontalCenter: parent.horizontalCenter
        Big { anchors.verticalCenter: parent.verticalCenter }
        Small { anchors.verticalCenter: parent.verticalCenter }
    }

    Column {
        id: col
        visible: root.host.bar.vertical
        Big { anchors.horizontalCenter: parent.horizontalCenter; font.pixelSize: 11 }
        Small { anchors.horizontalCenter: parent.horizontalCenter }
    }

    MouseArea {
        anchors.fill: parent
        anchors.margins: -8
        acceptedButtons: Qt.RightButton
        onClicked: if (root.svc) root.svc.best = 0
    }
}
