import qs.modules.common.widgets
import qs.modules.common
import QtQuick
import QtQuick.Layouts

// A settings row: icon, label, and a number box on the right.
RowLayout {
    id: root
    property string text: ""
    property string icon
    property string subtext: ""
    property alias value: spinBoxWidget.value
    property alias stepSize: spinBoxWidget.stepSize
    property alias from: spinBoxWidget.from
    property alias to: spinBoxWidget.to
    spacing: 12
    Layout.fillWidth: true
    Layout.minimumHeight: 44
    Layout.leftMargin: 8
    Layout.rightMargin: 8

    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        OptionalMaterialSymbol {
            icon: root.icon
            opacity: root.enabled ? 1 : 0.4
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            opacity: root.enabled ? 1 : 0.4
            StyledText {
                id: labelWidget
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: root.text
                font.pixelSize: Appearance.font.pixelSize.small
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
    }

    StyledSpinBox {
        id: spinBoxWidget
        Layout.fillWidth: false
        value: root.value
    }
}
