import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick

// Ashura: the bar's battery, the same in every bar look: a BatteryGlyph (the
// charge written into the battery). Hover it for a moment for the battery
// panel; a click opens the right sidebar.
MouseArea {
    id: root
    implicitWidth: glyph.implicitWidth + 2
    implicitHeight: Appearance.sizes.baseBarHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen

    BatteryGlyph {
        id: glyph
        anchors.centerIn: parent
    }

    BatteryPanel {
        anchorItem: root
        // not while the dashboard is out (crossing the island's battery on the
        // way down to it opened this panel beside the dashboard)
        targetHovered: root.containsMouse && !GlobalStates.dashboardOpen
        openDelay: 300
    }
}
