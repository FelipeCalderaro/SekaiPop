import QtQuick
import Quickshell
import QtQuick.Effects
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The screen of the sideways password phone (PasswordPhone.qml): what any password the
// system asks for is typed into (PasswordService.qml), with the password manager's entries
// one click away (VaultService.qml). Landscape, drawn like the Settings phone's screen:
//
//   (camera)  ┌──────────────┐   ◆ PASSWORD
//   (cut-out) │  (lock)      │   ( ●●●●●●●●                     (eye) )
//             │  ADMIN       │   ! Not that one. Try again.
//             └──────────────┘   ◆ BITWARDEN · ready
//             Authentication     [ Linux login · vlk ] [ sudo · root ]
//             required to …                          ( Cancel ) ( Unlock )
//
// Picking (Super + Shift + P's vault, or a browser field asking to be filled): the field
// searches, the entries are a list (↑ ↓ or the pointer pick one), and the keys under it say
// what happens to the pick: Fill (the browser), or Type it / Copy password / Copy username.
//
// Enter submits (or acts on the picked entry), Escape cancels (or leaves the vault's
// master-password mode). While picking: Ctrl+C copies the password, Ctrl+Shift+C the user name.
Item {
    id: face

    readonly property var mt: Theme.of(QsWindow.window)

    property real screenInset: 26
    property real cornerRadius: 80
    property real renderScale: 1

    // "auth": the system's password. "vault": the password manager's master password.
    property string mode: "auth"
    readonly property bool vaultMode: face.mode === "vault"
    readonly property bool canType: face.vaultMode ? !VaultService.busy : PasswordService.interactionAvailable
    // Fill / browse: the field searches the vault and the entries are a list.
    readonly property bool picking: PasswordService.picking && !face.vaultMode
    property int sel: 0
    readonly property var picked: VaultService.items.length ? VaultService.items[Math.min(face.sel, VaultService.items.length - 1)] : null

    // What to look the entry up by: the system password's entry (Settings), or the program asking.
    readonly property string query: (PasswordService.kind === "system" || PasswordService.kind === "sudo")
        ? SettingsService.get("passwords.entry") : PasswordService.kind

    function submit() {
        if (!face.canType)
            return
        if (face.vaultMode) {
            VaultService.unlock(input.text)
            input.text = ""
        } else {
            PasswordService.submit(input.text)
        }
    }
    function cancel() {
        if (face.vaultMode) {
            face.mode = "auth"
            input.text = ""
        } else {
            PasswordService.cancel()
        }
    }
    // Fill / browse: look the entries up again (what is typed, else the site / everything).
    function lookup() {
        face.sel = 0
        const q = input.text.trim()
        if (PasswordService.source === "fill" && q === "" && PasswordService.fillReq)
            VaultService.forUrl(PasswordService.fillReq.url)
        else
            VaultService.search(q)
    }
    Timer { id: searchSoon; interval: 260; onTriggered: face.lookup() }

    // Enter / the primary key on a picked entry.
    function act(item) {
        if (!item || VaultService.busy)
            return
        if (PasswordService.source === "fill")
            PasswordService.fill(item)
        else
            PasswordService.type(item)
    }

    // A click on an entry: fill it and send it.
    function useItem(item) {
        VaultService.fetch(item, secret => {
            if (face.vaultMode || !PasswordService.active)
                return
            input.text = secret
            face.submit()
        })
    }

    function focusField() { input.forceActiveFocus() }

    Component.onCompleted: {
        focusField()
        VaultService.refresh()
        // Already unlocked: the status won't change, so look up now.
        if (VaultService.status === "ready")
            face.firstLookup()
    }
    function firstLookup() {
        if (PasswordService.picking)
            face.lookup()
        else
            VaultService.search(face.query)
    }
    // A new request on a phone that is still up (a browser field after Super + Shift + P...).
    Connections {
        target: PasswordService
        function onSourceChanged() {
            if (!PasswordService.active)
                return
            input.text = ""
            face.mode = "auth"
            face.sel = 0
            VaultService.items = []
            if (VaultService.status === "ready")
                face.firstLookup()
            face.focusField()
        }
    }
    Connections {
        target: PasswordService
        function onInteractionAvailableChanged() {
            if (PasswordService.interactionAvailable && !face.vaultMode) {
                input.text = ""
                face.focusField()
            }
        }
        function onFailedChanged() { if (PasswordService.failed) shake.restart() }
    }
    Connections {
        target: VaultService
        function onStatusChanged() {
            if (VaultService.status === "ready") {
                if (face.vaultMode) {
                    face.mode = "auth"
                    face.focusField()
                }
                if (PasswordService.picking)
                    face.lookup()
                else
                    VaultService.search(face.query)
            }
        }
        function onItemsChanged() {
            // One clear match and auto-fill on: it is typed in for you; Enter sends it.
            if (SettingsService.flag("passwords.autoFill") && VaultService.items.length === 1
                    && input.text === "" && !face.vaultMode && !PasswordService.picking)
                VaultService.fetch(VaultService.items[0], secret => {
                    if (input.text === "" && !face.vaultMode) input.text = secret
                })
        }
        function onErrorChanged() { if (VaultService.error !== "" && face.vaultMode) shake.restart() }
    }

    focus: true
    Keys.onEscapePressed: face.cancel()

    // ===== backdrop, cropped to the glass (as SettingsFace does) =====
    Item {
        id: screenArea
        x: face.screenInset
        y: face.screenInset
        width: face.width - 2 * face.screenInset
        height: face.height - 2 * face.screenInset
        z: -10
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * face.renderScale * 2), Math.ceil(height * face.renderScale * 2))
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: screenMask
        }
        SekaiBackdrop {
            x: -face.screenInset
            y: -face.screenInset
            width: face.width
            height: face.height
        }
    }
    Item {
        id: screenMask
        width: screenArea.width
        height: screenArea.height
        visible: false
        layer.enabled: true
        layer.smooth: true
        layer.textureSize: Qt.size(Math.ceil(width * face.renderScale * 2), Math.ceil(height * face.renderScale * 2))
        Rectangle {
            anchors.fill: parent
            color: "black"
            radius: Math.max(0, face.cornerRadius - face.screenInset)
            antialiasing: true
        }
    }

    // ===== left: the plate and what is asking =====
    readonly property real leftX: 118
    readonly property real leftW: 380
    readonly property real rightX: 548
    readonly property real rightW: face.width - face.rightX - 92

    SekaiPlate {
        id: plate
        x: face.leftX
        y: 70
        width: face.leftW
        height: 214
        colorTop: face.vaultMode ? mt.attributeColors[1] : mt.accentMint
        colorBottom: face.vaultMode ? mt.attributeColors[2] : mt.accentCyan
        dotCorner: "br"

        // the lock, as a sticker badge that leans
        Rectangle {
            x: 26
            y: 26
            width: 92
            height: 92
            radius: 46
            rotation: -8
            color: "#ffffff"
            border.width: mt.borderWidth + 1
            border.color: mt.colBorder
            antialiasing: true
            MaterialIcon {
                anchors.centerIn: parent
                name: face.vaultMode ? "key" : (PasswordService.failed ? "lock" : "lock_open")
                size: 50
                fill: 1
                color: mt.colBorder
            }
        }
        StickerText {
            x: 24
            y: 126
            text: face.vaultMode ? "VAULT" : PasswordService.badge
            pixelSize: 54
            fillColor: plate.numberFill
            ringColor: plate.numberRing
        }
    }

    Column {
        x: face.leftX + 4
        y: plate.y + plate.height + 22
        width: face.leftW - 8
        spacing: 8

        Text {
            width: parent.width
            text: face.vaultMode ? "Unlock " + (VaultService.name || "the vault") : PasswordService.title
            elide: Text.ElideRight
            color: mt.pInk
            font.family: mt.fontFamily
            font.pixelSize: 30
            font.weight: Font.ExtraBold
            font.styleName: mt.fontStyleBold
        }
        Text {
            width: parent.width
            text: face.vaultMode
                ? "Your master password unlocks the vault for " + SettingsService.get("passwords.lockMinutes") + " minutes. It is never stored."
                : PasswordService.message
            wrapMode: Text.Wrap
            maximumLineCount: 4
            elide: Text.ElideRight
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 19
            font.weight: Font.DemiBold
        }
    }

    // ===== right: the field, the vault, the keys =====
    component Eyebrow: Row {
        id: eb
        readonly property var mt: Theme.of(QsWindow.window)
        property string text: ""
        property string note: ""
        spacing: 10
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 14
            height: 14
            rotation: 45
            radius: 3
            color: mt.dark ? mt.accentMint : mt.colBorder
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: eb.text
            color: mt.pInk
            font.family: mt.fontFamily
            font.pixelSize: 17
            font.weight: Font.ExtraBold
            font.styleName: mt.fontStyleBold
            font.letterSpacing: 2
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            visible: eb.note !== ""
            text: "· " + eb.note
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 16
            font.weight: Font.Bold
        }
    }

    // a keycap: the block that drops onto its shadow
    component Key: Item {
        id: key
        readonly property var mt: Theme.of(QsWindow.window)
        property string text: ""
        property string icon: ""
        property bool primary: false
        signal clicked()
        implicitWidth: Math.max(150, keyRow.implicitWidth + 44)
        implicitHeight: 62
        opacity: enabled ? 1 : 0.45
        Gradient {
            id: keyGrad
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: mt.accentMint }
            GradientStop { position: 1.0; color: mt.accentCyan }
        }
        Pill {
            anchors.fill: parent
            ringWidth: 5
            shadowDy: 5
            pressed: keyArea.pressed && key.enabled
            fillColor: keyArea.containsMouse ? mt.pSurfaceHover : mt.pSurface
            fillGradient: key.primary ? keyGrad : null
            Row {
                id: keyRow
                anchors.centerIn: parent
                spacing: 8
                MaterialIcon {
                    visible: key.icon !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    name: key.icon
                    size: 24
                    color: key.primary ? mt.colBorder : mt.pInk
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: key.text
                    color: key.primary ? mt.colBorder : mt.pInk
                    font.family: mt.fontFamily
                    font.pixelSize: 20
                    font.weight: Font.ExtraBold
                    font.styleName: mt.fontStyleBold
                }
            }
        }
        MouseArea {
            id: keyArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: key.clicked()
        }
    }

    Column {
        x: face.rightX
        y: 74
        width: face.rightW
        spacing: 16

        Eyebrow {
            text: face.vaultMode ? "MASTER PASSWORD" : PasswordService.prompt.toUpperCase()
        }

        // the field: a block with the typed dots on it
        Item {
            id: fieldBox
            width: parent.width
            height: 78
            property real shakeX: 0

            Pill {
                id: field
                x: fieldBox.shakeX
                width: parent.width
                height: parent.height
                ringWidth: 6
                shadowDy: 5
                cornerRadius: 26
                fillColor: mt.pSurface
                clicks: false
                opacity: face.canType ? 1 : 0.65

                MaterialIcon {
                    x: 20
                    anchors.verticalCenter: parent.verticalCenter
                    name: face.vaultMode ? "key" : face.picking ? "search" : "lock"
                    size: 28
                    color: mt.pInkSub
                }
                Text {
                    x: 62
                    anchors.verticalCenter: parent.verticalCenter
                    visible: input.text === ""
                    text: face.vaultMode ? (VaultService.name || "Vault") + " master password"
                        : face.picking ? "Search " + (VaultService.name || "your vault") + "…"
                        : (PasswordService.interactionAvailable ? "Type it, or pick it below" : "Checking…")
                    color: mt.pInkSub
                    font.family: mt.fontFamily
                    font.pixelSize: 21
                    font.weight: Font.DemiBold
                }
                TextInput {
                    id: input
                    x: 62
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 62 - 64
                    clip: true
                    enabled: face.canType
                    echoMode: (face.vaultMode || PasswordService.passwordMode) && !eye.on ? TextInput.Password : TextInput.Normal
                    passwordCharacter: "●"
                    color: mt.pInk
                    selectionColor: mt.accentCyan
                    selectedTextColor: mt.colBorder
                    font.family: mt.fontFamily
                    font.pixelSize: 24
                    font.weight: Font.Bold
                    font.letterSpacing: echoMode === TextInput.Password ? 3 : 0
                    cursorDelegate: Rectangle { width: 3; color: mt.pLine }
                    onAccepted: face.picking ? face.act(face.picked) : face.submit()
                    Keys.onEscapePressed: face.cancel()
                    onTextChanged: if (face.picking) searchSoon.restart()
                    Keys.onUpPressed: event => {
                        if (face.picking && VaultService.items.length) face.sel = (face.sel - 1 + VaultService.items.length) % VaultService.items.length
                        else event.accepted = false
                    }
                    Keys.onDownPressed: event => {
                        if (face.picking && VaultService.items.length) face.sel = (face.sel + 1) % VaultService.items.length
                        else event.accepted = false
                    }
                    Keys.onPressed: event => {
                        if (face.picking && PasswordService.source === "browse" && face.picked
                                && event.key === Qt.Key_C && (event.modifiers & Qt.ControlModifier)) {
                            PasswordService.copy(face.picked, (event.modifiers & Qt.ShiftModifier) ? "username" : "password")
                            event.accepted = true
                        }
                    }
                }
                // show / hide what was typed
                MaterialIcon {
                    id: eye
                    property bool on: false
                    visible: !face.picking
                    anchors.right: parent.right
                    anchors.rightMargin: 22
                    anchors.verticalCenter: parent.verticalCenter
                    name: eye.on ? "visibility_off" : "visibility"
                    size: 26
                    color: eyeArea.containsMouse ? mt.pInk : mt.pInkSub
                    MouseArea {
                        id: eyeArea
                        anchors.fill: parent
                        anchors.margins: -8
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: { eye.on = !eye.on; face.focusField() }
                    }
                }
            }

            SequentialAnimation {
                id: shake
                NumberAnimation { target: fieldBox; property: "shakeX"; to: -14; duration: 50 }
                NumberAnimation { target: fieldBox; property: "shakeX"; to: 12; duration: 70 }
                NumberAnimation { target: fieldBox; property: "shakeX"; to: -8; duration: 70 }
                NumberAnimation { target: fieldBox; property: "shakeX"; to: 0; duration: 140; easing.type: Easing.OutBack; easing.overshoot: 2 }
            }
        }

        // a wrong try: amber means "look", never red alone; it says so in words too
        Rectangle {
            readonly property string say: face.vaultMode ? VaultService.error
                : (PasswordService.failed ? "Not that one. Try again." : "")
            visible: say !== ""
            width: noteRow.implicitWidth + 32
            height: 40
            radius: 20
            color: mt.warnFill
            border.width: 2
            border.color: mt.colBorder
            Row {
                id: noteRow
                anchors.centerIn: parent
                spacing: 8
                MaterialIcon { anchors.verticalCenter: parent.verticalCenter; name: "error"; size: 20; color: mt.colBorder }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    text: parent.parent.say
                    color: mt.colBorder
                    font.family: mt.fontFamily
                    font.pixelSize: 16
                    font.weight: Font.ExtraBold
                    font.styleName: mt.fontStyleBold
                }
            }
        }

        // ----- the password manager -----
        Column {
            visible: VaultService.enabled && !face.vaultMode && !face.picking
            width: parent.width
            spacing: 12

            Eyebrow {
                text: (VaultService.name || "VAULT").toUpperCase()
                note: VaultService.busy ? "working…"
                    : VaultService.status === "ready" ? (VaultService.items.length ? "pick one to sign in" : "nothing matches “" + face.query + "”")
                    : VaultService.status === "locked" ? "locked"
                    : VaultService.status === "signedout" ? "log in once in a terminal"
                    : VaultService.status === "missing" ? "not installed"
                    : "…"
            }

            Flow {
                width: parent.width
                spacing: 12
                visible: VaultService.status === "ready"

                Repeater {
                    model: VaultService.items.slice(0, 4)
                    delegate: Key {
                        required property var modelData
                        icon: "key"
                        text: modelData.name + (modelData.user ? " · " + modelData.user : "")
                        enabled: !VaultService.busy && face.canType
                        onClicked: face.useItem(modelData)
                    }
                }
            }

            Key {
                visible: VaultService.status === "locked"
                icon: "lock_open"
                text: "Unlock " + (VaultService.name || "vault")
                enabled: !VaultService.busy
                onClicked: {
                    if (VaultService.unlockOnPhone) {
                        face.mode = "vault"
                        input.text = ""
                        face.focusField()
                    } else {
                        VaultService.unlockSelf()
                    }
                }
            }
        }
    }

    // ===== picking: the entries, as a list of slips =====
    Column {
        visible: face.picking
        x: face.rightX
        y: 74 + 16 + 24 + 16 + 78 + 18
        width: face.rightW
        spacing: 8

        Text {
            visible: !VaultService.enabled || VaultService.status !== "ready" || (VaultService.items.length === 0 && !VaultService.busy)
            width: parent.width
            wrapMode: Text.Wrap
            text: !VaultService.enabled ? "Pick a password manager first: Settings > General > Passwords."
                : VaultService.status === "missing" ? (VaultService.name || "The manager") + "'s command line tool isn't installed."
                : VaultService.status === "signedout" ? "Log in to " + (VaultService.name || "it") + " once in a terminal first."
                : VaultService.status === "locked" ? (VaultService.name || "The vault") + " is locked."
                : VaultService.status === "ready" ? (input.text.trim() !== "" ? "Nothing matches “" + input.text.trim() + "”." : "Nothing saved for this site. Search for it above.")
                : "Opening the vault…"
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 19
            font.weight: Font.Bold
        }

        Key {
            visible: face.picking && VaultService.status === "locked"
            icon: "lock_open"
            text: "Unlock " + (VaultService.name || "vault")
            enabled: !VaultService.busy
            onClicked: {
                if (VaultService.unlockOnPhone) {
                    face.mode = "vault"
                    input.text = ""
                    face.focusField()
                } else {
                    VaultService.unlockSelf()
                }
            }
        }

        Repeater {
            model: VaultService.status === "ready" ? VaultService.items.slice(0, 5) : []

            delegate: Item {
                id: slip
                required property var modelData
                required property int index
                readonly property bool on: slip.index === face.sel
                width: parent.width
                height: 50

                Gradient {
                    id: slipGrad
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0.0; color: mt.accentMint }
                    GradientStop { position: 1.0; color: mt.accentCyan }
                }
                Pill {
                    anchors.fill: parent
                    ringWidth: 4
                    shadowDy: 4
                    cornerRadius: 16
                    pressed: slipArea.pressed
                    fillColor: mt.pSurface
                    fillGradient: slip.on ? slipGrad : null

                    MaterialIcon {
                        x: 16
                        anchors.verticalCenter: parent.verticalCenter
                        name: "key"
                        size: 22
                        color: slip.on ? mt.colBorder : mt.pInkSub
                    }
                    Text {
                        x: 50
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 50 - userText.width - 30
                        elide: Text.ElideRight
                        text: slip.modelData.name
                        color: slip.on ? mt.colBorder : mt.pInk
                        font.family: mt.fontFamily
                        font.pixelSize: 19
                        font.weight: Font.ExtraBold
                        font.styleName: mt.fontStyleBold
                    }
                    Text {
                        id: userText
                        anchors.right: parent.right
                        anchors.rightMargin: 18
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width * 0.42)
                        elide: Text.ElideMiddle
                        text: slip.modelData.user
                        color: slip.on ? mt.colBorder : mt.pInkSub
                        font.family: mt.fontFamily
                        font.pixelSize: 16
                        font.weight: Font.Bold
                    }
                }
                MouseArea {
                    id: slipArea
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: if (containsMouse) face.sel = slip.index
                    onClicked: face.act(slip.modelData)
                }
            }
        }
    }

    // ===== the keys =====
    Row {
        visible: face.picking
        anchors.right: parent.right
        anchors.rightMargin: 92
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 64
        spacing: 14

        Key {
            text: "Cancel"
            onClicked: face.cancel()
        }
        Key {
            visible: PasswordService.source === "browse"
            icon: "person"
            text: "Copy user"
            enabled: face.picked !== null && !VaultService.busy
            onClicked: PasswordService.copy(face.picked, "username")
        }
        Key {
            visible: PasswordService.source === "browse"
            icon: "content_copy"
            text: "Copy password"
            enabled: face.picked !== null && !VaultService.busy
            onClicked: PasswordService.copy(face.picked, "password")
        }
        Key {
            primary: true
            icon: PasswordService.source === "fill" ? "login" : "keyboard"
            text: PasswordService.source === "fill" ? "Fill" : "Type it"
            enabled: face.picked !== null && !VaultService.busy && face.canType
            onClicked: face.act(face.picked)
        }
    }

    Row {
        visible: !face.picking
        anchors.right: parent.right
        anchors.rightMargin: 92
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 64
        spacing: 16

        Key {
            text: face.vaultMode ? "Back" : "Cancel"
            onClicked: face.cancel()
        }
        Key {
            primary: true
            icon: face.vaultMode ? "key" : "lock_open"
            text: face.vaultMode ? "Unlock vault" : "Unlock"
            enabled: face.canType
            onClicked: face.submit()
        }
    }
}
