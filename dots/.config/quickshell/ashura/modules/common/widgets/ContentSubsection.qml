import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// A labelled block inside a settings card. The info icon shows a tooltip.
ColumnLayout {
    id: root
    property string title: ""
    property string tooltip: ""
    default property alias contentData: sectionContent.data

    Layout.fillWidth: true
    Layout.topMargin: 6
    Layout.leftMargin: 4
    Layout.rightMargin: 4
    spacing: 4

    RowLayout {
        visible: root.title.length > 0
        spacing: 4
        ContentSubsectionLabel {
            text: root.title
        }
        MaterialSymbol {
            visible: root.tooltip.length > 0
            text: "info"
            iconSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colSubtext
            MouseArea {
                id: infoMouseArea
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.WhatsThisCursor
                StyledToolTip {
                    extraVisibleCondition: false
                    alternativeVisibleCondition: infoMouseArea.containsMouse
                    text: root.tooltip
                }
            }
        }
        Item { Layout.fillWidth: true }
    }
    ColumnLayout {
        id: sectionContent
        Layout.fillWidth: true
        spacing: 4
    }
}
