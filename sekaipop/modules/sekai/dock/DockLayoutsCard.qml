import QtQuick
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The dock's Layouts tool (Dock.qml): record the windows that are open, then bring them back.
// Record takes what is open (every workspace, or the one you are on: `layout.workspaces`),
// where each window is tiled or floats, and what each terminal runs and where; a layout
// comes back on its workspaces in the same tiling, terminals in their folders running their
// commands again (`layout.terminals`). The work is LayoutService / scripts/layouts/app-presets.py.
//
//   ◆ Layouts                                   Ready
//   ( Layout-3                         ) ( ● Record )
//   All workspaces · terminals run their commands again
//   ┌ Work            5 windows · 2 terminals   [▶] [🗑] ┐
//   └ Gaming          2 windows                 [▶] [🗑] ┘
//
// Click a layout (or its ▶) to restore it; the bin asks once more before deleting.
DockCard {
    id: root

    signal closeRequested()

    readonly property int shownMax: 6
    readonly property real listW: 380
    readonly property real rowH: 54
    readonly property var shown: LayoutService.layouts.slice(0, root.shownMax)
    property string armed: ""          // the layout whose bin was pressed once

    contentWidth: root.listW
    contentHeight: header.height + 12 + recordRow.height + 6 + hint.height + 14
        + Math.max(1, root.shown.length) * (root.rowH + 6) + (LayoutService.layouts.length > root.shownMax ? 22 : 0)

    onOpenChanged: {
        if (root.open) {
            root.armed = ""
            LayoutService.refresh()
            nameField.text = ""
            nameField.forceActiveFocus()
        }
    }

    function record() {
        LayoutService.record(nameField.text)
        nameField.text = ""
    }
    function restore(name) {
        LayoutService.restore(name)
        root.closeRequested()
    }
    Timer { id: disarm; interval: 3000; onTriggered: root.armed = "" }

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
            color: mt.accentMint
            border.width: 2
            border.color: mt.line
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "Layouts"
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
        text: LayoutService.doing === "record" ? "Recording…"
            : LayoutService.doing === "restore" ? "Restoring…"
            : LayoutService.message !== "" ? LayoutService.message : ""
        width: Math.min(implicitWidth, root.listW - header.width - 16)
        elide: Text.ElideRight
        color: mt.inkSub
        font.family: mt.fontFamily
        font.pixelSize: 13
        font.weight: Font.Bold
    }

    // ----- record -----
    Row {
        id: recordRow
        x: root.pad
        y: root.pad + header.height + 12
        spacing: 8
        height: 40

        Pill {
            width: root.listW - recordKey.width - 8
            height: 40
            ringWidth: 4
            shadowDy: 3
            cornerRadius: 14
            fillColor: mt.surface
            clicks: false

            Text {
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                visible: nameField.text === ""
                text: LayoutService.label(LayoutService.nextName())
                color: mt.inkSub
                font.family: mt.fontFamily
                font.pixelSize: 15
                font.weight: Font.DemiBold
            }
            TextInput {
                id: nameField
                x: 14
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - 28
                clip: true
                maximumLength: 40
                color: mt.ink
                font.family: mt.fontFamily
                font.pixelSize: 15
                font.weight: Font.Bold
                selectionColor: mt.accentCyan
                cursorDelegate: Rectangle { width: 2; color: mt.line }
                onAccepted: root.record()
                Keys.onEscapePressed: root.closeRequested()
            }
        }
        DockButton {
            id: recordKey
            height: 40
            accent: true
            icon: LayoutService.doing === "record" ? "progress_activity" : "radio_button_checked"
            label: "Record"
            fontSize: 14
            iconSize: 18
            enabled: !LayoutService.busy
            onClicked: root.record()
        }
    }
    Text {
        id: hint
        x: root.pad + 2
        y: recordRow.y + recordRow.height + 6
        width: root.listW
        wrapMode: Text.WordWrap
        text: (SettingsService.get("layout.workspaces") === "current" ? "This workspace" : "All workspaces")
            + " · terminals " + ({ run: "run their commands again", folder: "open in their folders", plain: "open plain" }[SettingsService.get("layout.terminals")] || "")
        color: mt.inkSub
        font.family: mt.fontFamily
        font.pixelSize: 12
        font.weight: Font.Bold
    }

    // ----- the layouts -----
    Text {
        visible: root.shown.length === 0
        x: root.pad
        y: hint.y + hint.height + 14
        width: root.listW
        wrapMode: Text.WordWrap
        text: "Nothing recorded yet. Arrange your windows, name it and press Record."
        color: mt.inkSub
        font.family: mt.fontFamily
        font.pixelSize: 14
        font.weight: Font.Bold
    }

    Column {
        x: root.pad
        y: hint.y + hint.height + 14
        width: root.listW
        spacing: 6

        Repeater {
            model: root.shown

            delegate: Item {
                id: row
                required property var modelData
                width: root.listW
                height: root.rowH

                Rectangle {
                    anchors.fill: parent
                    radius: 12
                    color: area.containsMouse
                        ? Qt.rgba(mt.accentCyan.r, mt.accentCyan.g, mt.accentCyan.b, area.pressed ? 0.34 : 0.2)
                        : "transparent"
                    border.width: 2
                    border.color: area.containsMouse ? mt.line : Qt.rgba(mt.line.r, mt.line.g, mt.line.b, 0.25)
                    Behavior on color { ColorAnimation { duration: 90 } }
                }
                MaterialIcon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    name: "dashboard"
                    size: 22
                }
                Column {
                    x: 44
                    anchors.verticalCenter: parent.verticalCenter
                    width: root.listW - 44 - 92
                    spacing: 1
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: LayoutService.label(row.modelData.name)
                        color: mt.ink
                        font.family: mt.fontFamily
                        font.pixelSize: 15
                        font.weight: Font.ExtraBold
                        font.styleName: mt.fontStyleBold
                    }
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: row.modelData.windows + (row.modelData.windows === 1 ? " window" : " windows")
                            + (row.modelData.terminals ? " · " + row.modelData.terminals + (row.modelData.terminals === 1 ? " terminal" : " terminals") : "")
                            + " · " + (row.modelData.workspaces.length === 1 ? "workspace " : "workspaces ") + row.modelData.workspaces.join(", ")
                        color: mt.inkSub
                        font.family: mt.fontFamily
                        font.pixelSize: 12
                        font.weight: Font.Bold
                    }
                }
                MouseArea {
                    id: area
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    enabled: !LayoutService.busy
                    onClicked: root.restore(row.modelData.name)
                }
                // After the row's own MouseArea, so they take their clicks.
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: 8
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    DockButton {
                        height: 34
                        icon: "play_arrow"
                        iconSize: 18
                        enabled: !LayoutService.busy
                        onClicked: root.restore(row.modelData.name)
                    }
                    DockButton {
                        height: 34
                        icon: root.armed === row.modelData.name ? "delete_forever" : "delete"
                        label: root.armed === row.modelData.name ? "Sure?" : ""
                        selected: root.armed === row.modelData.name
                        iconSize: 18
                        fontSize: 12
                        enabled: !LayoutService.busy
                        onClicked: {
                            if (root.armed === row.modelData.name) {
                                root.armed = ""
                                LayoutService.remove(row.modelData.name)
                            } else {
                                root.armed = row.modelData.name
                                disarm.restart()
                            }
                        }
                    }
                }
            }
        }

        Text {
            visible: LayoutService.layouts.length > root.shownMax
            width: root.listW
            horizontalAlignment: Text.AlignHCenter
            text: "+" + (LayoutService.layouts.length - root.shownMax) + " more in the app launcher (Layout: …)"
            color: mt.inkSub
            font.family: mt.fontFamily
            font.pixelSize: 12
            font.weight: Font.Bold
        }
    }
}
