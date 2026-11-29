import QtQuick
import Quickshell
import qs.services
import qs.modules.common

// General: how the shell behaves, apart from how it looks. Time and units,
// what the Quick Panel and notifications do, the launcher, the lockscreen,
// and the shell itself.
SettingsPage {
    id: page

    SectionCard {
        title: "Time & alerts"

        SettingToggle {
            icon: "schedule"
            label: "24-hour time"
            checked: SettingsService.flag("time.use24h")
            onToggled: {
                const on = !SettingsService.flag("time.use24h")
                SettingsService.set("time.use24h", on)
                // The desktop clock card keeps its own copy of this.
                ClockService.setUse24h(on)
            }
        }

        SettingChoice {
            label: "Temperature units"
            current: SettingsService.flag("weather.fahrenheit") ? "fahrenheit" : "celsius"
            options: [
                { id: "celsius", label: "Celsius (°C)" },
                { id: "fahrenheit", label: "Fahrenheit (°F)" }
            ]
            onPicked: id => SettingsService.set("weather.fahrenheit", id === "fahrenheit")
        }

        SettingToggle {
            icon: "sports_esports"
            label: "Steam notifications on the phone"
            detail: SteamNotifyService.status + " · opens Steam's local debugging port"
            checked: SettingsService.flag("steam.notify")
            onToggled: SettingsService.toggle("steam.notify")
        }

        SettingChoice {
            label: "Notification alert"
            sublabel: "Phone: the Quick Panel's phone rises. Popups: a stack of cards in the corner"
            current: SettingsService.get("notify.style")
            options: [
                { id: "phone", label: "Phone", icon: "smartphone" },
                { id: "popups", label: "Popups", icon: "notifications_active" }
            ]
            onPicked: id => SettingsService.set("notify.style", id)
        }

        SettingToggle {
            icon: "do_not_disturb_on"
            label: "Quiet while fullscreen"
            detail: "No popups or buzz while a window is fullscreen. They still wait in the list; urgent ones break through"
            checked: SettingsService.flag("notify.quietFullscreen")
            onToggled: SettingsService.toggle("notify.quietFullscreen")
        }

        SettingToggle {
            icon: "battery_alert"
            label: "Low battery warnings"
            detail: "A notification at 20, 15, 10 and 5 % on battery. The last two are urgent and break through do-not-disturb"
            checked: SettingsService.flag("battery.alerts")
            onToggled: SettingsService.toggle("battery.alerts")
        }

        SettingToggle {
            icon: "vibration"
            label: "Buzz on arrival"
            detail: SettingsService.get("notify.style") === "phone" ? "" : "Phone alert only"
            checked: SettingsService.flag("notify.buzz")
            onToggled: SettingsService.toggle("notify.buzz")
        }

        SettingAction {
            icon: "clear_all"
            label: "Clear all"
            detail: page.host && page.host.notificationSource
                ? (page.host.notificationSource.count === 0 ? "Nothing waiting" : page.host.notificationSource.count + " waiting") : ""
            onActivated: if (page.host && page.host.notificationSource) page.host.notificationSource.clearAll()
        }
    }

    SectionCard {
        title: "Weather"

        SettingText {
            label: "Location"
            sublabel: "Type your city, like Majayjay or Paris, France. Empty: a guess from your IP"
            value: SettingsService.get("weather.location")
            placeholder: "automatic (from your IP)"
            onSubmitted: text => SettingsService.set("weather.location", text)
            onCleared: SettingsService.set("weather.location", "")
        }

        SettingChoice {
            label: "Popup shows"
            sublabel: "The row under the details"
            current: SettingsService.get("weather.view")
            options: [
                { id: "days", label: "Next days", icon: "calendar_view_week" },
                { id: "hourly", label: "Hourly", icon: "schedule" }
            ]
            onPicked: id => SettingsService.set("weather.view", id)
        }

    }

    SectionCard {
        title: "Screen region"

        SettingToggle {
            icon: "screenshot_region"
            label: "Own region picker"
            detail: "For the Screenshot and Record keys"
            checked: SettingsService.flag("region.own")
            onToggled: SettingsService.toggle("region.own")
        }

        SettingToggle {
            icon: "preview"
            label: "Preview after a screenshot"
            detail: "A card to annotate, copy or save"
            checked: SettingsService.flag("region.preview")
            onToggled: SettingsService.toggle("region.preview")
        }

        SettingStepper {
            icon: "timer"
            label: "Preview stays"
            from: 2
            to: 20
            step: 1
            suffix: " s"
            value: SettingsService.get("region.previewSeconds")
            onMoved: v => SettingsService.set("region.previewSeconds", v)
        }

        SettingChoice {
            label: "Record with sound"
            sublabel: "Which sound goes in the video"
            current: SettingsService.get("region.audio")
            options: [
                { id: "system", label: "What you hear", icon: "volume_up" },
                { id: "mic", label: "Microphone", icon: "mic" }
            ]
            onPicked: id => SettingsService.set("region.audio", id)
        }

        SettingAction {
            icon: "crop_free"
            label: "Pick a region"
            detail: "Copy, save, text, search, record"
            onActivated: {
                if (page.host) page.host.closeRequested()
                RegionService.showLater("copy")
            }
        }
    }

    SectionCard {
        title: "Quick Panel"

        SettingToggle {
            icon: "swipe_up"
            label: "Hot edge"
            detail: SettingsService.flag("panel.hotEdge") ? "Bottom centre" : "OFF"
            checked: SettingsService.flag("panel.hotEdge")
            onToggled: SettingsService.toggle("panel.hotEdge")
        }

        SettingStepper {
            icon: "timer"
            label: "Edge delay"
            from: 40
            to: 800
            step: 20
            suffix: " ms"
            value: SettingsService.get("panel.hotDwell")
            onMoved: v => SettingsService.set("panel.hotDwell", v)
        }

        SettingToggle {
            icon: "ads_click"
            label: "Peek first"
            detail: SettingsService.flag("panel.hotPeek") ? "Edge shows the tip, click to open" : "OFF"
            checked: SettingsService.flag("panel.hotPeek")
            onToggled: SettingsService.toggle("panel.hotPeek")
        }

        SettingSlider {
            width: page.halfWidth
            icon: "vertical_align_top"
            label: "How much of the phone shows"
            from: 40
            to: 100
            step: 2
            suffix: "%"
            value: SettingsService.get("panel.peek")
            onMoved: v => SettingsService.set("panel.peek", v)
        }

        SettingToggle {
            icon: "keyboard"
            label: "Type to search apps"
            detail: SettingsService.flag("panel.typeToSearch") ? "A letter opens Apps" : "OFF"
            checked: SettingsService.flag("panel.typeToSearch")
            onToggled: SettingsService.toggle("panel.typeToSearch")
        }

        // The phone leans toward the pointer and a glare slides over its glass (QuickPanel.qml stage.look*).
        SettingSlider {
            width: page.halfWidth
            icon: "3d_rotation"
            label: "Lean toward the pointer"
            from: 0
            to: 5
            step: 0.5
            decimals: 1
            suffix: "°"
            specialValue: 0
            specialText: "Off"
            value: SettingsService.get("quick.lookTilt")
            onMoved: v => SettingsService.set("quick.lookTilt", v)
        }

        SettingToggle {
            icon: "flare"
            label: "Glass glare"
            detail: SettingsService.flag("quick.flat") ? "Not on the flat 2D phone"
                : SettingsService.flag("quick.glare") ? "A sheen slides over the screen" : "OFF"
            checked: SettingsService.flag("quick.glare")
            onToggled: SettingsService.toggle("quick.glare")
        }

        // Behind the Quick and Apps screens alike (PanelImages.phoneWallpaperFor). "A
        // picture" with none picked yet opens the chooser first, and only a picked
        // picture turns it on (PanelImages' picker), so cancelling changes nothing.
        SettingChoice {
            label: "Phone wallpaper"
            sublabel: "Behind the Quick and Apps screens, seen as an LCD. Desktop: the wallpaper of the monitor the phone is on"
            current: PanelImages.phoneMode
            options: [
                { id: "off", label: "Off", icon: "hide_image" },
                { id: "desktop", label: "Desktop", icon: "wallpaper" },
                { id: "picture", label: "A picture", icon: "image" }
            ]
            onPicked: id => {
                if (id === "picture" && PanelImages.phonePath === "")
                    PanelImages.pick("phone")
                else
                    SettingsService.set("phone.wallpaper", id)
            }
        }

        SettingAction {
            visible: PanelImages.phoneMode === "picture"
            icon: "add_photo_alternate"
            label: "Change the phone's picture"
            detail: PanelImages.busy ? "Choosing…" : "Opens a file chooser"
            busy: PanelImages.busy
            onActivated: PanelImages.pick("phone")
        }

        SettingAction {
            visible: PanelImages.phoneMode === "picture" && PanelImages.phone !== ""
            icon: "crop"
            label: "Frame the phone's picture"
            detail: "Choose which part of it shows"
            onActivated: {
                // The framer opens over the desktop; Settings (the phone) steps aside.
                if (page.host)
                    page.host.closeRequested()
                PanelImages.frame("phone", false, "")
            }
        }

        SettingChoice {
            label: "Picture picker"
            sublabel: "The window that opens when you pick a picture (avatar, banner, phone wallpaper). Auto: KDE's if installed. GTK / system goes through the desktop portal and can be slow"
            current: SettingsService.get("files.chooser")
            options: [
                { id: "auto", label: "Auto", icon: "auto_awesome" },
                { id: "kdialog", label: "KDE", icon: "folder_open" },
                { id: "zenity", label: "GTK / system", icon: "desktop_windows" },
                { id: "yad", label: "yad", icon: "folder" }
            ]
            onPicked: id => SettingsService.set("files.chooser", id)
        }

        SettingChoice {
            label: "Neofetch picture"
            sublabel: "What the SekaiPop neofetch config shows beside your system info in Kitty (scripts/theming/neofetch-setup.sh). Falls back to the other one, then to the distro logo, when it isn't set"
            current: SettingsService.get("terminal.fetchImage")
            options: [
                { id: "banner", label: "Banner", icon: "panorama" },
                { id: "avatar", label: "Profile picture", icon: "account_circle" }
            ]
            onPicked: id => SettingsService.set("terminal.fetchImage", id)
        }
    }

    SectionCard {
        title: "Launcher & lock"

        SettingToggle {
            icon: "search"
            label: "Web suggestions"
            detail: SettingsService.flag("launcher.webSuggestions") ? "Sent to DuckDuckGo" : "OFF"
            checked: SettingsService.flag("launcher.webSuggestions")
            onToggled: SettingsService.toggle("launcher.webSuggestions")
        }

        SettingToggle {
            icon: "content_paste"
            label: "Clipboard history"
            detail: SettingsService.flag("launcher.clipboard") ? "Recording" : "OFF"
            checked: SettingsService.flag("launcher.clipboard")
            onToggled: SettingsService.toggle("launcher.clipboard")
        }

        SettingChoice {
            label: "Apps order"
            sublabel: "Most used puts the apps you open most lately first, then the rest A to Z. It counts apps opened from the Apps screen, and moves when the screen next opens"
            current: SettingsService.get("launcher.order")
            options: [
                { id: "az", label: "A to Z", icon: "sort_by_alpha" },
                { id: "used", label: "Most used", icon: "history" }
            ]
            onPicked: id => SettingsService.set("launcher.order", id)
        }

        SettingChoice {
            label: "Lockscreen style"
            sublabel: "Gacha: the Project Sekai screen. Calendar: a printed poster with framed pictures from your wallpaper"
            current: SettingsService.get("lock.style")
            options: [
                { id: "gacha", label: "Gacha", icon: "stars" },
                { id: "calendar", label: "Calendar", icon: "calendar_month" }
            ]
            onPicked: id => SettingsService.set("lock.style", id)
        }

        SettingChoice {
            visible: SettingsService.get("lock.style") === "calendar"
            label: "Calendar pictures"
            sublabel: "Auto looks at your wallpaper for the parts worth showing (needs ImageMagick); Fixed always shows the same spots"
            current: SettingsService.get("lock.crop")
            options: [
                { id: "auto", label: "Auto", icon: "auto_awesome" },
                { id: "fixed", label: "Fixed", icon: "crop" }
            ]
            onPicked: id => SettingsService.set("lock.crop", id)
        }

        SettingChoice {
            visible: SettingsService.get("lock.style") === "calendar"
            label: "Calendar colours"
            sublabel: "Colour keeps your wallpaper's colours and prints your theme's inks around it; Black & white is the earlier monochrome poster"
            current: SettingsService.get("lock.tone")
            options: [
                { id: "color", label: "Colour", icon: "palette" },
                { id: "mono", label: "Black & white", icon: "contrast" }
            ]
            onPicked: id => SettingsService.set("lock.tone", id)
        }

        SettingToggle {
            visible: SettingsService.get("lock.style") === "calendar"
            icon: "power_settings_new"
            label: "Restart / Shut down keys"
            detail: SettingsService.flag("lock.powerButtons") ? "On the Calendar lockscreen" : "OFF (Ctrl + Enter still sleeps)"
            checked: SettingsService.flag("lock.powerButtons")
            onToggled: SettingsService.toggle("lock.powerButtons")
        }

        SettingToggle {
            icon: "lyrics"
            label: "Lyrics on the lockscreen"
            detail: SettingsService.flag("lock.lyrics")
                ? (SettingsService.get("lock.style") === "calendar" ? "Gacha lockscreen only" : "Asks the lyrics providers for the song that is playing")
                : "OFF"
            checked: SettingsService.flag("lock.lyrics")
            onToggled: SettingsService.toggle("lock.lyrics")
        }

        SettingToggle {
            icon: "bedtime"
            label: "Sleep the desktop while locked"
            detail: SettingsService.flag("lock.sleepDesktop") ? "Widgets are unloaded and the audio tap stops; unlocking brings them back" : "OFF (everything keeps running while locked)"
            checked: SettingsService.flag("lock.sleepDesktop")
            onToggled: SettingsService.toggle("lock.sleepDesktop")
        }

        SettingToggle {
            icon: "blur_on"
            label: "Blur lock wallpaper"
            detail: SettingsService.get("lock.style") === "calendar" ? "Gacha lockscreen only" : ""
            checked: SettingsService.flag("lock.blur")
            onToggled: SettingsService.toggle("lock.blur")
        }

        SettingToggle {
            icon: "auto_awesome"
            label: "Lockscreen animations"
            detail: SettingsService.flag("lock.animations") ? (SettingsService.get("lock.style") === "calendar" ? "Gacha lockscreen only" : "Sparkles on (turn off to save GPU)") : "OFF (no sparkles, lighter on the GPU)"
            checked: SettingsService.flag("lock.animations")
            onToggled: SettingsService.toggle("lock.animations")
        }

        SettingToggle {
            icon: "fingerprint"
            label: "Fingerprint unlock"
            detail: SettingsService.flag("lock.fingerprint") ? "Scans alongside the password field (needs fprintd and enrolled prints)" : "OFF"
            checked: SettingsService.flag("lock.fingerprint")
            onToggled: SettingsService.toggle("lock.fingerprint")
        }

        SettingAction {
            icon: "lock"
            label: "Lock now"
            detail: "Lock the screen"
            onActivated: {
                if (page.host)
                    page.host.closeRequested()
                LockState.lock()
            }
        }
    }

    // hypridle waits for these (IdleService.qml). A hypridle.conf that doesn't read
    // SekaiPop's file keeps its own times, so the switch comes first then.
    SectionCard {
        title: "Idle & sleep"

        Text {
            width: page.fullWidth
            text: "After how long without input. Keep Awake, and a video playing, hold all three off."
            color: Theme.pInkSub
            font.family: Theme.fontFamily
            font.pixelSize: 15
            wrapMode: Text.WordWrap
        }

        SettingAction {
            visible: IdleService.linked === "no" || IdleService.linked === "missing"
            icon: "link"
            label: "Use these times"
            detail: IdleService.linking ? "Switching…"
                : IdleService.linkError !== "" ? IdleService.linkError
                : IdleService.linked === "missing"
                    ? "There is no ~/.config/hypr/hypridle.conf, so nothing locks or sleeps on its own. This makes one that uses these times"
                    : "Your hypridle.conf has times of its own, so these do nothing yet. This switches it to them (its listeners are commented out; a copy is kept as hypridle.conf.sekaipop-bak)"
            busy: IdleService.linking
            onActivated: IdleService.link()
        }

        Text {
            visible: IdleService.linked === "yes" && !IdleService.running
            width: page.fullWidth
            text: "hypridle isn't running, so none of these happen. It is started with Hyprland (execs.lua); start it with: hypridle &"
            color: Theme.pInkSub
            font.family: Theme.fontFamily
            font.pixelSize: 15
            wrapMode: Text.WordWrap
        }

        SettingStepper {
            icon: "lock_clock"
            label: "Lock after"
            from: 0
            to: 120
            step: 1
            suffix: " min"
            specialValue: 0
            specialText: "Never"
            value: SettingsService.get("idle.lock")
            onMoved: v => SettingsService.set("idle.lock", v)
        }

        SettingStepper {
            icon: "desktop_access_disabled"
            label: "Screen off after"
            from: 0
            to: 120
            step: 1
            suffix: " min"
            specialValue: 0
            specialText: "Never"
            value: SettingsService.get("idle.screenOff")
            onMoved: v => SettingsService.set("idle.screenOff", v)
        }

        SettingStepper {
            icon: "bedtime"
            label: SettingsService.get("idle.sleepAction") === "hibernate" ? "Hibernate after" : "Sleep after"
            from: 0
            to: 240
            step: 5
            suffix: " min"
            specialValue: 0
            specialText: "Never"
            value: SettingsService.get("idle.sleep")
            onMoved: v => SettingsService.set("idle.sleep", v)
        }

        SettingChoice {
            label: "Sleep by"
            sublabel: IdleService.canHibernate === "no"
                ? "This machine can't hibernate as it is set up (it needs a swap at least as big as your memory, and resume from it): Hibernate would do nothing"
                : "Suspend keeps your session in memory and wakes in a moment. Hibernate writes it to disk and powers off (needs a big enough swap)"
            current: SettingsService.get("idle.sleepAction")
            options: [
                { id: "suspend", label: "Suspend", icon: "bedtime" },
                { id: "hibernate", label: "Hibernate", icon: "save" }
            ]
            onPicked: id => SettingsService.set("idle.sleepAction", id)
        }
    }

    // Passwords the system asks for: on the sideways phone, filled from a password manager
    // (PasswordService.qml, VaultService.qml, docs/PASSWORDS.md).
    SectionCard {
        title: "Passwords"

        SettingToggle {
            icon: "screen_rotation"
            label: "Password phone"
            detail: SettingsService.flag("auth.phone") ? "Admin, sudo and ssh prompts on the sideways phone" : "OFF: a plain card"
            checked: SettingsService.flag("auth.phone")
            onToggled: SettingsService.toggle("auth.phone")
        }

        SettingChoice {
            label: "Password manager"
            sublabel: VaultService.enabled
                ? (VaultService.status === "missing" ? "Its command line tool isn't installed (Bitwarden: bitwarden-cli; rbw: rbw)"
                    : VaultService.status === "signedout" ? "Log in once in a terminal first (bw login, or rbw login)"
                    : VaultService.status === "locked" ? "Locked: the phone unlocks it when a password is asked"
                    : VaultService.status === "ready" ? "Unlocked: its entries show on the phone"
                    : "Checking…")
                : "Fill system passwords from your vault. Optional; more can be added in scripts/passwords/providers"
            current: SettingsService.get("passwords.provider")
            options: [{ id: "", label: "Off", icon: "block" }, { id: "auto", label: "Auto", icon: "auto_awesome" }].concat(VaultService.providers.map(p => ({ id: p.id, label: p.name, icon: "passkey" })))
            onPicked: id => SettingsService.set("passwords.provider", id)
        }

        SettingText {
            visible: VaultService.enabled
            label: "Entry for the system password"
            sublabel: "What to look up when polkit or sudo asks: the name of the vault entry holding your login password"
            value: SettingsService.get("passwords.entry")
            placeholder: "linux login"
            onSubmitted: text => SettingsService.set("passwords.entry", text.trim())
            onCleared: SettingsService.set("passwords.entry", "")
        }

        SettingToggle {
            visible: VaultService.enabled
            icon: "auto_fix_high"
            label: "Fill by itself"
            detail: SettingsService.flag("passwords.autoFill") ? "One match is typed in; Enter sends it" : "OFF: click the entry"
            checked: SettingsService.flag("passwords.autoFill")
            onToggled: SettingsService.toggle("passwords.autoFill")
        }

        SettingToggle {
            visible: VaultService.enabled
            icon: "keyboard_return"
            label: "Enter after typing"
            detail: SettingsService.flag("passwords.typeEnter") ? "Super + Shift + P's Type it signs in too" : "OFF: it types, you press Enter"
            checked: SettingsService.flag("passwords.typeEnter")
            onToggled: SettingsService.toggle("passwords.typeEnter")
        }

        SettingStepper {
            visible: VaultService.enabled
            icon: "content_paste_off"
            label: "Clear a copied password after"
            from: 5
            to: 300
            step: 5
            suffix: " s"
            value: SettingsService.get("passwords.clearSeconds")
            onMoved: v => SettingsService.set("passwords.clearSeconds", v)
        }

        // The browser bridge: password fields in the browser ask the phone (docs/PASSWORDS.md).
        SettingAction {
            visible: VaultService.enabled
            icon: "public"
            label: "Fill in the browser"
            detail: VaultService.bridgeBusy ? "Setting up…"
                : VaultService.bridgeMessage !== "" ? VaultService.bridgeMessage
                : "Password fields in Zen / Firefox ask the phone instead of the Bitwarden extension"
            busy: VaultService.bridgeBusy
            onActivated: VaultService.setupBrowser()
        }

        SettingStepper {
            visible: VaultService.enabled
            icon: "lock_clock"
            label: "Lock the vault after"
            from: 1
            to: 240
            step: 5
            suffix: " min"
            value: SettingsService.get("passwords.lockMinutes")
            onMoved: v => SettingsService.set("passwords.lockMinutes", v)
        }
    }

    // Small touches that make the shell feel alive: the stage light (StageLight.qml) and the
    // clock's unit greeting (GreetingService.qml).
    SectionCard {
        title: "Feel"

        SettingToggle {
            icon: "wb_twilight"
            label: "Stage light follows the day"
            detail: SettingsService.flag("stage.timeOfDay") ? "Cool at dawn, steep at noon, amber at dusk" : "OFF"
            checked: SettingsService.flag("stage.timeOfDay")
            onToggled: SettingsService.toggle("stage.timeOfDay")
        }

        SettingSlider {
            visible: SettingsService.flag("stage.timeOfDay")
            width: page.halfWidth
            icon: "contrast"
            label: "How much it changes"
            from: 10
            to: 100
            step: 10
            suffix: "%"
            value: Math.round(SettingsService.get("stage.strength") * 100)
            onMoved: v => SettingsService.set("stage.strength", v / 100)
        }

        SettingToggle {
            icon: "waving_hand"
            label: "Unit greeting"
            detail: SettingsService.flag("greet.enabled") ? "The clock says hello once per session" : "OFF"
            checked: SettingsService.flag("greet.enabled")
            onToggled: SettingsService.toggle("greet.enabled")
        }
    }

    // The error sound: the bell a terminal (kitty) and GTK apps play on a refused key, like a
    // Backspace with nothing to delete. SoundService / scripts/theming/error-sound.sh (docs/SOUNDS.md).
    SectionCard {
        title: "Sounds"

        // Keycap sounds: UiSounds.qml, made by scripts/theming/ui-sounds.py.
        SettingChoice {
            label: "Click sounds"
            sublabel: SettingsService.get("sound.ui") === "auto"
                ? "Keys thock, switches tick, cards pop and get swallowed. Auto: each unit theme has its own material (now " + UiSounds.current + ")"
                : "Keys thock, switches tick, cards pop and get swallowed. Quiet during Game Mode"
            current: SettingsService.get("sound.ui")
            options: [
                { id: "auto", label: "Auto", icon: "palette" },
                { id: "thock", label: "Thock", icon: "keyboard" },
                { id: "bubbly", label: "Bubbly", icon: "bubble_chart" },
                { id: "lofi", label: "Lo-fi", icon: "nightlight" },
                { id: "chip", label: "Chip", icon: "videogame_asset" },
                { id: "crystal", label: "Crystal", icon: "diamond" },
                { id: "off", label: "Off", icon: "volume_off" }
            ]
            onPicked: id => SettingsService.set("sound.ui", id)
        }

        // Two volumes, each its own: the clicks above, and the system's notification sounds
        // (popups, the bell, other apps' alerts), which used to silence the clicks too.
        SettingSlider {
            width: page.halfWidth
            icon: "notifications_active"
            label: "Notification sounds"
            from: 0
            to: 100
            step: 5
            suffix: "%"
            specialValue: 0
            specialText: "Silent"
            value: Math.max(0, SoundService.eventVolume)
            onMoved: v => SoundService.setEventVolume(v)
            Component.onCompleted: SoundService.refreshEvent()
        }

        SettingSlider {
            visible: SettingsService.get("sound.ui") !== "off"
            width: page.halfWidth
            icon: "volume_up"
            label: "Click volume"
            from: 5
            to: 100
            step: 5
            suffix: "%"
            value: Math.round(SettingsService.get("sound.uiVolume") * 100)
            onMoved: v => SettingsService.set("sound.uiVolume", v / 100)
        }

        SettingChoice {
            label: "Error sound"
            sublabel: SoundService.status === "conflict"
                ? "You have a sound theme of your own in ~/.local/share/sounds/__custom, so this is left to it"
                : SoundService.error !== "" ? SoundService.error
                : "The bell, as when Backspace has nothing to delete in a terminal. Default is your sound theme's own"
            current: SettingsService.get("sound.error")
            options: [
                { id: "default", label: "Default", icon: "notifications" },
                { id: "soft", label: "Soft", icon: "music_note" },
                { id: "chime", label: "Chime", icon: "auto_awesome" },
                { id: "pop", label: "Pop", icon: "water_drop" },
                { id: "ding", label: "Ding", icon: "notifications_active" },
                { id: "file", label: "My file", icon: "upload_file" },
                { id: "off", label: "Off", icon: "notifications_off" }
            ]
            onPicked: id => SettingsService.set("sound.error", id)
        }

        SettingText {
            visible: SettingsService.get("sound.error") === "file"
            label: "Sound file"
            sublabel: "An .oga, .ogg or .wav file (a short one)"
            value: SettingsService.get("sound.errorFile")
            placeholder: "~/Music/blip.oga"
            onSubmitted: text => SettingsService.set("sound.errorFile", text.replace(/^~(?=\/)/, Quickshell.env("HOME")))
            onCleared: SettingsService.set("sound.errorFile", "")
        }

        SettingAction {
            icon: "play_arrow"
            label: "Try it"
            detail: SettingsService.get("sound.error") === "off" ? "The bell is off" : "Plays the bell as apps will"
            busy: SoundService.busy
            onActivated: SoundService.play()
        }
    }

    SectionCard {
        title: "Shell"

        SettingAction {
            icon: "refresh"
            label: "Reload shell"
            detail: "Rebuild every window"
            onActivated: Quickshell.reload(true)
        }

        SettingAction {
            icon: "restart_alt"
            label: "Reset settings"
            detail: SettingsService.changedCount === 0 ? "Nothing changed"
                : SettingsService.changedCount + (SettingsService.changedCount === 1 ? " change" : " changes")
            onActivated: SettingsService.reset()
        }
    }

    SectionCard {
        title: "Hooks"

        Text {
            width: page.fullWidth
            text: "Run custom scripts when system events occur. Each value is passed as a separate argument. The input placeholders show the argument order."
            color: Theme.pInkSub
            font.family: Theme.fontFamily
            font.pixelSize: 15
            wrapMode: Text.WordWrap
        }

        Repeater {
            model: HookService.definitions
            delegate: Column {
                required property var modelData
                width: page.fullWidth
                spacing: 4

                Text {
                    width: parent.width
                    text: modelData.label
                    color: Theme.pInk
                    font.family: Theme.fontFamily
                    font.pixelSize: 18
                    font.weight: Font.ExtraBold
                    font.styleName: Theme.fontStyleBold
                    wrapMode: Text.WordWrap
                }

                Text {
                    width: parent.width
                    text: modelData.args
                    color: Theme.pInkSub
                    font.family: Theme.fontFamily
                    font.pixelSize: 14
                    wrapMode: Text.WordWrap
                }

                SettingText {
                    width: parent.width
                    label: ""
                    labelWidth: 0
                    value: SettingsService.get(modelData.key)
                    placeholder: modelData.example
                    onSubmitted: text => SettingsService.set(modelData.key, text);
                    onCleared: SettingsService.set(modelData.key, "");
                }
            }
        }
    }
}
