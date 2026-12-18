import qs.services
import QtQuick
import Quickshell
import Quickshell.Io

// Ashura: the desktop lyrics' switch. They are drawn with the edge visualizer
// (EdgeMusic: in the wallpaper's window, or over windows with "Always on top"); the
// style is chosen in the music player's Settings tab.
// Toggle: `qs -c ashura ipc call lyrics toggle`.
Scope {
    // the analyzer hears drops, which end a line that is still filling (Lyrics)
    Binding { target: CavaFeed; property: "wantTempo"; value: Lyrics.desktopReady }
    IpcHandler {
        target: "lyrics"
        function toggle(): void { Lyrics.desktopEnabled = !Lyrics.desktopEnabled; }
    }
}
