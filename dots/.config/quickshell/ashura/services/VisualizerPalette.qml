pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura: tone() gives an accent of the theme the lightness that reads on the
 * wallpaper; the outline lyrics and the waves use it, so they keep the theme's hue.
 * Also the desktop lyrics' five colours: colours of the wallpaper that differ from
 * each other in hue, made dark and strong over a light wallpaper and light over a dark
 * one, so they are not lost against the part of the picture the words sit on (the
 * bottom strip, measured once per wallpaper).
 */
Singleton {
    id: root
    // How light the wallpaper's bottom strip is, 0..1 (-1 until measured)
    property real measured: -1
    // Without a measurement, the mean lightness of the wallpaper's colours
    property real meanLight: 0.4
    readonly property real stripLight: root.measured >= 0 ? root.measured : root.meanLight
    readonly property bool onBright: root.stripLight > 0.52
    // the middle of that strip, where the desktop lyrics stand: it can be far
    // lighter than the strip as a whole, and filled words need its own answer
    property real behindWords: -1
    readonly property bool wordsOnBright: (root.behindWords >= 0 ? root.behindWords : root.stripLight) > 0.56

    // an accent in the theme's own hue: light (over a dark picture) or dark (over a
    // bright one); lift moves it further from the ground (+) or back towards it (-)
    function tone(c, lift, bright) {
        const l = (bright ?? root.onBright) ? 0.30 - (lift ?? 0) : 0.80 + (lift ?? 0);
        return Qt.hsla(c.hslHue >= 0 ? c.hslHue : 0, c.hslSaturation, Math.max(0.08, Math.min(0.95, l)), 1);
    }

    readonly property var colors: root.vivid.length >= 3 ? root.fromBase(root.vivid)
        : root.fromBase([Appearance.m3colors.m3primary, Appearance.m3colors.m3tertiary, Appearance.m3colors.m3secondary,
                         Appearance.m3colors.m3primaryFixed, Appearance.m3colors.m3tertiaryFixed])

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
        source: path === "" ? ""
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
            + "for box in ((0, int(h * 0.86), w, h), (int(w * 0.3), int(h * 0.84), int(w * 0.7), int(h * 0.95))):\n"
            + "    d = list(im.crop(box).resize((48, 8)).getdata()); print(sum(d) / len(d) / 255)", quant.source.toString()]
        stdout: StdioCollector {
            onStreamFinished: {
                const [strip, words] = text.trim().split("\n").map(parseFloat);
                if (!isNaN(strip)) root.measured = strip;
                if (!isNaN(words)) root.behindWords = words;
            }
        }
    }
}
