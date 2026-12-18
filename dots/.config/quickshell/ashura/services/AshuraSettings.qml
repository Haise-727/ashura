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
    // The edge visualizer's look and the desktop lyrics (the music player's Settings tab)
    property alias visualizerStyle: adapter.visualizerStyle
    property alias visualizerColours: adapter.visualizerColours
    property alias visualizerHeight: adapter.visualizerHeight
    property alias visualizerLayers: adapter.visualizerLayers
    property alias visualizerMotion: adapter.visualizerMotion
    property alias visualizerDots: adapter.visualizerDots
    property alias visualizerBeats: adapter.visualizerBeats
    property alias visualizerFlash: adapter.visualizerFlash
    property alias visualizerTravel: adapter.visualizerTravel
    property alias visualizerOverWindows: adapter.visualizerOverWindows
    property alias lyricsStyle: adapter.lyricsStyle
    property alias lyricsOffset: adapter.lyricsOffset
    property alias lyricsShowNext: adapter.lyricsShowNext
    property alias lyricsOnTop: adapter.lyricsOnTop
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
            property string visualizerStyle: "ripple"            // ripple, dunes, threads or bars (the thin bars)
            property string visualizerColours: "wallpaper"       // wallpaper (its most vivid colours), accent or white
            property int visualizerHeight: 72                    // px of the strip at the edge
            property int visualizerLayers: 4                     // ripple layers; threads draws twice as many strings
            property real visualizerMotion: 1.0                  // speed of the waves, 0.4 .. 1.8
            property bool visualizerDots: true                   // halftone dots in the ripple's bands
            property bool visualizerBeats: true                  // drops surge (ripple) and tighten (threads)
            property bool visualizerFlash: false                 // a white flash from the middle on each beat
            property bool visualizerTravel: true                 // the music rolls out from the middle (off: a spectrum)
            property bool visualizerOverWindows: false           // drawn over windows, not under them
            property string lyricsStyle: "ride"                  // ride (karaoke over the waves) or sticker, or off ("lines" reads as ride)
            property real lyricsOffset: 0.0                      // seconds; + shows each line later
            property bool lyricsShowNext: true
            property bool lyricsOnTop: false                     // over windows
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
