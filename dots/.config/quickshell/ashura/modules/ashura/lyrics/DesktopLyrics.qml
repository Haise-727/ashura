import qs
import qs.services
import QtQuick
import Quickshell

// Ashura: the live lyrics as the desktop shows them: LyricsView fed from Lyrics,
// placed for its style (the sticker left of the middle, clear of a desktop clock in
// the corner; the others centred), fading in and out, its fill following the song.
// Put in a window (LyricsWidget, EdgeVisualizer) and anchor its bottom.
LyricsView {
    id: view
    property bool shown: false
    x: view.sticker ? Math.round((parent?.width ?? 0) * 0.22) : Math.round(((parent?.width ?? 0) - width) / 2)
    width: implicitWidth
    height: implicitHeight
    style: Lyrics.desktopStyle
    previous: Lyrics.previous
    current: Lyrics.current
    next: Lyrics.next
    showNext: AshuraSettings.lyricsShowNext
    opacity: view.shown ? 1 : 0
    Behavior on opacity { NumberAnimation { duration: 400 } }
    FrameAnimation {
        running: view.shown
        onTriggered: view.progress = Lyrics.lineProgress()
    }
}
