import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// A settings page: one centred column of groups that scrolls.
StyledFlickable {
    id: root
    property real baseWidth: 660
    property bool forceWidth: false
    property real bottomContentPadding: 60

    default property alias contentData: contentColumn.data

    clip: true
    contentHeight: contentColumn.implicitHeight + root.bottomContentPadding
    implicitWidth: contentColumn.implicitWidth

    ColumnLayout {
        id: contentColumn
        width: Math.min(root.width - 40, root.forceWidth ? root.baseWidth : Math.max(root.baseWidth, implicitWidth))
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
            topMargin: 8
        }
        spacing: 26
    }
}
