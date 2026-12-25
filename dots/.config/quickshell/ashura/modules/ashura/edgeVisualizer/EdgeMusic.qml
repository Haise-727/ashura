import qs
import qs.services
import qs.modules.common
import qs.modules.ashura.lyrics
import QtQuick
import Quickshell

// Ashura: the music along the bottom edge of one screen: the bars (the top edge when
// the bar is at the bottom) and the desktop lyrics just above their tallest height
// (ride and sticker, and the outline line while no window is open).
// Fills a full-screen window:
//   over: false  in the wallpaper's own window (Background), under windows. The
//                lyrics live here by default: two windows on the same layer change
//                order whenever one comes back, which put them behind the music
//   over: true   in EdgeVisualizer's window over windows, for the parts switched
//                to "Over windows" (the bars, by default; the lyrics if asked)
Item {
    id: edge
    required property var screen
    property bool over: false
    readonly property bool atTop: Config.options.bar.bottom
    readonly property int strip: AshuraSettings.edgeHeight
    readonly property bool barsHere: AshuraSettings.edgeVisualizer && AshuraSettings.barsOverWindows === edge.over
    readonly property bool lyricsHere: AshuraSettings.lyricsOnTop === edge.over
    readonly property bool playing: MprisController.activePlayer?.isPlaying ?? false
    readonly property bool anything: surface.opacity > 0 || lyrics.opacity > 0 || lineHolder.opacity > 0
    // over windows the words step aside when pointed at; the window takes input
    // only there, and only until then
    readonly property Item reach: pointed
    readonly property bool touchable: edge.over && pointed.visible && !pointed.aside
    readonly property bool windowsHere: HyprlandData.windowList.some(w => w.workspace?.id === edge.wsId && !w.hidden)
    // the lyrics stand above the tallest the bars get; with the bars at the top
    // (the bar is at the bottom) they clear that bar instead
    readonly property real lyricsFloor: edge.atTop || !AshuraSettings.edgeVisualizer ? 70 : edge.strip + 14

    // Windows on this screen's workspace that reach into the strip: where a bar stands
    // over one of them it takes another colour.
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
        over: edge.over
        quiet: edge.windowsHere
        overWindow: x => edge.over && edge.winRects.some(r => x >= r[0] && x <= r[1])
        opacity: edge.barsHere && edge.playing && !edge.crowded && !GlobalStates.screenLocked ? 0.85 : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 600 } }
    }

    DesktopLyrics {
        id: lyrics
        anchors.bottom: parent.bottom
        anchors.bottomMargin: edge.lyricsFloor - lyrics.pad
        shown: edge.lyricsHere && Lyrics.desktopReady && Lyrics.playing && !GlobalStates.screenLocked
            && (Lyrics.desktopStyle === "ride" || Lyrics.desktopStyle === "sticker")
        see: pointed.aside ? 0.12 : 1
        visible: opacity > 0
    }

    // The outline line has the empty desktop; with windows its capsule takes over
    // (LyricsWidget), unless the lyrics are set to show over windows.
    Item {
        id: lineHolder
        readonly property bool wanted: edge.lyricsHere && Lyrics.desktopStyle === "outline" && Lyrics.desktopReady
            && (edge.over ? !GlobalStates.musicBarShown : !edge.windowsHere) && !GlobalStates.screenLocked && Lyrics.phase !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: edge.lyricsFloor
        width: line.implicitWidth
        height: line.implicitHeight
        opacity: lineHolder.wanted ? (pointed.aside ? 0.12 : 1) : 0
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 300 } }
        OutlineLyrics {
            id: line
            anchors.fill: parent
            maxWidth: Math.round(edge.width * 0.7)
            onWindows: edge.over && edge.windowsHere
        }
    }

    // the box round whichever words are on show
    SeeThrough {
        id: pointed
        screen: edge.screen
        readonly property bool onLine: lineHolder.wanted
        visible: edge.over && (pointed.onLine || (lyrics.shown && lyrics.visible))
        x: pointed.onLine ? Math.round((edge.width - pointed.width) / 2) : lyrics.x + lyrics.padX
        y: pointed.onLine ? lineHolder.y : lyrics.y + lyrics.pad
        width: pointed.onLine ? line.inkWidth + 16 : Math.max(0, lyrics.width - 2 * lyrics.padX)
        height: pointed.onLine ? lineHolder.height : Math.max(0, lyrics.height - 2 * lyrics.pad)
    }
}
