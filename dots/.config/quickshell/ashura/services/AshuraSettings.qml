pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura's own settings (~/.config/ashura/settings.json; its own file because
 * the main config loader drops keys it does not know). Edited in Settings.
 */
Singleton {
    id: root
    property alias edgeVisualizer: adapter.edgeVisualizer
    property alias edgeVisualizerHideWithWindows: adapter.edgeVisualizerHideWithWindows
    property alias waveBorder: adapter.waveBorder
    // The bars along the edge and the desktop lyrics (the music player's Settings tab)
    property alias visualizerStyle: adapter.visualizerStyle
    property alias barsHeight: adapter.barsHeight
    property alias wavesHeight: adapter.wavesHeight
    property alias linesHeight: adapter.linesHeight
    // how tall the chosen style stands, in px
    readonly property int edgeHeight: adapter.visualizerStyle === "waves" ? adapter.wavesHeight
        : adapter.visualizerStyle === "lines" ? adapter.linesHeight : adapter.barsHeight
    property alias barsThickness: adapter.barsThickness
    property alias barsDropBoost: adapter.barsDropBoost
    property alias barsOverWindows: adapter.barsOverWindows
    // The music bar and the full player
    property alias titleStyle: adapter.titleStyle
    property alias queueClock: adapter.queueClock
    property alias lyricsStyle: adapter.lyricsStyle
    property alias lyricsOffset: adapter.lyricsOffset
    property alias lyricsShowNext: adapter.lyricsShowNext
    property alias lyricsOnTop: adapter.lyricsOnTop
    property alias lyricsFullscreen: adapter.lyricsFullscreen
    property alias chorusMode: adapter.chorusMode
    // Edge panels (EdgeHovers)
    property alias edgeRight: adapter.edgeRight
    property alias edgeLeft: adapter.edgeLeft
    property alias edgeBottom: adapter.edgeBottom
    property alias edgeOsd: adapter.edgeOsd
    // Desktop clock (DesktopClock)
    property alias clockEnabled: adapter.clockEnabled
    property alias clockSize: adapter.clockSize
    property alias clockPlacement: adapter.clockPlacement
    property alias clock24h: adapter.clock24h
    property alias clockShowDate: adapter.clockShowDate
    // Dashboard (DashboardPanel)
    property alias dashboardGif: adapter.dashboardGif
    property alias dashboardBongoCat: adapter.dashboardBongoCat
    function load() {}

    FileView {
        path: `${FileUtils.trimFileProtocol(Directories.home)}/.config/ashura/settings.json`
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: adapter
            property bool edgeVisualizer: true                   // the bars along the bottom edge
            property bool edgeVisualizerHideWithWindows: true    // off with 2+ windows (the wave border shows then)
            property bool waveBorder: true                       // the wave round the focused window
            property string visualizerStyle: "bars"              // bars, waves (filled, slow) or lines
            property int barsHeight: 46                          // px: how tall the bars stand at most
            property int wavesHeight: 110                        // px: how tall the filled waves stand at most
            property int linesHeight: 130                        // px: the lines, from their lowest to their highest
            property int barsThickness: 16                       // px: how wide each bar is (they fill the width)
            property bool barsDropBoost: true                    // stand taller on a drop
            property bool barsOverWindows: true                  // drawn over windows, not under them
            property string titleStyle: "outline"                // the title slider's letters: outline or glass
            property bool queueClock: true                       // the queue on a clock in the full player
            property string lyricsStyle: "outline"               // outline, caption, edge (on the music edge), ride, sticker, or off ("lines" reads as ride)
            property real lyricsOffset: 0.0                      // seconds; + shows each line later
            property bool lyricsShowNext: true
            property bool lyricsOnTop: false                     // over windows (outline, ride and sticker)
            property bool lyricsFullscreen: true                 // the caption shows over fullscreen windows too
            property bool chorusMode: true                       // the lyrics and the waves answer a chorus and a beat drop, calmly
            property bool edgeRight: true                        // right edge: volume and brightness sliders
            property bool edgeLeft: true                         // left edge: the left sidebar
            property bool edgeBottom: true                       // bottom edge: the music bar
            property bool edgeOsd: true                          // show the sliders when volume or brightness changes
            property bool clockEnabled: true
            property int clockSize: 96                           // px, the time; the date is ~18% of it
            property string clockPlacement: "auto"               // auto (quietest corner) or top-left, top-right, bottom-left, bottom-right
            property bool clock24h: true
            property bool clockShowDate: true
            property string dashboardGif: ""                     // empty: the bundled gif
            property bool dashboardBongoCat: true                // the cat that plays along with music
        }
    }
}
