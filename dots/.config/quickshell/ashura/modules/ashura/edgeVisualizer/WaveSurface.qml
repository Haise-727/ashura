pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import QtQuick
import Quickshell

// Ashura: the waves along the edge (assets/ashura/shaders/viswaves.frag): layered
// filled waves, or one sine line out of a point in the middle, in the wallpaper's
// accent. Bass, mids and highs each answer mostly to how far they jump above their own last half second,
// so a hit shows and a held note settles; they rise at once and fall quickly. The
// last second of them is kept: the shader reads further back the further it is
// from the middle, so every hit travels outwards. A chorus lifts the waves a
// little; a beat drop sends one tall swell out.
Item {
    id: surf
    property bool lines: false                  // the line instead of the filled layers
    property bool flip: false                   // hang from the top edge instead
    property bool faint: false                  // over windows: see-through, so their text shows

    readonly property int steps: 64             // as STEPS in the shader
    readonly property real stepSeconds: 0.018   // 44 of them (REACH) make about 0.8 s to the sides
    property var past: []                       // newest first: {b, m, h}
    property var peaks: [120, 120, 120]
    property var usual: [0, 0, 0]               // each range's average over about half a second
    property var held: [0, 0, 0]                // the levels now, after the rise and fall
    property real since: 0
    property real shift: 0
    property real time: 0
    property real chorus: 0
    property double dropAt: 0

    Connections {
        target: CavaFeed
        function onDrop() { if (AshuraSettings.chorusMode) surf.dropAt = Date.now(); }
    }

    // bass, mids, highs out of cava's 50 bars (0..1000)
    function ranges() {
        const p = CavaFeed.points, n = p.length;
        const part = (from, to) => {
            let sum = 0, high = 0, count = 0;
            for (let i = Math.floor(from * n); i < Math.min(n, Math.ceil(to * n)); i++) { sum += p[i]; high = Math.max(high, p[i]); count++; }
            return count > 0 ? (sum / count + high) / 2 : 0;
        };
        return [part(0, 0.12), part(0.14, 0.48), part(0.5, 1)];
    }

    function advance(dt) {
        const now = surf.ranges(), peaks = surf.peaks, usual = surf.usual, held = surf.held;
        for (let i = 0; i < 3; i++) {
            // (the floor keeps near silence from being blown up to full height)
            peaks[i] = Math.max(120, now[i], peaks[i] * Math.exp(-dt / 7));
            usual[i] += (now[i] - usual[i]) * (1 - Math.exp(-dt / 0.45));
            // how loud it is, plus (more) how far it has just jumped
            const loud = Math.pow(now[i] / peaks[i], 1.6);
            const jump = Math.max(0, now[i] - usual[i]) / (peaks[i] * 0.3);
            let to = Math.min(1, loud * 0.48 + jump * 0.8);
            if (i === 0) to = Math.min(1, to + CavaFeed.beatPulse * 0.15);
            if (Date.now() - surf.dropAt < 260) to = 1;
            held[i] += (to - held[i]) * (1 - Math.exp(-dt / (to > held[i] ? 0.022 : 0.16)));
        }
        surf.since += dt;
        if (surf.since >= surf.stepSeconds) {
            const past = surf.past.slice(0, surf.steps - 1);
            // a slow frame covers several steps
            for (let k = Math.min(8, Math.floor(surf.since / surf.stepSeconds)); k > 0; k--)
                past.unshift({ b: held[0], m: held[1], h: held[2] });
            surf.past = past.slice(0, surf.steps);
            surf.since %= surf.stepSeconds;
        }
        surf.shift = surf.since / surf.stepSeconds;
    }

    FrameAnimation {
        running: surf.visible
        onTriggered: {
            const dt = Math.min(0.1, frameTime);
            surf.advance(dt);
            surf.time += dt;
            surf.chorus += ((Lyrics.inChorus ? 1 : 0) - surf.chorus) * (1 - Math.exp(-dt / 0.9));
        }
    }

    // The history as a picture, one pixel a step: the shader reads it smoothly
    Row {
        id: strip
        width: surf.steps
        height: 1
        Repeater {
            model: surf.steps
            Rectangle {
                required property int index
                readonly property var at: surf.past[index]
                width: 1
                height: 1
                color: at ? Qt.rgba(at.b, at.m, at.h, 1) : "black"
            }
        }
    }
    ShaderEffectSource {
        id: history
        sourceItem: strip
        hideSource: true
        textureSize: Qt.size(surf.steps, 1)
        smooth: true
        visible: false
    }

    ShaderEffect {
        id: fx
        anchors.fill: parent
        opacity: surf.faint ? 0.6 : 1
        transform: Scale { origin.y: fx.height / 2; yScale: surf.flip ? -1 : 1 }
        vertexShader: Quickshell.shellPath("assets/ashura/shaders/vis.vert.qsb")
        fragmentShader: Quickshell.shellPath("assets/ashura/shaders/viswaves.frag.qsb")
        property var hist: history
        property real time: surf.time
        property real chorus: surf.chorus
        property real shift: surf.shift
        property real lines: surf.lines ? 1 : 0
        property size res: Qt.size(width, height)
        // one hue family (the theme's third colour is another hue altogether): the
        // back ones nearer to the ground, the front ones further from it
        property color c0: VisualizerPalette.tone(Appearance.colors.colSecondary, surf.lines ? -0.16 : -0.34)
        property color c1: VisualizerPalette.tone(Appearance.colors.colPrimary, surf.lines ? -0.06 : -0.17)
        property color c2: VisualizerPalette.tone(Appearance.colors.colPrimary)
    }
}
