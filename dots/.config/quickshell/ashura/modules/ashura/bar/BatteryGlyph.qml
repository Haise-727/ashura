import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// A plain battery the size of the bar's icons: an outline that fills to the
// charge (the accent while charging, red when low, ink otherwise).
Item {
    id: root
    property real percentage: Battery.percentage
    property bool charging: Battery.isCharging
    property bool low: Battery.isLow && !charging
    property color ink: Appearance.colors.colBarInk

    readonly property color fillColour: low ? Appearance.colors.colError
        : charging ? Appearance.colors.colBarAccent : ink

    implicitWidth: body.width + nub.width + 1
    implicitHeight: body.height

    Rectangle {
        id: body
        width: 24
        height: 13
        anchors.verticalCenter: parent.verticalCenter
        radius: 3.5
        color: "transparent"
        border.width: 1.5
        border.color: ColorUtils.transparentize(root.ink, 0.25)

        Rectangle { // the charge
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: 2.5 }
            width: Math.max(2, (parent.width - 5) * Math.max(0, Math.min(1, root.percentage)))
            radius: 1.5
            color: root.fillColour
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 300 } }
        }
    }
    Rectangle {
        id: nub
        anchors { left: body.right; leftMargin: 1; verticalCenter: body.verticalCenter }
        width: 2
        height: 5
        radius: 1
        color: ColorUtils.transparentize(root.ink, 0.25)
    }
}
