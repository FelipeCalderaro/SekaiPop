import QtQuick
import Quickshell
import QtQuick.Effects
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import "../../common/functions/VaultMath.js" as VM

// The vault's main screen on the sideways phone (Super + Shift + P; PasswordPhone.qml), for a
// password manager that can be browsed (VaultService.browses: Bitwarden). Drawn like the
// Settings phone's screen:
//
//   (camera) VAULT  Bitwarden · 214 items   ( search…                 )      [lock] [x]
//   (cut-   ┌ All items     214 ┐ ┌ (key) GitHub            vlk ★ ┐ ┌ (key) GitHub         ┐
//    out)   │ Favorites       9 │ │ (card) Visa      Visa *1111  │ │ Username   vlk  [⧉]  │
//           │ TYPES             │ │ (note) Wi-Fi codes           │ │ Password   ••• [👁][⧉]│
//           │ Logins        180 │ │ …                            │ │ Code   492 039 ▬▬ [⧉] │
//           │ FOLDERS           │ │                              │ │ Website  github.com ↗ │
//           └ Work           31 ┘ └──────────────────────────────┘ └ [Copy pw] [Type it]  ┘
//
// The list and the details carry no secrets; a password, a code, a card number or a hidden
// field is read when you show or copy it (VaultService.secret) and forgotten when you move on
// (or after 30 s). An item marked "master password re-prompt" asks for it first.
//
// Keys: type to search; ↑ ↓ the list, Ctrl+↑ ↓ the sidebar; Enter types the login into the
// window you were in; Ctrl+C copies its password, Ctrl+Shift+C its user name; Ctrl+L locks the
// vault; Escape clears the search, then closes.
Item {
    id: face

    readonly property var mt: Theme.of(QsWindow.window)

    property real screenInset: 26
    property real cornerRadius: 92
    property real renderScale: 1

    // ===== state =====
    property string view: "all"
    property string query: ""
    property int sel: 0
    readonly property var sidebar: VM.sidebar(VaultService.folders, VaultService.vault)
    readonly property var shown: VM.filter(VaultService.vault, face.view, face.query)
    readonly property var item: face.shown.length ? face.shown[Math.min(face.sel, face.shown.length - 1)] : null
    readonly property var detail: VaultService.detail
    readonly property bool ready: VaultService.status === "ready"

    // secrets shown on screen, by row key; forgotten when the item changes or after 30 s
    property var revealed: ({})
    property bool verified: false          // the master password was given again for this item
    property string askingFor: ""          // a secret waiting for that ("copy:password", "show:cardCode"...)
    property string totp: ""
    property int now: 0

    function focusField() { search.forceActiveFocus() }

    onItemChanged: {
        face.revealed = ({})
        face.verified = false
        face.askingFor = ""
        face.totp = ""
        showSoon.restart()
    }
    // (a moment's wait, so running down the list doesn't ask for every item on the way)
    Timer { id: showSoon; interval: 140; onTriggered: VaultService.show(face.item ? face.item.id : "") }
    Timer { id: forget; interval: 30000; onTriggered: face.revealed = ({}) }

    onDetailChanged: if (face.detail && face.detail.rows.some(r => r.kind === "totp") && !face.detail.reprompt) face.fetchTotp()
    function fetchTotp() {
        const id = face.detail.id
        // (answers can land after the phone has closed: then `face` is gone)
        VaultService.secret(id, "totp", v => { if (face && face.detail && face.detail.id === id) face.totp = v })
    }
    Timer {
        running: face.totp !== ""
        repeat: true
        interval: 1000
        triggeredOnStart: true
        onTriggered: {
            face.now = Date.now()
            if (VM.totpLeft(face.now) === 30 && face.detail) face.fetchTotp()
        }
    }

    Component.onCompleted: {
        face.focusField()
        VaultService.refresh()
        if (face.ready) VaultService.loadVault()
    }
    Connections {
        target: VaultService
        function onStatusChanged() {
            if (VaultService.status === "ready") {
                VaultService.loadVault()
                face.focusField()
            }
        }
    }

    // ----- actions -----
    function needVerify() { return face.detail && face.detail.reprompt && !face.verified }
    // "show" or "copy" a secret row (or the type-it / copy keys); asks for the master password
    // first on a re-prompt item.
    function useSecret(what, key) {
        if (!face.detail) return
        if (face.needVerify()) {
            face.askingFor = what + ":" + key
            master.text = ""
            master.forceActiveFocus()
            return
        }
        const id = face.detail.id
        if (what === "show") {
            if (face.revealed[key] !== undefined) {
                const r = Object.assign({}, face.revealed)
                delete r[key]
                face.revealed = r
                return
            }
            VaultService.secret(id, key, v => {
                if (!face || !face.detail || face.detail.id !== id) return
                const r = Object.assign({}, face.revealed)
                r[key] = v
                face.revealed = r
                forget.restart()
            })
        } else if (what === "copy") {
            if (key === "totp" && face.totp !== "")
                PasswordService.copySecret(face.totp)
            else
                VaultService.secret(id, key, v => PasswordService.copySecret(v))   // (copies even if the phone closed meanwhile)
        } else if (what === "type") {
            PasswordService.type({ id: id, user: face.item ? face.item.user : "" })
        }
    }
    function confirmMaster() {
        VaultService.verify(master.text, ok => {
            if (!face) return
            master.text = ""
            if (!ok) { masterShake.restart(); return }
            face.verified = true
            const a = face.askingFor.split(":")
            face.askingFor = ""
            face.focusField()
            if (face.detail.rows.some(r => r.kind === "totp")) face.fetchTotp()
            face.useSecret(a[0], a.slice(1).join(":"))
        })
    }
    function moveSel(step) {
        if (face.shown.length) face.sel = (Math.min(face.sel, face.shown.length - 1) + step + face.shown.length) % face.shown.length
    }
    function moveView(step) {
        const views = face.sidebar.filter(e => e.kind === "view")
        let i = views.findIndex(e => e.view === face.view)
        i = (i + step + views.length) % views.length
        face.view = views[i].view
        face.sel = 0
    }
    function copyRow(row) {
        if (row.secret) face.useSecret("copy", row.secret)
        else PasswordService.toClipboard(row.value, false)
    }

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

    // ===== pieces =====
    // a keycap: the block that drops onto its shadow
    component Key: Item {
        id: key
        readonly property var mt: Theme.of(QsWindow.window)
        property string text: ""
        property string icon: ""
        property bool primary: false
        property real keyHeight: 54
        signal clicked()
        implicitWidth: key.text === "" ? key.keyHeight : Math.max(120, keyRow.implicitWidth + 40)
        implicitHeight: key.keyHeight
        opacity: enabled ? 1 : 0.45
        Gradient {
            id: keyGrad
            orientation: Gradient.Horizontal
            GradientStop { position: 0.0; color: mt.accentMint }
            GradientStop { position: 1.0; color: mt.accentCyan }
        }
        Pill {
            anchors.fill: parent
            ringWidth: 4
            shadowDy: 4
            cornerRadius: Math.min(height / 2, 18)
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
                    size: 22
                    color: key.primary ? mt.colBorder : mt.pInk
                }
                Text {
                    visible: key.text !== ""
                    anchors.verticalCenter: parent.verticalCenter
                    text: key.text
                    color: key.primary ? mt.colBorder : mt.pInk
                    font.family: mt.fontFamily
                    font.pixelSize: 18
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

    // a small round action on a detail row (show, copy, open)
    component RowAction: Rectangle {
        id: ra
        readonly property var mt: Theme.of(QsWindow.window)
        property string icon: ""
        signal clicked()
        width: 38
        height: 38
        radius: 12
        color: raArea.containsMouse ? mt.pSurfaceHover : "transparent"
        border.width: raArea.containsMouse ? 2 : 0
        border.color: mt.pLine
        MaterialIcon {
            anchors.centerIn: parent
            name: ra.icon
            size: 20
            color: mt.pInk
        }
        MouseArea {
            id: raArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: ra.clicked()
        }
    }

    // a section heading: diamond + spaced capitals
    component Eyebrow: Row {
        id: eb
        readonly property var mt: Theme.of(QsWindow.window)
        property string text: ""
        spacing: 8
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 10
            height: 10
            rotation: 45
            radius: 2
            color: mt.dark ? mt.accentMint : mt.colBorder
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter
            text: eb.text.toUpperCase()
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 13
            font.weight: Font.ExtraBold
            font.styleName: mt.fontStyleBold
            font.letterSpacing: 2
        }
    }

    Gradient {
        id: litGrad
        orientation: Gradient.Horizontal
        GradientStop { position: 0.0; color: mt.accentMint }
        GradientStop { position: 1.0; color: mt.accentCyan }
    }

    // ===== header =====
    readonly property real padL: 112
    readonly property real padR: face.width - 92
    readonly property real padT: 54

    StickerText {
        id: title
        x: face.padL
        y: face.padT - 4
        text: "VAULT"
        pixelSize: 46
    }
    Column {
        anchors.left: title.right
        anchors.leftMargin: 16
        anchors.verticalCenter: title.verticalCenter
        spacing: 2
        Text {
            text: VaultService.name || "Passwords"
            color: mt.pInk
            font.family: mt.fontFamily
            font.pixelSize: 22
            font.weight: Font.ExtraBold
            font.styleName: mt.fontStyleBold
        }
        Text {
            text: !face.ready ? (VaultService.status === "locked" ? "Locked" : "Checking…")
                : (VaultService.loadingVault && !VaultService.hasVault) ? "Opening the vault…"
                : VaultService.vault.length + " items" + (VaultService.loadingVault ? " · updating" : "") + (PasswordService.target && PasswordService.target.title ? "  ·  for " + PasswordService.target.title : "")
            width: 260
            elide: Text.ElideRight
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 15
            font.weight: Font.Bold
        }
    }

    Pill {
        id: searchBox
        x: 600
        y: face.padT
        width: face.padR - 600 - 2 * 54 - 2 * 14 - 10
        height: 58
        ringWidth: 5
        shadowDy: 4
        cornerRadius: 22
        fillColor: mt.pSurface
        clicks: false
        enabled: face.ready
        opacity: enabled ? 1 : 0.55

        MaterialIcon {
            x: 18
            anchors.verticalCenter: parent.verticalCenter
            name: "search"
            size: 24
            color: mt.pInkSub
        }
        Text {
            x: 54
            anchors.verticalCenter: parent.verticalCenter
            visible: search.text === ""
            text: "Search " + (VaultService.name || "the vault") + "…"
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 19
            font.weight: Font.DemiBold
        }
        TextInput {
            id: search
            x: 54
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 54 - 20
            clip: true
            color: mt.pInk
            selectionColor: mt.accentCyan
            selectedTextColor: mt.colBorder
            font.family: mt.fontFamily
            font.pixelSize: 20
            font.weight: Font.Bold
            cursorDelegate: Rectangle { width: 3; color: mt.pLine }
            onTextChanged: { face.query = text; face.sel = 0 }
            onAccepted: if (face.item && face.item.type === "login") face.useSecret("type", "password")
            Keys.onUpPressed: event => (event.modifiers & Qt.ControlModifier) ? face.moveView(-1) : face.moveSel(-1)
            Keys.onDownPressed: event => (event.modifiers & Qt.ControlModifier) ? face.moveView(1) : face.moveSel(1)
            Keys.onEscapePressed: {
                if (search.text !== "") search.text = ""
                else PasswordService.cancel()
            }
            Keys.onPressed: event => {
                const ctrl = event.modifiers & Qt.ControlModifier
                if (ctrl && event.key === Qt.Key_L) { VaultService.lockNow(); event.accepted = true }
                else if (ctrl && event.key === Qt.Key_C && search.selectedText === "" && face.item && face.item.type === "login") {
                    if (event.modifiers & Qt.ShiftModifier) PasswordService.toClipboard(face.item.user, false)
                    else face.useSecret("copy", "password")
                    event.accepted = true
                }
            }
        }
    }

    Row {
        x: face.padR - width
        y: face.padT + 2
        spacing: 14
        Key {
            icon: "lock"
            enabled: face.ready
            onClicked: VaultService.lockNow()
        }
        Key {
            icon: "close"
            onClicked: PasswordService.cancel()
        }
    }

    // ===== locked / not set up: one panel across the body =====
    Item {
        visible: !face.ready
        x: face.padL
        y: 150
        width: face.padR - face.padL
        height: face.height - 150 - 64

        Column {
            anchors.centerIn: parent
            width: 560
            spacing: 18

            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: VaultService.status === "locked" ? "lock" : "key"
                size: 64
                color: mt.pInk
            }
            Text {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                text: !VaultService.enabled ? "Pick a password manager in Settings > General > Passwords."
                    : VaultService.status === "missing" ? (VaultService.name || "Its") + " command line tool isn't installed."
                    : VaultService.status === "signedout" ? "Log in to " + (VaultService.name || "it") + " once in a terminal first (bw login)."
                    : VaultService.status === "locked" ? (VaultService.unlockOnPhone ? "Your master password unlocks it for " + SettingsService.get("passwords.lockMinutes") + " minutes. It is never stored." : (VaultService.name || "The vault") + " is locked.")
                    : "Checking " + (VaultService.name || "the vault") + "…"
                color: mt.pInk
                font.family: mt.fontFamily
                font.pixelSize: 20
                font.weight: Font.Bold
            }
            Item {
                visible: VaultService.status === "locked" && VaultService.unlockOnPhone
                width: parent.width
                height: 62
                property real shakeX: 0
                id: unlockBox
                Pill {
                    x: unlockBox.shakeX
                    width: parent.width
                    height: parent.height
                    ringWidth: 5
                    shadowDy: 4
                    cornerRadius: 22
                    fillColor: mt.pSurface
                    clicks: false
                    MaterialIcon { x: 18; anchors.verticalCenter: parent.verticalCenter; name: "key"; size: 24; color: mt.pInkSub }
                    Text {
                        x: 54
                        anchors.verticalCenter: parent.verticalCenter
                        visible: unlockField.text === ""
                        text: (VaultService.name || "Vault") + " master password"
                        color: mt.pInkSub
                        font.family: mt.fontFamily
                        font.pixelSize: 19
                    }
                    TextInput {
                        id: unlockField
                        x: 54
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - 74
                        clip: true
                        echoMode: TextInput.Password
                        passwordCharacter: "●"
                        enabled: !VaultService.busy
                        color: mt.pInk
                        font.family: mt.fontFamily
                        font.pixelSize: 20
                        font.letterSpacing: 3
                        cursorDelegate: Rectangle { width: 3; color: mt.pLine }
                        onAccepted: { VaultService.unlock(text); text = "" }
                        Keys.onEscapePressed: PasswordService.cancel()
                    }
                }
                SequentialAnimation {
                    id: unlockShake
                    NumberAnimation { target: unlockBox; property: "shakeX"; to: -12; duration: 50 }
                    NumberAnimation { target: unlockBox; property: "shakeX"; to: 10; duration: 70 }
                    NumberAnimation { target: unlockBox; property: "shakeX"; to: 0; duration: 140; easing.type: Easing.OutBack; easing.overshoot: 2 }
                }
                Connections {
                    target: VaultService
                    function onErrorChanged() { if (VaultService.error !== "" && VaultService.status === "locked") unlockShake.restart() }
                }
                onVisibleChanged: if (visible) unlockField.forceActiveFocus()
            }
            Key {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: VaultService.status === "locked"
                primary: true
                icon: "lock_open"
                text: "Unlock"
                enabled: !VaultService.busy
                onClicked: {
                    if (VaultService.unlockOnPhone) { VaultService.unlock(unlockField.text); unlockField.text = "" }
                    else VaultService.unlockSelf()
                }
            }
        }
    }

    // ===== the sidebar =====
    WheelScroll { scroller: side }
    ListView {
        id: side
        visible: face.ready
        x: face.padL
        y: 150
        width: 268
        height: face.height - 150 - 64
        clip: true
        spacing: 6
        boundsBehavior: Flickable.StopAtBounds
        model: face.sidebar

        delegate: Item {
            id: sv
            required property var modelData
            readonly property bool on: sv.modelData.kind === "view" && sv.modelData.view === face.view
            width: side.width - 8
            height: sv.modelData.kind === "head" ? 34 : 46

            Eyebrow {
                visible: sv.modelData.kind === "head"
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 6
                x: 6
                text: sv.modelData.label || ""
            }
            Pill {
                visible: sv.modelData.kind === "view"
                anchors.fill: parent
                ringWidth: 3
                shadowDy: sv.on ? 4 : 0
                cornerRadius: 14
                fillColor: svArea.containsMouse ? mt.pSurfaceHover : "transparent"
                fillGradient: sv.on ? litGrad : null
                bare: !sv.on && !svArea.containsMouse
                clicks: false

                MaterialIcon {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    name: sv.modelData.icon || "folder"
                    size: 21
                    color: sv.on ? mt.colBorder : mt.pInk
                }
                Text {
                    x: 44
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 44 - 50
                    elide: Text.ElideRight
                    text: sv.modelData.label || ""
                    color: sv.on ? mt.colBorder : mt.pInk
                    font.family: mt.fontFamily
                    font.pixelSize: 17
                    font.weight: Font.ExtraBold
                    font.styleName: mt.fontStyleBold
                }
                Text {
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    text: String(sv.modelData.count || 0)
                    color: sv.on ? mt.colBorder : mt.pInkSub
                    font.family: mt.fontFamily
                    font.pixelSize: 15
                    font.weight: Font.Bold
                }
            }
            MouseArea {
                id: svArea
                visible: sv.modelData.kind === "view"
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { face.view = sv.modelData.view; face.sel = 0; face.focusField() }
            }
        }
    }

    // ===== the list =====
    WheelScroll { scroller: list }
    ListView {
        id: list
        visible: face.ready
        x: face.padL + 268 + 18
        y: 150
        width: 440
        height: face.height - 150 - 64
        clip: true
        spacing: 8
        boundsBehavior: Flickable.StopAtBounds
        model: face.shown
        currentIndex: Math.min(face.sel, face.shown.length - 1)
        highlightMoveDuration: 0
        highlightFollowsCurrentItem: false
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)

        delegate: Item {
            id: it
            required property var modelData
            required property int index
            readonly property bool on: it.index === Math.min(face.sel, face.shown.length - 1)
            width: list.width - 8
            height: 64

            Pill {
                anchors.fill: parent
                ringWidth: 4
                shadowDy: 4
                cornerRadius: 16
                pressed: itArea.pressed
                fillColor: itArea.containsMouse ? mt.pSurfaceHover : mt.pSurface
                fillGradient: it.on ? litGrad : null

                Rectangle {
                    x: 12
                    anchors.verticalCenter: parent.verticalCenter
                    width: 36
                    height: 36
                    radius: 18
                    color: it.on ? "#ffffff" : mt.pSurfaceHover
                    border.width: 2
                    border.color: mt.pLine
                    MaterialIcon {
                        anchors.centerIn: parent
                        name: VM.typeIcon(it.modelData.type)
                        size: 19
                        color: mt.colBorder
                    }
                }
                Column {
                    x: 60
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - 60 - 40
                    spacing: 1
                    Text {
                        width: parent.width
                        elide: Text.ElideRight
                        text: it.modelData.name
                        color: it.on ? mt.colBorder : mt.pInk
                        font.family: mt.fontFamily
                        font.pixelSize: 18
                        font.weight: Font.ExtraBold
                        font.styleName: mt.fontStyleBold
                    }
                    Text {
                        visible: it.modelData.subtitle !== ""
                        width: parent.width
                        elide: Text.ElideRight
                        text: it.modelData.subtitle
                        color: it.on ? mt.colBorder : mt.pInkSub
                        font.family: mt.fontFamily
                        font.pixelSize: 14
                        font.weight: Font.Bold
                    }
                }
                MaterialIcon {
                    visible: it.modelData.favorite
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    name: "star"
                    fill: 1
                    size: 18
                    color: it.on ? mt.colBorder : mt.pInkSub
                }
            }
            MouseArea {
                id: itArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: { face.sel = it.index; face.focusField() }
                onDoubleClicked: if (it.modelData.type === "login") face.useSecret("type", "password")
            }
        }

        // the first time since the shell started: the vault is being read (one call, a few seconds)
        Column {
            visible: VaultService.loadingVault && !VaultService.hasVault
            anchors.horizontalCenter: parent.horizontalCenter
            y: 40
            spacing: 12
            MaterialIcon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "progress_activity"
                size: 40
                color: mt.pInkSub
                RotationAnimation on rotation { running: parent.visible; loops: Animation.Infinite; from: 0; to: 360; duration: 900 }
            }
            Text {
                text: "Opening the vault…"
                color: mt.pInkSub
                font.family: mt.fontFamily
                font.pixelSize: 18
                font.weight: Font.Bold
            }
        }

        Text {
            visible: face.shown.length === 0 && !VaultService.loadingVault
            anchors.top: parent.top
            anchors.topMargin: 20
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: face.query !== "" ? "Nothing matches “" + face.query + "”." : "Nothing here yet."
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 18
            font.weight: Font.Bold
        }
    }

    // ===== the details =====
    Pill {
        id: card
        visible: face.ready
        x: list.x + list.width + 14
        y: 150
        width: face.padR - x
        height: face.height - 150 - 64
        ringWidth: mt.borderWidth
        innerRing: mt.cardRing
        cornerRadius: 22
        shadowDy: 5
        fillColor: mt.pSurface
        clicks: false

        readonly property var d: face.detail
        readonly property bool isLogin: card.d && card.d.type === "login"

        Text {
            visible: !card.d
            anchors.centerIn: parent
            width: parent.width - 40
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: VaultService.loadingDetail || showSoon.running ? "…" : (face.item ? "" : "Pick something on the left")
            color: mt.pInkSub
            font.family: mt.fontFamily
            font.pixelSize: 18
            font.weight: Font.Bold
        }

        WheelScroll { scroller: flick }
        Flickable {
            id: flick
            visible: card.d !== null
            x: 20
            y: 18
            width: parent.width - 40
            height: parent.height - 18 - (card.isLogin ? 84 : 20) - card.shadowDy
            clip: true
            contentHeight: body.implicitHeight
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: body
                width: flick.width
                spacing: 4

                // the item's name, on its type badge
                Row {
                    spacing: 12
                    bottomPadding: 10
                    Rectangle {
                        width: 48
                        height: 48
                        radius: 24
                        rotation: -6
                        color: mt.accentMint
                        border.width: mt.borderWidth
                        border.color: mt.colBorder
                        MaterialIcon {
                            anchors.centerIn: parent
                            name: VM.typeIcon(card.d ? card.d.type : "")
                            size: 24
                            color: mt.colBorder
                        }
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: 2
                        Text {
                            width: body.width - 60
                            elide: Text.ElideRight
                            text: card.d ? card.d.name : ""
                            color: mt.pInk
                            font.family: mt.fontFamily
                            font.pixelSize: 24
                            font.weight: Font.ExtraBold
                            font.styleName: mt.fontStyleBold
                        }
                        Text {
                            readonly property var folder: card.d ? VaultService.folders.find(f => f.id === card.d.folder) : null
                            text: (folder ? folder.name : "No folder") + (card.d && card.d.favorite ? "  ·  ★ Favorite" : "") + (card.d && card.d.reprompt ? "  ·  asks for the master password" : "")
                            color: mt.pInkSub
                            font.family: mt.fontFamily
                            font.pixelSize: 14
                            font.weight: Font.Bold
                        }
                    }
                }

                // the master password again, for a re-prompt item
                Item {
                    id: masterBox
                    visible: face.askingFor !== ""
                    width: body.width
                    height: visible ? 58 : 0
                    property real shakeX: 0
                    Pill {
                        x: masterBox.shakeX
                        width: parent.width
                        height: 54
                        ringWidth: 4
                        shadowDy: 4
                        cornerRadius: 18
                        fillColor: mt.warnFill
                        clicks: false
                        Text {
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            visible: master.text === ""
                            text: "Master password to show this"
                            color: mt.colBorder
                            font.family: mt.fontFamily
                            font.pixelSize: 16
                            font.weight: Font.Bold
                        }
                        TextInput {
                            id: master
                            x: 16
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - 32
                            clip: true
                            echoMode: TextInput.Password
                            passwordCharacter: "●"
                            color: mt.colBorder
                            font.family: mt.fontFamily
                            font.pixelSize: 18
                            font.letterSpacing: 3
                            onAccepted: face.confirmMaster()
                            Keys.onEscapePressed: { face.askingFor = ""; face.focusField() }
                        }
                    }
                    SequentialAnimation {
                        id: masterShake
                        NumberAnimation { target: masterBox; property: "shakeX"; to: -12; duration: 50 }
                        NumberAnimation { target: masterBox; property: "shakeX"; to: 10; duration: 70 }
                        NumberAnimation { target: masterBox; property: "shakeX"; to: 0; duration: 140; easing.type: Easing.OutBack; easing.overshoot: 2 }
                    }
                }

                Repeater {
                    model: card.d ? card.d.rows : []

                    delegate: Item {
                        id: row
                        required property var modelData
                        readonly property bool isTotp: row.modelData.kind === "totp"
                        readonly property bool shownSecret: row.modelData.secret !== "" && face.revealed[row.modelData.secret] !== undefined
                        readonly property string valueText: row.isTotp
                            ? (face.needVerify() ? "••• •••" : (face.totp !== "" ? VM.totpText(face.totp) : "…"))
                            : row.modelData.secret !== "" ? (row.shownSecret ? face.revealed[row.modelData.secret] : (row.modelData.value || "••••••••••"))
                            : row.modelData.value
                        width: body.width
                        height: 62

                        Rectangle {
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: 2
                            color: mt.pSurfaceHover
                        }
                        Text {
                            y: 8
                            text: row.modelData.label.toUpperCase()
                            color: mt.pInkSub
                            font.family: mt.fontFamily
                            font.pixelSize: 12
                            font.weight: Font.ExtraBold
                            font.styleName: mt.fontStyleBold
                            font.letterSpacing: 1.5
                        }
                        Text {
                            y: 28
                            width: parent.width - actions.width - 12
                            elide: Text.ElideRight
                            text: row.valueText
                            color: mt.pInk
                            font.underline: row.modelData.kind === "url"
                            font.family: row.modelData.secret !== "" && row.shownSecret ? "monospace" : mt.fontFamily
                            font.pixelSize: row.isTotp ? 22 : 18
                            font.weight: Font.Bold
                            font.letterSpacing: row.modelData.secret !== "" && !row.shownSecret && !row.isTotp ? 2 : 0
                        }
                        // the code's 30 seconds, running out
                        Rectangle {
                            visible: row.isTotp && face.totp !== ""
                            y: 54
                            height: 4
                            radius: 2
                            width: (parent.width - actions.width - 12) * VM.totpLeft(face.now || Date.now()) / 30
                            color: VM.totpLeft(face.now || Date.now()) <= 5 ? mt.warnFill : mt.accentMint
                            Behavior on width { NumberAnimation { duration: 900 } }
                        }
                        Row {
                            id: actions
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            RowAction {
                                visible: row.modelData.secret !== "" && !row.isTotp
                                icon: row.shownSecret ? "visibility_off" : "visibility"
                                onClicked: face.useSecret("show", row.modelData.secret)
                            }
                            RowAction {
                                visible: row.modelData.kind === "url"
                                icon: "open_in_new"
                                onClicked: { Quickshell.execDetached(["xdg-open", row.modelData.value]); PasswordService.cancel() }
                            }
                            RowAction {
                                icon: "content_copy"
                                onClicked: face.copyRow(row.modelData)
                            }
                        }
                    }
                }

                // notes
                Column {
                    visible: card.d && card.d.notes !== ""
                    width: body.width
                    topPadding: 12
                    spacing: 6
                    Eyebrow { text: "Notes" }
                    Rectangle {
                        width: parent.width
                        height: notesText.implicitHeight + 24
                        radius: 14
                        color: mt.pSurfaceHover
                        Text {
                            id: notesText
                            x: 14
                            y: 12
                            width: parent.width - 28
                            wrapMode: Text.Wrap
                            textFormat: Text.PlainText
                            text: card.d ? card.d.notes : ""
                            color: mt.pInk
                            font.family: mt.fontFamily
                            font.pixelSize: 16
                            font.weight: Font.DemiBold
                        }
                    }
                }
            }
        }

        // a login's keys
        Row {
            visible: card.isLogin
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.bottom: parent.bottom
            anchors.bottomMargin: 18 + card.shadowDy
            spacing: 12
            Key {
                icon: "content_copy"
                text: "Copy password"
                onClicked: face.useSecret("copy", "password")
            }
            Key {
                primary: true
                icon: "keyboard"
                text: "Type it"
                onClicked: face.useSecret("type", "password")
            }
        }
    }
}
