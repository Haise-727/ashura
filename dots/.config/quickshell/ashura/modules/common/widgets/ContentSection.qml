import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Ashura: a settings group in the style of GNOME's preference groups
// (libadwaita AdwPreferencesGroup): a small heading and an optional line of
// help above one rounded card that holds the rows.
ColumnLayout {
    id: root
    property string title
    property string icon: ""
    property string description: ""
    default property alias contentData: sectionContent.data

    Layout.fillWidth: true
    spacing: 6

    RowLayout {
        Layout.leftMargin: 6
        spacing: 8
        MaterialSymbol {
            visible: root.icon !== ""
            text: root.icon
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colPrimary
        }
        StyledText {
            text: root.title
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
    }
    StyledText {
        visible: root.description !== ""
        Layout.fillWidth: true
        Layout.leftMargin: 6
        Layout.rightMargin: 6
        wrapMode: Text.Wrap
        text: root.description
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }

    Rectangle {
        Layout.fillWidth: true
        implicitHeight: sectionContent.implicitHeight + 16
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer1
        ColumnLayout {
            id: sectionContent
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 8
            }
            spacing: 2
        }
    }
}
