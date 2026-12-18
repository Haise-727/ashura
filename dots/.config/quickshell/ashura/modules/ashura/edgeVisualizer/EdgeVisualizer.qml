import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland

// Ashura: the music visualizer along the bottom edge of the screen (the top edge
// when the bar is at the bottom), fading in only while something plays. Its
// style, colours and height are in the music player's Settings tab
// (VisualizerSurface draws it). The surface takes no input (empty mask), so
// clicks go to whatever is underneath. Under windows by default.
// Toggle: `qs -c ashura ipc call edgeVisualizer toggle`.
Scope {
    id: root
    property bool enabled: AshuraSettings.edgeVisualizer   // Settings, Music
    readonly property bool playing: MprisController.activePlayer?.isPlaying ?? false
    readonly property bool active: root.enabled && root.playing
    // The bar at the bottom takes the bottom edge: the visualizer hangs from the top.
    readonly property bool atTop: Config.options.bar.bottom

    Binding { target: CavaFeed; property: "wantEdge"; value: root.enabled }

    Variants {
        model: Quickshell.screens
        PanelWindow {
            id: visWin
            required property var modelData
            screen: modelData
            readonly property int strip: AshuraSettings.visualizerHeight
            // Windows on this screen's workspace that reach into the strip: where a
            // bar stands over one of them it takes another colour (bars style).
            readonly property int wsId: (HyprlandData.monitors.find(m => m.name === modelData.name)?.activeWorkspace?.id) ?? -1
            // With two or more windows the wave border takes over (Settings, Music).
            readonly property bool crowded: AshuraSettings.edgeVisualizerHideWithWindows
                && HyprlandData.windowList.filter(w => w.workspace?.id === visWin.wsId && !w.hidden).length > 1
            readonly property var winRects: HyprlandData.windowList
                .filter(w => w.workspace?.id === visWin.wsId && !w.hidden && (root.atTop
                    ? w.at[1] - (modelData.y ?? 0) < visWin.strip
                    : (w.at[1] + w.size[1]) > (modelData.height - visWin.strip)))
                .map(w => [w.at[0] - (modelData.x ?? 0), w.at[0] - (modelData.x ?? 0) + w.size[0]])
            anchors { left: true; right: true; bottom: !root.atTop; top: root.atTop }
            implicitHeight: visWin.strip
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:edgeVisualizer"
            WlrLayershell.layer: AshuraSettings.visualizerOverWindows ? WlrLayer.Top : WlrLayer.Bottom
            mask: Region {}                 // never takes input
            visible: surface.opacity > 0

            VisualizerSurface {
                id: surface
                anchors.fill: parent
                flip: root.atTop
                running: visWin.visible
                overWindow: x => AshuraSettings.visualizerOverWindows && visWin.winRects.some(r => x >= r[0] && x <= r[1])
                opacity: (root.active && !visWin.crowded) ? (surface.shader ? 1 : 0.85) : 0
                Behavior on opacity { NumberAnimation { duration: 600 } }
            }
        }
    }

    IpcHandler {
        target: "edgeVisualizer"
        function toggle(): void { root.enabled = !root.enabled; }
    }
}
