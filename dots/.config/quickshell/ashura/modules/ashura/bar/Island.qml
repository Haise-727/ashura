pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Hyprland

// The bar's island: one small floating capsule in the middle of the bar.
//
//   rest     workspace ticks, the time, the battery
//   hover    the window title and the song join in (a little wider)
//   news     it widens to say one thing and closes again: a notification
//            (app and title), a new song, the battery crossing a multiple of
//            10 percent, or the charger being plugged or unplugged
//   top edge the pointer on the screen's top edge above it opens the
//            dashboard, which grows out of the island (one shape)
//
// News waits its turn (one at a time), stays while the pointer is on the
// island, and is dropped while the dashboard is open. Everything is flat: no
// shadow, no glow.
Item {
    id: root

    // True while the bar must not be see-through (BarFill).
    property bool solid: false

    // 4 px in from the screen's edge; 32 px tall at rest, 40 expanded (hover,
    // dashboard out) so its circles and icons have room. It grows away from
    // the edge: down with the bar at the top, up with the bar at the bottom.
    readonly property real capsuleTop: 4
    readonly property real capsuleHeight: 32
    readonly property real expandedHeight: 40
    // (Bar.qml reserves capsuleTop + capsuleHeight = 36 px for it: windows
    // come up to the resting island.)
    readonly property real padX: 20
    // Extra height of this item beyond the bar, on the side away from the
    // screen's edge (BarContent sets it), so the hover zone below has room.
    // With the bar at the bottom the bar's own box starts that far down.
    property real overhang: 0
    readonly property bool atBottom: Config.options.bar.bottom
    readonly property real barTop: atBottom ? overhang : 0
    property alias dashboard: dashboardPanel
    // The only part of the bar that takes the pointer in this look (Bar.qml's
    // input mask): the island and its hover zone, less the 3 px along the
    // screen's edge (the dashboard's trigger strip lives there). Everywhere
    // else the clicks go through, to the sidebars' buttons under the bar.
    readonly property Item inputItem: inputArea
    Item {
        id: inputArea
        x: zone.x
        width: zone.width
        y: zone.y + (root.atBottom ? 0 : 3)
        height: zone.height - 3
    }

    // ---- news ---------------------------------------------------------
    QtObject {
        id: news
        property var current: null          // { kind, icon, image, text, sub, tone }
        property var queue: []
        property bool settled: false        // the first seconds after start-up bring no news
        function push(item) {
            if (!news.settled || GlobalStates.dashboardOpen || GlobalStates.screenLocked) return;
            // The same kind of news replaces what is waiting (or showing):
            // ten battery steps in a row are one line, not ten.
            if (news.current && news.current.kind === item.kind) {
                news.current = item;
                root.arm();
                return;
            }
            news.queue = [...news.queue.filter(q => q.kind !== item.kind), item];
            if (news.current === null) news.next();
        }
        function next() {
            if (news.queue.length === 0) { news.current = null; return; }
            news.current = news.queue[0];
            news.queue = news.queue.slice(1);
            root.arm();
        }
        function dismiss() { shown.stop(); news.current = null; pause.restart(); }
    }
    Timer { interval: 4000; running: true; onTriggered: news.settled = true }
    // How long a line stays; the pointer on the island holds it. (Started
    // by hand: restart() would break a bound `running`.)
    Timer {
        id: shown
        onTriggered: { news.current = null; pause.restart(); }
    }
    function arm() {
        if (news.current === null || hover.hovered) { shown.stop(); return; }
        shown.interval = news.current.hold ?? (news.current.kind === "notif" ? 4500 : 3500);
        shown.restart();
    }
    // A short breath between two lines
    Timer { id: pause; interval: 280; onTriggered: news.next() }
    Connections {
        target: GlobalStates
        function onDashboardOpenChanged() {
            if (!GlobalStates.dashboardOpen) return;
            news.queue = [];
            news.current = null;
        }
    }

    Connections {
        target: Notifications
        function onNotify(notif) {
            if (Notifications.popupInhibited) return;
            news.push({
                kind: "notif",
                image: Quickshell.iconPath(AppSearch.guessIcon(notif.appName), "image-missing"),
                text: notif.summary || notif.appName,
                sub: notif.summary ? notif.appName : ""
            });
        }
    }

    // Its width as it is now, and whether the bar has slid away, for what stands
    // beside it (the lyrics capsule)
    property bool tucked: false
    onTuckedChanged: root.tell(tellWidth)
    readonly property string screenName: root.QsWindow.window?.screen?.name ?? ""
    readonly property real tellWidth: capsule.width
    onTellWidthChanged: root.tell(tellWidth)
    onScreenNameChanged: root.tell(tellWidth)
    Component.onDestruction: root.tell(-1)
    function tell(w) {
        if (root.screenName === "") return;
        const all = Object.assign({}, GlobalStates.islands);
        if (w < 0) delete all[root.screenName];
        else all[root.screenName] = w;
        GlobalStates.islands = all;
        const away = Object.assign({}, GlobalStates.islandsTucked);
        away[root.screenName] = w >= 0 && root.tucked;
        GlobalStates.islandsTucked = away;
    }

    // A new song: the title changed while something is playing.
    readonly property string track: MprisController.activePlayer?.trackTitle ?? ""
    onTrackChanged: {
        if (track.length === 0 || !MprisController.activePlayer?.isPlaying) return;
        news.push({
            kind: "song",
            icon: "music_note",
            text: StringUtils.cleanMusicTitle(track),
            sub: MprisController.activePlayer?.trackArtist ?? ""
        });
    }

    // Battery: every 10 percent step, and the charger coming or going.
    property int lastStep: -1
    Component.onCompleted: lastStep = Math.floor(Battery.percentage * 10 + 1e-6)
    function batteryIcon() {
        if (Battery.isCharging) return "battery_charging_full";
        const bars = Math.max(0, Math.min(6, Math.round(Battery.percentage * 6)));
        return bars >= 6 ? "battery_full" : `battery_${bars}_bar`;
    }
    function batteryNews(sub) {
        news.push({
            kind: "battery",
            icon: root.batteryIcon(),
            text: `${Math.round(Battery.percentage * 100)}%`,
            sub: sub,
            tone: (Battery.isLow && !Battery.isCharging) ? "error" : ""
        });
    }
    Connections {
        target: Battery
        enabled: Battery.available
        function onPercentageChanged() {
            const step = Math.floor(Battery.percentage * 10 + 1e-6);
            if (step === root.lastStep) return;
            root.lastStep = step;
            root.batteryNews(Battery.isCharging ? Translation.tr("Charging") : "");
        }
        function onIsChargingChanged() {
            root.batteryNews(Battery.isCharging ? Translation.tr("Charging") : Translation.tr("On battery"));
        }
    }

    // ---- the capsule ----------------------------------------------------
    // Three layers in one capsule: rest, hover and news. Only one shows; they
    // crossfade while the capsule's width eases to the new layer's width. The
    // layers never re-lay themselves out while it moves (that stuttered).
    readonly property string timeShort: DateTime.time.replace(/\s*[AaPp]\.?[Mm]\.?$/, "")

    // The island's hover zone: the capsule plus a margin round it, up to the
    // screen's edge, and (while the dashboard is out) down across the gap to
    // it. Moving within it never closes anything; only pixel-perfect aim kept
    // a narrower one open. The capsule is its child, so hover over anything in
    // the capsule counts too.
    Item {
        id: zone
        anchors.horizontalCenter: parent.horizontalCenter
        // With the dashboard out the zone reaches across the gap to it: down
        // with the bar at the top, up with the bar at the bottom.
        // (to the card's edge, never onto it)
        readonly property real bridge: dashboardPanel.shown ? dashboardPanel.growGap + 2 : 0
        // How far the zone reaches from the screen's edge: the bar, or the
        // island plus the bridge when that is further.
        readonly property real reach: Math.max(Appearance.sizes.baseBarHeight,
            root.capsuleTop + capsule.height + bridge)
        y: root.atBottom ? root.barTop + Appearance.sizes.baseBarHeight - reach : 0
        height: reach
        // As wide as the island, or the dashboard while it is out, so the
        // pointer can cross the gap anywhere above the card.
        width: Math.max(capsule.width, bridge > 0 ? dashboardPanel.contentWidth : 0) + 24
        HoverHandler { id: hover; onHoveredChanged: root.arm() }

        BarFill {
            id: capsule
            anchors.horizontalCenter: parent.horizontalCenter
            height: showing === "hover" ? root.expandedHeight : root.capsuleHeight
            Behavior on height { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            // capsuleTop in from the screen's edge (the zone ends at that edge)
            y: root.atBottom ? zone.height - root.capsuleTop - height : root.capsuleTop
            // round, or squarer with Settings, Bar, Shape: Rect (as the pills)
            radius: Config.options.bar.cornerStyle === 2 ? 8 : height / 2
            solid: root.solid
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.86)
            clip: true

            // The dashboard being out counts as hover: the island stays wide with it.
            readonly property string showing: news.current !== null ? "news"
                : (hover.hovered || dashboardPanel.shown) ? "hover" : "rest"
            readonly property real restWidth: restRow.implicitWidth + root.padX * 2
            width: showing === "news" ? Math.max(restWidth, newsRow.implicitWidth + root.padX * 2)
                : showing === "hover" ? hoverRow.implicitWidth + root.padX * 2
                : restWidth
            Behavior on width { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }

            MouseArea {
                anchors.fill: parent
                // A click while news shows closes it (and follows it, if it leads
                // somewhere); otherwise it holds the dashboard open.
                onPressed: {
                    if (news.current === null) { dashboardPanel.pinned = !dashboardPanel.pinned; return; }
                    news.current.open?.();
                    news.dismiss();
                }
                z: -1
            }

            // Rest: the time in the very middle; the workspace ticks on its
            // left, the date and the battery on its right.
            // Both sides get the same width, so the time stays centred.
            IslandLayer {
                id: restRow
                name: "rest"
                showing: capsule.showing
                readonly property real side: Math.max(restLeft.implicitWidth, restRight.implicitWidth)
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: restRow.side
                    implicitHeight: capsule.height
                    WorkspaceTicks {
                        id: restLeft
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        height: capsule.height
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: root.timeShort
                    font.pixelSize: Appearance.font.pixelSize.large
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colBarInk
                }
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: restRow.side
                    implicitHeight: capsule.height
                    Row {
                        id: restRight
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        spacing: 12
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: DateTime.longDate
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colBarQuiet
                        }
                        BatteryIndicator {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: Battery.available
                        }
                    }
                }
            }

            // Hover (and while the dashboard is out): a dot in the very middle
            // between the time and the date. On the left the 阿 mark, the
            // window title, the workspaces as circles and the time; on the
            // right the date, the song, the icons and the battery. Both sides
            // get the same width, so the dot stays centred.
            IslandLayer {
                id: hoverRow
                name: "hover"
                showing: capsule.showing
                spacing: 10
                readonly property real side: Math.max(hoverLeft.implicitWidth, hoverRight.implicitWidth)
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: hoverRow.side
                    implicitHeight: capsule.height
                    Row {
                        id: hoverLeft
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        spacing: 14
                        LeftSidebarButton {
                            anchors.verticalCenter: parent.verticalCenter
                        }
                        ActiveWindow {
                            anchors.verticalCenter: parent.verticalCenter
                            height: capsule.height
                            slotWidth: 160
                            showSearchIcon: false
                        }
                        WorkspaceTicks {
                            anchors.verticalCenter: parent.verticalCenter
                            height: capsule.height
                            boxes: true
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: DateTime.time
                            font.pixelSize: Appearance.font.pixelSize.large
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colBarInk
                        }
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: "•"
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colBarQuiet
                }
                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitWidth: hoverRow.side
                    implicitHeight: capsule.height
                    Row {
                        id: hoverRight
                        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
                        spacing: 14
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            text: DateTime.longDate
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colBarQuiet
                        }
                        MusicSlot {
                            anchors.verticalCenter: parent.verticalCenter
                            height: capsule.height + 8      // its own capsule sits 4 px in
                            slotWidth: 200
                        }
                        IslandIcons {
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }

            // News: an icon (or the app's picture), the line, a quiet second line.
            IslandLayer {
                id: newsRow
                name: "news"
                showing: capsule.showing
                spacing: 10

                Item {
                    anchors.verticalCenter: parent.verticalCenter
                    width: 20
                    height: 20
                    Image {
                        anchors.fill: parent
                        visible: !!(news.current?.image)
                        source: news.current?.image ?? ""
                        sourceSize: Qt.size(40, 40)
                        fillMode: Image.PreserveAspectFit
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: !!(news.current?.icon)
                        fill: 1
                        text: news.current?.icon ?? ""
                        iconSize: Appearance.font.pixelSize.larger + 2
                        color: news.current?.tone === "error" ? Appearance.colors.colError : Appearance.colors.colBarAccent
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    text: news.current?.text ?? ""
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: news.current?.tone === "error" ? Appearance.colors.colError : Appearance.colors.colBarInk
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 320)
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (news.current?.sub ?? "").length > 0
                    text: news.current?.sub ?? ""
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colBarQuiet
                    elide: Text.ElideRight
                    width: Math.min(implicitWidth, 180)
                }
            }
        }
    }

    // ---- the dashboard, dropping out from under the island -----------------
    // It grows from just below the island, so the island stays on top and
    // usable (its workspaces, its battery) while the dashboard is out.
    DashboardPanel {
        id: dashboardPanel
        anchorItem: capsule
        growItem: capsule
        growItemHeight: root.expandedHeight     // it is expanded while the dashboard is out
        growBelow: true
        growRadius: capsule.radius
        growBorderColor: capsule.border.color
        attached: false
        holdHovered: hover.hovered
        // The top edge above the island, as wide as the island gets when
        // expanded, so the pointer can go up into the edge anywhere over it
        // without the island or the dashboard closing. Worked out from the
        // layers' fixed widths, never the live one: a strip that resized with
        // every frame of the island's animation made the whole thing stutter.
        readonly property real reach: Math.max(capsule.restWidth, hoverRow.implicitWidth + root.padX * 2) / 2 + 24
        triggerFromX: { root.width; return root.mapToItem(null, root.width / 2, 0).x - reach; }
        triggerToX: { root.width; return root.mapToItem(null, root.width / 2, 0).x + reach; }
    }
}
