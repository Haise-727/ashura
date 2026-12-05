import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// A settings row with a one-line text field: label on the left, the field on
// the right (or under it when `stacked`). Saves when Enter is pressed or the
// field loses focus, never on every key, so half-typed values are not used.
GridLayout {
    id: root
    property string text: ""
    property string icon: ""
    property string subtext: ""
    property string value: ""
    property string placeholder: ""
    property bool stacked: false
    property real fieldWidth: 260
    property bool monospace: false
    signal committed(string value)
    signal typed(string value) // every key, for live filters

    Layout.fillWidth: true
    Layout.leftMargin: 8
    Layout.rightMargin: 8
    columns: stacked ? 1 : 2
    columnSpacing: 12
    rowSpacing: 4
    opacity: enabled ? 1 : 0.4

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: 40
        spacing: 12
        MaterialSymbol {
            visible: root.icon !== ""
            text: root.icon
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colOnSecondaryContainer
        }
        ColumnLayout {
            Layout.fillWidth: true
            spacing: 1
            StyledText {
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
    Rectangle {
        Layout.fillWidth: root.stacked
        Layout.preferredWidth: root.stacked ? -1 : root.fieldWidth
        Layout.bottomMargin: root.stacked ? 6 : 0
        implicitHeight: 36
        radius: Appearance.rounding.small
        color: Appearance.colors.colLayer2
        border.width: input.activeFocus ? 2 : 1
        border.color: input.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
        TextInput {
            id: input
            anchors.fill: parent
            anchors.leftMargin: 10
            anchors.rightMargin: 10
            verticalAlignment: TextInput.AlignVCenter
            clip: true
            selectByMouse: true
            text: root.value
            font.family: root.monospace ? Appearance.font.family.monospace : Appearance.font.family.main
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer2
            selectionColor: Appearance.colors.colSecondaryContainer
            onEditingFinished: if (text !== root.value) root.committed(text)
            onTextChanged: root.typed(text)
            onActiveFocusChanged: if (activeFocus) selectAll()
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                elide: Text.ElideRight
                visible: input.text === "" && !input.activeFocus
                text: root.placeholder
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }
}
