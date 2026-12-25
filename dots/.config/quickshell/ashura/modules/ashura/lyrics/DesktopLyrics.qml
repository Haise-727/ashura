import qs
import qs.services
import QtQuick
import Quickshell

// Ashura: the live lyrics as the desktop shows them: LyricsView fed from Lyrics,
// placed for its style (the sticker left of the middle, clear of a desktop clock in
// the corner; the others centred), fading in and out, its fill following the song, and
// a bouncing note instead of the words while nobody sings.
// Put in a window (the wallpaper's, via EdgeMusic) and anchor its bottom.
LyricsView {
    id: view
    property bool shown: false          // there are timed lyrics to follow
    property real see: 1                // under 1: pointed at, over windows
    x: view.sticker ? Math.round((parent?.width ?? 0) * 0.22) : Math.round(((parent?.width ?? 0) - width) / 2)
    width: implicitWidth
    height: implicitHeight
    style: Lyrics.desktopStyle
    previous: Lyrics.previous
    current: Lyrics.current
    next: Lyrics.next
    showNext: AshuraSettings.lyricsShowNext
    opacity: view.shown && (Lyrics.current.length > 0 || view.interlude) ? view.see : 0
    Behavior on opacity { NumberAnimation { duration: 400 } }
    FrameAnimation {
        running: view.shown
        onTriggered: {
            Lyrics.follow();
            view.progress = Lyrics.lineProgress();
            view.interlude = Lyrics.isInterlude();
        }
    }
}
