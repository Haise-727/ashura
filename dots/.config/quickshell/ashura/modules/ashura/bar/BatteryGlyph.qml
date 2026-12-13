import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Services.UPower
import Qt5Compat.GraphicalEffects

// A battery with its charge written through it. The number is bigger than the
// battery, so its digits run off the top and bottom; they are clipped just
// inside the outline, which stays on top, so they seem to come in from inside
// its edges. Where a digit crosses the fill it is a real hole: whatever is
// under the battery shows through (the bar, frosted or solid). Over the empty
// part of the body the digit is drawn in ink. Full is a plain full body; on the
// charger a bolt is cut through instead. Charging fills in the accent colour,
// low in the error colour.
//
// Sizes scale from `bodyHeight`: the bar uses the small default, the dashboard
// a large one.
Item {
    id: root
    property real percentage: Battery.percentage
    property bool charging: Battery.isCharging
    // on the charger, full or not (Battery.isPluggedIn is false once fully charged)
    property bool pluggedIn: !UPower.onBattery
    property bool low: Battery.isLow && !charging
    property real bodyHeight: 20
    property real bodyWidth: bodyHeight * 2.05
    property color ink: Appearance.colors.colBarInk

    readonly property bool full: Math.round(percentage * 100) >= 100   // "100" never squeezes three digits in
    readonly property bool showBolt: full && pluggedIn
    readonly property string label: Math.round(percentage * 100)
    readonly property real stroke: Math.max(1.2, bodyHeight * 0.085)
    readonly property real inset: Math.max(1.5, bodyHeight * 0.12)
    readonly property color fillColour: low ? Appearance.colors.colError
        : charging ? Appearance.colors.colBarAccent : ink

    implicitWidth: bodyWidth + nub.width + 1
    implicitHeight: bodyHeight

    Item {
        id: body
        width: root.bodyWidth
        height: root.bodyHeight
        anchors.verticalCenter: parent.verticalCenter

        // Everything inside the outline, clipped to its inner edge, so the
        // digits seem to come in from inside its top and bottom.
        Item {
            id: inner
            x: root.stroke
            y: root.stroke
            width: body.width - root.stroke * 2
            height: body.height - root.stroke * 2
            clip: true

            // The charge, with the mark punched out of it.
            Item {
                id: art
                anchors.fill: parent
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: cut
                    invert: true
                }
                Rectangle {
                    id: fill
                    readonly property real gap: root.inset - root.stroke
                    x: gap
                    y: gap
                    height: parent.height - gap * 2
                    width: (parent.width - gap * 2) * (root.full ? 1 : Math.max(0.04, Math.min(1, root.percentage)))
                    radius: Math.max(1, root.bodyHeight * 0.3 - root.inset)
                    color: root.fillColour
                    Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                    Behavior on color { ColorAnimation { duration: 300 } }
                }
            }
            // the mask: the mark (it cuts the holes; below it is also drawn
            // in ink over the empty part)
            BatteryMark {
                id: cut
                width: inner.width
                height: inner.height
                label: root.label
                showNumber: !root.full
                showBolt: root.showBolt
                size: root.bodyHeight
                visible: false
                layer.enabled: true
            }
            // Over the empty part the mark is drawn in ink (there is no fill
            // there to cut it from).
            Item {
                x: fill.x + fill.width
                width: Math.max(0, inner.width - x)
                height: inner.height
                clip: true
                BatteryMark {
                    x: -parent.x
                    width: inner.width
                    height: inner.height
                    label: root.label
                    showNumber: !root.full
                    showBolt: root.showBolt
                    size: root.bodyHeight
                    colour: root.ink
                }
            }
        }

        // The outline, last: on top of the digits, never cut by them.
        Rectangle {
            anchors.fill: parent
            radius: root.bodyHeight * 0.3
            color: "transparent"
            border.width: root.stroke
            border.color: ColorUtils.transparentize(root.ink, 0.4)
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
