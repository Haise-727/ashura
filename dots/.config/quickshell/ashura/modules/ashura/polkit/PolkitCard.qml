import QtQuick
import QtQuick.Layouts
import qs.modules.common
import qs.modules.common.widgets

// Ashura: the password card for apps that ask for admin rights (layout C).
// A big lock, what is asking and why, one field, and Deny / Allow so you can
// always back out. Esc denies too. Wrong password: it shakes and says so.
Rectangle {
    id: root
    property string message: ""
    property string action: ""
    property string prompt: "Password"
    property bool hideInput: true
    property bool ready: true
    property bool failed: false
    signal allow(string text)
    signal deny()

    function focusField() { field.forceActiveFocus(); }
    function clear() { field.text = ""; }

    implicitWidth: 400
    implicitHeight: column.implicitHeight + 48
    radius: Appearance.rounding.verylarge
    color: Appearance.colors.colLayer0
    border.width: 1
    border.color: root.failed ? Appearance.colors.colError : Appearance.colors.colLayer0Border

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) { root.deny(); event.accepted = true; }
    }

    SequentialAnimation {
        id: shake
        running: false
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: -12; duration: 50 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: 12; duration: 70 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: -8; duration: 60 }
        NumberAnimation { target: root; property: "anchors.horizontalCenterOffset"; to: 0; duration: 50 }
    }
    onFailedChanged: if (failed) shake.restart()

    ColumnLayout {
        id: column
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 24 }
        spacing: 12

        Rectangle {
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 76
            implicitHeight: 76
            radius: 38
            color: root.failed ? Appearance.colors.colErrorContainer : Appearance.colors.colPrimaryContainer
            Behavior on color { ColorAnimation { duration: 150 } }
            MaterialSymbol {
                anchors.centerIn: parent
                text: root.failed ? "lock_reset" : "lock"
                iconSize: 40
                fill: 1
                color: root.failed ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnPrimaryContainer
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: root.failed ? qsTr("Wrong password, try again") : qsTr("An app needs your password")
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.DemiBold
            color: root.failed ? Appearance.colors.colError : Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: root.message
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer0
        }
        // What asked, exactly
        Rectangle {
            visible: root.action !== ""
            Layout.alignment: Qt.AlignHCenter
            Layout.maximumWidth: parent.width
            implicitWidth: actionText.implicitWidth + 20
            implicitHeight: actionText.implicitHeight + 8
            radius: Appearance.rounding.small
            color: Appearance.colors.colLayer2
            StyledText {
                id: actionText
                anchors.centerIn: parent
                width: Math.min(implicitWidth, parent.parent.width - 20)
                elide: Text.ElideMiddle
                text: root.action
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        // The field
        Rectangle {
            Layout.fillWidth: true
            Layout.topMargin: 4
            implicitHeight: 48
            radius: 24
            color: Appearance.colors.colLayer1
            border.width: field.activeFocus ? 2 : 1
            border.color: root.failed ? Appearance.colors.colError : field.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 18
                anchors.rightMargin: 18
                spacing: 8
                MaterialSymbol { text: "key"; iconSize: 20; color: Appearance.colors.colSubtext }
                TextInput {
                    id: field
                    Layout.fillWidth: true
                    enabled: root.ready
                    focus: true
                    echoMode: root.hideInput ? TextInput.Password : TextInput.Normal
                    passwordCharacter: "•"
                    inputMethodHints: Qt.ImhSensitiveData
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnLayer1
                    clip: true
                    onAccepted: if (root.ready) root.allow(text)
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) { root.deny(); event.accepted = true; }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: field.text.length === 0
                        text: root.prompt
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.topMargin: 4
            spacing: 10
            RippleButton {
                Layout.fillWidth: true
                implicitHeight: 44
                buttonRadius: 22
                colBackground: Appearance.colors.colLayer2
                onClicked: root.deny()
                contentItem: StyledText {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Deny")
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer2
                }
            }
            RippleButton {
                Layout.fillWidth: true
                implicitHeight: 44
                buttonRadius: 22
                enabled: root.ready
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                onClicked: root.allow(field.text)
                contentItem: StyledText {
                    anchors.fill: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    text: qsTr("Allow")
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnPrimary
                }
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: qsTr("Esc to deny")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
}
