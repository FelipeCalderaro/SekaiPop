import QtQuick
import qs.services
import qs.modules.common

// The SIM tray in the landscape phone's bottom edge, near the right corner (the notch is left). Drawn on the
// phone's own front plane (`phone.frontMatrix`), so it tilts with the 2.5D pose and lies flat in
// 2D. Its end shows at the edge all the time; clicking it pops a SIM out (SimCardService.eject).
//
//   eject   the tray slides out with this desktop's card, the card flies off, the tray goes back
//   insert  the tray slides out, a card flies onto it, the tray takes it in (About shows it)
//   drag    a .sekaisim dragged over the phone opens the tray halfway; dropped, it is inserted
Item {
    id: root

    required property Item phone
    required property var mt

    readonly property real faceW: phone.faceWidth
    readonly property real faceH: phone.faceHeight
    readonly property real trayW: 160       // along the edge
    readonly property real trayL: 150       // how far it comes out
    readonly property real tab: 14          // how much of the tray shows when it is in
    readonly property real cardY: 36        // the card's place in the tray's well
    readonly property real fly: 240         // how far the card flies off / comes from

    property real out: 0                    // 0 in, 1 all the way out (the animations)
    property real invite: drop.wanting ? 0.55 : 0
    Behavior on invite { NumberAnimation { duration: 260; easing.type: Easing.OutBack } }
    readonly property real shown: Math.max(root.out, root.invite)

    property string cardTheme: ""
    property bool mine: true

    // Same place and size as the phone item; the inner item is in face units.
    x: phone.x
    y: phone.y
    scale: phone.scale
    transformOrigin: Item.TopLeft

    Item {
        width: root.faceW
        height: root.faceH
        transform: Matrix4x4 { matrix: root.phone.frontMatrix }

        DropArea {
            id: drop
            anchors.fill: parent
            property bool wanting: containsDrag && drop.sim
            property bool sim: false
            onEntered: d => {
                drop.sim = d.hasUrls && d.urls.some(u => /\.sekaisim$/i.test(String(u)))
                d.accepted = drop.sim
            }
            onDropped: d => {
                const url = d.urls.find(u => /\.sekaisim$/i.test(String(u)))
                if (url && SimCardService.drop(url))
                    d.acceptProposedAction()
            }
        }

        // The slot: only what has come out of the edge is seen.
        Item {
            x: root.faceW * 0.8 - root.trayW / 2
            y: root.faceH
            width: root.trayW + 80
            height: root.trayL + root.fly + 80
            clip: true

            Item {
                id: tray
                y: -root.trayL + root.tab + root.shown * (root.trayL - root.tab)
                width: root.trayW
                height: root.trayL

                // hard shadow, then the tray
                Rectangle {
                    x: root.mt.shadowOffset; y: root.mt.shadowOffset
                    width: parent.width; height: parent.height
                    radius: 14
                    color: root.mt.colBorder
                }
                Rectangle {
                    anchors.fill: parent
                    radius: 14
                    color: root.mt.pSurface
                    border.color: root.mt.colBorder
                    border.width: root.mt.borderWidth

                    // the pin hole at the end
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 4
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: 6; height: 6; radius: 3
                        color: root.mt.colBorder
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    enabled: !SimCardService.busy && !ejectAnim.running && !insertAnim.running
                    onClicked: SimCardService.eject("")
                }

                // the card, sitting in the tray's well
                Item {
                    id: card
                    visible: false
                    x: (root.trayW - width) / 2
                    y: root.cardY
                    width: 130
                    height: 94
                    transformOrigin: Item.Center

                    Rectangle {
                        x: 3; y: 3
                        width: parent.width; height: parent.height
                        radius: 10
                        color: root.mt.colBorder
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: 10
                        color: root.mine ? root.mt.accentMint : root.mt.accentCyan
                        border.color: root.mt.colBorder
                        border.width: root.mt.borderWidth

                        // the chip
                        Rectangle {
                            x: 14; y: 18
                            width: 38; height: 30
                            radius: 6
                            color: "#e8c45c"
                            border.color: root.mt.colBorder
                            border.width: 2
                            Rectangle { x: 0; y: 14; width: parent.width; height: 2; color: root.mt.colBorder }
                            Rectangle { x: 18; y: 0; width: 2; height: parent.height; color: root.mt.colBorder }
                        }
                        Text {
                            x: 14
                            anchors.bottom: parent.bottom
                            anchors.bottomMargin: 10
                            width: parent.width - 20
                            elide: Text.ElideRight
                            text: root.cardTheme !== "" ? root.cardTheme.toUpperCase() : "SEKAI"
                            color: root.mt.colBorder
                            font.family: root.mt.fontFamily
                            font.pixelSize: 15
                            font.weight: Font.Black
                        }
                    }
                }
            }
        }
    }

    function play(kind) {
        ejectAnim.stop()
        insertAnim.stop()
        root.mine = kind === "eject"
        root.cardTheme = kind === "eject" ? ThemeService.current
            : (SimCardService.card && SimCardService.card.theme) || ""
        card.visible = true
        if (kind === "eject") {
            card.y = root.cardY; card.opacity = 1; card.rotation = 0
            ejectAnim.start()
        } else {
            card.y = root.cardY + root.fly; card.opacity = 0; card.rotation = 14
            insertAnim.start()
        }
    }
    Connections {
        target: SimCardService
        function onMotion(kind) { root.play(kind) }
    }

    SequentialAnimation {
        id: ejectAnim
        NumberAnimation { target: root; property: "out"; to: 1; duration: 420; easing.type: Easing.OutBack }
        PauseAnimation { duration: 260 }
        ParallelAnimation {
            NumberAnimation { target: card; property: "y"; to: root.cardY + root.fly; duration: 360; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "rotation"; to: 14; duration: 360; easing.type: Easing.InCubic }
            NumberAnimation { target: card; property: "opacity"; to: 0; duration: 360; easing.type: Easing.InCubic }
        }
        NumberAnimation { target: root; property: "out"; to: 0; duration: 300; easing.type: Easing.InCubic }
        ScriptAction { script: card.visible = false }
    }
    SequentialAnimation {
        id: insertAnim
        NumberAnimation { target: root; property: "out"; to: 1; duration: 320; easing.type: Easing.OutBack }
        ParallelAnimation {
            NumberAnimation { target: card; property: "y"; to: root.cardY; duration: 380; easing.type: Easing.OutBack }
            NumberAnimation { target: card; property: "rotation"; to: 0; duration: 380; easing.type: Easing.OutBack }
            NumberAnimation { target: card; property: "opacity"; to: 1; duration: 200 }
        }
        PauseAnimation { duration: 220 }
        NumberAnimation { target: root; property: "out"; to: 0; duration: 340; easing.type: Easing.InCubic }
        ScriptAction { script: card.visible = false }
    }
}
