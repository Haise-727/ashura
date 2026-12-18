pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura: the edge visualizer's and the lyrics' five colours (Settings: the music
 * player's Settings tab, Colours).
 *   wallpaper  colours of the wallpaper that differ from each other in hue, made
 *              dark and strong over a light wallpaper and light over a dark one, so
 *              they are not lost against the part of the picture they sit on (the
 *              bottom strip, measured once per wallpaper)
 *   accent     shades of the theme's primary colour, with the same contrast
 *   white      whites and light greys
 */
Singleton {
    id: root
    readonly property string mode: AshuraSettings.visualizerColours

    // How light the wallpaper's bottom strip is, 0..1 (-1 until measured)
    property real measured: -1
    // Without a measurement, the mean lightness of the wallpaper's colours
    property real meanLight: 0.4
    readonly property real stripLight: root.measured >= 0 ? root.measured : root.meanLight
    readonly property bool onBright: root.stripLight > 0.52

    readonly property var colors: mode === "white" ? ["#ffffff", "#e6e4ee", "#cfcbd9", "#f4f2f8", "#bdb8c9"]
        : mode === "accent" ? root.fromBase(root.accentSet)
        : root.vivid.length >= 3 ? root.fromBase(root.vivid)
        : root.fromBase([Appearance.m3colors.m3primary, Appearance.m3colors.m3tertiary, Appearance.m3colors.m3secondary,
                         Appearance.m3colors.m3primaryFixed, Appearance.m3colors.m3tertiaryFixed])
    readonly property var accentSet: {
        const c = Appearance.colors.colPrimary;
        return [c, Qt.hsla((c.hslHue + 0.05) % 1, c.hslSaturation, 0.5, 1), Qt.hsla((c.hslHue + 0.95) % 1, c.hslSaturation, 0.5, 1), c, c];
    }

    // The tone each of the five takes: over light ground dark and strong, over dark
    // ground light; the steps between them keep neighbouring colours apart
    readonly property var darkSteps: [0.62, 0.72, 0.55, 0.78, 0.67]
    readonly property var lightSteps: [0.36, 0.44, 0.30, 0.5, 0.4]
    function fromBase(list) {
        const steps = root.onBright ? root.lightSteps : root.darkSteps;
        return Array.from({ length: 5 }, (_, i) => {
            const c = list[i % list.length];
            return Qt.hsla(c.hslHue >= 0 ? c.hslHue : 0, Math.max(0.62, Math.min(1, c.hslSaturation * 1.2)), steps[i], 1);
        });
    }

    function hueDist(a, b) { const d = Math.abs(a - b); return Math.min(d, 1 - d); }
    // Up to five colours of the wallpaper that differ in hue (the most saturated
    // first); a wallpaper of one colour is padded with shifted hues of it
    function pick(list) {
        const cands = list.filter(c => c.hslSaturation > 0.12 && c.hslLightness > 0.08 && c.hslLightness < 0.95 && c.hslHue >= 0)
            .map(c => ({ c, w: Math.pow(c.hslSaturation, 1.3) })).sort((a, b) => b.w - a.w);
        if (cands.length === 0) return [];
        const out = [cands[0].c];
        while (out.length < 5) {
            let best = null, bestScore = 0;
            for (const o of cands) {
                if (out.includes(o.c)) continue;
                let dmin = 1;
                for (const p of out) dmin = Math.min(dmin, root.hueDist(o.c.hslHue, p.hslHue));
                const score = dmin * o.w;
                if (score > bestScore) { bestScore = score; best = o; }
            }
            if (!best || bestScore < 0.02) break;
            out.push(best.c);
        }
        const shifts = [0.08, -0.08, 0.16, -0.16];
        for (let i = 0; out.length < 5; i++) {
            const b = out[0];
            out.push(Qt.hsla((b.hslHue + shifts[i % 4] + 1) % 1, b.hslSaturation, b.hslLightness, 1));
        }
        return out;
    }
    readonly property var vivid: {
        const list = Array.from(quant.colors ?? []);
        return root.pick(list);
    }
    Connections {
        target: quant
        function onColorsChanged() {
            const l = Array.from(quant.colors ?? []);
            root.meanLight = l.length ? l.reduce((a, c) => a + c.hslLightness, 0) / l.length : 0.4;
        }
    }

    ColorQuantizer {
        id: quant
        readonly property string path: Config.options.background.wallpaperPath
        readonly property bool isVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(path)
        readonly property bool isShader: path.endsWith(".ashura")
        source: root.mode === "white" || path === "" ? ""
            : isShader ? "file://" + Quickshell.shellPath(`assets/ashura/shaders/${path.split("/").pop().slice(0, -7)}.png`)
            : Qt.resolvedUrl(isVideo ? Config.options.background.thumbnailPath : path)
        depth: 4            // 2^4 = 16 colours
        rescaleSize: 64
        onSourceChanged: measure.restart()
    }

    // The lightness of the bottom 14% of the picture, once per wallpaper
    Timer { id: measure; interval: 400; onTriggered: if (quant.source.toString() !== "") stripProc.running = true }
    Process {
        id: stripProc
        command: ["python3", "-c", "import sys, urllib.parse\nfrom PIL import Image\n"
            + "p = urllib.parse.unquote(sys.argv[1].replace('file://', '', 1))\n"
            + "im = Image.open(p).convert('L'); w, h = im.size\n"
            + "c = im.crop((0, int(h * 0.86), w, h)).resize((48, 8))\n"
            + "d = list(c.getdata()); print(sum(d) / len(d) / 255)", quant.source.toString()]
        stdout: StdioCollector {
            onStreamFinished: { const v = parseFloat(text); if (!isNaN(v)) root.measured = v; }
        }
    }
}
