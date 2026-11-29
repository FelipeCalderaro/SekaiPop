import QtQuick
import qs.services

// The keystroke overlay's keyboard look (`keystrokes.style` "keyboard"): a small 60% board with
// arrows (a short right Shift, ↑ beside it, ← ↓ → in the bottom-right corner),
// leaning back `keystrokes.tilt` degrees (0 = flat 2D), whose keys sink onto their skirts and
// light up while held (KeystrokeService.down). A tap shows for a moment at least.
Item {
    id: root

    required property var mt
    property real boardWidth: 420
    property real tilt: 30
    property var down: KeystrokeService.down

    // [evdev names it lights for, label, width in units]; 15 units a row.
    readonly property var rows: [
        [[["ESC", "GRAVE"], "Esc", 1], [["1"], "1", 1], [["2"], "2", 1], [["3"], "3", 1], [["4"], "4", 1], [["5"], "5", 1],
         [["6"], "6", 1], [["7"], "7", 1], [["8"], "8", 1], [["9"], "9", 1], [["0"], "0", 1], [["MINUS"], "-", 1],
         [["EQUAL"], "=", 1], [["BACKSPACE"], "⌫", 2]],
        [[["TAB"], "Tab", 1.5], [["Q"], "Q", 1], [["W"], "W", 1], [["E"], "E", 1], [["R"], "R", 1], [["T"], "T", 1],
         [["Y"], "Y", 1], [["U"], "U", 1], [["I"], "I", 1], [["O"], "O", 1], [["P"], "P", 1], [["LEFTBRACE"], "[", 1],
         [["RIGHTBRACE"], "]", 1], [["BACKSLASH"], "\\", 1.5]],
        [[["CAPSLOCK"], "Caps", 1.75], [["A"], "A", 1], [["S"], "S", 1], [["D"], "D", 1], [["F"], "F", 1], [["G"], "G", 1],
         [["H"], "H", 1], [["J"], "J", 1], [["K"], "K", 1], [["L"], "L", 1], [["SEMICOLON"], ";", 1],
         [["APOSTROPHE"], "'", 1], [["ENTER", "KPENTER"], "Enter", 2.25]],
        [[["LEFTSHIFT"], "Shift", 2.25], [["Z"], "Z", 1], [["X"], "X", 1], [["C"], "C", 1], [["V"], "V", 1], [["B"], "B", 1],
         [["N"], "N", 1], [["M"], "M", 1], [["COMMA"], ",", 1], [["DOT"], ".", 1], [["SLASH"], "/", 1],
         [["RIGHTSHIFT"], "Shift", 1.75], [["UP"], "↑", 1]],
        [[["LEFTCTRL"], "Ctrl", 1.25], [["LEFTMETA"], "Super", 1.25], [["LEFTALT"], "Alt", 1.25], [["SPACE"], "", 6.25],
         [["RIGHTALT", "RIGHTMETA"], "Alt", 1], [["RIGHTCTRL", "COMPOSE"], "Ctrl", 1],
         [["LEFT"], "←", 1], [["DOWN"], "↓", 1], [["RIGHT"], "→", 1]]
    ]
    readonly property var mods: ["LEFTCTRL", "RIGHTCTRL", "LEFTMETA", "RIGHTMETA", "LEFTALT", "RIGHTALT", "LEFTSHIFT", "RIGHTSHIFT"]

    readonly property real pad: root.boardWidth * 0.03
    readonly property real u: (root.boardWidth - 2 * root.pad) / 15
    readonly property real depth: Math.max(2, root.u * 0.16)     // how far a key sinks
    readonly property real caseDepth: root.u * 0.35              // the board's own thickness

    width: root.boardWidth
    height: 5 * root.u + 2 * root.pad + root.caseDepth

    Item {
        id: board
        width: root.boardWidth
        height: 5 * root.u + 2 * root.pad
        transform: Rotation {
            origin.x: board.width / 2
            origin.y: board.height
            axis { x: 1; y: 0; z: 0 }
            angle: root.tilt
        }

        // the case: its front wall, then the top
        Rectangle {
            y: root.caseDepth
            width: parent.width
            height: parent.height
            radius: root.u * 0.35
            color: root.mt.colBorder
        }
        Rectangle {
            anchors.fill: parent
            radius: root.u * 0.35
            color: root.mt.pSurface
            border.width: 2
            border.color: root.mt.colBorder
        }

        Column {
            x: root.pad
            y: root.pad
            Repeater {
                model: root.rows
                delegate: Row {
                    id: row
                    required property var modelData
                    Repeater {
                        model: row.modelData
                        delegate: Item {
                            id: key
                            required property var modelData
                            readonly property var names: key.modelData[0]
                            readonly property bool mod: root.mods.indexOf(key.names[0]) >= 0
                            readonly property bool held: key.names.some(n => root.down[n] === true)
                            // shown pressed while held, and for a beat after a quick tap
                            property bool lit: false
                            onHeldChanged: {
                                if (key.held) {
                                    key.lit = true
                                    beat.restart()
                                } else if (!beat.running) {
                                    key.lit = false
                                }
                            }
                            Timer { id: beat; interval: 110; onTriggered: if (!key.held) key.lit = false }

                            width: key.modelData[2] * root.u
                            height: root.u

                            readonly property real gap: Math.max(1.5, root.u * 0.07)
                            readonly property color fill: key.lit ? (key.mod ? root.mt.accentMint : root.mt.accentCyan)
                                : (key.mod ? Qt.tint("#ffffff", Qt.alpha(root.mt.colBorder, 0.1)) : "#ffffff")

                            // the skirt (the key's side), then the cap
                            Rectangle {
                                x: key.gap; y: key.gap + root.depth
                                width: key.width - 2 * key.gap
                                height: key.height - 2 * key.gap - root.depth
                                radius: root.u * 0.18
                                color: root.mt.colBorder
                            }
                            Rectangle {
                                x: key.gap
                                y: key.gap + (key.lit ? root.depth : 0)
                                width: key.width - 2 * key.gap
                                height: key.height - 2 * key.gap - root.depth
                                radius: root.u * 0.18
                                color: key.fill
                                border.width: Math.max(1, root.u * 0.05)
                                border.color: root.mt.colBorder
                                Behavior on y { NumberAnimation { duration: 60; easing.type: Easing.OutQuad } }

                                Text {
                                    anchors.centerIn: parent
                                    text: key.modelData[1]
                                    color: root.mt.colBorder
                                    font.family: root.mt.fontFamily
                                    font.pixelSize: Math.max(6, root.u * (key.modelData[1].length > 2 ? 0.24 : 0.36))
                                    font.weight: Font.ExtraBold
                                    font.styleName: root.mt.fontStyleBold
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
