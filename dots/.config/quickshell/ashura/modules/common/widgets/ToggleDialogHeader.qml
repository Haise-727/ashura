import qs.modules.common

import QtQuick
import QtQuick.Layouts

// Ashura: the top of the Wi-Fi, Bluetooth and sound dialogs. An icon in a
// circle, the title with a status line, and on the right an optional
// "scan again" button and an on/off switch, so the thing can be switched off
// right here.
RowLayout {
    id: root
    property string icon
    property string title
    property string subtitle
    property bool on: true
    property bool showSwitch: true
    property bool showRescan: false
    property bool busy: false
    signal switched(bool on)
    signal rescan()

    Layout.fillWidth: true
    spacing: 12

    Rectangle {
        implicitWidth: 44
        implicitHeight: 44
        radius: 22
        color: root.on ? Appearance.colors.colPrimary : Appearance.colors.colLayer2
        Behavior on color { ColorAnimation { duration: 150 } }
        MaterialSymbol {
            anchors.centerIn: parent
            text: root.icon
            iconSize: 24
            fill: 1
            color: root.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        }
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0
        StyledText {
            text: root.title
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnSurface
        }
        StyledText {
            Layout.fillWidth: true
            visible: text !== ""
            elide: Text.ElideRight
            text: root.subtitle
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
    }
    RippleButton {
        visible: root.showRescan && root.on
        implicitWidth: 36; implicitHeight: 36; buttonRadius: 18
        enabled: !root.busy
        onClicked: root.rescan()
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: "refresh"
            iconSize: 20
            color: Appearance.colors.colOnSurface
            RotationAnimation on rotation {
                running: root.busy
                from: 0; to: 360; duration: 900; loops: Animation.Infinite
            }
        }
        StyledToolTip { text: qsTr("Scan again") }
    }
    StyledSwitch {
        visible: root.showSwitch
        checked: root.on
        onClicked: root.switched(checked)
    }
}
