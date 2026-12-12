import QtQuick
import QtQuick.Layouts
import Quickshell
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
    // Ashura: the bar's look (Config bar.style). "classic" keeps the pills with
    // media and workspaces around the clock; "line" and "outline" put the
    // window title, a compact media line and the workspaces on the left and
    // the clock alone in the middle; "island" shows only one small island in
    // the middle (workspaces, time, battery).
    readonly property string barStyle: Config.options.bar.style
    readonly property bool classic: barStyle === "classic"
    readonly property bool island: barStyle === "island"
    readonly property bool outlineBar: barStyle === "outline" && !Config.options.bar.outlinePills
    readonly property bool outlinePills: barStyle === "outline" && Config.options.bar.outlinePills
    readonly property string wsIndicator: classic ? "pill" : barStyle === "outline" ? "square" : "line"
    readonly property int centerSideModuleWidth: (useShortenedForm == 2) ? Appearance.sizes.barCenterSideModuleWidthHellaShortened : (useShortenedForm == 1) ? Appearance.sizes.barCenterSideModuleWidthShortened : Appearance.sizes.barCenterSideModuleWidth

    component VerticalBarSeparator: Rectangle {
        Layout.topMargin: Appearance.sizes.baseBarHeight / 3
        Layout.bottomMargin: Appearance.sizes.baseBarHeight / 3
        Layout.fillHeight: true
        implicitWidth: 1
        color: Appearance.colors.colOutlineVariant
    }

    // Background shadow
    Loader {
        active: Config.options.bar.showBackground && Config.options.bar.cornerStyle === 1 && Config.options.bar.floatStyleShadow
        anchors.fill: barBackground
        sourceComponent: StyledRectangularShadow {
            anchors.fill: undefined // The loader's anchors act on this, and this should not have any anchor
            target: barBackground
        }
    }
    // Background
    Rectangle {
        id: barBackground
        anchors {
            fill: parent
            margins: Config.options.bar.cornerStyle === 1 ? (Appearance.sizes.hyprlandGapsOut) : 0 // idk why but +1 is needed
        }
        color: !Config.options.bar.showBackground || root.island || root.outlinePills ? "transparent"
            : root.outlineBar ? ColorUtils.transparentize(Appearance.colors.colLayer0, 0.55)
            : Appearance.colors.colLayer0
        radius: Config.options.bar.cornerStyle === 1 ? Appearance.rounding.windowRounding : 0
        border.width: Config.options.bar.cornerStyle === 1 ? 1 : 0
        border.color: Appearance.colors.colLayer0Border

        // The see-through bar's thin line along its lower edge
        Rectangle {
            visible: root.outlineBar
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 1
            color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.65)
        }
    }

    // The workspaces in their group; right-click for the overview
    component WorkspacesGroup: BarGroup {
        padding: 4
        Workspaces {
            Layout.fillHeight: true
            indicatorStyle: root.wsIndicator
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
            spacing: 0
            visible: !root.island

            LeftSidebarButton { // Left sidebar button
                id: leftSidebarButton
                Layout.alignment: Qt.AlignVCenter
                Layout.leftMargin: Appearance.rounding.screenRounding
                colBackground: barLeftSideMouseArea.hovered ? Appearance.colors.colLayer1Hover : ColorUtils.transparentize(Appearance.colors.colLayer1Hover, 1)
            }

            ActiveWindow {
                Layout.leftMargin: 10 + (leftSidebarButton.visible ? 0 : Appearance.rounding.screenRounding)
                Layout.rightMargin: Appearance.rounding.screenRounding
                // Ashura: at most 60% of the space up to the middle section
                // (classic); with media and workspaces beside it, 260 px.
                Layout.maximumWidth: root.classic ? Math.round(leftSectionRowLayout.width * 0.6) : 260
                Layout.fillHeight: true
                visible: root.useShortenedForm === 0
                showSearchIcon: root.classic
            }
            // The newer styles: a compact media line, then the workspaces
            BarGroup {
                visible: !root.classic && compactMedia.activePlayer !== null
                Layout.rightMargin: 6
                Media {
                    id: compactMedia
                    compact: true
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
        anchors {
            top: parent.top
            bottom: parent.bottom
            horizontalCenter: parent.horizontalCenter
        }
        spacing: 4

        // The island's one background, behind the whole middle
        Rectangle {
            parent: middleSection.parent
            visible: root.island
            anchors {
                verticalCenter: middleSection.verticalCenter
                left: middleSection.left
                right: middleSection.right
                leftMargin: -6
                rightMargin: -6
            }
            height: Appearance.sizes.baseBarHeight - 8
            radius: 10
            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
        }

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
            visible: Config.options?.bar.borderless
        }

        WorkspacesGroup {
            id: middleCenterGroup
            visible: root.classic || root.island
            anchors.verticalCenter: parent.verticalCenter
        }

        VerticalBarSeparator {
            visible: Config.options?.bar.borderless
        }

        MouseArea {
            id: rightCenterGroup
            anchors.verticalCenter: parent.verticalCenter
            implicitWidth: root.classic ? root.centerSideModuleWidth : rightCenterGroupContent.implicitWidth
            implicitHeight: rightCenterGroupContent.implicitHeight

            // Ashura: the dashboard opens from the top edge of the screen (its
            // own trigger strip); a click on the clock also opens it, pinned.
            onPressed: dashboardPanel.pinned = !dashboardPanel.pinned

            DashboardPanel {
                id: dashboardPanel
                anchorItem: rightCenterGroup
                holdHovered: middleHover.hovered
                // The top-edge strip runs from the workspaces to the end of
                // the clock; the edge above the media pill opens nothing.
                triggerFromX: { middleSection.x; middleCenterGroup.x; middleSection.width; return (middleCenterGroup.visible ? middleCenterGroup : rightCenterGroup).mapToItem(null, 0, 0).x; }
                triggerToX: { middleSection.x; rightCenterGroup.x; rightCenterGroup.width; return rightCenterGroup.mapToItem(null, rightCenterGroup.width, 0).x; }
            }

            BarGroup {
                id: rightCenterGroupContent
                anchors.fill: parent
                padding: root.classic ? 5 : 10

                ClockWidget {
                    showDate: (Config.options.bar.verbose && root.useShortenedForm < 2 && !root.island)
                    Layout.alignment: Qt.AlignVCenter
                    Layout.fillWidth: true
                }
                // The island keeps the battery with the time
                BatteryIndicator {
                    visible: root.island && Battery.available
                    Layout.alignment: Qt.AlignVCenter
                    Layout.leftMargin: 8
                }

                // Ashura: screenshot, keyboard and theme live in the right
                // sidebar's toggles; the battery sits at the far right.
            }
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

        // Outlined pills: one outlined pill behind the indicators and the battery
        Rectangle {
            visible: root.outlinePills && rightSectionRowLayout.visible
            x: rightSidebarButton.x - 4
            width: barBattery.x + barBattery.width - rightSidebarButton.x + 12
            anchors.verticalCenter: parent.verticalCenter
            height: Appearance.sizes.baseBarHeight - 8
            radius: 8
            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.5)
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.65)
        }

        RowLayout {
            id: rightSectionRowLayout
            anchors.fill: parent
            spacing: 5
            layoutDirection: Qt.RightToLeft
            visible: !root.island

            // Ashura: the battery at the far right of the bar.
            BatteryIndicator {
                id: barBattery
                visible: Battery.available
                Layout.alignment: Qt.AlignRight | Qt.AlignVCenter
                Layout.rightMargin: Appearance.rounding.screenRounding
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
                property color colText: toggled ? Appearance.m3colors.m3onSecondaryContainer : Appearance.colors.colOnLayer0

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
                        Layout.alignment: Qt.AlignVCenter
                        Layout.rightMargin: indicatorsRowLayout.realSpacing
                        text: "keyboard"
                        fill: GlobalStates.oskOpen ? 1 : 0
                        iconSize: Appearance.font.pixelSize.larger
                        color: GlobalStates.oskOpen ? Appearance.colors.colPrimary : rightSidebarButton.colText
                        MouseArea {
                            anchors.fill: parent
                            anchors.margins: -4
                            cursorShape: Qt.PointingHandCursor
                            onPressed: mouse => { mouse.accepted = true; GlobalStates.oskOpen = !GlobalStates.oskOpen; }
                        }
                    }
                    // The network icon with its traffic as sliding chevrons.
                    NetworkIndicator {
                        Layout.alignment: Qt.AlignVCenter
                        color: rightSidebarButton.colText
                    }
                    // Ashura: volume in place of the Bluetooth icon (Bluetooth is in
                    // the sidebar's toggles). Hover it for the per-app mixer.
                    MaterialSymbol {
                        id: volumeIcon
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

            SysTray {
                visible: root.useShortenedForm === 0
                Layout.fillWidth: false
                Layout.fillHeight: true
                invertSide: Config?.options.bar.bottom
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
            }
        }
    }
}
