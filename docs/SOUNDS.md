# The error sound (the bell)

The sound a terminal plays when Backspace has nothing to delete, or an app refuses a key, is the
desktop's **bell**. Hyprland itself makes no sound; kitty and GTK apps play it through libcanberra
from your XDG sound theme.

## Choosing it

**Settings > General > Sounds > Error sound**:

| Choice | The bell |
| --- | --- |
| Default | your sound theme's own (nothing of SekaiPop's in the way) |
| Soft, Chime, Pop, Ding | sounds of the freedesktop theme (`sound-theme-freedesktop`, installed with SekaiPop): message, complete, message-new-instant, dialog-information |
| My file | a short `.oga`, `.ogg` or `.wav` of yours (**Sound file**) |
| Off | no bell at all |

**Try it** plays the bell the way apps will. `qs -c sekaipop ipc call options set sound.error chime`,
`ipc call sound play`. A desktop preset leaves the choice as it is.

## How it works

`scripts/theming/error-sound.sh` (run by `services/SoundService.qml` when the setting changes)
writes the sound theme the XDG spec reserves for this, `~/.local/share/sounds/__custom/`:

- `index.theme` inherits the theme you had (freedesktop, ocean...), so only the bell is its own;
- `stereo/bell.oga` (or `.wav`) is the chosen sound; for Off, `stereo/bell.disabled`, the spec's own
  way to silence one sound;
- kitty plays its bell from `__custom` by default (`linux_bell_theme`); for GTK apps the GTK sound
  theme (`gsettings org.gnome.desktop.sound theme-name`) is set to `__custom`, and the name it had is
  kept in `~/.local/state/sekaipop/sound-theme-before`.

**Default** takes it all out again: the `__custom` folder goes and GTK gets its theme name back.

A `__custom` theme you made yourself is never touched: the card says so, and nothing is written
until you remove it.

## Files and checks

- `sekaipop/scripts/theming/error-sound.sh` (set / revert / status / play)
- `sekaipop/services/SoundService.qml`, the card in `modules/sekai/settings/SettingsPageGeneral.qml`
- `python3 -B sekaipop/tests/sound-test/error_sound_test.py`: every choice in a throwaway home with a
  stand-in gsettings, the way back, your own file, and a theme of yours left alone.


## Kitty and other Wayland apps: the compositor's bell

Kitty (and foot, and other Wayland apps) don't play their bell themselves when the compositor
offers the Wayland system-bell protocol: they hand it to Hyprland, which plays it with libcanberra
as `bell-window-system` from the default `freedesktop` theme, never reading `__custom`. So the
setting also writes a user-level `~/.local/share/sounds/freedesktop/` holding only
`stereo/bell-window-system.*` (the choice, or `.disabled` for Off). libcanberra merges it ahead of
`/usr/share/sounds/freedesktop`, so that bell changes and every other sound stays the system's.
*Default* removes it. A `freedesktop` folder of your own there is left alone. **Try it** plays the
bell the way Hyprland does.


## Click sounds (keycap sounds)

Settings > General > Sounds > **Click sounds** (`sound.ui`, `sound.uiVolume`). The shell's own
blocks make a sound at the moment their motion lands, so the sound and the picture agree:

Only the shell's own buttons click, and only under a pointer press: a key that goes down because
its window got the focus, its popup is open or the keyboard pulsed it makes no sound, and nothing
on a phone (Quick Panel, Settings, launcher, password phone) ever does.

| Event | When | Where it is called |
| --- | --- | --- |
| press | a cap drops onto its shadow under the pointer | `Pill.qml` `fingerDown` (defaults to `pressed`; a pill whose `pressed` also shows a state sets it to the press alone) |
| tick | a segmented switch's thumb overshoots after a click | `SegmentSwitch.qml` |
| pop | a bar popup grows out of its pill | `SekaiPopup.qml` |
| buzz / swallow | the clipboard printer starts / its receipt is torn off | `DockClipboardCard.qml` |

A phone marks its items with `phoneScreen: true` (`PhoneBody.qml`, the Quick Panel's stage);
`UiSounds.onPhone(item)` keeps them quiet.

Sets: **Auto** (each unit theme has its own: Virtual Singer crystal, MORE MORE JUMP! bubbly,
Nightcord lo-fi, Wonderlands×Showtime chip, the rest thock), Thock, Bubbly, Lo-fi, Chip, Crystal,
Off. They play through `pw-play` on a stream of their own (`SekaiPop clicks`), a burst of the same
event inside 35 ms plays once, and nothing plays during Game Mode.

**Two volumes.** *Click volume* is the clicks' own. *Notification sounds* (Settings > General >
Sounds) is the system's volume for notification and alert sounds (the "event" role WirePlumber keeps
per role: popups, the bell, other apps' alerts), set by `scripts/theming/event-volume.sh get|set`.
The clicks used to play through Qt's `SoundEffect`, which plays as an event sound, so with
notification sounds turned down in a mixer the clicks went silent too; now one never affects the
other. `ipc call sound eventVolume` / `setEventVolume <0-100>`.

The WAVs in `sekaipop/assets/sounds/ui/<set>/` are synthesised, not recorded:
`python3 sekaipop/scripts/theming/ui-sounds.py` rewrites them; change a set's pitch, wave, grit or
tail there. `node sekaipop/tests/feel-test/feel_unit.js` checks every set has every event.

