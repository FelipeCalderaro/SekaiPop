import QtQuick
import Quickshell
import qs.services
import qs.modules.common

// A plugin's dock tool (plugin.json `dock`, docs/PLUGINS.md "A dock tool"): the dock's card with the plugin's
// Dock.qml inside, sized by its implicitWidth / implicitHeight. One card serves every plugin tool; `pluginId` is
// the one whose key was pressed.
DockCard {
    id: root

    property string pluginId: ""
    signal closeRequested()
    readonly property var st: root.pluginId !== "" ? PluginService.states[root.pluginId] ?? null : null
    readonly property var mt: Theme.of(QsWindow.window)

    contentWidth: face.item ? Math.max(120, face.item.implicitWidth) : 120
    contentHeight: face.item ? Math.max(40, face.item.implicitHeight) : 40

    onOpenChanged: if (root.st) root.st.want("dock:" + root.pluginId, root.open)
    // Loaded when the plugin is known (its state can arrive after the id: plugins load after the dock).
    property string loadedFor: ""
    onStChanged: root.load()
    Component.onCompleted: root.load()
    function load() {
        const want = root.st ? root.pluginId : ""
        if (want === root.loadedFor)
            return
        root.loadedFor = want
        face.source = ""
        if (want !== "")
            face.setSource("file://" + root.st.dir + "/Dock.qml", { host: hostApi })
    }

    Loader {
        id: face
        x: root.pad
        y: root.pad
        width: root.contentWidth
        height: root.contentHeight
        onStatusChanged: if (face.status === Loader.Error) console.warn("DockPluginCard: " + root.pluginId + "/Dock.qml did not load")
    }

    // The plugin interface for a dock tool (docs/PLUGINS.md); in step with the widget's host.
    QtObject {
        id: hostApi
        readonly property int apiVersion: PluginService.apiVersion
        readonly property string id: root.pluginId
        readonly property string name: root.st ? root.st.plugin.name : ""
        readonly property string version: root.st ? root.st.plugin.version : ""
        readonly property string dir: root.st ? root.st.dir : ""
        readonly property var theme: root.mt
        readonly property var settings: root.st ? root.st.settings : ({})
        readonly property var secrets: root.st ? root.st.secrets : ({})
        readonly property bool working: root.open
        readonly property var service: root.st ? root.st.service : null
        readonly property var wanted: root.st ? root.st.wanted : []
        readonly property var ui: PluginUi
        readonly property QtObject dock: QtObject {
            readonly property bool open: root.open
            function close() { root.closeRequested() }
        }
        function path(rel) { return hostApi.dir + "/" + rel }
        function setSetting(key, value) { return root.st ? root.st.setSetting(key, value) : false }
        function reloadSecrets() { if (root.st) root.st.reloadSecrets() }
        function openPhone(on) { if (root.st) root.st.setPhoneOpen(on === undefined ? true : on) }
    }
}
