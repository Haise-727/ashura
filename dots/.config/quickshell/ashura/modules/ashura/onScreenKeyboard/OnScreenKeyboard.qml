import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool pinned: Config.options?.osk.pinnedOnStartup ?? false
    // Where the keyboard is (Ashura). It docks to the bottom or the top of the
    // screen ("bottom", "top"), or floats where you left it ("" with posX and
    // posY, its top left corner on the screen). Kept until the shell restarts.
    property string dock: "bottom"
    property real posX: -1 // -1: centred
    property real posY: 0

    component OskControlButton: GroupButton { // Pin button
        baseWidth: 40
        baseHeight: 40
        clickedWidth: baseWidth
        clickedHeight: baseHeight + 10
        buttonRadius: Appearance.rounding.normal
    }

    Loader {
        id: oskLoader
        active: GlobalStates.oskOpen
        onActiveChanged: {
            if (!oskLoader.active) {
                Ydotool.releaseAllKeys();
            }
        }

        sourceComponent: Scope {
        // Pinned and docked: a strip with nothing in it holds the keyboard's
        // space at that edge, so windows make room for it.
        PanelWindow {
            visible: root.pinned && root.dock !== "" && !GlobalStates.screenLocked
            screen: oskRoot.screen
            anchors { left: true; right: true; bottom: root.dock === "bottom"; top: root.dock === "top" }
            implicitHeight: 1
            exclusiveZone: oskBackground.height + oskRoot.gap
            color: "transparent"
            mask: Region {}
            WlrLayershell.namespace: "quickshell:oskSpace"
            WlrLayershell.layer: WlrLayer.Bottom
        }

        PanelWindow { // Window
            id: oskRoot
            visible: oskLoader.active && !GlobalStates.screenLocked

            // Ashura: the window covers the whole screen and takes input only on
            // the keyboard, which moves INSIDE it. Moving the window itself
            // (as before) made the drag jump about: the pointer was read
            // against a window that was still catching up with the last step.
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore

            function hide() {
                GlobalStates.oskOpen = false
            }
            WlrLayershell.namespace: "quickshell:osk"
            WlrLayershell.layer: WlrLayer.Overlay
            // Hyprland 0.49: Focus is always exclusive and setting this breaks mouse focus grab
            // WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"

            // Input only on the keyboard, but on the whole screen while it is
            // dragged: a quick pointer got ahead of the keyboard, left its input
            // area and the drag stopped halfway.
            mask: Region {
                item: gripArea.pressed ? wholeScreen : oskBackground
            }
            Item { id: wholeScreen; anchors.fill: parent }

            // Make it usable with other panels
            Component.onCompleted: {
                GlobalFocusGrab.addPersistent(oskRoot);
            }
            Component.onDestruction: {
                GlobalFocusGrab.removePersistent(oskRoot);
            }

            // The free part of the screen: the bar is above or below it.
            readonly property real gap: Appearance.sizes.hyprlandGapsOut * 2
            readonly property real topLimit: Config.options.bar.bottom ? 0 : Appearance.sizes.barHeight
            readonly property real bottomLimit: height - (Config.options.bar.bottom ? Appearance.sizes.barHeight : 0)
            readonly property real maxX: Math.max(0, width - oskBackground.width)
            readonly property real dockTopY: topLimit + gap
            readonly property real dockBottomY: Math.max(dockTopY, bottomLimit - oskBackground.height - gap)
            function clampX(x) { return Math.max(0, Math.min(maxX, x)); }
            function clampY(y) { return Math.max(dockTopY, Math.min(dockBottomY, y)); }

            // Background
            StyledRectangularShadow {
                target: oskBackground
            }
            Rectangle {
                id: oskBackground
                x: root.posX < 0 ? oskRoot.maxX / 2 : oskRoot.clampX(root.posX)
                y: root.dock === "top" ? oskRoot.dockTopY
                    : root.dock === "bottom" ? oskRoot.dockBottomY : oskRoot.clampY(root.posY)
                // Glide when it jumps (the top/bottom button, snapping to an
                // edge), but follow the pointer exactly while dragged.
                Behavior on x { enabled: !gripArea.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                Behavior on y { enabled: !gripArea.pressed; NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                color: Appearance.colors.colLayer0
                radius: Appearance.rounding.windowRounding
                property real padding: 10
                width: oskRowLayout.implicitWidth + padding * 2
                height: oskRowLayout.implicitHeight + padding * 2

                Keys.onPressed: (event) => { // Esc to close
                    if (event.key === Qt.Key_Escape) {
                        oskRoot.hide()
                    }
                }

                RowLayout {
                    id: oskRowLayout
                    anchors.centerIn: parent
                    spacing: 5
                    // Grip: drag to move the keyboard.
                    Rectangle {
                        Layout.fillHeight: true
                        Layout.topMargin: 6
                        Layout.bottomMargin: 6
                        implicitWidth: 22
                        radius: Appearance.rounding.full
                        color: gripArea.pressed ? Appearance.colors.colLayer2Active
                            : gripArea.containsMouse ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: "drag_indicator"
                            iconSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colSubtext
                        }
                        MouseArea {
                            id: gripArea
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                            // Where on the keyboard it was grabbed. The window
                            // never moves, so positions in it are screen positions.
                            property point grab
                            onPressed: mouse => {
                                const p = mapToItem(null, mouse.x, mouse.y);
                                grab = Qt.point(p.x - oskBackground.x, p.y - oskBackground.y);
                                root.posX = oskBackground.x;
                                root.posY = oskBackground.y;
                                root.dock = "";
                            }
                            onPositionChanged: mouse => {
                                if (!pressed) return;
                                const p = mapToItem(null, mouse.x, mouse.y);
                                root.posX = oskRoot.clampX(p.x - grab.x);
                                root.posY = oskRoot.clampY(p.y - grab.y);
                            }
                            // Let go near the top or the bottom: it docks there.
                            onReleased: {
                                if (root.posY >= oskRoot.dockBottomY - 40) root.dock = "bottom";
                                else if (root.posY <= oskRoot.dockTopY + 40) root.dock = "top";
                            }
                        }
                    }
                    VerticalButtonGroup {
                        OskControlButton { // Ashura: jump between the bottom and the top
                            onClicked: () => { root.dock = root.dock === "bottom" ? "top" : "bottom"; }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: root.dock === "bottom" ? "vertical_align_top" : "vertical_align_bottom"
                                iconSize: Appearance.font.pixelSize.larger
                            }
                            StyledToolTip { text: root.dock === "bottom" ? Translation.tr("Move to the top") : Translation.tr("Move to the bottom") }
                        }
                        OskControlButton { // Pin button
                            toggled: root.pinned
                            downAction: () => root.pinned = !root.pinned
                            contentItem: MaterialSymbol {
                                text: "keep"
                                horizontalAlignment: Text.AlignHCenter
                                iconSize: Appearance.font.pixelSize.larger
                                color: root.pinned ? Appearance.m3colors.m3onPrimary : Appearance.colors.colOnLayer0
                            }
                        }
                        OskControlButton {
                            onClicked: () => {
                                oskRoot.hide()
                            }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: "keyboard_hide"
                                iconSize: Appearance.font.pixelSize.larger
                            }
                        }
                    }
                    Rectangle {
                        Layout.topMargin: 20
                        Layout.bottomMargin: 20
                        Layout.fillHeight: true
                        implicitWidth: 1
                        color: Appearance.colors.colOutlineVariant
                    }
                    OskContent {
                        id: oskContent
                        Layout.fillWidth: true
                    }
                }
            }

        }
        }
    }

    IpcHandler {
        target: "osk"

        function toggle(): void {
            GlobalStates.oskOpen = !GlobalStates.oskOpen;
        }

        function close(): void {
            GlobalStates.oskOpen = false
        }

        function open(): void {
            GlobalStates.oskOpen = true
        }
    }

    GlobalShortcut {
        name: "oskToggle"
        description: "Toggles on screen keyboard on press"

        onPressed: {
            GlobalStates.oskOpen = !GlobalStates.oskOpen;
        }
    }

    GlobalShortcut {
        name: "oskOpen"
        description: "Opens on screen keyboard on press"

        onPressed: {
            GlobalStates.oskOpen = true
        }
    }

    GlobalShortcut {
        name: "oskClose"
        description: "Closes on screen keyboard on press"

        onPressed: {
            GlobalStates.oskOpen = false
        }
    }

}
