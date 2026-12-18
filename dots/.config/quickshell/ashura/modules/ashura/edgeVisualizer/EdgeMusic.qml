import qs
import qs.services
import qs.modules.common
import qs.modules.ashura.lyrics
import Qt5Compat.GraphicalEffects
import QtQuick
import Quickshell

// Ashura: the music along the bottom edge of one screen: the visualizer strip (the
// top edge when the bar is at the bottom) and the desktop lyrics above it, the
// waves rising behind the words. Fills a full-screen window:
//   over: false  in the wallpaper's own window (Background), so it is always above
//                the picture and under windows; two windows on the same layer
//                change order whenever one comes back, which hid the strip or put
//                the lyrics behind the waves
//   over: true   in EdgeVisualizer's window over windows, for the parts switched
//                to "Over windows" / "Always on top"
Item {
    id: edge
    required property var screen
    property bool over: false
    readonly property bool atTop: Config.options.bar.bottom
    readonly property int strip: AshuraSettings.visualizerHeight
    readonly property bool visualizerHere: AshuraSettings.edgeVisualizer && AshuraSettings.visualizerOverWindows === edge.over
    readonly property bool lyricsHere: AshuraSettings.lyricsOnTop === edge.over
    readonly property bool playing: MprisController.activePlayer?.isPlaying ?? false
    readonly property bool anything: surface.opacity > 0 || lyrics.opacity > 0

    // Windows on this screen's workspace that reach into the strip: where a bar stands
    // over one of them it takes another colour (bars style, over windows).
    readonly property int wsId: (HyprlandData.monitors.find(m => m.name === edge.screen?.name)?.activeWorkspace?.id) ?? -1
    // With two or more windows the wave border takes over (Settings, Music).
    readonly property bool crowded: AshuraSettings.edgeVisualizerHideWithWindows
        && HyprlandData.windowList.filter(w => w.workspace?.id === edge.wsId && !w.hidden).length > 1
    readonly property var winRects: HyprlandData.windowList
        .filter(w => w.workspace?.id === edge.wsId && !w.hidden && (edge.atTop
            ? w.at[1] - (edge.screen?.y ?? 0) < edge.strip
            : (w.at[1] + w.size[1]) > ((edge.screen?.height ?? 0) - edge.strip)))
        .map(w => [w.at[0] - (edge.screen?.x ?? 0), w.at[0] - (edge.screen?.x ?? 0) + w.size[0]])

    VisualizerSurface {
        id: surface
        anchors { left: parent.left; right: parent.right; bottom: edge.atTop ? undefined : parent.bottom; top: edge.atTop ? parent.top : undefined }
        height: edge.strip
        flip: edge.atTop
        running: opacity > 0
        overWindow: x => edge.over && edge.winRects.some(r => x >= r[0] && x <= r[1])
        opacity: edge.visualizerHere && edge.playing && !edge.crowded && !GlobalStates.screenLocked ? (surface.shader ? 1 : 0.85) : 0
        Behavior on opacity { NumberAnimation { duration: 600 } }
    }

    // The white flash on beats (Settings, off by default): a round glow from the middle
    // of the edge, drawn here and not in the shaders so it is not cut off at the strip
    RadialGradient {
        visible: AshuraSettings.visualizerFlash && surface.opacity > 0
        width: Math.min(edge.width * 0.5, 720)
        height: width
        x: (edge.width - width) / 2
        y: edge.atTop ? -height / 2 : edge.height - height / 2
        opacity: Math.min(0.55, CavaFeed.beatPulse * 0.55) * surface.opacity
        gradient: Gradient {
            GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 1) }
            GradientStop { position: 0.45; color: Qt.rgba(1, 1, 1, 0.25) }
            GradientStop { position: 1.0; color: Qt.rgba(1, 1, 1, 0) }
        }
    }

    // over the waves; with the strip at the top, clear of the bar at the bottom
    DesktopLyrics {
        id: lyrics
        anchors.bottom: parent.bottom
        anchors.bottomMargin: edge.atTop || !AshuraSettings.edgeVisualizer ? 70 : Math.round(edge.strip * 0.45) + 8
        shown: edge.lyricsHere && Lyrics.desktopReady && !GlobalStates.screenLocked
    }
}
