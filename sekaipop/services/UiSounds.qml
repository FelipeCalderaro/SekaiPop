pragma Singleton
import QtQuick
import Quickshell
import qs.modules.common

// The keycap sounds (Settings > General > Sounds > Click sounds; docs/SOUNDS.md). Blocks
// call these at the moment their motion lands, so the sound and the picture agree:
//
//   press(item)  Pill: the cap drops onto its shadow under a pointer press (`fingerDown`)
//   tick(item)   SegmentSwitch: the thumb slides and overshoots after a click
//   pop()        SekaiPopup: a card grows out of its pill
//   swallow()    the clipboard receipt torn off
//   buzz()       the clipboard printer starting
// Only for the shell's buttons, under the pointer: a key going down because a window got the
// focus or a popup is open makes no sound, and nothing on a phone does.
//
// `sound.ui` picks the set: off | auto (follows the theme: each unit has its own
// material) | thock | bubbly | lofi | chip | crystal. The WAVs are made by
// scripts/theming/ui-sounds.py. Silent during Game Mode.
//
//   qs -c sekaipop ipc call options set sound.ui lofi
Singleton {
    id: root

    readonly property var sets: ["thock", "bubbly", "lofi", "chip", "crystal"]
    // Which material each theme wears in `auto`. Anything not named (mono, matugen, custom) is thock.
    readonly property var themeSets: ({ vs: "crystal", leoneed: "thock", mmj: "bubbly", vbs: "thock", wxs: "chip", nightcord: "lofi" })

    readonly property string choice: SettingsService.get("sound.ui") || "off"
    readonly property string current: root.choice === "auto" ? (root.themeSets[ThemeService.current] || "thock")
        : (root.sets.indexOf(root.choice) >= 0 ? root.choice : "")
    readonly property real volume: Math.max(0, Math.min(1, SettingsService.get("sound.uiVolume")))
    readonly property bool live: root.current !== "" && root.volume > 0 && SettingsService.loaded && !GameModeService.enabled

    // Played by pw-play on a stream of their own ("SekaiPop clicks"), not Qt's SoundEffect: that one
    // plays as an "event" sound, which follows the system's notification-sounds volume, so with
    // notifications turned down the clicks went silent. Now the two have separate volumes (this
    // one is `sound.uiVolume`; notifications: SoundService.eventVolume). A burst of the same event
    // inside `gap` ms plays once: a row of pills reacting to one change is one sound.
    readonly property int gap: 35
    property var last: ({})
    readonly property var gains: ({ press: 1.0, tick: 0.8, pop: 0.7, swallow: 0.6, buzz: 0.8 })
    function fire(ev) {
        if (!root.live)
            return
        const now = Date.now()
        if (now - (root.last[ev] || 0) < root.gap)
            return
        root.last[ev] = now
        Quickshell.execDetached(["pw-play", "--media-role=Accessibility",
            "-P", '{ application.name = "SekaiPop clicks" node.name = "sekaipop-clicks" }',
            "--volume=" + (root.volume * root.gains[ev]).toFixed(3),
            Directories.asset("sounds/ui/" + root.current + "/" + ev + ".wav")])
    }

    // Only the shell's own buttons click, never anything on a phone (the Quick Panel, the
    // Settings, the launcher, the password phone): a phone sets `phoneScreen` on its items.
    function onPhone(item) {
        for (let p = item; p; p = p.parent)
            if (p.phoneScreen === true)
                return true
        return false
    }
    function press(item) { if (!root.onPhone(item)) root.fire("press") }
    function tick(item) { if (!root.onPhone(item)) root.fire("tick") }
    function pop() { root.fire("pop") }
    function swallow() { root.fire("swallow") }
    function buzz() { root.fire("buzz") }
}
