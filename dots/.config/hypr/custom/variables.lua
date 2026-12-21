-- Ashura: default apps. Loaded right after the base hyprland/variables.lua, so these
-- globals replace its "first available" picks (which would choose foot,
-- Chrome, Antigravity and Dolphin on this machine).
terminal = "kitty"
browser = "firefox"
codeEditor = "code"
-- Luciole: a light native Wayland file manager that also serves the Open/Save
-- dialogs (portal) and takes the wallpaper colours. Falls back to nautilus.
fileManager = "~/.config/hypr/hyprland/scripts/launch_first_available.sh 'luciole' 'nautilus'"

-- Every Super combo cancels the "tap Super = search" trigger (see the file).
require("custom.super_release")
