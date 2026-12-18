import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Ashura: synced lyrics on the desktop, low on the screen, only while something
// plays and synced lyrics were found (Lyrics). The style is chosen in the music
// player's Settings tab (LyricsView draws it): over the edge visualizer's waves
// by default, under windows unless "Always on top" is on.
// Toggle: `qs -c ashura ipc call lyrics toggle`.
Scope {
    id: root
    property bool enabled: true
    readonly property string style: AshuraSettings.lyricsStyle
    readonly property bool show: root.enabled && root.style !== "off" && Lyrics.playing && Lyrics.status === "found" && Lyrics.current.length > 0
    // The visualizer has the bottom edge unless the bar is down there
    readonly property bool overWaves: !Config.options.bar.bottom && AshuraSettings.edgeVisualizer

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: lyricsWin
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; bottom: true }
            // the waves rise behind the words; the first style stays clear of them
            margins.bottom: root.style !== "lines" && root.overWaves ? Math.round(AshuraSettings.visualizerHeight * 0.45) + 8 : 70
            implicitHeight: view.implicitHeight + 24
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:lyrics"
            WlrLayershell.layer: AshuraSettings.lyricsOnTop ? WlrLayer.Top : WlrLayer.Bottom
            mask: Region {}
            visible: view.opacity > 0

            LyricsView {
                id: view
                anchors.bottom: parent.bottom
                anchors.bottomMargin: 8
                // the sticker stands left of the middle, clear of a desktop clock in the corner
                x: view.sticker ? Math.round(lyricsWin.width * 0.22) : Math.round((lyricsWin.width - width) / 2)
                width: implicitWidth
                height: implicitHeight
                style: root.style
                previous: Lyrics.previous
                current: Lyrics.current
                next: Lyrics.next
                showNext: AshuraSettings.lyricsShowNext
                opacity: root.show ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400 } }
                FrameAnimation {
                    running: root.show && root.style !== "lines"
                    onTriggered: view.progress = Lyrics.lineProgress()
                }
            }
        }
    }

    IpcHandler {
        target: "lyrics"
        function toggle(): void { root.enabled = !root.enabled; }
    }
}
