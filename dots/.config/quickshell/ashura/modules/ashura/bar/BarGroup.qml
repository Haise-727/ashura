import qs.modules.common
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

Item {
    id: root
    property bool vertical: false
    property real padding: 5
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
        // Ashura: by bar style (Config bar.style). Only "classic" and outlined
        // pills give a group its own background.
        readonly property string barStyle: Config.options.bar.style
        readonly property bool outlined: barStyle === "outline" && Config.options.bar.outlinePills
        color: Config.options?.bar.borderless ? "transparent"
            : barStyle === "classic" ? Appearance.colors.colLayer1
            : outlined ? ColorUtils.transparentize(Appearance.colors.colLayer0, 0.5)
            : "transparent"
        border.width: outlined ? 1 : 0
        border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.65)
        radius: outlined ? 8 : Appearance.rounding.small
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