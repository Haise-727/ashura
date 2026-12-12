import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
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
    readonly property real pitch: boxes ? 26 : 11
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
                // the box (boxes mode)
                Rectangle {
                    visible: root.boxes
                    anchors.centerIn: parent
                    width: 22
                    height: 22
                    radius: 7
                    color: cell.active ? Appearance.colors.colBarAccent
                        : ColorUtils.transparentize(Appearance.colors.colBarInk, cell.hovered ? 0.8 : cell.occupied ? 0.88 : 0.95)
                    Behavior on color { ColorAnimation { duration: 150 } }
                    readonly property var win: wsModel.biggestWindow[cell.index] ?? null
                    Image {
                        visible: parent.win !== null
                        anchors.centerIn: parent
                        width: 15
                        height: 15
                        sourceSize: Qt.size(30, 30)
                        source: parent.win ? Quickshell.iconPath(AppSearch.guessIcon(parent.win.class), "image-missing") : ""
                    }
                    Rectangle { // an empty workspace: a dot
                        visible: parent.win === null
                        anchors.centerIn: parent
                        width: 4; height: 4; radius: 2
                        color: cell.active ? Appearance.colors.colOnPrimary : Appearance.colors.colBarQuiet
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
