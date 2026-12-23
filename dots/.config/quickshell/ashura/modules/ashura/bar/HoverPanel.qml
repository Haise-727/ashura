import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura: a panel that drops out of the bar, caelestia-style. Unlike
// StyledPopup it stays open while the pointer is on the panel too, so its
// contents (sliders, tabs, buttons) can be used.
//
// Two ways to open it:
//   targetHovered      bind to a bar item's hover (the volume icon's mixer)
//   triggerFraction    > 0: a thin strip on the very top edge of the screen,
//                      that fraction of its width, centred, opens it (the
//                      dashboard: the middle half of the top edge)
//   triggerFromX/ToX   when both are >= 0, the strip spans exactly these
//                      x positions on the screen instead (the dashboard:
//                      from the workspaces to the end of the clock)
//
//   attached       the panel hangs flush from the bar (square top corners) and
//                  the bar's band above it counts as part of the panel, so the
//                  pointer can travel from the top edge down into it
//   graceMs        how long it stays after the pointer leaves
//   pinned         keep open regardless of hover; cleared when the pointer
//                  leaves the panel after visiting it
//   centerOnScreen centre it on the screen instead of under the item
//   growItem       the card grows out of this item (the island, the clock pill)
//                  instead of dropping: it starts as the item's own shape and
//                  eases to full size, so handle and panel are one object.
//                  growRadius, growBorderColor and growFromAlpha describe the
//                  item's look so the first frame matches it exactly.
//
// With the bar at the bottom (Settings, Bar) everything is mirrored: the
// panel rises out of the bar and the trigger strip is on the bottom edge.
Scope {
    id: root
    required property Item anchorItem
    property bool targetHovered: false
    property bool pinned: false
    property bool centerOnScreen: false
    property bool attached: false
    property Item growItem: null
    property real growRadius: 14
    property color growBorderColor: "transparent"
    property real growFromAlpha: 1          // the item's fill strength; the card firms up to solid as it grows
    readonly property bool grow: growItem !== null && !attached
    // Grow from just below the item instead of over it, so the item stays
    // visible and usable above the panel (the island: its workspaces).
    property bool growBelow: false
    readonly property real growGap: 6
    // The grow item's height once the panel is out, if it changes then (the
    // island expands while the dashboard is out); -1: its height as it is.
    property real growItemHeight: -1
    property bool disabled: false           // another panel does this one's job (the bar's island has its own dashboard)
    property real triggerFraction: 0
    property real triggerFromX: -1
    property real triggerToX: -1
    readonly property bool triggerSpan: root.triggerFromX >= 0 && root.triggerToX > root.triggerFromX
    property string namespace: "quickshell:hoverPanel"
    property int openDelay: 0                 // ms of hover before opening
    property int graceMs: 250
    default property alias content: body.data
    property real contentWidth: 300
    property real contentHeight: 200

    property bool panelHovered: false
    // Keeps an open panel open (never opens it): the bar's middle while the
    // pointer passes through it. The band over the bar takes no input, so the
    // workspaces and clock under it stay clickable.
    property bool holdHovered: false
    property bool triggerHovered: false
    property bool armed: false                // hover has lasted openDelay
    readonly property bool wanted: root.targetHovered || root.triggerHovered
    // Open is a state, not a formula: only the trigger (or pinning) opens the
    // panel. Hover on the panel or on the bar's middle only keeps an OPEN
    // panel open. While it slides shut it takes no input, so a pointer that
    // crosses it again does not bring it back and reaches what is beneath.
    property bool open: false
    readonly property bool shown: !GlobalStates.screenLocked && root.open
    // The wallpaper slides away from an open panel (Background.qml) - counted
    // here so it knows one is open.
    onShownChanged: GlobalStates.barPanelsOpen = Math.max(0, GlobalStates.barPanelsOpen + (shown ? 1 : -1))
    Component.onDestruction: if (shown) GlobalStates.barPanelsOpen = Math.max(0, GlobalStates.barPanelsOpen - 1)
    readonly property bool flip: Config.options.bar.bottom   // the bar is at the bottom
    readonly property real band: root.attached ? Appearance.sizes.barHeight : 0
    readonly property real fillet: root.attached ? Appearance.rounding.screenRounding : 0
    readonly property var screen: root.anchorItem?.QsWindow?.window?.screen ?? Quickshell.screens[0]

    function update() {
        // another panel does this one's job: it never opens, however it is asked
        if (root.disabled) root.open = false;
        else if (root.pinned || (root.wanted && root.armed)) root.open = true;
        else if (root.open && !(root.panelHovered || root.holdHovered || grace.running)) root.open = false;
    }
    onWantedChanged: {
        if (wanted) {
            if (root.openDelay > 0) delay.restart(); else root.armed = true;
        } else {
            delay.stop();
            if (root.armed) grace.restart();
            root.armed = false;
        }
        root.update();
    }
    onArmedChanged: root.update()
    // The search asks every dashboard on the screen. A hidden one that stayed
    // pinned could never be left, and the wallpaper kept sliding away from it.
    onPinnedChanged: {
        if (root.disabled) root.pinned = false;
        root.update();
    }
    // Leaving the bar's middle (on the way down from the top edge into the
    // panel) gets the same grace as leaving the edge strip; without it a slow
    // pointer crossing the gap under the workspace pills closed the panel.
    onHoldHoveredChanged: {
        if (!holdHovered) grace.restart();
        root.update();
    }
    onPanelHoveredChanged: {
        if (!panelHovered) { grace.restart(); root.pinned = false; }
        root.update();
    }
    onOpenChanged: if (!open) root.panelHovered = false
    // Switched off while open (the bar's look changed): close it for good,
    // its trigger strip is gone and could never clear the hover.
    onDisabledChanged: if (disabled) { root.triggerHovered = false; root.pinned = false; root.open = false; }

    Timer { id: delay; interval: root.openDelay; onTriggered: root.armed = root.wanted }
    Timer { id: grace; interval: root.graceMs; onTriggered: root.update() }

    // Fullscreen on this screen (a video, a game): the bar's edge stays quiet.
    readonly property bool fullscreenHere: Hyprland.monitorFor(root.screen)?.activeWorkspace?.hasFullscreen ?? false
    onFullscreenHereChanged: if (fullscreenHere) root.triggerHovered = false

    // The trigger strip on the bar's edge (not while something is fullscreen).
    Loader {
        active: root.triggerFraction > 0 && !root.fullscreenHere && !root.disabled
        sourceComponent: PanelWindow {
            screen: root.screen
            anchors { top: !root.flip; bottom: root.flip; left: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: `${root.namespace}:trigger`
            WlrLayershell.layer: WlrLayer.Overlay
            implicitWidth: root.triggerSpan ? Math.round(root.triggerToX - root.triggerFromX)
                : Math.round((screen?.width ?? 1920) * root.triggerFraction)
            implicitHeight: 3
            margins.left: root.triggerSpan ? Math.round(root.triggerFromX)
                : Math.round(((screen?.width ?? 1920) - implicitWidth) / 2)
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onContainsMouseChanged: root.triggerHovered = containsMouse
            }
        }
    }

    PanelWindow {
        id: win
        screen: root.screen
        // Mapped ahead of time; closed it is empty and takes no input. Mapping
        // the window when it opened cost the first frames of the slide (jitter).
        // Not mapped at all while its bar item is hidden or another panel does
        // its job (the other bar looks' battery and dashboard): every mapped
        // window costs the shell about 10 MB.
        visible: !root.disabled && (root.anchorItem?.visible ?? true)
        color: "transparent"
        anchors { top: !root.flip; bottom: root.flip; left: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: root.namespace
        WlrLayershell.layer: WlrLayer.Overlay
        // Keyboard only on demand while open: a click into a text field (the
        // dashboard's agenda) gets the keys; nothing is grabbed otherwise.
        WlrLayershell.keyboardFocus: root.shown ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        implicitWidth: root.contentWidth + Appearance.sizes.elevationMargin * 2 + root.fillet * 2
        implicitHeight: root.band + root.contentHeight + Appearance.sizes.elevationMargin * 2
        // How far the grow item sits from the bar's screen edge; the card
        // starts there so it lines up with the item.
        property real growEdge: 0
        readonly property real farEdge: root.grow ? win.growEdge : Appearance.sizes.barHeight
        margins {
            top: root.attached || root.flip ? 0 : win.farEdge - Appearance.sizes.elevationMargin
            bottom: root.attached || !root.flip ? 0 : win.farEdge - Appearance.sizes.elevationMargin
            left: win.placeX
        }
        // Where the panel sits. Worked out when it opens and then KEPT while it
        // closes: falling back to the screen centre on close made a panel under
        // the volume icon jump sideways as it faded (the mixer glitch).
        property real placeX: 0
        function place() {
            const w = win.screen?.width ?? 1920;
            let x = (w - win.implicitWidth) / 2;
            if (!root.centerOnScreen && root.anchorItem?.QsWindow && root.anchorItem?.Window?.window) {
                // The bar item may not be in its window yet at start-up.
                try { x = root.anchorItem.QsWindow.mapFromItem(root.anchorItem, root.anchorItem.width / 2, 0).x - win.implicitWidth / 2; }
                catch (e) {}
            }
            win.placeX = Math.max(0, Math.min(w - win.implicitWidth, x));
            if (root.grow && root.growItem.QsWindow?.window) {
                const p = root.growItem.QsWindow.mapFromItem(root.growItem, 0, 0);
                const winH = root.growItem.QsWindow.window.height;
                // the item keeps its edge on the screen's side; its far edge
                // is where it will be with the panel out
                const h = root.growItemHeight >= 0 ? root.growItemHeight : root.growItem.height;
                const near = root.flip ? winH - (p.y + root.growItem.height) : p.y;
                win.growEdge = root.growBelow ? near + h + root.growGap : near;
            }
        }
        Connections {
            target: root
            // Again on the next tick: right after the bar changes look, the item
            // it grows from may not have its final place yet.
            function onShownChanged() { if (root.shown) { win.place(); Qt.callLater(win.place); } }
        }
        Component.onCompleted: win.place()
        mask: Region { item: root.shown ? inputArea : noInput }
        // Input only on the card and its corners, not on the band over the bar.
        Item {
            id: inputArea
            x: hoverArea.x
            y: hoverArea.y + (root.flip ? 0 : root.band)
            width: hoverArea.width
            height: root.contentHeight
        }
        Item { id: noInput; width: 0; height: 0 }

        // Everything lives inside hoverArea, and the HoverHandler sits on it, so
        // hover is seen through any child (tabs and sliders take hover for
        // themselves; a handler beside them lost it and the panel kept closing
        // and reopening).
        Item {
            id: hoverArea
            x: Appearance.sizes.elevationMargin
            // Attached, it touches the screen edge on the bar's side; the
            // spare margin (for the shadow) is on the other side.
            y: root.attached ? (root.flip ? Appearance.sizes.elevationMargin * 2 : 0) : Appearance.sizes.elevationMargin
            width: root.contentWidth + root.fillet * 2
            height: root.band + root.contentHeight
            HoverHandler { onHoveredChanged: root.panelHovered = hovered && root.open }

            // Attached: the card slides out of the bar; detached: it drops
            // (or rises) a little and fades in.
            Item {
                id: clipper
                x: root.fillet
                y: root.flip ? 0 : root.band
                width: root.contentWidth
                height: root.contentHeight
                clip: root.attached

                StyledRectangularShadow { target: card; opacity: card.reveal; visible: !root.attached && !root.grow }

                Rectangle {
                    id: card
                    property real reveal: root.shown ? 1 : 0
                    // Opening eases out; closing ends crisply (an OutQuint
                    // tail left the card and its corners hanging for a while).
                    // Growing out of an item: calm and a little shorter.
                    Behavior on reveal {
                        NumberAnimation {
                            duration: root.grow ? (root.shown ? 240 : 200) : root.attached ? 260 : 220
                            easing.type: root.shown ? (root.grow ? Easing.OutCubic : Easing.OutQuint) : Easing.InOutCubic
                        }
                    }
                    // Grown: from the item's size to the full card, one shape.
                    function between(from, to) { return from + (to - from) * reveal; }
                    width: root.grow ? between(root.growItem.width, root.contentWidth) : root.contentWidth
                    height: root.grow ? between(root.growBelow ? 0 : root.growItem.height, root.contentHeight) : root.contentHeight
                    x: root.grow ? (root.contentWidth - width) / 2 : 0
                    y: root.grow ? (root.flip ? root.contentHeight - height : 0)
                        : (root.flip ? 1 : -1) * (1 - reveal) * (root.attached ? height : 16)
                    visible: !root.grow || reveal > 0.001
                    // Attached panels slide without fading: a fade crosses
                    // Hyprland's blur cut-off and flashes.
                    opacity: root.attached || root.grow ? 1 : reveal
                    readonly property real growRound: between(root.growRadius, Appearance.rounding.large)
                    // square where it joins the bar
                    topLeftRadius: root.grow ? growRound : root.attached && !root.flip ? 0 : Appearance.rounding.large
                    topRightRadius: root.grow ? growRound : root.attached && !root.flip ? 0 : Appearance.rounding.large
                    bottomLeftRadius: root.grow ? growRound : root.attached && root.flip ? 0 : Appearance.rounding.large
                    bottomRightRadius: root.grow ? growRound : root.attached && root.flip ? 0 : Appearance.rounding.large
                    color: root.grow ? ColorUtils.transparentize(Appearance.colors.colBarSurface,
                            1 - (root.growFromAlpha + (1 - root.growFromAlpha) * Math.min(1, reveal * 3)))
                        : root.attached ? Appearance.colors.colBarSurface : Appearance.m3colors.m3surfaceContainer
                    border.width: root.grow ? 1 : root.attached ? 0 : 1
                    border.color: root.grow ? root.growBorderColor : Appearance.colors.colLayer0Border
                    clip: true

                    // Full size always, so the contents never reflow while the
                    // card grows; they fade in once the shape is mostly there.
                    Item {
                        id: body
                        width: root.grow ? root.contentWidth : parent.width
                        height: root.grow ? root.contentHeight : parent.height
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: root.grow && root.flip ? parent.height - height : 0
                        opacity: root.grow ? Math.max(0, Math.min(1, (card.reveal - 0.5) / 0.4)) : 1
                        visible: !root.grow || card.reveal > 0.5    // nothing to draw (or lay out) while the shape is small
                    }
                }
            }

            // Attached: inverted corners joining the card to the bar, the way
            // the bar joins the screen edges. They shrink with the visible
            // part of the card, so no ramps are left behind while it closes.
            // Gone before the card is: they shrink while the visible card
            // goes from two fillets tall to one.
            readonly property real filletNow: root.fillet * Math.max(0, Math.min(1, (card.reveal * root.contentHeight - root.fillet) / root.fillet))
            RoundCorner {
                visible: root.attached && hoverArea.filletNow > 0.5
                x: root.fillet - hoverArea.filletNow
                y: root.flip ? root.contentHeight - hoverArea.filletNow : root.band
                implicitSize: hoverArea.filletNow
                color: Appearance.colors.colBarSurface
                corner: root.flip ? RoundCorner.CornerEnum.BottomRight : RoundCorner.CornerEnum.TopRight
            }
            RoundCorner {
                visible: root.attached && hoverArea.filletNow > 0.5
                x: root.fillet + root.contentWidth
                y: root.flip ? root.contentHeight - hoverArea.filletNow : root.band
                implicitSize: hoverArea.filletNow
                color: Appearance.colors.colBarSurface
                corner: root.flip ? RoundCorner.CornerEnum.BottomLeft : RoundCorner.CornerEnum.TopLeft
            }
        }
    }
}
