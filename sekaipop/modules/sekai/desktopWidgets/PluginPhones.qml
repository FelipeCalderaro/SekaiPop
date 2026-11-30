import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.sekai.phone

// Plugin apps on the shell's phone (plugin.json `phone`, docs/PLUGINS.md "A phone app"): the Quick Panel's portrait
// phone (its body, pose and scale; it rises from the bottom edge, a click beside it or Escape puts it away), with the backdrop on its
// glass and the plugin's Phone.qml on top, cropped to the glass. A click beside it or Escape puts it away, as with the
// other phones (docs/PHONE-CLICK-AWAY.md). Open / close: host.openPhone(), `ipc call plugins phone <id> toggle`.
Scope {
    id: root

    // Any other way the keys take you somewhere puts a plugin's phone away, as the shell's own phones do: another
    // workspace or window (SUPER + a number, the arrows), the Quick Panel's phone (SUPER: the launcher, SUPER + I:
    // Settings, SUPER + N: notifications; shell.qml, PluginService.closePhones). Talking (SUPER + ,) changes none.
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "workspacev2" || event.name === "activewindowv2" || event.name === "focusedmonv2")
                PluginService.closePhones()
        }
    }

    Variants {
        model: Object.keys(PluginService.states).filter(id => PluginService.states[id].plugin.phone)

        delegate: Scope {
            id: app
            required property string modelData
            readonly property var st: PluginService.states[app.modelData]
            // Held past closing so the phone can drop away.
            property bool shown: false
            readonly property bool open: app.st ? app.st.phoneOpen : false
            onOpenChanged: if (app.open) app.shown = true

            Loader {
                active: app.shown

                sourceComponent: PanelWindow {
                    id: win

                    // The monitor Hyprland had focused when it opened, kept while it shows.
                    screen: {
                        const f = Hyprland.focusedMonitor ? Hyprland.focusedMonitor.name : ""
                        return Quickshell.screens.find(s => s.name === f) || Quickshell.screens[0]
                    }
                    anchors { top: true; left: true; right: true; bottom: true }
                    color: "transparent"
                    exclusionMode: ExclusionMode.Ignore
                    WlrLayershell.namespace: "sekaipop-plugin-phone"
                    WlrLayershell.layer: WlrLayer.Overlay
                    WlrLayershell.keyboardFocus: app.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

                    readonly property var mt: Theme.of(win)
                    readonly property bool flatLook: mt.quickFlat
                    // The Quick Panel's portrait phone (its face, pose and scale), so a key is the same size on both.
                    readonly property real faceW: 654
                    readonly property real faceH: 1214
                    readonly property real cap: Math.min((win.width - 24) / (win.faceW * 1.3), (win.height - 24) / (win.faceH * 1.15))
                    readonly property real fit: Math.max(0.3, Math.min(win.cap, PhoneMetrics.settingsFit > 0
                        ? PhoneMetrics.settingsFit : Math.min(1, (win.height - 135) / 1300)))
                    // 0 = below the screen, 1 = up (it rises from the bottom edge, as the Quick Panel does)
                    property real rise: 0
                    readonly property bool moving: inAnim.running || outAnim.running

                    Component.onCompleted: {
                        inAnim.restart()
                        app.st.want("phone:" + win.screen.name, true)
                    }
                    Component.onDestruction: if (app.st) app.st.want("phone:" + win.screen.name, false)
                    Connections {
                        target: app
                        function onOpenChanged() {
                            if (app.open) {
                                outAnim.stop()
                                inAnim.restart()
                            } else {
                                inAnim.stop()
                                outAnim.restart()
                            }
                        }
                    }
                    NumberAnimation {
                        id: inAnim
                        target: win; property: "rise"; to: 1; duration: 520; easing.type: Easing.OutBack; easing.overshoot: 0.9
                    }
                    SequentialAnimation {
                        id: outAnim
                        NumberAnimation { target: win; property: "rise"; to: 0; duration: 280; easing.type: Easing.InCubic }
                        ScriptAction { script: app.shown = false }
                    }

                    Shortcut {
                        sequence: "Escape"
                        enabled: app.open
                        onActivated: app.st.setPhoneOpen(false)
                    }

                    // A click beside the phone closes it and is used up; one on the phone is left alone.
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.AllButtons
                        onPressed: mouse => {
                            if (win.moving)
                                return
                            const halfW = win.faceW * win.fit / 2 + 40
                            const halfH = win.faceH * win.fit / 2 + 40
                            if (Math.abs(mouse.x - pivot.x) > halfW || Math.abs(mouse.y - pivot.y) > halfH)
                                app.st.setPhoneOpen(false)
                        }
                    }

                    Item {
                        id: pivot
                        x: win.width / 2
                        y: win.height / 2 + (1 - win.rise) * win.height * 0.85

                        PhoneBody {
                            id: phone
                            yaw: win.flatLook ? 0 : 33
                            pitch: win.flatLook ? 0 : 18
                            flat: win.flatLook && !win.moving
                            plain: win.flatLook
                            windowShown: true
                            moving: win.moving
                            renderScale: win.fit
                            transformOrigin: Item.TopLeft
                            scale: win.fit
                            x: -phone.screenCenterX * win.fit
                            y: -phone.screenCenterY * win.fit

                            // The screen: the backdrop cropped to the glass's rounded shape (a static layer, drawn once),
                            // and the plugin's face over it clipped to the glass's rectangle (no per-frame effect while it
                            // scrolls; its margins keep it clear of the rounded corners).
                            Item {
                                id: glass
                                x: phone.screenInset
                                y: phone.screenInset
                                width: win.faceW - 2 * phone.screenInset
                                height: win.faceH - 2 * phone.screenInset
                                layer.enabled: true
                                layer.smooth: true
                                layer.textureSize: Qt.size(Math.ceil(width * win.fit * 2), Math.ceil(height * win.fit * 2))
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: glassMask }

                                SekaiBackdrop {
                                    x: -phone.screenInset
                                    y: -phone.screenInset
                                    width: win.faceW
                                    height: win.faceH
                                }
                            }
                            Item {
                                x: phone.screenInset
                                y: phone.screenInset
                                width: glass.width
                                height: glass.height
                                clip: true
                                Loader {
                                    id: face
                                    x: -phone.screenInset
                                    y: -phone.screenInset
                                    width: win.faceW
                                    height: win.faceH
                                    enabled: app.open && !outAnim.running
                                    Component.onCompleted: face.setSource("file://" + app.st.dir + "/Phone.qml", { host: hostApi })
                                    onStatusChanged: if (face.status === Loader.Error)
                                        console.warn("PluginPhones: " + app.modelData + "/Phone.qml did not load")
                                }
                            }
                            Item {
                                id: glassMask
                                width: glass.width
                                height: glass.height
                                visible: false
                                layer.enabled: true
                                layer.smooth: true
                                layer.textureSize: Qt.size(Math.ceil(width * win.fit * 2), Math.ceil(height * win.fit * 2))
                                Rectangle {
                                    anchors.fill: parent
                                    color: "black"
                                    radius: Math.max(0, phone.cornerRadius - phone.screenInset)
                                    antialiasing: true
                                }
                            }
                        }
                    }

                    // The plugin interface for a phone app (docs/PLUGINS.md); in step with the widget's host.
                    QtObject {
                        id: hostApi
                        readonly property int apiVersion: PluginService.apiVersion
                        readonly property string id: app.modelData
                        readonly property string name: app.st ? app.st.plugin.name : ""
                        readonly property string version: app.st ? app.st.plugin.version : ""
                        readonly property string dir: app.st ? app.st.dir : ""
                        readonly property var theme: win.mt
                        readonly property var settings: app.st ? app.st.settings : ({})
                        readonly property var secrets: app.st ? app.st.secrets : ({})
                        readonly property string screenName: win.screen ? win.screen.name : ""
                        readonly property real scale: win.fit
                        readonly property bool working: app.open
                        readonly property var service: app.st ? app.st.service : null
                        readonly property var wanted: app.st ? app.st.wanted : []
                        readonly property var ui: PluginUi
                        // What only a phone app gets: the portrait face (654 x 1214, the Quick Panel's) and its margins
                        // (the notch is at the top). The shell draws the backdrop and crops the face to the glass.
                        readonly property QtObject phone: QtObject {
                            readonly property bool open: app.open
                            readonly property real faceWidth: win.faceW
                            readonly property real faceHeight: win.faceH
                            readonly property var margins: ({ left: 44, right: 44, top: 96, bottom: 48 })
                            readonly property real screenInset: phone.screenInset
                            readonly property real cornerRadius: phone.cornerRadius
                            function close() { app.st.setPhoneOpen(false) }
                        }
                        function path(rel) { return hostApi.dir + "/" + rel }
                        function setSetting(key, value) { return app.st.setSetting(key, value) }
                        function reloadSecrets() { app.st.reloadSecrets() }
                        function openPhone(on) { app.st.setPhoneOpen(on === undefined ? true : on) }
                    }
                }
            }
        }
    }
}
