import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// A settings row for a list of words (sites, keywords, monitor names):
// each one is a chip with an x, and a field adds more (Enter).
ColumnLayout {
    id: root
    property string text: ""
    property string icon: ""
    property string subtext: ""
    property var values: []
    property string placeholder: Translation.tr("Add…")
    signal edited(var values)

    Layout.fillWidth: true
    Layout.leftMargin: 8
    Layout.rightMargin: 8
    spacing: 6
    opacity: enabled ? 1 : 0.4

    RowLayout {
        Layout.fillWidth: true
        Layout.minimumHeight: 36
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
    Flow {
        Layout.fillWidth: true
        Layout.bottomMargin: 6
        spacing: 6
        Repeater {
            model: root.values
            delegate: Rectangle {
                id: chip
                required property var modelData
                required property int index
                implicitHeight: 30
                implicitWidth: chipRow.implicitWidth + 20
                radius: 15
                color: Appearance.colors.colSecondaryContainer
                RowLayout {
                    id: chipRow
                    anchors.centerIn: parent
                    spacing: 4
                    StyledText {
                        text: String(chip.modelData)
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    MaterialSymbol {
                        text: "close"
                        iconSize: 16
                        color: Appearance.colors.colOnSecondaryContainer
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                const list = Array.from(root.values);
                                list.splice(chip.index, 1);
                                root.edited(list);
                            }
                        }
                    }
                }
            }
        }
        Rectangle {
            implicitHeight: 30
            implicitWidth: 150
            radius: 15
            color: "transparent"
            border.width: addInput.activeFocus ? 2 : 1
            border.color: addInput.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
            TextInput {
                id: addInput
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                font.family: Appearance.font.family.main
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
                onAccepted: {
                    const word = text.trim();
                    if (word !== "" && !Array.from(root.values).includes(word))
                        root.edited(Array.from(root.values).concat([word]));
                    text = "";
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: addInput.text === "" && !addInput.activeFocus
                    text: root.placeholder
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
