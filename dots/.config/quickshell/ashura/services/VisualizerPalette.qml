pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell

/*
 * Ashura: the edge visualizer's five colours (Settings: the music player's
 * Settings tab, Colours).
 *   wallpaper  the wallpaper's most vivid colours, brightened enough to read
 *              over it (the theme's own colours are all one hue)
 *   accent     shades of the theme's primary colour
 *   white      whites and light greys
 */
Singleton {
    id: root
    readonly property string mode: AshuraSettings.visualizerColours
    readonly property var colors: mode === "white" ? ["#ffffff", "#e6e4ee", "#cfcbd9", "#f4f2f8", "#bdb8c9"]
        : mode === "accent" ? root.shades(Appearance.colors.colPrimary)
        : root.vivid.length >= 3 ? root.vivid.concat(root.shades(root.vivid[0])).slice(0, 5)
        : [Appearance.m3colors.m3primary, Appearance.m3colors.m3tertiary, Appearance.m3colors.m3secondary,
           Appearance.m3colors.m3primaryFixed, Appearance.m3colors.m3tertiaryFixed]

    function shades(c) {
        return [c, Qt.lighter(c, 1.2), Qt.lighter(c, 1.45), Qt.darker(c, 1.15), Qt.lighter(c, 1.7)];
    }

    // The five most vivid of sixteen colours from the wallpaper: saturation counts
    // most; each is pushed to a clear, bright version of itself so it reads as that
    // colour on the strip (the quantizer averages, which dulls them)
    readonly property var vivid: {
        const list = Array.from(quant.colors ?? []);
        return list
            .filter(c => c.hslSaturation > 0.12)
            .map(c => ({ c, score: Math.pow(c.hslSaturation, 1.5) * (1 - Math.abs(c.hslLightness - 0.5)) }))
            .sort((a, b) => b.score - a.score)
            .slice(0, 5)
            .map(o => Qt.hsla(o.c.hslHue, Math.max(0.6, Math.min(1, o.c.hslSaturation * 1.35)),
                              Math.max(0.55, Math.min(0.72, o.c.hslLightness)), 1));
    }

    ColorQuantizer {
        id: quant
        readonly property string path: Config.options.background.wallpaperPath
        readonly property bool isVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(path)
        readonly property bool isShader: path.endsWith(".ashura")
        source: root.mode !== "wallpaper" || path === "" ? ""
            : isShader ? "file://" + Quickshell.shellPath(`assets/ashura/shaders/${path.split("/").pop().slice(0, -7)}.png`)
            : Qt.resolvedUrl(isVideo ? Config.options.background.thumbnailPath : path)
        depth: 4            // 2^4 = 16 colours
        rescaleSize: 64
    }
}
