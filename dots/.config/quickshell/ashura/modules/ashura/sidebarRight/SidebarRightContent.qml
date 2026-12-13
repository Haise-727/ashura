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
            // With pills the sidebar runs behind the bar (top or bottom): its
            // contents keep clear of it, that band stays blank. The island
            // covers nothing at the sides, so there they go right to the edge.
            readonly property real barBand: Config.options.bar.style === "outline" ? Appearance.sizes.barHeight : 0
            anchors.topMargin: sidebarPadding + (Config.options.bar.bottom ? 0 : barBand)
            anchors.bottomMargin: sidebarPadding + (Config.options.bar.bottom ? barBand : 0)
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

            // Ashura: notifications fill the sidebar; Docker is a bar at the
            // bottom that opens into its full view. With Docker open the
            // notifications shrink to a card, which can still be expanded.
            // (Calendar is in the dashboard, to-do and timer are gone, per-app
            // usage is in the dashboard's Performance tab.)
            Rectangle {
                id: notifCard
                property bool expanded: false
                readonly property bool fills: expanded || !dockerCard.open
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.fillHeight: fills
                Layout.preferredHeight: fills ? -1 : 250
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
                        visible: dockerCard.open    // only shrinks while Docker is open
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

            DockerBar {
                id: dockerCard
                visible: Config.options.sidebar.docker.enable && Docker.cliAvailable
                Layout.alignment: Qt.AlignHCenter
                Layout.fillWidth: true
                Layout.fillHeight: open && !notifCard.expanded
                Layout.preferredHeight: !open ? barHeight : (notifCard.expanded ? 260 : -1)
                Layout.minimumHeight: open ? 220 : barHeight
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

    // Ashura: the sidebar's header. A tall banner of the current wallpaper
    // (services/HeaderBanner.qml), zoomed to cover it around its character.
    // With a character: the wallpaper blurred and the character, cut out,
    // standing on it and rising above its top edge, centred between the text
    // and the right edge when it is narrow enough, else as wide as the banner.
    // Without one: the wallpaper alone, slightly blurred. The day and uptime
    // sit on the banner over a soft shade; the Ashura mark and the shell
    // buttons above it. Settings > Panels > Header banner (sidebar.banner)
    // turns it off (a plain card with the date) and sets its size and blur.
    component SystemButtonRow: Item {
        id: header
        readonly property var cfg: Config.options.sidebar.banner
        implicitHeight: cfg.enable ? cfg.height : topRow.height + 10 + textBlock.implicitHeight + 32
        readonly property bool hasBand: cfg.enable && HeaderBanner.band !== "" && bandImage.status === Image.Ready
        readonly property bool hasChar: hasBand && cfg.character && HeaderBanner.character !== "" && charImage.status === Image.Ready
        readonly property int rise: 44          // how far the character rises above the banner

        // The Ashura mark, small, then the shell buttons
        RowLayout {
            id: topRow
            z: 1                                // over a character rising into it
            anchors {
                top: parent.top
                left: parent.left
            }
            spacing: 8
            Rectangle {
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: 4
                implicitWidth: 30
                implicitHeight: 30
                radius: 15
                color: Appearance.colors.colPrimaryContainer
                Text {
                    anchors.centerIn: parent
                    text: "阿"
                    font.family: "Noto Serif CJK JP"
                    font.pixelSize: 17
                    font.weight: Font.Bold
                    color: Appearance.colors.colOnPrimaryContainer
                }
            }
            ButtonGroup {
                id: systemButtonsRow
                color: "transparent"
                padding: 0
                spacing: 6

                QuickToggleButton {
                    // Each on a circle of the sidebar's own colour: unseen on the
                    // plain background, it keeps the button readable over a
                    // character rising behind it (who still shows between them)
                    colBackground: Appearance.colors.colLayer0
                    toggled: root.editMode
                    buttonIcon: "edit"
                    onClicked: root.editMode = !root.editMode
                    StyledToolTip {
                        text: Translation.tr("Edit quick toggles") + (root.editMode && Config.options.sidebar.quickToggles.style === "android" ? Translation.tr("\nLMB to enable/disable\nRMB to toggle size\nScroll to swap position") : "")
                    }
                }
                QuickToggleButton {
                    colBackground: Appearance.colors.colLayer0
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
                    colBackground: Appearance.colors.colLayer0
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
                    colBackground: Appearance.colors.colLayer0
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

        Rectangle {
            id: band
            anchors {
                left: parent.left
                right: parent.right
                bottom: parent.bottom
            }
            height: parent.height - topRow.height - 10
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
                visible: false                                  // drawn through the blur below
                source: header.cfg.enable && HeaderBanner.band ? "file://" + HeaderBanner.band : ""
                // Zoomed to cover the banner, short wallpapers too, around the
                // character
                readonly property real zoom: implicitWidth > 0 && implicitHeight > 0
                    ? Math.max(parent.width / implicitWidth, parent.height / implicitHeight) : 1
                width: implicitWidth * zoom
                height: implicitHeight * zoom
                x: Math.max(parent.width - width, Math.min(0, parent.width / 2 - HeaderBanner.focusX * width))
                y: Math.max(parent.height - height, Math.min(0, parent.height / 2 - HeaderBanner.focusY * height))
                asynchronous: true
                smooth: true
                mipmap: true
            }
            MultiEffect {                                       // well blurred behind a character, slightly when alone
                source: bandImage
                anchors.fill: bandImage
                visible: header.hasBand
                blurEnabled: true
                blurMax: 40
                blur: (header.hasChar ? header.cfg.blurWithCharacter : header.cfg.blurAlone) / 100
                brightness: header.hasChar ? -0.22 : -0.08
                saturation: header.hasChar ? 0.1 : 0.0
            }
            // A soft shade under the text, so it reads on bright wallpapers too
            Rectangle {
                visible: header.hasBand
                anchors {
                    left: parent.left
                    right: parent.right
                    bottom: parent.bottom
                }
                height: 120
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "transparent" }
                    GradientStop { position: 1.0; color: Qt.rgba(0, 0, 0, 0.55) }
                }
            }
        }

        // The character: on the banner's bottom edge, rising above its top,
        // clipped to the banner's rounded bottom corners.
        Item {
            id: charLayer
            anchors.fill: parent
            visible: header.hasChar
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Item {
                    width: charLayer.width
                    height: charLayer.height
                    Rectangle {
                        y: band.y
                        width: parent.width
                        height: band.height
                        radius: band.radius
                    }
                    Rectangle {
                        width: parent.width
                        height: band.y + band.radius
                    }
                }
            }
            Image {
                id: charImage
                source: header.cfg.enable && header.cfg.character && HeaderBanner.character ? "file://" + HeaderBanner.character : ""
                // As tall as the banner plus the rise, so it stands out of the top.
                // A wide one may be up to 30% wider than the banner for that, cut at
                // its sides (more on the side away from the head); wider still
                // (someone lying down, group shots) it is made smaller instead.
                readonly property real aspect: HeaderBanner.charHeight > 0 ? HeaderBanner.charWidth / HeaderBanner.charHeight : 0
                readonly property real fit: band.width - 16
                width: aspect > 0 ? Math.min(fit * 1.3, (band.height + header.rise) * aspect) : 0
                height: aspect > 0 ? width / aspect : 0
                // Decoded at the size it is shown: sharper than mipmapping a
                // big picture down
                sourceSize: Qt.size(Math.round(width), Math.round(height))
                y: header.height - height
                // Narrow enough: centred between the text's right end and the right
                // edge; wider: as far right as it goes (the text may sit over it);
                // wider than the banner: cut at both sides, the head's side less.
                readonly property real textEnd: textBlock.x + textBlock.width + 12
                readonly property real room: band.width - 8 - textEnd
                x: width <= room ? textEnd + (room - width) / 2
                    : width <= fit ? band.width - 8 - width
                    : (band.width - width) * (0.25 + 0.5 * HeaderBanner.headX)
                asynchronous: true
                smooth: true
            }
        }

        ColumnLayout {
            id: textBlock
            anchors {
                left: band.left
                leftMargin: 16
                bottom: band.bottom
                bottomMargin: 16
            }
            spacing: 0
            // White with a soft shadow over the picture, whatever the theme
            layer.enabled: header.hasBand
            layer.effect: MultiEffect {
                shadowEnabled: true
                shadowColor: "#000000"
                shadowOpacity: 0.8
                shadowBlur: 0.7
                shadowVerticalOffset: 1
            }
            StyledText {
                text: Qt.locale().toString(DateTime.clock.date, "dddd")
                font.pixelSize: 30
                font.weight: Font.DemiBold
                color: header.hasBand ? "#ffffff" : Appearance.colors.colOnLayer1
            }
            StyledText {
                text: Qt.locale().toString(DateTime.clock.date, "d MMMM") + "  ·  " + Translation.tr("up %1").arg(DateTime.uptime)
                font.pixelSize: Appearance.font.pixelSize.normal
                color: header.hasBand ? "#f0f0f0" : Appearance.colors.colSubtext
            }
        }
    }
}
