-- Ashura: environment overrides, loaded after the base hyprland/env.lua.

-- Qt apps take the wallpaper palette through qt6ct (matugen writes
-- ~/.config/qt6ct/colors/ashura.conf). The base used "kde", which needs
-- plasma-integration and much of KDE Frameworks.
hl.env("QT_QPA_PLATFORMTHEME", "qt6ct")

-- Qt Quick draws on its own render thread instead of the main one. The
-- shell runs every panel on one main thread; with the basic loop a playing
-- video in the music player reached about 4 fps, threaded about 11+ (the
-- most the test could see). Qt's usual default for GL; other Qt apps are fine.
hl.env("QSG_RENDER_LOOP", "threaded")
