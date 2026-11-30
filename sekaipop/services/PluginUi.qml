pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common.widgets
import qs.modules.sekai.phone

// The shell's own parts, for plugins (`host.ui`, docs/PLUGINS.md "Shell parts"). A plugin's files live outside
// the shell's folder, so `import qs...` does not reach them; these Components are made here, inside it, and a
// plugin instantiates them: `Loader { sourceComponent: host.ui.phoneKey; onLoaded: item.label = "Send" }`.
// Adding a part is fine at any time; renaming or removing one is a new plugin api (PluginManifest.js).
Singleton {
    readonly property Component phoneBody: Component { PhoneBody {} }      // the phone itself: put a face inside
    readonly property Component phoneKey: Component { PhoneKey {} }
    readonly property Component sekaiKey: Component { SekaiKey {} }
    readonly property Component sekaiNavKey: Component { SekaiNavKey {} }
    readonly property Component phonePlate: Component { PhonePlate {} }
    readonly property Component phoneCard: Component { PhoneCard {} }
    readonly property Component pill: Component { Pill {} }
    readonly property Component searchPill: Component { SearchPill {} }
    readonly property Component segmentSwitch: Component { SegmentSwitch {} }
    readonly property Component materialIcon: Component { MaterialIcon {} }
    readonly property Component stickerText: Component { StickerText {} }
    readonly property Component scrollBar: Component { SekaiScrollBar {} }
    readonly property Component sekaiPlate: Component { SekaiPlate {} }    // the printed header plate
    readonly property Component diamondDot: Component { DiamondDot {} }
}
