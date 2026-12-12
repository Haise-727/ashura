import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Services.UPower

// A battery drawn with its charge written into it. The body fills from the
// left in solid ink; the percentage is one thick number in the middle, and
// where the fill passes behind it the number is cut out of the fill (drawn in
// the hole colour), so number and battery read as one shape. Full (100%) is a
// plain full body, or a bolt cut out of it while plugged in. Charging fills in
// the accent colour, low in the error colour.
//
// Sizes scale together from `bodyHeight`: the bar uses the small default, the
// dashboard a large one.
Item {
    id: root
    property real percentage: Battery.percentage
    property bool charging: Battery.isCharging
    // on the charger, full or not (Battery.isPluggedIn is false once fully charged)
    property bool pluggedIn: !UPower.onBattery
    property bool low: Battery.isLow && !charging
    property real bodyHeight: 17
    property real bodyWidth: bodyHeight * 1.9
    property color ink: Appearance.colors.colBarInk
    property color hole: Appearance.colors.colBarSurface    // the colour the number is cut out in

    readonly property bool full: percentage >= 0.995
    readonly property real stroke: Math.max(1.2, bodyHeight * 0.085)
    readonly property real inset: Math.max(1.5, bodyHeight * 0.12)
    readonly property color fillColour: low ? Appearance.colors.colError
        : charging ? Appearance.colors.colBarAccent : ink
    readonly property color cutColour: low ? Appearance.colors.colOnError
        : charging ? Appearance.m3colors.m3onPrimary : hole

    implicitWidth: bodyWidth + nub.width + 1
    implicitHeight: bodyHeight

    Rectangle {
        id: body
        width: root.bodyWidth
        height: root.bodyHeight
        anchors.verticalCenter: parent.verticalCenter
        radius: root.bodyHeight * 0.3
        color: "transparent"
        border.width: root.stroke
        border.color: ColorUtils.transparentize(root.ink, 0.4)

        // The number over the empty part, in ink.
        StyledText {
            id: number
            visible: !root.full
            anchors.centerIn: parent
            anchors.verticalCenterOffset: 0.5
            text: Math.round(root.percentage * 100)
            font.pixelSize: root.bodyHeight * 0.72
            font.weight: Font.Black
            color: root.ink
        }

        // The charge. It clips a second copy of the number drawn in the hole
        // colour, exactly over the first, so the fill looks punched out.
        Rectangle {
            id: fill
            x: root.inset
            y: root.inset
            height: parent.height - root.inset * 2
            width: (parent.width - root.inset * 2) * (root.full ? 1 : Math.max(0.04, Math.min(1, root.percentage)))
            radius: Math.max(1, body.radius - root.inset)
            color: root.fillColour
            clip: true
            Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
            Behavior on color { ColorAnimation { duration: 300 } }

            StyledText {
                visible: !root.full
                x: number.x - fill.x
                y: number.y - fill.y
                text: number.text
                font: number.font
                color: root.cutColour
            }
            MaterialSymbol {
                visible: root.full && root.pluggedIn
                anchors.centerIn: parent
                text: "bolt"
                fill: 1
                iconSize: root.bodyHeight * 0.85
                color: root.cutColour
            }
        }
    }
    Rectangle {
        id: nub
        anchors { left: body.right; leftMargin: 1; verticalCenter: body.verticalCenter }
        width: Math.max(2, root.bodyHeight * 0.13)
        height: root.bodyHeight * 0.4
        radius: width / 2
        color: root.charging ? Appearance.colors.colBarAccent : ColorUtils.transparentize(root.ink, 0.4)
    }
}
