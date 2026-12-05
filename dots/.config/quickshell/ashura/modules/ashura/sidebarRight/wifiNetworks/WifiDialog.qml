import qs
import qs.services
import qs.services.network
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

// Ashura: Wi-Fi. The header switches Wi-Fi on or off and scans again. The
// network you are on gets its own card (signal, band, security, Disconnect);
// the others are listed under it, strongest first. Click one to connect.
WindowDialog {
    id: root
    backgroundHeight: 600
    backgroundWidth: 380

    readonly property bool wifiOn: Network.wifiEnabled
    readonly property var others: Network.friendlyWifiNetworks.filter(n => !n.active)
    function band(freq) { return freq >= 5900 ? "6 GHz" : freq >= 4900 ? "5 GHz" : "2.4 GHz"; }

    ToggleDialogHeader {
        icon: root.wifiOn ? "wifi" : "wifi_off"
        title: Translation.tr("Wi-Fi")
        subtitle: !root.wifiOn ? Translation.tr("Off")
            : Network.active ? Translation.tr("Connected to %1").arg(Network.active.ssid)
            : Network.wifiScanning ? Translation.tr("Looking for networks…") : Translation.tr("Not connected")
        on: root.wifiOn
        showRescan: true
        busy: Network.wifiScanning
        onSwitched: on => Network.enableWifi(on)
        onRescan: Network.rescanWifi()
    }

    // The current network
    Rectangle {
        visible: root.wifiOn && Network.active !== null
        Layout.fillWidth: true
        implicitHeight: currentCol.implicitHeight + 24
        radius: Appearance.rounding.normal
        color: Appearance.colors.colSecondaryContainer
        ColumnLayout {
            id: currentCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 8
            RowLayout {
                Layout.fillWidth: true
                spacing: 10
                MaterialSymbol {
                    text: Network.materialSymbol
                    iconSize: 26
                    fill: 1
                    color: Appearance.colors.colOnSecondaryContainer
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Network.active?.ssid ?? ""
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnSecondaryContainer
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Network.active ? `${Network.active.strength}% · ${root.band(Network.active.frequency)} · ${Network.active.isSecure ? Network.active.security : Translation.tr("open")}` : ""
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnSecondaryContainer
                        opacity: 0.8
                    }
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                DialogButton {
                    visible: (Network.active?.security ?? "x").trim().length === 0
                    buttonText: Translation.tr("Sign-in page")
                    onClicked: { Network.openPublicWifiPortal(); GlobalStates.sidebarRightOpen = false; }
                }
                Item { Layout.fillWidth: true }
                DialogButton {
                    buttonText: Translation.tr("Disconnect")
                    onClicked: Network.disconnectWifiNetwork()
                }
            }
        }
    }

    StyledText {
        visible: root.wifiOn
        text: Translation.tr("Other networks")
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colSubtext
    }

    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        ListView {
            anchors.fill: parent
            anchors.leftMargin: -Appearance.rounding.large
            anchors.rightMargin: -Appearance.rounding.large
            visible: root.wifiOn
            clip: true
            spacing: 0
            model: ScriptModel {
                values: root.others
            }
            delegate: WifiNetworkItem {
                required property WifiAccessPoint modelData
                wifiNetwork: modelData
                width: ListView.view.width
            }
        }
        ColumnLayout {
            anchors.centerIn: parent
            visible: !root.wifiOn || (root.others.length === 0 && !Network.wifiScanning)
            spacing: 6
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: root.wifiOn ? "wifi_find" : "wifi_off"
                iconSize: 40
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: root.wifiOn ? Translation.tr("No other networks nearby") : Translation.tr("Wi-Fi is off")
                color: Appearance.colors.colSubtext
            }
            DialogButton {
                Layout.alignment: Qt.AlignHCenter
                visible: !root.wifiOn
                buttonText: Translation.tr("Turn on")
                onClicked: Network.enableWifi(true)
            }
        }
    }

    WindowDialogButtonRow {
        DialogButton {
            buttonText: Translation.tr("Network settings")
            onClicked: {
                Quickshell.execDetached(["bash", "-c", `${Network.ethernet ? Config.options.apps.networkEthernet : Config.options.apps.network}`]);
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
}
