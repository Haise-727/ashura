import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import QtQuick.Effects
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Hyprland

import qs.modules.ashura.sidebarRight.quickToggles
import qs.modules.ashura.sidebarRight.quickToggles.classicStyle

import qs.modules.ashura.sidebarRight.bluetoothDevices
import qs.modules.ashura.sidebarRight.nightLight
import qs.modules.ashura.sidebarRight.volumeMixer
import qs.modules.ashura.sidebarRight.wifiNetworks
import qs.modules.ashura.sidebarRight.docker // Ashura

Item {
    id: root
    property int sidebarWidth: Appearance.sizes.sidebarWidth
    property int sidebarPadding: 10
    property string settingsQmlPath: Quickshell.shellPath("settings.qml")
    property bool showAudioOutputDialog: false
    property bool showAudioInputDialog: false
    property bool showBluetoothDialog: false
    property bool showNightLightDialog: false
    property bool showWifiDialog: false
    property bool editMode: false

    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (!GlobalStates.sidebarRightOpen) {
                root.showWifiDialog = false;
                root.showBluetoothDialog = false;
                root.showAudioOutputDialog = false;
                root.showAudioInputDialog = false;
            }
        }
    }

    implicitHeight: sidebarRightBackground.implicitHeight
    implicitWidth: sidebarRightBackground.implicitWidth

    StyledRectangularShadow {
        target: sidebarRightBackground
        visible: false // Ashura: attached to the edge, no shadow
    }
    RoundCorner {
        anchors { right: sidebarRightBackground.left; top: sidebarRightBackground.top }
        implicitSize: Appearance.rounding.screenRounding
        color: Appearance.colors.colLayer0
        corner: RoundCorner.CornerEnum.TopRight
    }
    RoundCorner {
        anchors { right: sidebarRightBackground.left; bottom: sidebarRightBackground.bottom }
        implicitSize: Appearance.rounding.screenRounding
        color: Appearance.colors.colLayer0
        corner: RoundCorner.CornerEnum.BottomRight
    }
    Rectangle {
        id: sidebarRightBackground

        anchors.fill: parent
        implicitHeight: parent.height
        implicitWidth: sidebarWidth
        color: Appearance.colors.colLayer0
        // Ashura: hugs the right edge, square, joined to the bar above and the
        // screen edge below by inverted corners (as the bar joins the
        // screen's sides).
        radius: 0

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: sidebarPadding
            spacing: sidebarPadding

            SystemButtonRow {
                Layout.fillHeight: false
                Layout.fillWidth: true
                // Layout.margins: 10
                Layout.topMargin: 5
                Layout.bottomMargin: 0
            }

            Loader {
                id: slidersLoader
                Layout.fillWidth: true
                visible: active
                active: {
                    const configQuickSliders = Config.options.sidebar.quickSliders
                    if (!configQuickSliders.enable) return false
                    if (!configQuickSliders.showMic && !configQuickSliders.showVolume && !configQuickSliders.showBrightness) return false;
                    return true;
                }
                sourceComponent: QuickSliders {}
            }

            LoaderedQuickPanelImplementation {
                styleName: "classic"
                sourceComponent: ClassicQuickPanel {
                    editMode: root.editMode
                }
            }

            LoaderedQuickPanelImplementation {
                styleName: "android"
                sourceComponent: AndroidQuickPanel {
                    editMode: root.editMode
                }
            }

            // Ashura: notifications are a compact card that expands on demand;
            // Docker has the rest of the sidebar to itself. (Calendar is in the
            // dashboard, to-do and timer are gone, per-app usage is in the
            // dashboard's Performance tab.)
            Rectangle {
                id: notifCard
                property bool expanded: false
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.fillHeight: expanded
                Layout.preferredHeight: expanded ? -1 : 250
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1
                clip: true

                RowLayout {
                    id: notifHeader
                    anchors { top: parent.top; left: parent.left; right: parent.right; margins: 8; leftMargin: 14 }
                    spacing: 6
                    MaterialSymbol { text: "notifications"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnLayer1 }
                    StyledText {
                        Layout.fillWidth: true
                        text: Translation.tr("Notifications")
                        color: Appearance.colors.colOnLayer1
                    }
                    RippleButton {
                        implicitWidth: 32; implicitHeight: 32; buttonRadius: 16
                        onClicked: notifCard.expanded = !notifCard.expanded
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            text: notifCard.expanded ? "unfold_less" : "unfold_more"
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colOnLayer1
                        }
                        StyledToolTip { text: notifCard.expanded ? Translation.tr("Smaller") : Translation.tr("Show all") }
                    }
                }
                CenterWidgetGroup {
                    anchors { top: notifHeader.bottom; left: parent.left; right: parent.right; bottom: parent.bottom }
                    color: "transparent"
                }
            }

            Rectangle {
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.fillHeight: !notifCard.expanded
                Layout.preferredHeight: notifCard.expanded ? 220 : -1
                Layout.minimumHeight: 220
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer1
                clip: true
                DockerWidget {
                    anchors.fill: parent
                }
            }
        }
    }

    ToggleDialog {
        shownPropertyString: "showAudioOutputDialog"
        dialog: VolumeDialog {
            isSink: true
        }
    }

    ToggleDialog {
        shownPropertyString: "showAudioInputDialog"
        dialog: VolumeDialog {
            isSink: false
        }
    }

    ToggleDialog {
        shownPropertyString: "showBluetoothDialog"
        dialog: BluetoothDialog {}
        onShownChanged: {
            if (!shown) {
                Bluetooth.defaultAdapter.discovering = false;
            } else {
                Bluetooth.defaultAdapter.enabled = true;
                Bluetooth.defaultAdapter.discovering = true;
            }
        }
    }

    ToggleDialog {
        shownPropertyString: "showNightLightDialog"
        dialog: NightLightDialog {}
    }

    ToggleDialog {
        shownPropertyString: "showWifiDialog"
        dialog: WifiDialog {}
        onShownChanged: {
            if (!shown) return;
            Network.enableWifi();
            Network.rescanWifi();
        }
    }

    component ToggleDialog: Loader {
        id: toggleDialogLoader
        required property string shownPropertyString
        property alias dialog: toggleDialogLoader.sourceComponent
        readonly property bool shown: root[shownPropertyString]
        anchors.fill: parent

        onShownChanged: if (shown) toggleDialogLoader.active = true;
        active: shown
        onActiveChanged: {
            if (active) {
                item.show = true;
                item.forceActiveFocus();
            }
        }
        Connections {
            target: toggleDialogLoader.item
            function onDismiss() {
                toggleDialogLoader.item.show = false
                root[toggleDialogLoader.shownPropertyString] = false;
            }
            function onVisibleChanged() {
                if (!toggleDialogLoader.item.visible && !root[toggleDialogLoader.shownPropertyString]) toggleDialogLoader.active = false;
            }
        }
    }

    component LoaderedQuickPanelImplementation: Loader {
        id: quickPanelImplLoader
        required property string styleName
        Layout.alignment: item?.Layout.alignment ?? Qt.AlignHCenter
        Layout.fillWidth: item?.Layout.fillWidth ?? false
        visible: active
        active: Config.options.sidebar.quickToggles.style === styleName
        Connections {
            target: quickPanelImplLoader.item
            function onOpenAudioOutputDialog() {
                root.showAudioOutputDialog = true;
            }
            function onOpenAudioInputDialog() {
                root.showAudioInputDialog = true;
            }
            function onOpenBluetoothDialog() {
                root.showBluetoothDialog = true;
            }
            function onOpenNightLightDialog() {
                root.showNightLightDialog = true;
            }
            function onOpenWifiDialog() {
                root.showWifiDialog = true;
            }
        }
    }

    // Ashura: the sidebar's header. A band of the current wallpaper with its
    // character, cut out, standing over it (services/HeaderBanner.qml); the day
    // and the uptime on the band; the shell buttons above it. No character: the
    // Ashura mark stands in. No picture at all: a plain band in the layer colour.
    component SystemButtonRow: Item {
        id: header
        implicitHeight: 182
        readonly property bool hasBand: HeaderBanner.band !== "" && bandImage.status === Image.Ready
        readonly property bool hasChar: HeaderBanner.character !== "" && charImage.status === Image.Ready

        Rectangle {
            id: band
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: 132
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: band.width
                    height: band.height
                    radius: band.radius
                }
            }
            Image {
                id: bandImage
                visible: false
                source: HeaderBanner.band ? "file://" + HeaderBanner.band : ""
                width: parent.width
                height: implicitWidth > 0 ? parent.width * implicitHeight / implicitWidth : parent.height
                // The slice of the wallpaper around its character
                y: Math.max(parent.height - height, Math.min(0, parent.height / 2 - HeaderBanner.focusY * height))
                asynchronous: true
                smooth: true
                mipmap: true
            }
            MultiEffect {
                source: bandImage
                anchors.fill: bandImage
                visible: header.hasBand
                blurEnabled: true
                blurMax: 32
                blur: 0.5
                brightness: -0.32
                saturation: 0.1
            }
        }

        // The character, standing on the band and rising above it
        Image {
            id: charImage
            source: HeaderBanner.character ? "file://" + HeaderBanner.character : ""
            anchors {
                right: parent.right
                rightMargin: 6
                bottom: parent.bottom
            }
            height: parent.height
            width: Math.min(parent.width * 0.58, implicitWidth > 0 ? height * implicitWidth / implicitHeight : 0)
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignRight
            verticalAlignment: Image.AlignBottom
            visible: header.hasChar
            asynchronous: true
            smooth: true
            mipmap: true
        }

        Row {
            anchors {
                left: band.left
                leftMargin: 14
                bottom: band.bottom
                bottomMargin: 14
            }
            spacing: 12
            // The Ashura mark (the kanji the bar uses), when there is no character
            Rectangle {
                visible: !header.hasChar
                anchors.verticalCenter: parent.verticalCenter
                implicitWidth: 46
                implicitHeight: 46
                radius: 23
                color: Appearance.colors.colPrimaryContainer
                Text {
                    anchors.centerIn: parent
                    text: "阿"
                    font.family: "Noto Serif CJK JP"
                    font.pixelSize: 26
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnPrimaryContainer
                }
            }
            ColumnLayout {
                id: dayColumn
                spacing: 0
                // White with a soft shadow over the picture, whatever the theme
                layer.enabled: header.hasBand
                layer.effect: MultiEffect {
                    shadowEnabled: true
                    shadowColor: "#000000"
                    shadowOpacity: 0.75
                    shadowBlur: 0.6
                    shadowVerticalOffset: 1
                }
                StyledText {
                    text: Qt.locale().toString(DateTime.clock.date, "dddd")
                    font.pixelSize: Appearance.font.pixelSize.huge
                    font.weight: Font.DemiBold
                    color: header.hasBand ? "#ffffff" : Appearance.colors.colOnLayer1
                }
                StyledText {
                    text: Qt.locale().toString(DateTime.clock.date, "d MMMM") + "  ·  " + Translation.tr("up %1").arg(DateTime.uptime)
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: header.hasBand ? "#ececec" : Appearance.colors.colSubtext
                }
            }
        }

        ButtonGroup {
            id: systemButtonsRow
            anchors {
                top: parent.top
                left: parent.left
            }
            color: "transparent"
            padding: 0
            spacing: 2

            QuickToggleButton {
                toggled: root.editMode
                buttonIcon: "edit"
                onClicked: root.editMode = !root.editMode
                StyledToolTip {
                    text: Translation.tr("Edit quick toggles") + (root.editMode && Config.options.sidebar.quickToggles.style === "android" ? Translation.tr("\nLMB to enable/disable\nRMB to toggle size\nScroll to swap position") : "")
                }
            }
            QuickToggleButton {
                toggled: false
                buttonIcon: "restart_alt"
                onClicked: {
                    Quickshell.execDetached(["hyprctl", "reload"])
                    Quickshell.reload(true);
                }
                StyledToolTip {
                    text: Translation.tr("Reload Hyprland & Quickshell")
                }
            }
            QuickToggleButton {
                toggled: false
                buttonIcon: "settings"
                onClicked: {
                    GlobalStates.sidebarRightOpen = false;
                    Quickshell.execDetached(["qs", "-p", root.settingsQmlPath]);
                }
                StyledToolTip {
                    text: Translation.tr("Settings")
                }
            }
            QuickToggleButton {
                toggled: false
                buttonIcon: "power_settings_new"
                onClicked: {
                    GlobalStates.sessionOpen = true;
                }
                StyledToolTip {
                    text: Translation.tr("Session")
                }
            }
        }
    }
}
