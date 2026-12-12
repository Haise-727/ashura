import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick

// Ashura: the bar's battery, the same in every bar look. A rounded battery
// body with the percentage written inside it; the charge fills the body from
// the left behind the number (the accent while charging, red when low, a soft
// ink otherwise) and a small bolt sits before the number while charging.
// Hover it (for half a second) for the battery panel; a click opens the right
// sidebar.
MouseArea {
    id: root
    readonly property bool isCharging: Battery.isCharging
    readonly property real percentage: Battery.percentage
    readonly property bool isLow: percentage <= Config.options.battery.low / 100
    readonly property color ink: Appearance.colors.colBarInk
    readonly property color fillColour: (isLow && !isCharging) ? Appearance.colors.colError
        : isCharging ? Appearance.colors.colBarAccent
        : ink

    implicitWidth: body.width + nub.width + 3
    implicitHeight: Appearance.sizes.baseBarHeight
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen

    Rectangle {
        id: body
        anchors.verticalCenter: parent.verticalCenter
        x: 1
        width: label.implicitWidth + (root.isCharging ? bolt.width : 0) + 12
        height: 17
        radius: 5.5
        color: ColorUtils.transparentize(root.ink, 0.92)
        border.width: 1.2
        border.color: ColorUtils.transparentize(root.ink, 0.45)
        Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }

        // the charge, behind the number
        Rectangle {
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 2 }
            width: Math.max(radius * 2, (parent.width - 4) * Math.max(0, Math.min(1, root.percentage)))
            radius: 3.5
            color: ColorUtils.transparentize(root.fillColour, root.isCharging || root.isLow ? 0.45 : 0.72)
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 300 } }
        }

        Row {
            anchors.centerIn: parent
            spacing: 0
            MaterialSymbol {
                id: bolt
                visible: root.isCharging
                anchors.verticalCenter: parent.verticalCenter
                text: "bolt"
                fill: 1
                iconSize: 12
                color: root.ink
            }
            StyledText {
                id: label
                anchors.verticalCenter: parent.verticalCenter
                text: Math.round(root.percentage * 100)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: root.ink
            }
        }
    }
    Rectangle { // the nub
        id: nub
        anchors { left: body.right; leftMargin: 1; verticalCenter: body.verticalCenter }
        width: 2; height: 6; radius: 1
        color: ColorUtils.transparentize(root.ink, 0.45)
    }

    BatteryPanel {
        anchorItem: root
        targetHovered: root.containsMouse
        openDelay: 500
    }
}
