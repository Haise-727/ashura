import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell

// Ashura: the music along the edge (and in the Settings tab's preview), as bars or as
// waves (WaveSurface). Each style has its own height. The bars: thin bars in the accent colour, mirrored from the
// middle so the bass sits in the middle of the screen, tapering down onto the edge at
// both ends. Heights are cava's bars scaled to the music's own peak (CavaFeed); a drop
// makes them stand taller. The style, how tall it stands and how wide each bar is are
// in the music player's Settings tab.
Item {
    id: surf
    property var overWindow: x => false         // is there a window behind this x? (they take a lighter colour there)
    property bool flip: false                   // hang from the top edge instead
    property bool quiet: false                  // windows are open: the waves lie lower
    property bool over: false                   // drawn over those windows
    readonly property bool waves: AshuraSettings.visualizerStyle === "waves" || AshuraSettings.visualizerStyle === "lines"

    Loader {
        active: surf.waves
        anchors { left: parent.left; right: parent.right; bottom: surf.flip ? undefined : parent.bottom; top: surf.flip ? parent.top : undefined }
        // the filled layers reach about four fifths of their item, the lines all of it
        height: (AshuraSettings.visualizerStyle === "lines" ? AshuraSettings.linesHeight : AshuraSettings.wavesHeight * 1.25) * low
        property real low: surf.quiet ? 0.65 : 1
        Behavior on low { NumberAnimation { duration: 900; easing.type: Easing.InOutSine } }
        sourceComponent: WaveSurface {
            lines: AshuraSettings.visualizerStyle === "lines"
            flip: surf.flip
            faint: surf.over && surf.quiet
        }
    }

    Row {
        id: barRow
        visible: !surf.waves
        anchors.bottom: surf.flip ? undefined : parent.bottom
        anchors.top: surf.flip ? parent.top : undefined
        anchors.horizontalCenter: parent.horizontalCenter
        height: surf.height
        spacing: 3
        // each half has as many bars as fit at the chosen thickness; each takes the
        // bar of cava that lies at its distance from the middle
        readonly property int half: Math.max(8, Math.round(surf.width / (AshuraSettings.barsThickness + spacing) / 2))
        readonly property int count: half * 2
        readonly property real barWidth: Math.max(2, surf.width / count - spacing)
        Repeater {
            model: surf.waves ? 0 : barRow.count
            Rectangle {
                required property int index
                anchors.bottom: surf.flip ? undefined : parent.bottom
                anchors.top: surf.flip ? parent.top : undefined
                width: barRow.barWidth
                // 0 in the middle .. 1 at the ends
                readonly property real far: (index < barRow.half ? barRow.half - 1 - index : index - barRow.half) / barRow.half
                readonly property real taper: Math.pow(Math.sin(Math.PI * (index + 0.5) / barRow.count), 0.7)
                // cava's raw config outputs 0..1000; scaled to the music's own peak, drops make them stand taller
                height: Math.max(2, Math.min(1, (CavaFeed.points[Math.floor(far * CavaFeed.points.length)] ?? 0) / CavaFeed.peak
                    * (1 + (AshuraSettings.barsDropBoost ? CavaFeed.dropPulse * 0.6 : 0))) * AshuraSettings.barsHeight * taper)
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
