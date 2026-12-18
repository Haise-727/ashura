import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Ashura: the music visualizer along the bottom edge of the screen (the top edge
// when the bar is at the bottom), fading in only while something plays, and the
// desktop lyrics over it (EdgeMusic draws both). Its style, colours and height are
// in the music player's Settings tab. Under windows (the default) it is drawn in the
// wallpaper's window (Background); this window over windows only holds what is
// switched to "Over windows" (the visualizer) or "Always on top" (the lyrics).
// Takes no input (empty mask), so clicks go to whatever is underneath.
// Toggle: `qs -c ashura ipc call edgeVisualizer toggle`.
Scope {
    id: root
    readonly property bool anyOver: (AshuraSettings.edgeVisualizer && AshuraSettings.visualizerOverWindows) || AshuraSettings.lyricsOnTop

    Binding { target: CavaFeed; property: "wantEdge"; value: AshuraSettings.edgeVisualizer }

    Variants {
        model: root.anyOver ? Quickshell.screens : []
        PanelWindow {
            id: overWin
            required property var modelData
            screen: modelData
            anchors { left: true; right: true; top: true; bottom: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell:edgeVisualizer"
            WlrLayershell.layer: WlrLayer.Top
            mask: Region {}                 // never takes input
            visible: music.anything

            EdgeMusic {
                id: music
                anchors.fill: parent
                screen: overWin.modelData
                over: true
            }
        }
    }

    IpcHandler {
        target: "edgeVisualizer"
        function toggle(): void { AshuraSettings.edgeVisualizer = !AshuraSettings.edgeVisualizer; }
    }
}
