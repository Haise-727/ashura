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

    // The five most vivid of eight colours from the wallpaper, lifted to a readable lightness
    readonly property var vivid: {
        const list = Array.from(quant.colors ?? []);
        return list
            .map(c => ({ c, score: c.hslSaturation * (1 - Math.abs(c.hslLightness - 0.55)) }))
            .sort((a, b) => b.score - a.score)
            .slice(0, 5)
            .map(o => o.c.hslLightness < 0.5 ? Qt.hsla(o.c.hslHue, Math.max(o.c.hslSaturation, 0.35), 0.6, 1)
                : o.c.hslLightness > 0.85 ? Qt.hsla(o.c.hslHue, o.c.hslSaturation, 0.82, 1) : o.c);
    }

    ColorQuantizer {
        id: quant
        readonly property string path: Config.options.background.wallpaperPath
        readonly property bool isVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(path)
        readonly property bool isShader: path.endsWith(".ashura")
        source: root.mode !== "wallpaper" || path === "" ? ""
            : isShader ? "file://" + Quickshell.shellPath(`assets/ashura/shaders/${path.split("/").pop().slice(0, -7)}.png`)
            : Qt.resolvedUrl(isVideo ? Config.options.background.thumbnailPath : path)
        depth: 3            // 2^3 = 8 colours
        rescaleSize: 64
    }
}
