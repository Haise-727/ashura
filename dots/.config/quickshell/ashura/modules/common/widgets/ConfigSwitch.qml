import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// A settings row: icon, label (and an optional second line), switch.
// The whole row toggles.
RippleButton {
    id: root
    property string buttonIcon
    property string subtext: ""
    property alias iconSize: iconWidget.iconSize

    Layout.fillWidth: true
    implicitHeight: Math.max(44, contentItem.implicitHeight + 8 * 2)
    buttonRadius: Appearance.rounding.small
    font.pixelSize: Appearance.font.pixelSize.small

    onClicked: checked = !checked

    contentItem: RowLayout {
        spacing: 12
        OptionalMaterialSymbol {
            id: iconWidget
            Layout.leftMargin: 4
            icon: root.buttonIcon
            opacity: root.enabled ? 1 : 0.4
            iconSize: Appearance.font.pixelSize.larger
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            StyledText {
                id: labelWidget
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.text
                font: root.font
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                visible: root.subtext !== ""
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.subtext
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        StyledSwitch {
            id: switchWidget
            down: root.down
            Layout.fillWidth: false
            checked: root.checked
            onClicked: root.clicked()
        }
    }
}
