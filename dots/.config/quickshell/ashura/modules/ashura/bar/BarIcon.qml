import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick

// One icon on the bar's right side, on its own: a round highlight under the
// pointer, and a click that opens the right sidebar (where volume, network and
// the rest are controlled) unless `action` says otherwise. The icon is the
// child.
MouseArea {
    id: root
    default property alias content: holder.data
    property var action: () => { GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen; }
    readonly property real pad: 6

    implicitWidth: holder.implicitWidth + pad * 2
    implicitHeight: 28
    hoverEnabled: true
    cursorShape: Qt.PointingHandCursor
    onClicked: root.action()

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: ColorUtils.transparentize(Appearance.colors.colBarInk, root.containsMouse ? 0.9 : 1)
        Behavior on color { ColorAnimation { duration: 120 } }
    }
    Item {
        id: holder
        anchors.centerIn: parent
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
        width: implicitWidth
        height: implicitHeight
    }
}
