import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Hyprland
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item { // Bar content region
    id: root

    property var screen: root.QsWindow.window?.screen
    property var brightnessMonitor: Brightness.getMonitorForScreen(screen)
    property real useShortenedForm: (Appearance.sizes.barHellaShortenScreenWidthThreshold >= screen?.width) ? 2 : (Appearance.sizes.barShortenScreenWidthThreshold >= screen?.width) ? 1 : 0
    // Ashura: the bar's look (Config bar.style).
    //   line     one plain bar: the 阿 mark, the window title in a fixed slot and
    //            the workspaces as ticks on the left, the clock in the middle,
    //            the song, tray, indicators and battery on the right
    //   outline  the same pieces, each group in its own outlined pill
    //   island   one small island in the middle that grows for news
    //            (Island.qml); no bar
    //   classic  rounded groups in a full bar, the workspaces beside the clock
    readonly property string barStyle: Config.options.bar.style
    readonly property bool classic: barStyle === "classic"
    readonly property bool island: barStyle === "island"
    readonly property bool pills: barStyle === "outline"
    readonly property bool ticks: !classic && !pills        // the workspaces as ticks (line, island)
    readonly property int centerSideModuleWidth: (useShortenedForm == 2) ? Appearance.sizes.barCenterSideModuleWidthHellaShortened : (useShortenedForm == 1) ? Appearance.sizes.barCenterSideModuleWidthShortened : Appearance.sizes.barCenterSideModuleWidth

    // The fills must be solid (not frosted) while the dashboard hangs from the
    // bar, or while a window sits under it (a floating window dragged up, say),
    // so the text never depends on what is behind.
    readonly property HyprlandMonitor monitor: Hyprland.monitorFor(screen)
    readonly property bool windowUnder: {
        const mon = HyprlandData.monitors.find(m => m.id === root.monitor?.id);
        if (!mon) return false;
        const band = Appearance.sizes.barHeight;
        return HyprlandData.windowList.some(w => w.mapped && !w.hidden
            && w.workspace.id === mon.activeWorkspace?.id && w.monitor === mon.id
            && (Config.options.bar.bottom ? w.at[1] + w.size[1] > mon.y + mon.height - band : w.at[1] < mon.y + band));
    }
    readonly property bool solidNow: GlobalStates.dashboardOpen || root.windowUnder

    // Quiet icons: the tray and status icons rest at a lower strength and come
    // up with the pointer on the bar, or when something needs you.
    HoverHandler { id: barHover }
    readonly property bool needsYou: Notifications.unread > 0 || Battery.isLow || GlobalStates.sidebarRightOpen
    readonly property bool iconsUp: !Config.options.bar.quietIcons || barHover.hovered || needsYou
    property real iconAlpha: iconsUp ? 1 : 0.62
    Behavior on iconAlpha { NumberAnimation { duration: 200 } }

    component VerticalBarSeparator: Rectangle {
        Layout.topMargin: Appearance.sizes.baseBarHeight / 3
        Layout.bottomMargin: Appearance.sizes.baseBarHeight / 3
        Layout.fillHeight: true
        implicitWidth: 1
        color: Appearance.colors.colOutlineVariant
    }

    // Background shadow
    Loader {
        active: !root.island && !root.pills && Config.options.bar.cornerStyle === 1 && Config.options.bar.floatStyleShadow
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined // The loader's anchors act on this, and this should not have any anchor
            target: barBackground
        }
    }
    // Background: the full bar (line and classic). The pill and island styles
    // draw their own fills.
    BarFill {
        id: barBackground
        visible: !root.island && !root.pills
        solid: root.solidNow
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0 // idk why but +1 is needed
        }
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border

        // Frosted, the bar needs a line to end on
        Rectangle {
            visible: BarGlass.enabled
            anchors { left: parent.left; right: parent.right; bottom: Config.options.bar.bottom ? undefined : parent.bottom; top: Config.options.bar.bottom ? parent.top : undefined }
            height: 1
            color: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.86)
        }
    }

    // The workspaces in their group; right-click for the overview
    component WorkspacesGroup: BarGroup {
        padding: 4
        solid: root.solidNow
        WorkspaceTicks {
            visible: root.ticks
            Layout.fillHeight: true
        }
        Workspaces {
            visible: !root.ticks
            Layout.fillHeight: true
            indicatorStyle: root.pills ? "square" : "pill"
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.RightButton
                onPressed: event => {
                    if (event.button === Qt.RightButton)
                        GlobalStates.overviewOpen = !GlobalStates.overviewOpen;
                }
            }
        }
    }

    FocusedScrollMouseArea { // Left side | scroll to change brightness
        id: barLeftSideMouseArea

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: parent.left
            right: middleSection.left
        }
        implicitWidth: leftSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        // Ashura: no brightness scroll on the bar
        onPressed: event => {
            if (event.button === Qt.LeftButton)
                GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        }

        // Visual content

        RowLayout {
            id: leftSectionRowLayout
            anchors.fill: parent
            spacing: 8
            visible: !root.island

            // The 阿 mark and the window title: in the outlined bar one pill.
            BarGroup {
                plain: root.classic
                padding: root.pills ? 6 : 0
                solid: root.solidNow
                Layout.leftMargin: Appearance.rounding.screenRounding
                LeftSidebarButton { // Left sidebar button
                    id: leftSidebarButton
                    Layout.alignment: Qt.AlignVCenter
                    colBackground: barLeftSideMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                }
                ActiveWindow {
                    Layout.leftMargin: 4
                    Layout.rightMargin: root.pills ? 6 : 0
                    // Classic: at most 60% of the space up to the middle section.
                    // The others: a fixed 260 px slot, so a title never moves
                    // what is beside it.
                    Layout.maximumWidth: root.classic ? Math.round(leftSectionRowLayout.width * 0.6) : 260
                    Layout.fillHeight: true
                    slotWidth: root.classic ? 0 : 260
                    visible: root.useShortenedForm === 0
                    showSearchIcon: root.classic
                }
            }
            WorkspacesGroup {
                visible: !root.classic
            }
            Item { Layout.fillWidth: true }
        }
    }

    Row { // Middle section
        id: middleSection
        HoverHandler { id: middleHover }    // keeps an open dashboard open (Ashura)
        visible: !root.island
        anchors {
            top: parent.top
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
        }
        spacing: 4

        BarGroup {
            id: leftCenterGroup
            visible: root.classic
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.centerSideModuleWidth

            // Ashura: CPU/RAM moved to the dashboard (hover the clock).
            Media {
                Layout.fillWidth: true
            }
        }

        VerticalBarSeparator {
            visible: root.classic && Config.options?.bar.borderless
        }

        WorkspacesGroup {
            id: middleCenterGroup
            visible: root.classic
            anchors.verticalCenter: parent.verticalCenter
        }

        VerticalBarSeparator {
            visible: root.classic && Config.options?.bar.borderless
        }

        MouseArea {
            id: rightCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.classic ? root.centerSideModuleWidth : rightCenterGroupContent.implicitWidth
            implicitHeight: rightCenterGroupContent.implicitHeight

            // Ashura: the dashboard opens from the top edge of the screen (its
            // own trigger strip); a click on the clock also opens it, pinned.
            onPressed: dashboardPanel.pinned = !dashboardPanel.pinned

            // Where the dashboard comes from depends on the look: the line and
            // classic bars are one piece, so it hangs from the bar (which turns
            // solid); the outlined bar has only pills, so the dashboard grows
            // out of the clock pill; the island has its own (Island.qml).
            DashboardPanel {
                id: dashboardPanel
                anchorItem: rightCenterGroup
                disabled: root.island
                attached: !root.pills
                growItem: root.pills ? rightCenterGroupContent.pill : null
                growRadius: 8
                growBorderColor: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.65)
                growFromAlpha: (BarGlass.enabled && !root.solidNow) ? BarGlass.tint : 1
                holdHovered: middleHover.hovered
                // The top-edge strip runs over the clock (and, in the classic
                // bar, from the workspaces beside it); the edge above the media
                // pill opens nothing.
                triggerFromX: { middleSection.x; middleCenterGroup.x; middleSection.width; return (root.classic ? middleCenterGroup : rightCenterGroup).mapToItem(null, 0, 0).x - (root.classic ? 0 : 30); }
                triggerToX: { middleSection.x; rightCenterGroup.x; rightCenterGroup.width; return rightCenterGroup.mapToItem(null, rightCenterGroup.width, 0).x + (root.classic ? 0 : 30); }
            }

            BarGroup {
                id: rightCenterGroupContent
                anchors.fill: parent
                padding: root.classic ? 5 : 10
                solid: root.solidNow

                ClockWidget {
                    showDate: (Config.options.bar.verbose && root.useShortenedForm < 2)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                }

                // Ashura: screenshot, keyboard and theme live in the right
                // sidebar's toggles; the battery sits at the far right.
            }
        }
    }

    // The island (its own dashboard, news and hover)
    Loader {
        anchors.fill: parent
        active: root.island
        sourceComponent: Island {
            solid: root.solidNow
        }
    }

    FocusedScrollMouseArea { // Right side | scroll to change volume
        id: barRightSideMouseArea

        anchors {
            top: parent.top
            bottom: parent.bottom
            left: middleSection.right
            right: parent.right
        }
        implicitWidth: rightSectionRowLayout.implicitWidth
        implicitHeight: Appearance.sizes.baseBarHeight

        // Ashura: no volume scroll on the bar
        onPressed: event => {
            if (event.button === Qt.LeftButton) {
                GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
            }
        }

        // Visual content

        RowLayout {
            id: rightSectionRowLayout
            anchors.fill: parent
            spacing: 8
            layoutDirection: Qt.RightToLeft
            visible: !root.island

            // The battery at the far right (a pill of its own in the outlined bar).
            BarGroup {
                visible: Battery.available
                plain: !root.pills
                padding: root.pills ? 8 : 0
                solid: root.solidNow
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                Layout.rightMargin: Appearance.rounding.screenRounding
                BatteryIndicator {
                    id: barBattery
                    Layout.alignment: Qt.AlignVCenter
                }
            }

            // The song, the tray and the indicators: in the outlined bar one pill.
            BarGroup {
                plain: !root.pills
                padding: root.pills ? 8 : 0
                solid: root.solidNow
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter

                MusicSlot {
                    visible: root.useShortenedForm === 0 && !root.classic
                    Layout.alignment: Qt.AlignVCenter
                    Layout.rightMargin: 6
                }
                SysTray {
                    visible: root.useShortenedForm === 0
                    opacity: root.iconAlpha
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    invertSide: Config?.options.bar.bottom
                }
                RippleButton { // Right sidebar button
                    id: rightSidebarButton

                    Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                    Layout.rightMargin: 2
                    Layout.fillWidth: false

                    implicitWidth: indicatorsRowLayout.implicitWidth + 10 * 2
                    implicitHeight: indicatorsRowLayout.implicitHeight + 5 * 2

                    buttonRadius: Appearance.rounding.full
                    colBackground: barRightSideMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
                    colBackgroundHover: Appearance.colors.colLayer1Hover
                    colRipple: Appearance.colors.colLayer1Active
                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                    colRippleToggled: Appearance.colors.colSecondaryContainerActive
                    toggled: GlobalStates.sidebarRightOpen
                    property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colBarInk

                    Behavior on colText {
                        animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
                    }

                    onPressed: {
                        GlobalStates.sidebarRightOpen = !GlobalStates.sidebarRightOpen;
                    }

                    RowLayout {
                        id: indicatorsRowLayout
                        anchors.centerIn: parent
                        property real realSpacing: 15
                        spacing: 0

                        Revealer {
                            reveal: Audio.sink?.audio?.muted ?? false
                            Layout.fillHeight: true
                            Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                            Behavior on Layout.rightMargin {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            MaterialSymbol {
                                text: "volume_off"
                                iconSize: Appearance.font.pixelSize.larger
                                color: rightSidebarButton.colText
                            }
                        }
                        Revealer {
                            reveal: Audio.source?.audio?.muted ?? false
                            Layout.fillHeight: true
                            Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                            Behavior on Layout.rightMargin {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            MaterialSymbol {
                                text: "mic_off"
                                iconSize: Appearance.font.pixelSize.larger
                                color: rightSidebarButton.colText
                            }
                        }
                        HyprlandXkbIndicator {
                            opacity: root.iconAlpha
                            Layout.alignment: Qt.AlignVCenter
                            Layout.rightMargin: indicatorsRowLayout.realSpacing
                            color: rightSidebarButton.colText
                        }
                        Revealer {
                            reveal: Notifications.silent || Notifications.unread > 0
                            Layout.fillHeight: true
                            Layout.rightMargin: reveal ? indicatorsRowLayout.realSpacing : 0
                            implicitHeight: reveal ? notificationUnreadCount.implicitHeight : 0
                            implicitWidth: reveal ? notificationUnreadCount.implicitWidth : 0
                            Behavior on Layout.rightMargin {
                                animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                            }
                            NotificationUnreadCount {
                                id: notificationUnreadCount
                            }
                        }
                        // Ashura: on-screen keyboard toggle. Its own click area, so a
                        // click here does not also open the sidebar.
                        MaterialSymbol {
                            id: oskIcon
                            opacity: root.iconAlpha
                            Layout.alignment: Qt.AlignVCenter
                            Layout.rightMargin: indicatorsRowLayout.realSpacing
                            text: "keyboard"
                            fill: GlobalStates.oskOpen ? 1 : 0
                            iconSize: Appearance.font.pixelSize.larger
                            color: GlobalStates.oskOpen ? Appearance.colors.colBarAccent : rightSidebarButton.colText
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onPressed: mouse => { mouse.accepted = true; GlobalStates.oskOpen = !GlobalStates.oskOpen; }
                            }
                        }
                        // The network icon with its traffic as sliding chevrons.
                        NetworkIndicator {
                            opacity: root.iconAlpha
                            Layout.alignment: Qt.AlignVCenter
                            color: rightSidebarButton.colText
                        }
                        // Ashura: volume in place of the Bluetooth icon (Bluetooth is in
                        // the sidebar's toggles). Hover it for the per-app mixer.
                        MaterialSymbol {
                            id: volumeIcon
                            opacity: root.iconAlpha
                            Layout.leftMargin: indicatorsRowLayout.realSpacing
                            readonly property real vol: Audio.sink?.audio.volume ?? 0
                            text: (Audio.sink?.audio.muted ?? false) ? "volume_off" : vol > 0.66 ? "volume_up" : vol > 0 ? "volume_down" : "volume_mute"
                            iconSize: Appearance.font.pixelSize.larger
                            color: rightSidebarButton.colText
                            HoverHandler { id: volumeHover }
                            MixerPanel {
                                anchorItem: volumeIcon
                                targetHovered: volumeHover.hovered
                            }
                        }
                    }
                }


            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }
}
