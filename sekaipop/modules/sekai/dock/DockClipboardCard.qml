import QtQuick
import Quickshell
import Quickshell.Io
import "../../common/functions/Extras.js" as X
import "../../common/functions/Receipt.js" as R
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The dock's Clipboard key (Dock.qml), drawn as a receipt printer: the last copies are
// the line items of a paper strip that feeds out of a printer block, newest first. Click
// a line to tear it off (it goes back on the clipboard and the card closes); the bin on a
// hovered line deletes it from the history. Same history the launcher's "clip" search
// shows (cliphist + wl-clipboard; ExtrasSource.qml keeps `wl-paste --watch cliphist store`).
//
// The feed follows a real thermal printer: the strip comes out in short steps (`R.STEP`
// px, each eased in, with a slightly uneven pause), the housing buzzes while the motor
// runs, and the strip sways on the slot once it is out. A receipt that hasn't changed
// since the last time is simply hanging there; only new copies print again.
// Built from the design system: the printer is a block (outline, ring, hard shadow), the
// paper has an outline, a serrated bottom and a hard shadow straight down.
DockCard {
    id: root

    signal closeRequested()
    // Open the full history in the launcher.
    signal moreRequested()

    property var entries: []
    property bool missing: false

    readonly property int shownMax: 8
    readonly property real listW: 360
    readonly property var shown: root.entries.slice(0, root.shownMax)
    readonly property bool more: root.entries.length > root.shownMax

    // ===== layout =====
    readonly property real housingH: 50                 // the printer's cap, without its shadow
    readonly property real slotY: root.housingH - 13    // where the paper comes out
    readonly property real paperW: 304
    readonly property real tooth: 8                     // serration: width, and half that tall
    readonly property real rowH: 26
    readonly property real paperH: body.implicitHeight + 32
    readonly property real paperFull: root.paperH + root.tooth / 2 + mt.shadowOffset

    // `dock.clipBare`: no dock card behind the printer, just the printer and its paper.
    bare: SettingsService.flag("dock.clipBare")

    contentWidth: root.listW
    contentHeight: root.slotY + root.paperFull + 4 + (root.more ? 40 : 0)

    // ===== paper ink =====
    // Receipts are paper whatever the theme: a warm white with the theme's outline as ink.
    readonly property color paper: "#fdfbf4"
    readonly property color ink: mt.colBorder
    readonly property color inkSoft: Qt.rgba(mt.colBorder.r, mt.colBorder.g, mt.colBorder.b, 0.6)
    readonly property string mono: "monospace"

    // ===== keys =====
    // Up / Down pick a line (the pointer picks one too), Enter tears it off, Delete removes it
    // from the history, Escape closes the card. -1 = none picked.
    property int picked: -1
    function pickBy(step) {
        const n = root.shown.length
        if (n === 0)
            return
        root.picked = root.picked < 0 ? (step > 0 ? 0 : n - 1) : (root.picked + step + n) % n
    }
    Item {
        id: keys
        focus: true
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Down || event.key === Qt.Key_Tab) root.pickBy(1)
            else if (event.key === Qt.Key_Up || event.key === Qt.Key_Backtab) root.pickBy(-1)
            else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && root.picked >= 0) root.choose(root.shown[root.picked])
            else if (event.key === Qt.Key_Delete && root.picked >= 0) {
                root.deleteEntry(root.shown[root.picked])
                root.picked = Math.min(root.picked, root.shown.length - 1)
            }
            else if (event.key === Qt.Key_Escape) root.closeRequested()
            else return
            event.accepted = true
        }
    }

    // ===== feeding =====
    property real revealed: 0            // px of paper out of the slot
    property bool feeding: false
    property string printedKey: ""       // the entries the hanging receipt shows
    property real buzz: 0
    property real nudge: 0

    // Reads the history each time the card opens.
    onOpenChanged: {
        if (root.open) {
            root.picked = -1
            tearAnim.stop()
            strip.tearY = 0
            strip.tearSpin = 0
            strip.opacity = 1
            root.refresh()
            keys.forceActiveFocus()
        }
    }

    function refresh() {
        list.running = false
        list.running = true
    }

    function printReceipt() {
        const key = R.keyOf(root.shown, root.missing)
        if (key === root.printedKey && !root.feeding) {
            root.revealed = root.paperFull
            return
        }
        root.printedKey = key
        root.revealed = 0
        root.feeding = true
        UiSounds.buzz()
        feedStep.interval = R.FIRST_PAUSE
        feedStep.restart()
    }

    Timer {
        id: feedStep
        onTriggered: {
            const next = Math.min(root.paperFull, root.revealed + R.STEP)
            root.revealed = next
            if (next >= root.paperFull) {
                root.feeding = false
                sway.restart()
            } else {
                feedStep.interval = R.stepMs(Math.random())
                feedStep.restart()
            }
        }
    }
    Behavior on revealed {
        enabled: root.feeding
        NumberAnimation { duration: R.MOVE_MS; easing.type: Easing.OutCubic }
    }
    // The motor's buzz: the housing shivers sideways while the strip moves.
    FrameAnimation {
        running: root.feeding && root.open
        onTriggered: root.buzz = Math.sin(Date.now() / 9) * 0.7
        onRunningChanged: if (!running) root.buzz = 0
    }

    Process {
        id: list
        command: ["cliphist", "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.missing = false
                root.entries = X.parseClipList(text)
                root.printReceipt()
            }
        }
        onExited: (code) => {
            if (code !== 0) {
                root.missing = true
                root.entries = []
                root.printReceipt()
            }
        }
    }

    function copyEntry(entry) {
        if (entry.image) {
            // A picture goes back with its own type (png, jpeg...), found from the
            // file itself, so what you paste is the same picture (same as the launcher).
            Quickshell.execDetached(["sh", "-c",
                "f=$(mktemp) && cliphist decode \"$1\" > \"$f\" && t=$(file -b --mime-type \"$f\" 2>/dev/null); "
                + "case \"$t\" in image/*) ;; *) t=image/png;; esac; wl-copy --type \"$t\" < \"$f\"; rm -f \"$f\"", "sh", entry.id])
        } else {
            Quickshell.execDetached(["sh", "-c", "cliphist decode \"$1\" | wl-copy", "sh", entry.id])
        }
    }

    function deleteEntry(entry) {
        Quickshell.execDetached(["sh", "-c", "printf '%s\\t\\n' \"$1\" | cliphist delete", "sh", entry.id])
        root.entries = root.entries.filter(e => e.id !== entry.id)
        root.printedKey = R.keyOf(root.entries.slice(0, root.shownMax), root.missing)   // the strip shrinks, no reprint
        root.revealed = root.paperFull
    }

    // Picking a copy tears the whole receipt off: the strip rips free of the slot and falls
    // away turning, the printer jolts, and the card closes as it leaves. The next opening
    // prints a fresh one.
    function choose(entry) {
        if (tearAnim.running)
            return
        root.copyEntry(entry)
        root.printedKey = ""
        feedStep.stop()
        root.feeding = false
        sway.stop()
        strip.rotation = 0
        strip.spinDir = Math.random() < 0.5 ? -1 : 1
        tearAnim.restart()
        jolt.restart()
        UiSounds.swallow()
        closeSoon.restart()
    }
    Timer { id: closeSoon; interval: 380; onTriggered: root.closeRequested() }

    // ===== the paper (under the printer, so it comes out of the slot) =====
    Item {
        id: viewport
        x: root.pad + (root.listW - root.paperW) / 2
        y: root.pad + root.slotY
        width: root.paperW + 4
        height: root.paperFull + 4
        clip: true

        Item {
            id: strip
            width: root.paperW
            height: root.paperFull
            y: root.revealed - root.paperFull + strip.tearY
            transformOrigin: Item.Top
            property real tearY: 0
            property real tearSpin: 0
            property int spinDir: 1
            // (the fall's turn rides on top of the sway, about the torn top edge)
            transform: Rotation { origin.x: strip.width / 2; origin.y: 0; angle: strip.tearSpin * strip.spinDir }

            ParallelAnimation {
                id: tearAnim
                NumberAnimation { target: strip; property: "tearY"; from: 0; to: 260; duration: 380; easing.type: Easing.InCubic }
                NumberAnimation { target: strip; property: "tearSpin"; from: 0; to: 14; duration: 380; easing.type: Easing.OutQuad }
                NumberAnimation { target: strip; property: "opacity"; from: 1; to: 0; duration: 380; easing.type: Easing.InQuad }
            }

            // The paper's shape, with its hard shadow: open at the top (that end is still in
            // the printer), straight sides, a serrated bottom. Drawn once per size / colour.
            Canvas {
                id: shape
                anchors.fill: parent
                readonly property var key: [width, height, root.ink, mt.lineShadow, root.paper]
                onKeyChanged: requestPaint()
                onPaint: {
                    const c = getContext("2d")
                    c.reset()
                    const w = root.paperW, h = root.paperH, t = root.tooth, sd = mt.shadowOffset
                    const path = (dy) => {
                        c.beginPath()
                        c.moveTo(1, -2 + dy)
                        c.lineTo(1, h + dy)
                        let x = 1
                        while (x < w - 1) {
                            const nx = Math.min(w - 1, x + t)
                            c.lineTo((x + nx) / 2, h + t / 2 + dy)
                            c.lineTo(nx, h + dy)
                            x = nx
                        }
                        c.lineTo(w - 1, -2 + dy)
                    }
                    path(sd)
                    c.fillStyle = mt.lineShadow
                    c.fill()
                    path(0)
                    c.fillStyle = root.paper
                    c.fill()
                    c.lineWidth = 2
                    c.strokeStyle = root.ink
                    c.stroke()
                }
            }

            Column {
                id: body
                x: 16
                y: 18
                width: root.paperW - 32
                spacing: 3

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: "CLIPBOARD"
                    color: root.ink
                    font.family: mt.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.ExtraBold
                    font.styleName: mt.fontStyleBold
                    font.letterSpacing: 3
                }
                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: Qt.formatDateTime(new Date(), "d MMM yyyy · hh:mm") + (root.shown.length ? "  ·  No. " + root.shown[0].id : "")
                    color: root.inkSoft
                    font.family: root.mono
                    font.pixelSize: 11
                }

                Text { width: parent.width; clip: true; text: R.rule(60); color: root.inkSoft; font.family: root.mono; font.pixelSize: 11 }

                // nothing to list: a short receipt that says why
                Text {
                    visible: root.shown.length === 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    wrapMode: Text.WordWrap
                    text: root.missing ? "Needs cliphist and wl-clipboard installed." : "Nothing copied yet."
                    color: root.ink
                    font.family: mt.fontFamily
                    font.pixelSize: 13
                    font.weight: Font.Bold
                    topPadding: 4
                    bottomPadding: 4
                }

                Repeater {
                    model: root.shown

                    delegate: Item {
                        id: row
                        required property var modelData
                        required property int index
                        readonly property string label: row.modelData.image ? X.imageLabel(row.modelData.preview)
                                                                            : row.modelData.preview.replace(/\s+/g, " ").trim()
                        // Only a line that is out of the printer takes clicks.
                        readonly property bool out: (row.y + body.y + row.height) <= root.revealed

                        width: body.width
                        height: root.rowH
                        enabled: row.out

                        Rectangle {
                            x: -6
                            width: parent.width + 12
                            height: parent.height
                            radius: 6
                            color: Qt.rgba(mt.accentCyan.r, mt.accentCyan.g, mt.accentCyan.b, area.pressed ? 0.42 : 0.26)
                            visible: area.containsMouse || delArea.containsMouse || root.picked === row.index
                        }

                        Text {
                            id: num
                            anchors.verticalCenter: parent.verticalCenter
                            text: R.two(row.index + 1)
                            color: root.inkSoft
                            font.family: root.mono
                            font.pixelSize: 12
                            font.weight: Font.Bold
                        }
                        Text {
                            x: 28
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 28 - 40
                            elide: Text.ElideRight
                            maximumLineCount: 1
                            text: row.label
                            color: root.ink
                            font.family: root.mono
                            font.pixelSize: 12
                            font.weight: Font.DemiBold
                        }
                        Text {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !(area.containsMouse || delArea.containsMouse)
                            text: row.modelData.image ? "IMG" : "TXT"
                            color: root.inkSoft
                            font.family: root.mono
                            font.pixelSize: 11
                            font.weight: Font.Bold
                        }

                        MouseArea {
                            id: area
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onContainsMouseChanged: if (containsMouse) root.picked = row.index
                            onClicked: root.choose(row.modelData)
                        }

                        // Delete from the history. After the row's own MouseArea so it takes its click.
                        MaterialIcon {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: area.containsMouse || delArea.containsMouse
                            name: "delete"
                            size: 17
                            weight: 700
                            color: delArea.containsMouse ? "#e0575b" : root.ink

                            MouseArea {
                                id: delArea
                                anchors.fill: parent
                                anchors.margins: -5
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.deleteEntry(row.modelData)
                            }
                        }
                    }
                }

                Text { width: parent.width; clip: true; text: R.rule(60); color: root.inkSoft; font.family: root.mono; font.pixelSize: 11 }

                Item {
                    width: parent.width
                    height: 20
                    Text {
                        text: "ITEMS"
                        color: root.ink
                        font.family: mt.fontFamily
                        font.pixelSize: 13
                        font.weight: Font.ExtraBold
                        font.styleName: mt.fontStyleBold
                        font.letterSpacing: 1
                    }
                    Text {
                        anchors.right: parent.right
                        text: String(root.entries.length)
                        color: root.ink
                        font.family: root.mono
                        font.pixelSize: 14
                        font.weight: Font.ExtraBold
                    }
                }

                // A barcode made from the ids on it: the same history prints the same code.
                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    topPadding: 8
                    height: 38
                    spacing: 1
                    Repeater {
                        model: R.bars(root.printedKey, 38)
                        delegate: Rectangle {
                            required property var modelData
                            required property int index
                            width: modelData
                            height: 30
                            color: index % 2 === 0 ? root.ink : "transparent"
                        }
                    }
                }

                Text {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: root.shown.length ? "Pick a line (↑ ↓ Enter) to tear it off" : "Thank you, come again"
                    color: root.inkSoft
                    font.family: mt.fontFamily
                    font.pixelSize: 11
                    font.weight: Font.Bold
                }
            }

            SequentialAnimation {
                id: sway
                NumberAnimation { target: strip; property: "rotation"; to: 1.4; duration: 110; easing.type: Easing.OutSine }
                NumberAnimation { target: strip; property: "rotation"; to: -0.9; duration: 240; easing.type: Easing.InOutSine }
                NumberAnimation { target: strip; property: "rotation"; to: 0.4; duration: 240; easing.type: Easing.InOutSine }
                NumberAnimation { target: strip; property: "rotation"; to: 0; duration: 260; easing.type: Easing.InOutSine }
            }
        }
    }

    // ===== the printer =====
    Pill {
        id: printer
        z: 2
        x: root.pad + root.buzz
        y: root.pad + root.nudge
        width: root.listW
        height: root.housingH + shadowDy
        cornerRadius: 16
        ringWidth: mt.borderWidth + 2
        fillColor: mt.surfaceHover
        clicks: false

        Row {
            x: 14
            y: 10
            spacing: 9

            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: 12
                height: 12
                radius: 4
                rotation: 45
                color: mt.accentMint
                border.width: 2
                border.color: mt.line
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: "Clipboard"
                color: mt.ink
                font.family: mt.fontFamily
                font.pixelSize: 16
                font.weight: Font.ExtraBold
                font.styleName: mt.fontStyleBold
            }
        }

        // what the printer is doing, with a live dot while it prints
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 16
            y: 13
            spacing: 6
            Rectangle {
                id: liveDot
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: root.feeding ? mt.accentMint : mt.inkSub
                SequentialAnimation on opacity {
                    running: root.feeding
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.45; duration: 350; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: 350; easing.type: Easing.InOutSine }
                    onRunningChanged: if (!running) liveDot.opacity = 1
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: root.feeding ? "Printing…" : (root.entries.length ? "Ready" : "Idle")
                color: mt.inkSub
                font.family: mt.fontFamily
                font.pixelSize: 12
                font.weight: Font.Bold
            }
        }

        // the slot the strip comes out of
        Rectangle {
            x: (root.listW - root.paperW) / 2 - 10 - printer.ringWidth
            y: root.slotY - 3 - printer.ringWidth
            width: root.paperW + 20
            height: 6
            radius: 3
            color: mt.line
        }
    }

    SequentialAnimation {
        id: jolt
        NumberAnimation { target: root; property: "nudge"; to: 1.5; duration: 60; easing.type: Easing.OutQuad }
        NumberAnimation { target: root; property: "nudge"; to: 0; duration: 220; easing.type: Easing.OutBack; easing.overshoot: 2 }
    }

    // More than fits: open the whole history in the launcher.
    DockButton {
        visible: root.more
        x: root.pad + (root.listW - width) / 2
        y: root.pad + root.slotY + root.paperFull + 8
        height: 30
        icon: "search"
        label: "More in search"
        fontSize: 13
        iconSize: 18
        onClicked: root.moreRequested()
    }
}
