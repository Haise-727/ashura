---
name: ashura
description: How the Ashura desktop (Hyprland with a Quickshell shell) is put together and how to change it safely. Use when asked to change the desktop, bar, panels, keybinds, wallpaper, theming, lock screen, or anything under ~/.config/hypr or ~/.config/quickshell/ashura.
---

# Ashura

## Where things are

The repo is the source; `~/.config` holds copies. Find the repo with
`dirname "$(dirname "$(readlink -f ~/.claude/skills/ashura)")"` and edit there.

| What | In the repo |
| --- | --- |
| Hyprland (Lua; `.conf` files are not read) | `dots/.config/hypr/` |
| Your own binds, rules, variables | `dots/.config/hypr/custom/*.lua` |
| Shell (QML) | `dots/.config/quickshell/ashura/` |
| Panels and bar | `.../modules/ashura/` |
| Services | `.../services/` |
| Shell settings (defaults) | `.../modules/common/Config.qml` |
| Helper scripts | `.../scripts/ashura/` |

`ashura/sync.sh` copies the repo over the installed files and reloads
(`--dry-run` lists what would change). It overwrites edits made only under
`~/.config`, so check the dry run first.

## Rules

- Never reload or change shell files while the screen is locked: the reload
  drops the lock screen. `sync.sh` refuses then.
- Never stop processes by name (`pkill qs`, `killall`): kill by PID.
- Colour files are generated from the wallpaper. Do not edit
  `hypr/hyprland/colors.lua`, `hyprlock/colors.conf` or anything under
  `~/.local/state/quickshell/user/generated/`.
- `monitors.lua` is per machine and not in the repo.
- A service or a widget behind a Loader is not hot reloaded: restart the shell.
- A new app window (`qs -p name.qml`) has to be added to the list of apps in
  `custom/scripts/ashura-lockguard`, or the guard takes it for the shell.
- Every keybind has to work without an Alt key.
