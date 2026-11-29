import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import QtQuick
import qs.services

// Every password prompt the system raises (PasswordService.qml: polkit, and sudo -A / ssh
// through scripts/passwords/askpass.sh). See services/PolkitService.qml for what polkit is
// and the one-agent-per-session catch. The prompt is the sideways phone
// (PasswordPhone.qml, `auth.phone`, the default) or the old card (PolkitDialog.qml).
//
// While an app is asking for authentication, every screen gets a dimming
// scrim on the Overlay layer, and the card (PolkitDialog.qml) appears on
// ONE screen — whichever monitor Hyprland had focused when the request
// came in. It's decided once per prompt, so moving the mouse to another
// monitor mid-typing doesn't make the card jump.
//
// It's deliberately modal: the focused screen takes keyboard focus
// exclusively (so a password can never end up typed into a window
// underneath), and the scrims swallow clicks. Escape or Cancel gets you
// out. If the screen is locked the prompt simply waits behind the
// lockscreen — the session lock covers every other surface.
Scope {
    id: root

    readonly property string focusedName: Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""

    // Loader (not just `visible`) so the dialog — and the password field
    // in it — is created fresh for every prompt instead of hanging on to
    // the last one's text.
    Loader {
        // Held a moment past the request so the phone can turn back and drop away.
        active: PasswordService.shown

        sourceComponent: Variants {
            model: Quickshell.screens

            PanelWindow {
                id: win

                required property var modelData
                screen: modelData

                // Latched once, when this prompt's windows are created.
                // Falls back to the first screen if Hyprland's focused
                // monitor can't be matched to one.
                property bool isTarget: false
                Component.onCompleted: {
                    const names = Quickshell.screens.map(s => s.name)
                    const f = root.focusedName
                    isTarget = (f !== "" && names.includes(f))
                        ? modelData.name === f
                        : modelData === Quickshell.screens[0]
                }

                anchors {
                    top: true
                    left: true
                    right: true
                    bottom: true
                }
                color: "transparent"
                exclusionMode: ExclusionMode.Ignore

                WlrLayershell.namespace: "sekaipop-polkit"
                WlrLayershell.layer: WlrLayer.Overlay
                // Out of the way (and off the keyboard) while a password manager's own unlock
                // window asks for its master password (VaultService.unlockSelf).
                visible: !PasswordService.aside
                WlrLayershell.keyboardFocus: win.isTarget && PasswordService.active ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                // The old card dims everything (navy at ~half strength). The phone doesn't, like
                // every other phone (the Quick Panel, the Settings): it stands over the desktop
                // as it is, and a click beside it closes it (PasswordPhone.qml).
                Rectangle {
                    id: scrim
                    anchors.fill: parent
                    color: SettingsService.flag("auth.phone") ? "transparent" : "#99555473"
                    opacity: PasswordService.active ? 1 : 0
                    Behavior on opacity { NumberAnimation { duration: 180 } }

                    // Swallow clicks so nothing underneath is touched.
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                    }
                }

                // The phone: fills the window, the phone in the middle at this monitor's scale.
                Loader {
                    anchors.fill: parent
                    active: win.isTarget && SettingsService.flag("auth.phone")
                    sourceComponent: PasswordPhone {
                        pixelRatio: win.screen ? win.screen.devicePixelRatio : 1
                    }
                }

                // The old card, for `auth.phone` off.
                Loader {
                    anchors.centerIn: parent
                    active: win.isTarget && !SettingsService.flag("auth.phone") && PasswordService.active
                    // This monitor's scale (scale.json / services/
                    // ShellScale.qml); the card grows around its centre.
                    scale: ShellScale.forScreen(win.screen)

                    sourceComponent: PolkitDialog {
                        message: PasswordService.message
                        prompt: PasswordService.prompt
                        passwordMode: PasswordService.passwordMode
                        interactionAvailable: PasswordService.interactionAvailable
                        failed: PasswordService.failed

                        onSubmitted: text => PasswordService.submit(text)
                        onCancelled: PasswordService.cancel()
                    }
                }
            }
        }
    }
}
