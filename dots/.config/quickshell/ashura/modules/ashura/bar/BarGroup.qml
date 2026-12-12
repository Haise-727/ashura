import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property bool vertical: false
    property real padding: 5
    // True while the bar must not be see-through (BarFill).
    property bool solid: false
    // No layer of its own, even in the classic bar (a group used only for layout).
    property bool plain: false
    // The visible body (for the dashboard, which grows out of the clock pill).
    readonly property Item pill: background
    implicitWidth: vertical ? Appearance.sizes.baseVerticalBarWidth : (gridLayout.implicitWidth + padding * 2)
    implicitHeight: vertical ? (gridLayout.implicitHeight + padding * 2) : Appearance.sizes.baseBarHeight
    default property alias items: gridLayout.children

    Rectangle {
        id: background
        anchors {
            fill: parent
            topMargin: root.vertical ? 0 : 4
            bottomMargin: root.vertical ? 0 : 4
            leftMargin: root.vertical ? 4 : 0
            rightMargin: root.vertical ? 4 : 0
        }
        // Ashura: by bar style (Config bar.style). "classic" gives a group its
        // own layer; "outline" a pill (a BarFill with a thin line); the
        // others none.
        readonly property string barStyle: Config.options.bar.style
        readonly property bool outlined: barStyle === "outline"
        color: root.plain || Config.options?.bar.borderless ? "transparent"
            : barStyle === "classic" ? Appearance.colors.colLayer1
            : "transparent"
        // Pills are fully round; Settings, Bar, Shape: Rect keeps the squarer ones.
        radius: outlined ? (Config.options.bar.cornerStyle === 2 ? 8 : height / 2) : Appearance.rounding.small

        BarFill {
            anchors.fill: parent
            visible: background.outlined && !root.plain
            solid: root.solid
            radius: background.radius
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.65)
        }
    }

    GridLayout {
        id: gridLayout
        columns: root.vertical ? 1 : -1
        anchors {
            verticalCenter: root.vertical ? undefined : parent.verticalCenter
            horizontalCenter: root.vertical ? parent.horizontalCenter : undefined
            left: root.vertical ? undefined : parent.left
            right: root.vertical ? undefined : parent.right
            top: root.vertical ? parent.top : undefined
            bottom: root.vertical ? parent.bottom : undefined
            margins: root.padding
        }
        columnSpacing: 4
        rowSpacing: 12
    }
}