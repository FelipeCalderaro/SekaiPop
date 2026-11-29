# Layouts: record your windows, bring them back

The dock's **Layouts** key (a dashboard icon after Timer; Edit Desktop > DOCK > TOOLS turns it on
and off) records the windows that are open and brings them back later, in the same places.

## Record

Type a name (or keep the suggested *Layout N*) and press **Record** (or Enter). It saves, for every
window:

- the app (from its `.desktop` entry, else its command line), its workspace, and whether it is tiled
  or floating, with its position and size;
- for a **terminal** (kitty, foot, Alacritty, WezTerm, Ghostty, Konsole, xterm, Console): its shell,
  the folder that shell is in, and the command running in the foreground (`nvim notes.md`,
  `npm run dev`, `htop`...), read from `/proc`. With tabs, the tab running something is taken.

## Restore

Click a layout (or its ▶). Each workspace is rebuilt in the same tiling (the saved rectangles are cut
back into Hyprland's split tree), floating windows go back where they were, and an app that is
already open is moved into place instead of opened twice. Terminals are always opened anew: in their
folder, running their command again; when the command ends, the shell's prompt is left.

The bin deletes a layout (it asks once more: *Sure?*). Each layout is also in the app launcher as
**Layout: NAME**, which restores it the same way.

## Options (Settings > Desktop > Layouts)

| Option | Setting | Default |
| --- | --- | --- |
| Record takes: the workspace you are on, or all of them | `layout.workspaces` | current |
| Terminals come back: running their command / in their folder / plain | `layout.terminals` | run |
| Never run again: programs a restore won't run (that terminal only opens in its folder) | `layout.neverRun` | sudo su doas pkexec rm dd mkfs shred wipefs shutdown reboot poweroff halt |
| Reuse open apps | `layout.reuseOpen` | on |
| Floating windows back where they were | `layout.floating` | on |
| In the app launcher | `layout.launcher` | on |

A shell typed inside a shell is followed one level down. A terminal whose windows all share one
server process (footclient, GNOME Terminal) can't be told apart: it comes back plain.

## Files

- `sekaipop/scripts/layouts/app-presets.py` (save / load / list / delete; it reads the options
  from `~/.config/sekaipop/settings.json` itself). `hypr/hyprland/scripts/app-presets.py` passes
  on to it.
- Layouts: `~/.config/sekaipop/app-presets/NAME.json` (editable; part of a SIM card).
- `services/LayoutService.qml`, `modules/sekai/dock/DockLayoutsCard.qml`.
- `ipc call layouts record NAME | restore NAME | list`.
- Tests: `python3 -B sekaipop/tests/layouts-test/layouts_test.py`.
