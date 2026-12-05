import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// A settings row for a list of words (sites, keywords, monitor names):
// each one is a chip with an x, and a field adds more (Enter).
// folders: true makes it a list of folders, with a Browse button that opens
// a folder chooser (kdialog, else zenity); home is shown as ~.
ColumnLayout {
    id: root
    property string text: ""
    property string icon: ""
    property string subtext: ""
    property var values: []
    property string placeholder: Translation.tr("Add…")
    property bool folders: false
    signal edited(var values)

    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    function add(word) {
        word = word.trim();
        if (root.folders) word = word.replace(/^~(?=\/|$)/, root.home).replace(/\/+$/, "");
        if (word !== "" && !Array.from(root.values).includes(word))
            root.edited(Array.from(root.values).concat([word]));
    }
    Process {
        id: chooser
        // kdialog draws its own dialog; zenity (GTK) waits for a file chooser
        // portal and never shows without one.
        command: ["bash", "-c", 'if command -v kdialog >/dev/null; then exec kdialog --getexistingdirectory "$1" --title "$2"; fi; exec zenity --file-selection --directory --title "$2" --filename "$1/"', "_", root.home, root.text]
        stdout: StdioCollector { onStreamFinished: if (text.trim() !== "") root.add(text.trim()) }
    }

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
                        text: root.folders ? String(chip.modelData).replace(root.home, "~") : String(chip.modelData)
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
                    root.add(text);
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
        RippleButton {
            visible: root.folders
            implicitHeight: 30
            implicitWidth: browseRow.implicitWidth + 24
            buttonRadius: 15
            colBackground: Appearance.colors.colSecondaryContainer
            colBackgroundHover: Appearance.colors.colSecondaryContainerHover
            onClicked: chooser.running = true
            contentItem: RowLayout {
                id: browseRow
                anchors.centerIn: parent
                spacing: 4
                MaterialSymbol { text: "folder_open"; iconSize: 16; color: Appearance.colors.colOnSecondaryContainer }
                StyledText { text: Translation.tr("Browse…"); font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnSecondaryContainer }
            }
        }
    }
}
