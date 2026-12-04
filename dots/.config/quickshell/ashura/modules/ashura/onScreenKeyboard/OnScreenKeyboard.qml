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
    // Position (Ashura): x from the left (-1 = centred), y from the edge it docks to.
    property real posX: -1
    property real posY: 0
    property bool atTop: false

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
        
        sourceComponent: PanelWindow { // Window
            id: oskRoot
            visible: oskLoader.active && !GlobalStates.screenLocked

            // Ashura: a floating window you can move, so it never covers what
            // you type. Drag the grip, or use the arrow button to jump between
            // the bottom and the top of the screen. Where it was is kept until
            // the shell restarts.
            anchors {
                bottom: !root.atTop
                top: root.atTop
                left: true
            }
            readonly property real maxX: Math.max(0, (screen?.width ?? 1920) - implicitWidth)
            readonly property real maxY: Math.max(0, (screen?.height ?? 1080) - implicitHeight - Appearance.sizes.barHeight)
            margins.left: Math.round(Math.max(0, Math.min(maxX, root.posX < 0 ? maxX / 2 : root.posX)))
            margins.bottom: root.atTop ? 0 : Math.round(Math.max(0, Math.min(maxY, root.posY)))
            margins.top: root.atTop ? Math.round(Appearance.sizes.barHeight + Math.max(0, Math.min(maxY, root.posY))) : 0

            function hide() {
                GlobalStates.oskOpen = false
            }
            // Pinned reserves space only where it docks (no offset from the edge).
            exclusiveZone: root.pinned && root.posY <= 0 ? implicitHeight - Appearance.sizes.hyprlandGapsOut : 0
            implicitWidth: oskBackground.width + Appearance.sizes.elevationMargin * 2
            implicitHeight: oskBackground.height + Appearance.sizes.elevationMargin * 2
            WlrLayershell.namespace: "quickshell:osk"
            WlrLayershell.layer: WlrLayer.Overlay
            // Hyprland 0.49: Focus is always exclusive and setting this breaks mouse focus grab
            // WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: "transparent"

            mask: Region {
                item: oskBackground
            }

            // Make it usable with other panels
            Component.onCompleted: {
                GlobalFocusGrab.addPersistent(oskRoot);
            }
            Component.onDestruction: {
                GlobalFocusGrab.removePersistent(oskRoot);
            }

            // Background
            StyledRectangularShadow {
                target: oskBackground
            }
            Rectangle {
                id: oskBackground
                anchors.centerIn: parent
                color: Appearance.colors.colLayer0
                radius: Appearance.rounding.windowRounding
                property real padding: 10
                implicitWidth: oskRowLayout.implicitWidth + padding * 2
                implicitHeight: oskRowLayout.implicitHeight + padding * 2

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
                            property point last
                            onPressed: mouse => {
                                last = mapToItem(null, mouse.x, mouse.y);
                                if (root.posX < 0) root.posX = oskRoot.margins.left;
                            }
                            // The window moves under the pointer, so each step
                            // applies only the movement since the last one.
                            onPositionChanged: mouse => {
                                if (!pressed) return;
                                const p = mapToItem(null, mouse.x, mouse.y);
                                const dx = p.x - last.x, dy = p.y - last.y;
                                root.posX = Math.max(0, Math.min(oskRoot.maxX, root.posX + dx));
                                root.posY = Math.max(0, Math.min(oskRoot.maxY, root.posY + (root.atTop ? dy : -dy)));
                                last = Qt.point(p.x - dx, p.y - dy);
                            }
                        }
                    }
                    VerticalButtonGroup {
                        OskControlButton { // Ashura: jump between the bottom and the top
                            onClicked: () => { root.atTop = !root.atTop; root.posY = 0; }
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: root.atTop ? "vertical_align_bottom" : "vertical_align_top"
                                iconSize: Appearance.font.pixelSize.larger
                            }
                            StyledToolTip { text: root.atTop ? Translation.tr("Move to the bottom") : Translation.tr("Move to the top") }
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
