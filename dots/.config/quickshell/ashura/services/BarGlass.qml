pragma Singleton

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Frosted glass for the top bar (Settings, Bar, Frosted glass).
 *
 * With glass on, the bar's fills (the bar, the pills, the island) are the
 * surface colour at some strength instead of fully solid, and Hyprland blurs
 * the wallpaper behind them (hypr/custom/rules.lua). How strong the tint must
 * be depends on the picture: a pale wallpaper under a dark surface needs a
 * strong tint to keep the quiet text readable, a dark one needs little.
 *
 * So the average colour of the wallpaper under the bar is measured
 * (scripts/ashura/bar_luma.py, in three parts across the screen) and the tint
 * is raised from `base` until the quiet text reaches 4.5:1 against the
 * worst part. Everything is solid again (`tint` = 1) with glass off.
 */
Singleton {
    id: root

    readonly property bool enabled: Config.options.bar.glass
    readonly property real base: 0.55
    readonly property real cap: 0.85
    // Left, middle and right of the strip under the bar, as [r, g, b] 0..255.
    // Until the first measurement: a mid grey, which asks for a middle tint.
    property var regions: [[128, 128, 128], [128, 128, 128], [128, 128, 128]]

    // The strength the fills use. Reads the colours, so it follows the theme.
    readonly property real tint: enabled ? solve(Appearance.colors.colBarSurface, Appearance.colors.colBarInk, regions) : 1

    function lin(c) { return c <= 0.04045 ? c / 12.92 : Math.pow((c + 0.055) / 1.055, 2.4); }
    function lum(r, g, b) { return 0.2126 * lin(r) + 0.7152 * lin(g) + 0.0722 * lin(b); }
    function ratio(a, b) {
        const x = lum(a[0], a[1], a[2]), y = lum(b[0], b[1], b[2]);
        return (Math.max(x, y) + 0.05) / (Math.min(x, y) + 0.05);
    }
    // Worst contrast of the quiet text (ink at 70 percent over the fill) when
    // the surface has strength `a` over the picture.
    function worst(surface, ink, regs, a) {
        let low = 99;
        for (const reg of regs) {
            const bg = [0, 1, 2].map(i => surface[i] * a + reg[i] / 255 * (1 - a));
            const quiet = [0, 1, 2].map(i => ink[i] * 0.7 + bg[i] * 0.3);
            low = Math.min(low, root.ratio(quiet, bg));
        }
        return low;
    }
    function solve(surface, ink, regs) {
        const s = [surface.r, surface.g, surface.b], i = [ink.r, ink.g, ink.b];
        let a = root.base;
        while (a < root.cap && root.worst(s, i, regs, a) < 4.5) a += 0.02;
        return Math.min(a, root.cap);
    }

    // The picture to measure: a video wallpaper has its still frame beside it.
    readonly property string picture: {
        const p = Config.options.background.wallpaperPath ?? "";
        return /\.(mp4|webm|mkv|mov|avi)$/i.test(p) ? (Config.options.background.thumbnailPath ?? "") : p;
    }
    onPictureChanged: root.measure()
    // The strip under the bar moves when the bar does.
    readonly property bool atBottom: Config.options.bar.bottom
    onAtBottomChanged: root.measure()
    Component.onCompleted: root.measure()

    function measure() {
        if (!root.picture) return;
        const screen = Quickshell.screens[0];
        sampler.command = ["/usr/bin/python3",
            `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/bar_luma.py`,
            FileUtils.trimFileProtocol(root.picture), `${screen?.width ?? 1920}`, `${screen?.height ?? 1080}`,
            `${Appearance.sizes.barHeight}`, Config.options.bar.bottom ? "bottom" : "top"];
        sampler.running = false;
        sampler.running = true;
    }
    Process {
        id: sampler
        stdout: StdioCollector {
            onStreamFinished: {
                let r;
                try { r = JSON.parse(text); } catch (e) { return; }
                if (r.l && r.c && r.r) root.regions = [r.l, r.c, r.r];
            }
        }
    }
}
