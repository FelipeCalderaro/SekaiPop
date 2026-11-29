pragma Singleton
import QtQuick
import Quickshell

// The landscape phone's measurements, shared by everything drawn as it (docs/DESIGN-SYSTEM.md,
// "The landscape phone"): the Settings / Wallpapers phone (SettingsStage.qml) and the password
// phone (PasswordPhone.qml) are the same body at the same scale, so a pill is the same size on
// all of them. QuickPanel.qml owns the scale (`win.sFit`: the Quick Panel's own, never bigger
// than the monitor allows) and publishes it here.
Singleton {
    // The Settings phone's scale on the monitor the Quick Panel last stood on; 0 = not known yet.
    property real settingsFit: 0
    property string screenName: ""

    // The landscape body and its pose (SettingsStage.qml's defaults).
    readonly property real faceWidth: 1440
    readonly property real faceHeight: 760
    readonly property real cornerRadius: 92
    readonly property real thickness: 135
    readonly property real yaw: 24
    readonly property real pitch: 12
    readonly property real perspective: 6000
}
