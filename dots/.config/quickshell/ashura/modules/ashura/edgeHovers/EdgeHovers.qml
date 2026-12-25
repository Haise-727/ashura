import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.lyrics
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura edge hovers. Thin strips in the middle of three screen edges, each with a
// small highlight that grows while the pointer is on it (as in the old Ashura
// shell). No dragging: this touchpad cannot drag reliably.
//
//   right   hover -> volume and brightness sliders (caelestia-style); click the
//                    edge or the panel -> the full right sidebar.
//                    The same sliders pop up when volume or brightness changes
//                    (replaces the old on-screen display).
//   left    hover -> a rail of icons (translator, booru); an icon opens the
//           sidebar on that tab. Click -> sidebar.
//   bottom  hover -> the music card; it stays while the pointer is on it.
//           With "lyrics on the music edge" a short tab stands there with the
//           line, and pointing at it brings the card up too.
//           With the bar at the bottom (Settings, Bar) the music edge is the
//           top one instead, so it never meets the bar's dashboard edge.
//
// The left strip is on the Top layer, so fullscreen windows cover it; the right
// and bottom strips are on Overlay and still answer over a fullscreen window.
// (The top edge's dashboard stays quiet in fullscreen: HoverPanel.)
// IPC: `qs -c ashura ipc call edgeHovers toggle` (all strips on/off).
Scope {
    id: root
    property bool enabled: true
    readonly property int depth: 3              // px of edge that reacts
    readonly property int graceMs: 300          // time to move from edge to panel

    // Every edge panel follows one rule: only the edge strip opens it. Hover
    // on the panel itself only keeps an OPEN panel open, and a closing panel
    // takes no input. Otherwise a pointer crossing a panel while it slid
    // away brought it straight back and blocked what was beneath it.

    // ---- right: sliders ----
    property bool rightEdgeHovered: false
    property bool slidersHovered: false
    property bool slidersOpen: false
    // Each edge can be switched off in Settings, Edges.
    readonly property bool slidersShown: AshuraSettings.edgeRight && !GlobalStates.sidebarRightOpen && !GlobalStates.screenLocked
        && root.slidersOpen
    function updateSliders() {
        if (root.rightEdgeHovered) root.slidersOpen = true;
        else if (!root.slidersHovered && !rightGrace.running) root.slidersOpen = false;
    }
    onSlidersOpenChanged: if (!slidersOpen) root.slidersHovered = false

    // ---- left: the icon rail ----
    property bool leftEdgeHovered: false
    property bool railHovered: false
    property bool railOpen: false                 // set on arrival at the edge, cleared after the grace
    readonly property bool railShown: AshuraSettings.edgeLeft && root.railOpen
        && !GlobalStates.sidebarLeftOpen && !GlobalStates.screenLocked
    Timer { id: railGrace; interval: root.graceMs; onTriggered: if (!root.leftEdgeHovered && !root.railHovered) root.railOpen = false }
    onLeftEdgeHoveredChanged: if (!leftEdgeHovered) railGrace.restart()
    onRailHoveredChanged: if (!railHovered) railGrace.restart()
    onRailOpenChanged: if (!railOpen) root.railHovered = false

    // ---- bottom (or top): music ----
    readonly property bool musicAtTop: Config.options.bar.bottom
    property bool bottomEdgeHovered: false
    property bool tabHovered: false          // the lyrics tab on the edge is pointed at
    // (a function, not a property: the change handlers run before a binding would update)
    function pointed() { return root.bottomEdgeHovered || root.tabHovered; }
    // lyrics on the music edge: the tab, and the line in the bar
    readonly property bool edgeLyrics: Lyrics.desktopStyle === "edge" && Lyrics.desktopEnabled
        && Lyrics.status === "found" && Lyrics.synced
    Binding { target: GlobalStates; property: "musicBarShown"; value: root.musicShown }
    property bool musicHovered: false
    property bool musicOpen: false
    readonly property bool musicShown: AshuraSettings.edgeBottom && !GlobalStates.overviewOpen && !GlobalStates.screenLocked
        && root.musicOpen
    // Pinned: opened by Super+M or a click on the bar's media pill. It stays
    // until the same key or click again, or until the pointer has been on it
    // and leaves. If the pointer never comes, it closes by itself after 6 s.
    property bool musicPinned: false
    function toggleMusic() {
        root.musicPinned = !root.musicPinned;
        musicPinTimeout.interval = 6000;
        if (root.musicPinned) musicPinTimeout.restart();
        root.updateMusic();
    }
    Timer { id: musicPinTimeout; interval: 6000; onTriggered: if (!root.musicHovered) { root.musicPinned = false; root.updateMusic(); } }

    // A new song: the bar comes up for 2 s to say what is playing, then goes (it stays while pointed at, as always). Only for a
    // new title that is really playing (a browser tab that changes page
    // while paused does not count), not over a fullscreen window, and not
    // when the full player is open (it shows the song already).
    property string lastTitle: ""
    // Not for a fast stream of titles (YouTube Shorts, skipping through a
    // playlist): only when the song before played for a while, and not more
    // often than every half minute.
    property double lastTitleAt: 0
    property double lastPopAt: 0
    readonly property int minSongMs: 40000
    readonly property int popCooldownMs: 30000
    Connections {
        target: MprisController.activePlayer
        function onTrackTitleChanged() { songSettle.restart(); }
    }
    Connections {
        target: MprisController
        function onActivePlayerChanged() { songSettle.restart(); }
    }
    // Players send the title, then the playing state: look once both are in.
    Timer {
        id: songSettle
        interval: 600
        onTriggered: {
            const p = MprisController.activePlayer;
            const title = p?.trackTitle ?? "";
            if (PaperMusic.isOurs(p)) return;   // wallpaper music changes with every wallpaper: no pop
            if (title === "" || title === root.lastTitle) return;
            root.lastTitle = title;
            const now = Date.now(), playedFor = now - root.lastTitleAt;
            root.lastTitleAt = now;
            if (playedFor < root.minSongMs || now - root.lastPopAt < root.popCooldownMs) return;
            const fullscreen = Hyprland.focusedMonitor?.activeWorkspace?.hasFullscreen ?? false;
            // osdArmed: not for what was already playing when the shell started
            if (!root.osdArmed || !p.isPlaying || fullscreen || GlobalStates.musicPlayerOpen) return;
            if (!root.musicOpen) {
                root.lastPopAt = now;
                root.musicPinned = true;
                musicPinTimeout.interval = 2000;
                musicPinTimeout.restart();
                root.updateMusic();
            }
        }
    }
    // The full player closing leaves the pointer on the bottom edge it was opened from;
    // the music bar then came up for a moment and went when the pointer moved on. It
    // waits for the pointer to leave the edge once.
    property bool musicSuppressed: false
    Connections {
        target: GlobalStates
        function onMusicPlayerOpenChanged() { if (!GlobalStates.musicPlayerOpen && root.bottomEdgeHovered) root.musicSuppressed = true; }
    }
    function updateMusic() {
        if (!root.pointed()) root.musicSuppressed = false;
        // Pointed at: it opens after 130 ms of that, so a pointer only passing the edge (to
        // a window, a tab, the screen's corner) does not make its outline come up and go
        if (root.pointed() && !root.musicSuppressed && !root.musicPinned && !root.musicOpen) {
            if (!musicHoverDelay.running) musicHoverDelay.restart();
            return;
        }
        musicHoverDelay.stop();
        if ((root.pointed() && !root.musicSuppressed) || root.musicPinned) root.musicOpen = true;
        else if (!root.musicHovered && !bottomGrace.running) root.musicOpen = false;
    }
    onMusicOpenChanged: if (!musicOpen) root.musicHovered = false

    Timer { id: rightGrace; interval: root.graceMs; onTriggered: root.updateSliders() }
    Timer { id: musicHoverDelay; interval: 130; onTriggered: { if (root.pointed() && !root.musicSuppressed) root.musicOpen = true; } }
    Timer { id: bottomGrace; interval: 150; onTriggered: root.updateMusic() }    // short: it closes almost at once
    onRightEdgeHoveredChanged: { if (!rightEdgeHovered) rightGrace.restart(); root.updateSliders(); }
    onSlidersHoveredChanged: { if (!slidersHovered) rightGrace.restart(); root.updateSliders(); }
    onBottomEdgeHoveredChanged: { if (!bottomEdgeHovered) bottomGrace.restart(); root.updateMusic(); }
    onTabHoveredChanged: { if (!tabHovered) bottomGrace.restart(); root.updateMusic(); }
    onMusicHoveredChanged: {
        if (!musicHovered) { root.musicPinned = false; bottomGrace.restart(); }
        else musicPinTimeout.stop();
        root.updateMusic();
    }

    // On-screen display: a ripple out of the right edge when a value changes
    // (EdgeRipple). Not during the first seconds, while devices report their
    // initial values, and not while the dial is out (it already shows them).
    property bool osdArmed: false
    property string rippleKind: "volume"
    property int rippleSerial: 0
    readonly property bool rippleOn: rippleTimer.running
    Timer { interval: 2500; running: true; onTriggered: root.osdArmed = true }
    Timer { id: rippleTimer; interval: 1600 }
    function osd(kind) {
        if (!root.osdArmed || !AshuraSettings.edgeOsd || root.slidersShown || GlobalStates.screenLocked) return;
        root.rippleKind = kind;
        root.rippleSerial++;
        rippleTimer.restart();
    }
    Connections {
        target: Audio.sink?.audio ?? null
        function onVolumeChanged() { root.osd("volume"); }
        function onMutedChanged() { root.osd("volume"); }
    }
    Connections {
        target: Brightness.monitors[0] ?? null
        function onBrightnessChanged() { root.osd("brightness"); }
    }

    function openSidebar(side) {
        root.rightEdgeHovered = false;
        root.slidersHovered = false;
        rightGrace.stop();
        root.slidersOpen = false;
        rippleTimer.stop();
        root.railOpen = false;
        GlobalStates.sidebarLeftOpen = side === "left";
        GlobalStates.sidebarRightOpen = side === "right";
    }

    // The music card reads bars from the shared cava while it is up.

    // ------------------------------------------------------------ edge strip
    component Strip: PanelWindow {
        id: strip
        required property string side
        required property var screenRef
        property alias hovered: area.containsMouse
        property bool edgeOn: true               // this edge's switch in Settings
        property bool showHighlight: true        // the growing line; off where a panel already answers the hover
        property bool overFullscreen: false      // Overlay layer: still reachable over a fullscreen window
        signal clicked()
        screen: screenRef
        readonly property bool vertical: side === "left" || side === "right"
        anchors { left: side === "left"; right: side === "right"; bottom: side === "bottom"; top: side === "top" }
        implicitWidth: vertical ? root.depth : Math.round((screenRef?.width ?? 1920) * 0.30)
        implicitHeight: vertical ? Math.round((screenRef?.height ?? 1080) * 0.40) : root.depth
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: `quickshell:edgeHover:${side}`
        WlrLayershell.layer: overFullscreen ? WlrLayer.Overlay : WlrLayer.Top
        visible: root.enabled && edgeOn

        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: strip.clicked()
        }
        // The highlight: a short line that grows and brightens on hover.
        Rectangle {
            anchors.centerIn: parent
            width: strip.vertical ? 3 : (area.containsMouse ? parent.width * 0.75 : parent.width * 0.3)
            height: strip.vertical ? (area.containsMouse ? parent.height * 0.75 : parent.height * 0.3) : 3
            radius: 2
            color: Appearance.colors.colPrimary
            opacity: (strip.showHighlight && area.containsMouse) ? 0.9 : 0.0
            Behavior on width { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on height { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
    }

    Variants {
        model: Quickshell.screens
        Scope {
            id: perScreen
            required property var modelData

            // ---- right
            Strip {
                side: "right"; screenRef: perScreen.modelData; edgeOn: AshuraSettings.edgeRight
                overFullscreen: true                     // the dial works over a fullscreen video too
                onHoveredChanged: root.rightEdgeHovered = hovered
                onClicked: root.openSidebar("right")
            }
            PanelWindow {
                id: slidersWin
                screen: perScreen.modelData
                anchors.right: true
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "quickshell:edgeSliders"
                WlrLayershell.layer: WlrLayer.Overlay
                implicitWidth: slidersCard.implicitWidth
                implicitHeight: slidersCard.implicitHeight
                visible: root.slidersShown || slidersCard.slide < 1
                mask: Region { item: root.slidersShown ? slidersHoverRoot : noSliderInput }
                Item { id: noSliderInput; width: 0; height: 0 }

                // Hover is checked on the whole window, flush with the screen
                // edge: a margin between the edge and the card made the panel
                // hide and reopen every second with the pointer on the edge.
                // A handler, not a MouseArea: the sliders take hover themselves.
                // The card is a CHILD of this item, so its HoverHandler still sees
                // the pointer while the sliders take hover for themselves (a
                // handler on a sibling lost it: the panel closed and reopened).
                Item {
                    id: slidersHoverRoot
                    anchors.fill: parent
                    HoverHandler { onHoveredChanged: root.slidersHovered = hovered && root.slidersOpen }
                }

                // The arc dial (panel style R2a), sliding out of the edge.
                Item {
                    id: slidersCard
                    parent: slidersHoverRoot
                    property real slide: root.slidersShown ? 0 : 1      // 0 = in, 1 = out
                    Behavior on slide { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                    x: slide * (width + 2)
                    implicitWidth: dial.implicitWidth
                    implicitHeight: dial.implicitHeight
                    ArcDial {
                        id: dial
                        anchors.fill: parent
                        screenRef: perScreen.modelData
                        onClicked: root.openSidebar("right")
                    }
                }
            }

            // Volume or brightness changed from a key: a ripple out of the edge
            // with the new value (panel style X3). Click-through, never focused.
            PanelWindow {
                id: rippleWin
                screen: perScreen.modelData
                anchors.right: true
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "quickshell:edgeRipple"
                WlrLayershell.layer: WlrLayer.Overlay
                implicitWidth: 210
                implicitHeight: 420
                visible: root.rippleOn
                mask: Region { item: noRippleInput }
                Item { id: noRippleInput; width: 0; height: 0 }
                EdgeRipple {
                    anchors.fill: parent
                    kind: root.rippleKind
                    serial: root.rippleSerial
                    screenRef: perScreen.modelData
                }
            }

            // ---- left: a rail of icons joined to the edge (panel style L3).
            // Resting on the edge pushes it out; an icon opens the sidebar on
            // that tab. A click on the edge itself opens the sidebar at once.
            Strip {
                id: leftStrip
                side: "left"; screenRef: perScreen.modelData; edgeOn: AshuraSettings.edgeLeft
                showHighlight: false                     // the rail is the answer to the hover
                onClicked: root.openSidebar("left")
                // Instant, like the right edge. Only a fresh arrival counts:
                // closing the sidebar with the pointer still there must not
                // bring the rail back.
                onHoveredChanged: {
                    root.leftEdgeHovered = hovered;
                    if (hovered && !GlobalStates.sidebarLeftOpen) root.railOpen = true;
                }
            }
            PanelWindow {
                id: railWin
                screen: perScreen.modelData
                anchors.left: true
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "quickshell:edgeRail"
                WlrLayershell.layer: WlrLayer.Overlay
                readonly property real fillet: Appearance.rounding.screenRounding
                implicitWidth: railCard.width
                implicitHeight: railCard.height + fillet * 2
                // Always mapped, empty and click-through while closed (as the
                // music bar), so opening never waits for a new window.
                visible: true
                mask: Region { item: root.railShown ? railHoverRoot : noRailInput }
                Item { id: noRailInput; width: 0; height: 0 }

                Item {
                    id: railHoverRoot
                    anchors.fill: parent
                    HoverHandler { onHoveredChanged: root.railHovered = hovered && root.railOpen }

                    Item {
                        id: railSlide
                        property real slide: root.railShown ? 0 : 1      // 0 = out, 1 = tucked away
                        Behavior on slide { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                        width: parent.width
                        height: parent.height
                        x: -slide * (width + 2)

                        Rectangle {
                            id: railCard
                            y: railWin.fillet
                            width: railCol.implicitWidth + 16
                            height: railCol.implicitHeight + 20
                            color: Appearance.colors.colLayer0
                            topRightRadius: Appearance.rounding.large
                            bottomRightRadius: Appearance.rounding.large
                            // A click on the rail itself (not an icon) opens the
                            // sidebar on the tool it had last.
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openSidebar("left")
                            }

                            ColumnLayout {
                                id: railCol
                                anchors.centerIn: parent
                                spacing: 8
                                Repeater {
                                    model: [
                                        { icon: "g_translate", tab: "translator" },
                                        { icon: "bookmark_heart", tab: "booru" },
                                        { icon: "photo_library", tab: "images" }
                                    ]
                                    delegate: RippleButton {
                                        required property var modelData
                                        // No lasting highlight: the rail only shows while
                                        // the sidebar is closed, so nothing is "current".
                                        readonly property bool current: false
                                        implicitWidth: 52
                                        implicitHeight: 52
                                        buttonRadius: Appearance.rounding.normal
                                        onClicked: {
                                            GlobalStates.sidebarLeftTab = modelData.tab;
                                            root.openSidebar("left");
                                        }
                                        contentItem: MaterialSymbol {
                                            anchors.centerIn: parent
                                            text: modelData.icon
                                            iconSize: 28
                                            color: current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                                        }
                                    }
                                }
                            }
                        }
                        // Joined to the edge above and below, like the music bar.
                        RoundCorner {
                            anchors { left: parent.left; bottom: railCard.top }
                            implicitSize: railWin.fillet
                            color: Appearance.colors.colLayer0
                            corner: RoundCorner.CornerEnum.BottomLeft
                        }
                        RoundCorner {
                            anchors { left: parent.left; top: railCard.bottom }
                            implicitSize: railWin.fillet
                            color: Appearance.colors.colLayer0
                            corner: RoundCorner.CornerEnum.TopLeft
                        }
                    }
                }
            }

            // ---- bottom (top with the bar at the bottom)
            Strip {
                side: root.musicAtTop ? "top" : "bottom"; screenRef: perScreen.modelData; edgeOn: AshuraSettings.edgeBottom
                overFullscreen: true                     // so does the music bar
                onHoveredChanged: root.bottomEdgeHovered = hovered
                // A click on the bottom edge opens the full music player
                onClicked: GlobalStates.musicPlayerOpen = true
            }
            // The music bar: hangs from the bottom edge, joined to it by
            // inverted corners (as the dashboard hangs from the bar). Always
            // mapped, empty and click-through while closed, so opening does not
            // stall on creating the window.
            PanelWindow {
                id: musicWin
                screen: perScreen.modelData
                anchors.bottom: !root.musicAtTop
                anchors.top: root.musicAtTop
                exclusionMode: ExclusionMode.Ignore
                color: "transparent"
                WlrLayershell.namespace: "quickshell:edgeMusic"
                WlrLayershell.layer: WlrLayer.Overlay
                readonly property real fillet: Appearance.rounding.screenRounding
                implicitWidth: musicBar.implicitWidth + fillet * 2
                implicitHeight: 400     // room for the queue list; only the bar takes input
                visible: true
                mask: Region { item: root.musicShown ? musicArea : tabSlide.wanted ? tab : noMusicInput }
                readonly property bool fullscreen: Hyprland.monitorFor(perScreen.modelData)?.activeWorkspace?.hasFullscreen ?? false
                Item { id: noMusicInput; width: 0; height: 0 }
                Item {   // where the bar is once it is up
                    id: musicArea
                    x: musicWin.fillet
                    y: root.musicAtTop ? 0 : parent.height - height
                    width: musicBar.implicitWidth
                    height: musicBar.height
                }

                Item {
                    id: musicHoverRoot
                    anchors.fill: parent
                    HoverHandler {
                        id: musicHover
                        // (the bar can open under a pointer already in here, from the tab)
                        readonly property bool held: musicHover.hovered && root.musicOpen
                        onHeldChanged: root.musicHovered = musicHover.held
                    }

                    // The lyrics tab: stands on the edge until the bar comes up
                    Item {
                        id: tabSlide
                        readonly property bool wanted: root.edgeLyrics && !root.musicShown && !musicWin.fullscreen
                            && !GlobalStates.screenLocked && !GlobalStates.overviewOpen && !GlobalStates.musicPlayerOpen
                            && !(Lyrics.phase === "end" && Lyrics.over > 9.3)
                        property real away: tabSlide.wanted ? 0 : 1
                        Behavior on away { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                        anchors.fill: parent
                        // gone at once when the bar takes its place
                        visible: !root.musicShown && tabSlide.away < 1
                        LyricTab {
                            id: tab
                            atTop: root.musicAtTop
                            art: PlayQueue.now?.art ?? ""
                            width: implicitWidth
                            height: implicitHeight
                            x: Math.round((parent.width - width) / 2)
                            y: root.musicAtTop ? -tabSlide.away * height : parent.height - height * (1 - tabSlide.away)
                            HoverHandler { onHoveredChanged: root.tabHovered = hovered && tabSlide.visible }
                        }
                    }

                    Item {
                        id: musicSlide
                        property real slide: root.musicShown ? 0 : 1
                        Behavior on slide { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                        width: parent.width
                        height: parent.height
                        y: (root.musicAtTop ? -1 : 1) * slide * (barBg.height + 2)

                        Rectangle {
                            id: barBg
                            x: musicWin.fillet
                            y: root.musicAtTop ? 0 : parent.height - height
                            width: musicBar.implicitWidth
                            height: musicBar.height
                            color: Appearance.colors.colLayer0
                            // round on the side away from the screen edge
                            topLeftRadius: root.musicAtTop ? 0 : Appearance.rounding.large
                            topRightRadius: root.musicAtTop ? 0 : Appearance.rounding.large
                            bottomLeftRadius: root.musicAtTop ? Appearance.rounding.large : 0
                            bottomRightRadius: root.musicAtTop ? Appearance.rounding.large : 0
                            MusicBar {
                                id: musicBar
                                width: parent.width
                                height: implicitHeight
                                shown: root.musicShown
                            }
                        }
                        RoundCorner {
                            x: barBg.x - width
                            y: root.musicAtTop ? 0 : parent.height - height
                            implicitSize: musicWin.fillet
                            color: Appearance.colors.colLayer0
                            corner: root.musicAtTop ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight
                        }
                        RoundCorner {
                            x: barBg.x + barBg.width
                            y: root.musicAtTop ? 0 : parent.height - height
                            implicitSize: musicWin.fillet
                            color: Appearance.colors.colLayer0
                            corner: root.musicAtTop ? RoundCorner.CornerEnum.TopLeft : RoundCorner.CornerEnum.BottomLeft
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "edgeHovers"
        function toggle(): void { root.enabled = !root.enabled; }
        function osd(): void { root.osdArmed = true; root.osd("volume"); }
        function music(): void { root.toggleMusic(); }
    }

    // Super+M (and the bar's media pill) show the music bar.
    GlobalShortcut {
        name: "musicBarToggle"
        description: "Show or hide the music bar"
        onPressed: root.toggleMusic()
    }
}
