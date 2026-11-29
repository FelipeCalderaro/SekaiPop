import QtQuick
import QtCore
import Qt.labs.folderlistmodel
import "kit"
import "GifFrame.js" as GF

// GIF Frame: a looping picture in a polaroid, taped or block frame. The source is a file, or a
// folder it picks from at random (FolderListModel) and changes every `changeMinutes`. The grid
// key (on hover) opens a picker of the folder's pictures: the ones ticked (`picks`, saved with
// each desktop preset) are the only ones it shows, in turn; none ticked = any in the folder.
// It plays only while the widget is on screen (host.working) and not paused.
Item {
    id: root
    required property var host

    readonly property var t: root.host.theme
    readonly property var s: root.host.settings
    readonly property string home: String(StandardPaths.writableLocation(StandardPaths.HomeLocation)).replace("file://", "")
    readonly property string path: GF.expand(root.s.source, root.home)
    readonly property bool fromFolder: GF.isFolder(root.path)
    readonly property var picks: GF.parsePicks(root.s.picks)
    readonly property bool usePicks: root.picks.length > 0
    // What it shows in turn: the picks, else the folder.
    readonly property bool rotating: root.usePicks || root.fromFolder
    property string current: root.rotating ? "" : root.path
    property bool picking: false
    property bool paused: !root.s.autoplay

    readonly property real w: Math.max(140, root.s.width)
    readonly property string look: root.s.look
    readonly property real pad: root.look === "polaroid" ? 12 : (root.look === "tape" ? 8 : 0)
    // The picture's own caption (from the picks), else the widget's, else its file name.
    readonly property string ownCap: root.usePicks ? GF.pickCaption(root.s.picks, root.current) : ""
    readonly property string cap: GF.caption(root.ownCap !== "" ? root.ownCap : root.s.caption, root.current, root.s.showName)
    readonly property bool canCaption: root.look === "polaroid" && root.usePicks && root.picks.indexOf(root.current) >= 0
    property bool editingCap: false

    // Typing a caption needs the keyboard: the host takes it only while editing.
    Binding { target: root.host; property: "keyboard"; value: root.editingCap }

    function saveCaption(text) {
        if (root.editingCap)
            root.host.setSetting("picks", GF.setCaption(root.s.picks, root.current, text))
        root.editingCap = false
    }
    readonly property real capH: root.look === "polaroid" ? (root.cap !== "" || root.editingCap ? 40 : 26) : 0
    readonly property real picW: root.w - 2 * root.pad - (root.look === "block" ? 0 : 2 * root.t.borderWidth)
    readonly property real picH: root.picking ? Math.max(300, GF.boxHeight(root.picW, pic.implicitWidth, pic.implicitHeight))
                                              : GF.boxHeight(root.picW, pic.implicitWidth, pic.implicitHeight)

    // room for the tilt and the tape sticking out
    implicitWidth: root.w + 24
    implicitHeight: card.height + 28

    // ----- the folder
    FolderListModel {
        id: folder
        folder: root.fromFolder ? "file://" + root.path : ""
        showDirs: false
        showHidden: false
        nameFilters: GF.EXTS.map(e => "*." + e).concat(GF.EXTS.map(e => "*." + e.toUpperCase()))
        sortField: FolderListModel.Name
        onStatusChanged: if (status === FolderListModel.Ready && !root.usePicks) root.next()
        onCountChanged: if (status === FolderListModel.Ready && root.current === "" && !root.usePicks) root.next()
    }

    function next() {
        if (root.usePicks) {
            root.current = GF.pickNext(root.picks, root.current, Math.random())
            return
        }
        if (!root.fromFolder)
            return
        const names = []
        for (let i = 0; i < folder.count; i++)
            names.push(String(folder.get(i, "filePath")))
        root.current = GF.pickNext(names, root.current, Math.random())
    }

    // Picks changed (ticked here, typed in Settings, or a preset worn): show one of them now,
    // unless what's on already is one.
    onPicksChanged: if (root.usePicks ? root.picks.indexOf(root.current) < 0 : root.fromFolder) root.next()
    onPathChanged: if (!root.rotating) root.current = root.path
    // Picks already there when the widget is made (a preset at boot): onPicksChanged never fires,
    // so nothing was chosen and it sat on "Looking in…" until Next.
    Component.onCompleted: if (root.usePicks) root.next()

    Timer {
        interval: Math.max(1, root.s.changeMinutes) * 60000
        repeat: true
        running: root.rotating && root.s.changeMinutes > 0 && root.host.working
                 && (root.usePicks ? root.picks.length > 1 : true)
        onTriggered: root.next()
    }

    // ----- the card
    Item {
        id: card
        x: 12
        y: 14
        width: root.w
        height: root.look === "block" ? root.picH + 2 * frameBlock.ringWidth + root.t.shadowOffset
                                      : root.picH + 2 * root.pad + root.capH + 2 * root.t.borderWidth + root.t.shadowOffset
        rotation: root.s.tilt
        antialiasing: true

        // polaroid / tape: paper on a hard shadow, outlined; block: the shell's block
        Block {
            id: frameBlock
            anchors.fill: parent
            t: root.t
            radius: root.look === "block" ? 14 : 6
            ringWidth: root.look === "block" ? root.t.borderWidth + 2 : root.t.borderWidth
            fill: root.t.pSurface
        }

        Item {
            id: picBox
            x: root.look === "block" ? frameBlock.ringWidth : root.t.borderWidth + root.pad
            y: root.look === "block" ? frameBlock.ringWidth : root.t.borderWidth + root.pad
            width: root.look === "block" ? card.width - 2 * frameBlock.ringWidth : root.picW
            height: root.picH
            clip: true

            Rectangle {
                anchors.fill: parent
                color: root.t.pSurfaceDivider
            }
            AnimatedImage {
                id: pic
                anchors.fill: parent
                source: root.current !== "" ? "file://" + root.current : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
                smooth: true
                playing: root.host.working && !root.paused
                onStatusChanged: if (status === AnimatedImage.Error && root.rotating) retry.restart()
            }
            // one bad file in a folder: try another a moment later, not a broken frame forever
            Timer { id: retry; interval: 1500; onTriggered: root.next() }

            // nothing to show: said in words
            Column {
                visible: pic.status !== AnimatedImage.Ready && !root.picking
                anchors.centerIn: parent
                width: parent.width - 24
                spacing: 6
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    t: root.t
                    name: pic.status === AnimatedImage.Loading ? "progress_activity" : "imagesmode"
                    spinning: pic.status === AnimatedImage.Loading
                    color: root.t.pInkSub
                    size: 28
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    color: root.t.pInkSub
                    font.family: root.t.fontFamily
                    font.pixelSize: 12
                    font.weight: Font.DemiBold
                    text: pic.status === AnimatedImage.Loading ? "Loading…"
                        : pic.status === AnimatedImage.Error ? "Can't open " + String(root.current).split("/").pop()
                        : root.fromFolder && folder.status === FolderListModel.Ready && folder.count === 0
                          ? "No GIFs or pictures found in " + root.path.replace(root.home, "~")
                        : root.path === "" ? "Pick a GIF or a folder in Settings > Desktop > Plugins > GIF Frame"
                        : "Looking in " + root.path.replace(root.home, "~")
                }
            }

            // controls: shown on hover, so the picture stays clean
            HoverHandler { id: hover }
            Row {
                anchors.right: parent.right
                anchors.bottom: parent.bottom
                anchors.margins: 6
                spacing: 6
                opacity: hover.hovered || root.host.selected ? 1 : 0
                visible: opacity > 0 && !root.picking && (pic.status === AnimatedImage.Ready || root.fromFolder)
                Behavior on opacity { NumberAnimation { duration: 140 } }
                Key {
                    t: root.t
                    keyHeight: 24
                    icon: root.paused ? "play_arrow" : "pause"
                    visible: pic.frameCount > 1
                    onClicked: root.paused = !root.paused
                }
                Key {
                    t: root.t
                    keyHeight: 24
                    icon: "skip_next"
                    visible: root.usePicks ? root.picks.length > 1 : root.fromFolder && folder.count > 1
                    onClicked: root.next()
                }
                Key {
                    t: root.t
                    keyHeight: 24
                    icon: "edit"
                    tip: "Caption for this one"
                    visible: root.canCaption
                    onClicked: root.editingCap = true
                }
                Key {
                    t: root.t
                    keyHeight: 24
                    icon: "grid_view"
                    tip: "Choose which ones"
                    on: root.usePicks
                    visible: root.fromFolder && folder.count > 0
                    onClicked: root.picking = true
                }
            }

            // ----- the picker: the folder's pictures, tick the ones to show
            Rectangle {
                id: picker
                anchors.fill: parent
                visible: root.picking
                color: root.t.pSurface

                Row {
                    id: pickHead
                    x: 8
                    y: 8
                    width: parent.width - 16
                    spacing: 6
                    Text {
                        width: parent.width - allKey.width - doneKey.width - 12
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        text: root.usePicks ? root.picks.length + " chosen" : "Any of them"
                        color: root.t.pInk
                        font.family: root.t.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.ExtraBold
                        font.styleName: root.t.fontStyleBold
                    }
                    Key {
                        id: allKey
                        t: root.t
                        keyHeight: 24
                        label: "All"
                        tip: "Show any of them again"
                        visible: root.usePicks
                        onClicked: root.host.setSetting("picks", "")
                    }
                    Key {
                        id: doneKey
                        t: root.t
                        keyHeight: 24
                        label: "Done"
                        on: true
                        onClicked: root.picking = false
                    }
                }

                GridView {
                    id: grid
                    anchors.fill: parent
                    anchors.topMargin: pickHead.height + 16
                    anchors.margins: 8
                    clip: true
                    readonly property int cols: Math.max(2, Math.floor(width / 80))
                    cellWidth: width / grid.cols
                    cellHeight: grid.cellWidth
                    model: root.picking ? folder : null
                    boundsBehavior: Flickable.StopAtBounds

                    delegate: Item {
                        id: cell
                        required property string filePath
                        required property string fileName
                        readonly property bool chosen: root.picks.indexOf(cell.filePath) >= 0
                        width: grid.cellWidth
                        height: grid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 3
                            radius: 8
                            color: root.t.pSurfaceDivider
                            border.width: cell.chosen ? 3 : 1
                            border.color: cell.chosen ? root.t.accentCyan : root.t.colBorder
                            clip: true

                            Image {
                                anchors.fill: parent
                                anchors.margins: parent.border.width
                                source: "file://" + cell.filePath
                                sourceSize.width: 160
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                                opacity: root.usePicks && !cell.chosen ? 0.55 : 1
                            }

                            // the tick
                            Rectangle {
                                visible: cell.chosen
                                anchors.right: parent.right
                                anchors.top: parent.top
                                anchors.margins: 4
                                width: 20
                                height: 20
                                radius: 10
                                color: root.t.accentCyan
                                border.width: 2
                                border.color: root.t.colBorder
                                Icon {
                                    anchors.centerIn: parent
                                    t: root.t
                                    name: "check"
                                    size: 13
                                    color: root.t.colBorder
                                }
                            }
                        }

                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.host.setSetting("picks", GF.togglePick(root.s.picks, cell.filePath))
                        }
                    }
                }
            }
        }

        // editing this picture's own caption: Enter saves, Esc cancels, clicking away saves
        Rectangle {
            visible: root.editingCap
            x: picBox.x
            y: picBox.y + picBox.height + 6
            width: picBox.width
            height: 26
            radius: 6
            color: root.t.pSurfaceDivider
            border.width: 2
            border.color: root.t.accentCyan

            TextInput {
                id: capInput
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 8
                verticalAlignment: TextInput.AlignVCenter
                horizontalAlignment: TextInput.AlignHCenter
                clip: true
                maximumLength: 80
                color: root.t.pInk
                selectionColor: root.t.accentCyan
                font.family: root.t.fontFamily
                font.pixelSize: 15
                font.weight: Font.ExtraBold
                font.styleName: root.t.fontStyleBold
                onAccepted: root.saveCaption(text)
                Keys.onEscapePressed: root.editingCap = false
                onActiveFocusChanged: if (!activeFocus && root.editingCap && focusArm.armed) root.saveCaption(text)

                Text {
                    anchors.centerIn: parent
                    visible: capInput.text === ""
                    text: "Caption…"
                    color: root.t.pInkSub
                    font: capInput.font
                }
            }
        }

        // The keyboard arrives a moment after host.keyboard turns on: focus then, and only
        // count losing focus as "clicked away" once it was had.
        Timer {
            id: focusArm
            property bool armed: false
            interval: 80
            running: root.editingCap
            onTriggered: { capInput.forceActiveFocus(); armed = true }
        }
        Connections {
            target: root
            function onEditingCapChanged() {
                focusArm.armed = false
                if (root.editingCap)
                    capInput.text = root.ownCap
            }
            function onCurrentChanged() { root.editingCap = false }
        }

        // the polaroid's caption
        Text {
            visible: root.look === "polaroid" && root.cap !== "" && !root.editingCap
            x: picBox.x
            y: picBox.y + picBox.height + 8
            width: picBox.width
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            maximumLineCount: 1
            textFormat: Text.PlainText
            text: root.cap
            color: root.t.pInk
            font.family: root.t.fontFamily
            font.pixelSize: 15
            font.weight: Font.ExtraBold
            font.styleName: root.t.fontStyleBold
        }

        // washi tape over the two top corners (one of the design system's deliberate translucent pieces)
        Repeater {
            model: root.look === "tape" ? 2 : 0
            Rectangle {
                required property int index
                width: 74
                height: 22
                x: index === 0 ? -16 : card.width - 58
                y: -8
                rotation: index === 0 ? -32 : 32
                antialiasing: true
                readonly property color base: Qt.color(index === 0 ? root.t.accentMint : root.t.accentCyan)
                color: Qt.rgba(base.r, base.g, base.b, 0.78)
                Row {
                    anchors.centerIn: parent
                    spacing: 7
                    Repeater {
                        model: 6
                        Rectangle { width: 3; height: 22; color: Qt.rgba(1, 1, 1, 0.22) }
                    }
                }
            }
        }
    }
}
