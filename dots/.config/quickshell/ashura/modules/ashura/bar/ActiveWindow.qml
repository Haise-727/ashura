import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura: the active window's name is also the search button. It shows the
// focused window's title (or "Search" on an empty workspace) next to a search
// icon, and a click opens search, so search is reachable with the mouse.
// The small line above says which app, or "cockpit · <repo>" inside the cockpit.
// In the classic bar the title types itself in on a focus change
// (TypewriterText); in the others it sits in a fixed slot and crossfades, so a
// longer or shorter title never moves the pieces beside it.
MouseArea {
    id: root
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(root.QsWindow.window?.screen)
    readonly property Toplevel activeWindow: ToplevelManager.activeToplevel

    property string activeWindowAddress: `0x${activeWindow?.HyprlandToplevel?.address}`
    property bool focusingThisMonitor: HyprlandData.activeWorkspace?.monitor == monitor?.name
    property var biggestWindow: HyprlandData.biggestWindowForWorkspace(HyprlandData.monitors[root.monitor?.id]?.activeWorkspace.id)
    readonly property bool hasWindow: (root.focusingThisMonitor && root.activeWindow?.activated && root.biggestWindow) || !!root.biggestWindow
    property bool showSearchIcon: true      // off in the newer bar styles: the title alone is the button
    property real slotWidth: 0               // > 0: a fixed slot of this width (the newer bar styles)
    readonly property bool inCockpit: (monitor?.activeWorkspace?.id ?? 0) > 100 && (monitor?.activeWorkspace?.id ?? 0) <= 110

    implicitWidth: slotWidth > 0 ? slotWidth : rowLayout.implicitWidth
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: GlobalStates.overviewOpen = !GlobalStates.overviewOpen

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4
        anchors.leftMargin: -6
        radius: Appearance.rounding.full
        color: root.containsMouse ? ColorUtils.transparentize(Appearance.colors.colBarInk, 0.92) : "transparent"
        Behavior on color { animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this) }
    }

    RowLayout {
        id: rowLayout
        anchors.fill: parent
        spacing: 8

        MaterialSymbol {
            visible: root.showSearchIcon
            Layout.alignment: Qt.AlignVCenter
            text: "search"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colBarInk
        }

        ColumnLayout {
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: -4

            StyledText {
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.inCockpit ? Appearance.colors.colBarAccent : Appearance.colors.colBarQuiet
                elide: Text.ElideRight
                text: root.inCockpit ? `cockpit · ${Cockpit.currentName || Translation.tr("no repo")}`
                    : root.focusingThisMonitor && root.activeWindow?.activated && root.biggestWindow
                        ? root.activeWindow?.appId : (root.biggestWindow?.class) ?? Translation.tr("Desktop")
            }

            readonly property string title: (root.focusingThisMonitor && root.activeWindow?.activated && root.biggestWindow
                ? root.activeWindow?.title
                : (root.biggestWindow?.title) ?? Translation.tr("Search")) ?? ""

            // Classic: the title types itself in when focus changes.
            TypewriterText {
                visible: root.slotWidth <= 0
                Layout.fillWidth: true
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colBarInk
                elide: Text.ElideRight
                target: parent.title
            }
            // The others: a fixed slot, crossfading.
            CrossfadeText {
                visible: root.slotWidth > 0
                Layout.fillWidth: true
                target: parent.title
            }
        }
    }
}
