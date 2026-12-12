import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Hyprland

// The workspaces as thin ticks: the active one is taller and in the accent
// colour, an occupied one is in ink, an empty one is short and quiet. No
// numbers, no icons. With `boxes` (the island under the pointer) each tick is
// a small box instead, easy to hit, holding the app icon of its biggest
// window. Click to go there, scroll to step, right click for the overview.
MouseArea {
    id: root
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.QsWindow.window?.screen)
    WorkspaceModel {
        id: wsModel
        monitor: root.monitor
    }
    property bool boxes: false
    readonly property real pitch: boxes ? 28 : 11
    readonly property int activeIndex: (wsModel.activeWorkspace - 1) % wsModel.shownCount

    implicitWidth: wsModel.shownCount * pitch
    implicitHeight: Appearance.sizes.baseBarHeight
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton | Qt.RightButton

    onPressed: mouse => {
        if (mouse.button === Qt.RightButton) {
            GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
            return;
        }
        const i = Math.max(0, Math.min(wsModel.shownCount - 1, Math.floor(mouse.x / root.pitch)));
        Hyprland.dispatch(`hl.dsp.focus({workspace = ${wsModel.getWorkspaceIdAt(i)}})`);
    }
    onWheel: event => {
        Hyprland.dispatch(`hl.dsp.focus({workspace = "${event.angleDelta.y < 0 ? "r+1" : "r-1"}"})`);
    }

    Row {
        anchors.verticalCenter: parent.verticalCenter
        Repeater {
            model: wsModel.shownCount
            delegate: Item {
                id: cell
                required property int index
                readonly property bool active: index === root.activeIndex
                readonly property bool occupied: wsModel.occupied[index] ?? false
                readonly property bool hovered: root.containsMouse && Math.floor(root.mouseX / root.pitch) === index
                width: root.pitch
                height: root.height
                // boxes mode: a circle per workspace, with the app icon of its
                // biggest window tinted the way the classic workspaces tint
                // theirs, or the workspace's number when it has none
                Rectangle {
                    id: circle
                    visible: root.boxes
                    anchors.centerIn: parent
                    width: 24
                    height: 24
                    radius: 12
                    color: cell.active ? Appearance.colors.colBarAccent
                        : ColorUtils.transparentize(Appearance.colors.colBarInk, cell.hovered ? 0.8 : cell.occupied ? 0.88 : 0.94)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    readonly property var win: wsModel.biggestWindow[cell.index] ?? null

                    AppIcon {
                        id: appIcon
                        anchors.centerIn: parent
                        visible: false          // drawn by the colorizer below
                        implicitSize: 16
                        source: circle.win ? Quickshell.iconPath(AppSearch.guessIcon(circle.win.class), "image-missing") : ""
                    }
                    Circle {
                        id: iconMask
                        visible: false
                        layer.enabled: true
                        diameter: appIcon.implicitSize
                    }
                    Loader {
                        active: circle.visible && circle.win !== null
                        anchors.fill: appIcon
                        sourceComponent: Colorizer {
                            implicitWidth: appIcon.implicitWidth
                            implicitHeight: appIcon.implicitHeight
                            source: appIcon
                            colorizationColor: cell.active ? Appearance.m3colors.m3onPrimary : Appearance.colors.colBarInk
                            colorization: Config.options.bar.workspaces.monochromeIcons ? 0.8 : 0.5
                            brightness: 0
                            maskEnabled: true
                            maskSource: iconMask
                        }
                    }
                    StyledText {
                        visible: circle.win === null
                        anchors.centerIn: parent
                        text: wsModel.getWorkspaceIdAt(cell.index)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        font.weight: cell.active ? Font.Bold : Font.Medium
                        color: cell.active ? Appearance.m3colors.m3onPrimary : Appearance.colors.colBarQuiet
                    }
                }
                Rectangle {
                    visible: !root.boxes
                    anchors.centerIn: parent
                    width: 3
                    radius: 1.5
                    height: cell.active ? 22 : cell.occupied ? 14 : 8
                    color: cell.active ? Appearance.colors.colBarAccent
                        : cell.occupied ? Appearance.colors.colBarInk : Appearance.colors.colBarQuiet
                    // an empty tick is quieter still; the one under the pointer lifts
                    opacity: cell.active || cell.occupied || cell.hovered ? 1 : 0.55
                    Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 180 } }
                    Behavior on opacity { NumberAnimation { duration: 150 } }
                }
            }
        }
    }
}
