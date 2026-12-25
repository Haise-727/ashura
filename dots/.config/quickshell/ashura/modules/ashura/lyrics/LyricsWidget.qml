pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura: the desktop lyrics' switch and their windows over other windows: the
// outline line's capsule beside the island, and the caption. The line on an empty
// desktop is drawn with the edge visualizer (EdgeMusic) and the tab on the music
// edge by EdgeHovers. The style is chosen in the music player's Settings tab.
// Neither window takes input (the caption fades when pointed at and lets the next
// click through).
// Toggle: `qs -c ashura ipc call lyrics toggle`.
Scope {
    id: root
    // the analyzer hears drops, which end a line that is still filling (Lyrics)
    // and mark the drop for the lyrics and the waves
    Binding {
        target: CavaFeed
        property: "wantTempo"
        value: Lyrics.playing && (Lyrics.desktopReady || (AshuraSettings.chorusMode && AshuraSettings.edgeVisualizer))
    }
    // where the song is, for every style that shows moments
    FrameAnimation {
        running: Lyrics.desktopReady && !GlobalStates.screenLocked
        onTriggered: Lyrics.tick()
    }

    readonly property bool clear: Lyrics.desktopReady && !GlobalStates.screenLocked && !GlobalStates.overviewOpen
        && !GlobalStates.musicPlayerOpen

    Variants {
        model: root.clear && Lyrics.desktopStyle === "outline" ? Quickshell.screens : []
        PanelWindow {
            id: capsuleWin
            required property var modelData
            screen: modelData
            readonly property var monitor: HyprlandData.monitors.find(m => m.name === capsuleWin.modelData.name)
            readonly property int wsId: capsuleWin.monitor?.activeWorkspace?.id ?? -1
            readonly property bool fullscreen: Hyprland.monitorFor(capsuleWin.modelData)?.activeWorkspace?.hasFullscreen ?? false
            readonly property bool windows: HyprlandData.windowList.some(w => w.workspace?.id === capsuleWin.wsId && !w.hidden)
            // the island's width right now (-1: another bar style)
            readonly property real island: GlobalStates.islands[capsuleWin.modelData.name] ?? -1
            // 1 once the bar has slid away: the capsule glides into its place
            property real away: GlobalStates.islandsTucked[capsuleWin.modelData.name] ? 1 : 0
            Behavior on away { NumberAnimation { duration: 300; easing.type: Easing.InOutCubic } }
            // beside the island; with a full bar there is no free room up there,
            // so it takes the other edge
            readonly property bool low: Config.options.bar.bottom === (capsuleWin.island >= 0)
            anchors { left: true; right: true; top: !capsuleWin.low; bottom: capsuleWin.low }
            implicitHeight: 40
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell:lyricsCapsule"
            WlrLayershell.layer: WlrLayer.Top
            mask: Region {}
            visible: holder.opacity > 0

            LyricCapsule {
                id: holder
                readonly property bool wanted: capsuleWin.windows && !capsuleWin.fullscreen && !AshuraSettings.lyricsOnTop
                    && Lyrics.phase !== ""
                    && !(Lyrics.phase === "end" && Lyrics.over > 9.3)
                readonly property real middle: (capsuleWin.width - holder.width) / 2
                readonly property real beside: Math.min(capsuleWin.width - holder.width - 8, capsuleWin.width / 2 + capsuleWin.island / 2 + 8)
                x: Math.round(capsuleWin.island < 0 ? middle : beside + (middle - beside) * capsuleWin.away)
                y: capsuleWin.low ? capsuleWin.height - height - 4 : 4
                width: implicitWidth
                height: implicitHeight
                opacity: holder.wanted ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 250 } }
            }
        }
    }

    Variants {
        model: root.clear && Lyrics.desktopStyle === "caption" ? Quickshell.screens : []
        PanelWindow {
            id: captionWin
            required property var modelData
            screen: modelData
            readonly property bool fullscreen: Hyprland.monitorFor(captionWin.modelData)?.activeWorkspace?.hasFullscreen ?? false
            readonly property bool wanted: (!captionWin.fullscreen || AshuraSettings.lyricsFullscreen) && !GlobalStates.musicBarShown
            anchors { left: true; right: true; bottom: true }
            implicitHeight: 240
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickshell:lyricsCaption"
            WlrLayershell.layer: WlrLayer.Overlay
            mask: Region { item: reach.aside || !captionWin.wanted ? nothing : reach }
            visible: holder.opacity > 0 && caption.plate.opacity > 0
            Item { id: nothing; width: 0; height: 0 }

            Item {
                id: holder
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                anchors.bottomMargin: Config.options.bar.bottom ? Appearance.sizes.barHeight + 16 : 76
                width: caption.width
                height: caption.height
                opacity: captionWin.wanted ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                CaptionPlate {
                    id: caption
                    width: implicitWidth
                    height: implicitHeight
                    opacity: reach.aside ? 0.12 : 1
                    Behavior on opacity { NumberAnimation { duration: 180 } }
                }
                SeeThrough {
                    id: reach
                    anchors.fill: parent
                    screen: captionWin.modelData
                    windowHeight: captionWin.height
                }
            }
        }
    }

    IpcHandler {
        target: "lyrics"
        function toggle(): void { Lyrics.desktopEnabled = !Lyrics.desktopEnabled; }
    }
}
