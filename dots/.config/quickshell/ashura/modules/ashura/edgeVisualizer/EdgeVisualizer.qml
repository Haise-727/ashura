import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Ashura: the music bars along the bottom edge of the screen (the top edge when the
// bar is at the bottom), fading in only while something plays, with the desktop
// lyrics just above them (EdgeMusic draws both). Their height and thickness are in the
// music player's Settings tab. This window is over windows and holds what is set
// to "Over windows" (the bars, by default) or "Always on top" (the lyrics); the rest
// is drawn in the wallpaper's window (Background), under windows.
// Takes no input (empty mask), so clicks go to whatever is underneath.
// Toggle: `qs -c ashura ipc call edgeVisualizer toggle`.
Scope {
    id: root
    readonly property bool anyOver: (AshuraSettings.edgeVisualizer && AshuraSettings.barsOverWindows) || AshuraSettings.lyricsOnTop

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
