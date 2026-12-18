import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell

// Ashura: the music visualizer itself, in any of its styles (Settings: the music
// player's Settings tab). The edge strip (EdgeVisualizer) and the tab's preview
// both draw one. Fed by CavaFeed:
//   ripple   layers of waves that start in the middle and roll out to both
//            edges; far layers small and hazy, near ones big and sharp
//   dunes    the music in dots, a dune that rolls out (or a spectrum)
//   threads  glowing strings; a beat tightens them instead of making them bigger
//   bars     thin bars in the accent colour, bass in the middle (the first style)
// The first three are shaders (assets/ashura/shaders/vis*.frag); they read the
// last 1.5 s of levels, so each point shows what the middle played a moment ago.
Item {
    id: surf
    property string style: AshuraSettings.visualizerStyle
    property bool running: true                 // animate (off: hold still)
    property var overWindow: x => false         // bars: is there a window behind this x?
    property bool flip: false                   // hang from the top edge instead
    readonly property var palette: VisualizerPalette.colors
    readonly property bool shader: ["ripple", "dunes", "threads"].includes(surf.style)

    function hv(i) {
        const h = CavaFeed.history[i] ?? [0, 0, 0, 0];
        return Qt.vector4d(h[0], h[1], h[2], AshuraSettings.visualizerBeats ? h[3] : 0);
    }
    function sv(i) {
        const s = CavaFeed.spectrum;
        return Qt.vector4d(s[i * 4] ?? 0, s[i * 4 + 1] ?? 0, s[i * 4 + 2] ?? 0, s[i * 4 + 3] ?? 0);
    }

    ShaderEffect {
        id: fx
        visible: surf.shader
        anchors.fill: parent
        transform: Scale { origin.y: fx.height / 2; yScale: surf.flip ? -1 : 1 }
        vertexShader: Quickshell.shellPath("assets/ashura/shaders/vis.vert.qsb")
        fragmentShader: surf.shader ? Quickshell.shellPath(`assets/ashura/shaders/vis${surf.style}.frag.qsb`) : ""
        property real time: 0
        property real layers: AshuraSettings.visualizerLayers
        property real dots: AshuraSettings.visualizerDots ? 1 : 0
        property real flash: AshuraSettings.visualizerFlash ? 1 : 0
        property real travel: AshuraSettings.visualizerTravel ? 1 : 0
        property real histPhase: 0
        property real beat: AshuraSettings.visualizerBeats ? CavaFeed.beatPulse : 0
        property size res: Qt.size(width, height)
        property color c0: surf.palette[0]
        property color c1: surf.palette[1]
        property color c2: surf.palette[2]
        property color c3: surf.palette[3]
        property color c4: surf.palette[4]
        property vector4d h0: surf.hv(0)
        property vector4d h1: surf.hv(1)
        property vector4d h2: surf.hv(2)
        property vector4d h3: surf.hv(3)
        property vector4d h4: surf.hv(4)
        property vector4d h5: surf.hv(5)
        property vector4d h6: surf.hv(6)
        property vector4d h7: surf.hv(7)
        property vector4d h8: surf.hv(8)
        property vector4d h9: surf.hv(9)
        property vector4d h10: surf.hv(10)
        property vector4d h11: surf.hv(11)
        property vector4d h12: surf.hv(12)
        property vector4d h13: surf.hv(13)
        property vector4d h14: surf.hv(14)
        property vector4d h15: surf.hv(15)
        property vector4d s0: surf.sv(0)
        property vector4d s1: surf.sv(1)
        property vector4d s2: surf.sv(2)
        property vector4d s3: surf.sv(3)
        property vector4d s4: surf.sv(4)
        property vector4d s5: surf.sv(5)
        property vector4d s6: surf.sv(6)
        property vector4d s7: surf.sv(7)
        property vector4d s8: surf.sv(8)
        property vector4d s9: surf.sv(9)
        property vector4d s10: surf.sv(10)
        property vector4d s11: surf.sv(11)
        property vector4d s12: surf.sv(12)
        FrameAnimation {
            running: surf.running && surf.shader && surf.visible
            onTriggered: {
                fx.time += frameTime * AshuraSettings.visualizerMotion;
                fx.histPhase = Math.max(0, Math.min(1, (Date.now() - CavaFeed.historyStamp) / 100));
            }
        }
    }

    // ---- bars: mirrored from the middle, so the bass sits in the middle of the
    // screen, tapering down onto the edge at both ends
    Row {
        id: barRow
        visible: surf.style === "bars"
        anchors.bottom: surf.flip ? undefined : parent.bottom
        anchors.top: surf.flip ? parent.top : undefined
        anchors.horizontalCenter: parent.horizontalCenter
        height: surf.height
        spacing: 3
        readonly property real maxHeight: Math.round(surf.height * 0.68)
        readonly property var mirrored: CavaFeed.points.slice().reverse().concat(CavaFeed.points)
        readonly property real barWidth: Math.max(2, surf.width / Math.max(1, mirrored.length) - spacing)
        Repeater {
            model: barRow.visible ? barRow.mirrored.length : 0
            Rectangle {
                required property int index
                anchors.bottom: surf.flip ? undefined : parent.bottom
                anchors.top: surf.flip ? parent.top : undefined
                width: barRow.barWidth
                // cava's raw config outputs 0..1000
                readonly property real taper: Math.pow(Math.sin(Math.PI * (index + 0.5) / barRow.mirrored.length), 0.7)
                // scaled to the music's own peak; drops (CavaFeed) make them stand taller
                height: Math.max(2, Math.min(1, (barRow.mirrored[index] ?? 0) / CavaFeed.peak * (1 + (AshuraSettings.visualizerBeats ? CavaFeed.dropPulse * 0.6 : 0))) * barRow.maxHeight * taper)
                // round at the free end, square where they stand on the edge
                topLeftRadius: surf.flip ? 0 : width / 2
                topRightRadius: surf.flip ? 0 : width / 2
                bottomLeftRadius: surf.flip ? width / 2 : 0
                bottomRightRadius: surf.flip ? width / 2 : 0
                readonly property bool overWin: surf.overWindow(barRow.x + x + width / 2)
                color: overWin ? Qt.lighter(Appearance.colors.colPrimary, 1.5)   // a light tint of the wallpaper's colour over windows
                               : ColorUtils.transparentize(Appearance.colors.colPrimary, 0.15)
                Behavior on color { ColorAnimation { duration: 150 } }
                Behavior on height { NumberAnimation { duration: 60 } }
            }
        }
    }
}
