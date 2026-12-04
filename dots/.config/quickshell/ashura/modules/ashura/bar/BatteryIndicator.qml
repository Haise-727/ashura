import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Layouts

// Ashura: the bar's battery. A small battery outline that fills to the
// charge (red when low, the accent while charging, with a bolt), and the
// percentage beside it. Hover it for the battery panel.
MouseArea {
    id: root
    readonly property bool isCharging: Battery.isCharging
    readonly property real percentage: Battery.percentage
    readonly property bool isLow: percentage <= Config.options.battery.low / 100
    readonly property color ink: Appearance.colors.colOnLayer0
    readonly property color fillColour: (isLow && !isCharging) ? Appearance.colors.colError
        : isCharging ? Appearance.colors.colPrimary : ink

    implicitWidth: row.implicitWidth + 4
    implicitHeight: Appearance.sizes.barHeight
    hoverEnabled: true

    RowLayout {
        id: row
        anchors.centerIn: parent
        spacing: 5

        // The battery shape
        Item {
            implicitWidth: 25
            implicitHeight: 13
            Rectangle {
                id: shell
                anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                width: 22
                radius: 3.5
                color: "transparent"
                border.width: 1.5
                border.color: root.ink
                opacity: 0.85
            }
            Rectangle { // the nub
                anchors { left: shell.right; leftMargin: 1; verticalCenter: parent.verticalCenter }
                width: 2; height: 5; radius: 1
                color: root.ink
                opacity: 0.85
            }
            Rectangle { // the charge
                anchors { left: shell.left; top: shell.top; bottom: shell.bottom; margins: 3 }
                width: Math.max(2, (shell.width - 6) * root.percentage)
                radius: 1.5
                color: root.fillColour
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            }
            MaterialSymbol {
                visible: root.isCharging
                anchors.centerIn: shell
                text: "bolt"
                fill: 1
                iconSize: 15
                color: Appearance.colors.colLayer0
                style: Text.Outline
                styleColor: root.fillColour
            }
        }
        StyledText {
            text: Math.round(root.percentage * 100)
            font.pixelSize: Appearance.font.pixelSize.small
            font.weight: Font.DemiBold
            color: (root.isLow && !root.isCharging) ? Appearance.colors.colError : root.ink
        }
    }

    BatteryPanel {
        anchorItem: root
        targetHovered: root.containsMouse
    }
}
