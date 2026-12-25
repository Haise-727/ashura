

-- Ashura panels draw their own opaque backgrounds. With the blur the base gives
-- every quickshell layer, a panel that slides or fades in crosses the blur
-- cut-off (ignore_alpha) mid-animation and the blurred backdrop flashes.
for _, ns in ipairs({ "quickshell:dashboard.*", "quickshell:mixerPanel.*", "quickshell:edgeSliders",
    "quickshell:edgeMusic", "quickshell:edgeHover:.*", "quickshell:desktopClock", "quickshell:wallpaperFx", "quickshell:waveBorder",
    -- the full player slides itself out; Hyprland's own close animation replayed its last
    -- frame, so its top edge came up at the bottom of the screen for a moment
    "quickshell:musicPlayer", "quickshell:edgeVisualizer", "quickshell:lyricsCaption" }) do
    hl.layer_rule({ match = { namespace = ns }, blur = false })
    hl.layer_rule({ match = { namespace = ns }, no_anim = true })   -- they animate themselves
end

-- Frosted glass (Settings, Bar): the bar's fills are only partly opaque, so the
-- blur has to draw wherever the bar paints anything (the base rule starts it at
-- 79 percent). With glass off every fill is solid and the blur is never seen.
-- xray stays on, so the blur is the wallpaper's only, never a window's.
hl.layer_rule({ match = { namespace = "quickshell:bar" }, ignore_alpha = 0.1 })
-- the lyrics capsule beside the island is filled like it
hl.layer_rule({ match = { namespace = "quickshell:lyricsCapsule" }, ignore_alpha = 0.1 })
hl.layer_rule({ match = { namespace = "quickshell:lyricsCapsule" }, no_anim = true })

-- Luciole's Open/Save dialogs: floating, centred, a comfortable size.
hl.window_rule({ match = { class = "^dev\\.noctalia\\.luciole-chooser$" }, float = true })
hl.window_rule({ match = { class = "^dev\\.noctalia\\.luciole-chooser$" }, center = true })
hl.window_rule({ match = { class = "^dev\\.noctalia\\.luciole-chooser$" }, size = "1100 700" })
