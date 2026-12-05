import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Bluetooth

// Ashura: Bluetooth. The header switches Bluetooth on or off and starts or
// stops scanning. "Your devices" (connected and paired) come first with a
// Connect or Disconnect button right on the row; "Nearby" lists new devices
// to pair. Click a row for more (Forget, Pair).
WindowDialog {
    id: root
    backgroundHeight: 600
    backgroundWidth: 380

    readonly property bool btOn: Bluetooth.defaultAdapter?.enabled ?? false
    readonly property bool scanning: Bluetooth.defaultAdapter?.discovering ?? false
    readonly property var mine: [...BluetoothStatus.connectedDevices, ...BluetoothStatus.pairedButNotConnectedDevices]
    readonly property var nearby: BluetoothStatus.unpairedDevices.filter(d => (d.name ?? "").length > 0)

    ToggleDialogHeader {
        icon: root.btOn ? "bluetooth" : "bluetooth_disabled"
        title: Translation.tr("Bluetooth")
        subtitle: !root.btOn ? Translation.tr("Off")
            : BluetoothStatus.activeDeviceCount > 0 ? Translation.tr("%1 connected").arg(BluetoothStatus.activeDeviceCount)
            : root.scanning ? Translation.tr("Looking for devices…") : Translation.tr("On")
        on: root.btOn
        showRescan: true
        busy: root.scanning
        onSwitched: on => { if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = on; }
        onRescan: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.discovering = true
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true

        StyledFlickable {
            anchors.fill: parent
            anchors.leftMargin: -Appearance.rounding.large
            anchors.rightMargin: -Appearance.rounding.large
            visible: root.btOn
            clip: true
            contentHeight: listCol.implicitHeight
            ColumnLayout {
                id: listCol
                width: parent.width
                spacing: 0
                SectionLabel { visible: root.mine.length > 0; text: Translation.tr("Your devices") }
                Repeater {
                    model: ScriptModel { values: root.mine }
                    delegate: BluetoothDeviceItem {
                        required property BluetoothDevice modelData
                        device: modelData
                        Layout.fillWidth: true
                    }
                }
                SectionLabel { visible: root.nearby.length > 0; text: Translation.tr("Nearby") }
                Repeater {
                    model: ScriptModel { values: root.nearby }
                    delegate: BluetoothDeviceItem {
                        required property BluetoothDevice modelData
                        device: modelData
                        Layout.fillWidth: true
                    }
                }
            }
        }
        ColumnLayout {
            anchors.centerIn: parent
            visible: !root.btOn || (root.mine.length === 0 && root.nearby.length === 0)
            spacing: 6
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: root.btOn ? "bluetooth_searching" : "bluetooth_disabled"
                iconSize: 40
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: root.btOn ? Translation.tr("No devices yet") : Translation.tr("Bluetooth is off")
                color: Appearance.colors.colSubtext
            }
            DialogButton {
                Layout.alignment: Qt.AlignHCenter
                visible: !root.btOn
                buttonText: Translation.tr("Turn on")
                onClicked: if (Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled = true
            }
        }
    }

    WindowDialogButtonRow {
        DialogButton {
            buttonText: Translation.tr("Bluetooth settings")
            onClicked: {
                Quickshell.execDetached(["bash", "-c", `${Config.options.apps.bluetooth}`]);
                GlobalStates.sidebarRightOpen = false;
            }
        }
        Item {
            Layout.fillWidth: true
        }
        DialogButton {
            buttonText: Translation.tr("Done")
            onClicked: root.dismiss()
        }
    }

    component SectionLabel: StyledText {
        Layout.leftMargin: Appearance.rounding.large
        Layout.topMargin: 10
        Layout.bottomMargin: 2
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colSubtext
    }
}
