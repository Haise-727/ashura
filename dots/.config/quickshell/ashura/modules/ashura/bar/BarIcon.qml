import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick

// One icon on the bar's right side, on its own: a click opens the right
// sidebar (where volume, network and the rest are controlled) unless `action`
// says otherwise. The icon is the child. No hover highlight: when the pointer
// left an icon straight into another window (the dashboard under the island)
// the bar never heard it leave, and the highlight stayed.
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

    Item {
        id: holder
        anchors.centerIn: parent
        implicitWidth: childrenRect.width
        implicitHeight: childrenRect.height
        width: implicitWidth
        height: implicitHeight
    }
}
