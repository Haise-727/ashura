pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets

Scope {
    id: bar
    // Ashura: only a full bar ("classic", "line") hangs its rounded corners
    // under it; the pill and island styles have none
    property bool showBarBackground: ["classic", "line"].includes(Config.options.bar.style)

    Variants {
        // For each monitor
        model: {
            const screens = Quickshell.screens;
            const list = Config.options.bar.screenList;
            if (!list || list.length === 0)
                return screens;
            return screens.filter(screen => list.includes(screen.name));
        }
        LazyLoader {
            id: barLoader
            active: GlobalStates.barOpen && !GlobalStates.screenLocked
            required property ShellScreen modelData
            component: PanelWindow { // Bar window
                id: barRoot
                screen: barLoader.modelData

                Timer {
                    id: showBarTimer
                    interval: (Config?.options.bar.autoHide.showWhenPressingSuper.delay ?? 100)
                    repeat: false
                    onTriggered: {
                        barRoot.superShow = true
                    }
                }
                Connections {
                    target: GlobalStates
                    function onSuperDownChanged() {
                        if (!Config?.options.bar.autoHide.showWhenPressingSuper.enable) return;
                        if (GlobalStates.superDown) showBarTimer.restart();
                        else {
                            showBarTimer.stop();
                            barRoot.superShow = false;
                        }
                    }
                }
                property bool superShow: false
                property bool mustShow: hoverRegion.containsMouse || superShow

                // Ashura: after a while with no input at all (Config bar.idleHide)
                // the bar slides away and windows take its space; any key or
                // pointer movement brings it back. Never while a panel, a sidebar
                // or the overview is open.
                IdleMonitor {
                    id: idleMonitor
                    enabled: Config.options.bar.idleHide.enable
                    timeout: Math.max(3, Config.options.bar.idleHide.seconds)
                    respectInhibitors: true
                }
                readonly property bool idleHidden: Config.options.bar.idleHide.enable && idleMonitor.isIdle
                    && GlobalStates.barPanelsOpen === 0 && !GlobalStates.sidebarLeftOpen && !GlobalStates.sidebarRightOpen
                    && !GlobalStates.overviewOpen
                exclusionMode: ExclusionMode.Ignore
                exclusiveZone: (barRoot.idleHidden || (Config?.options.bar.autoHide.enable && (!mustShow || !Config?.options.bar.autoHide.pushWindows))) ? 0 :
                    // Pills and the island end short of the bar's edge, so windows
                    // come up to them with the same gap as at the sides.
                    (Config.options.bar.style === "island" ? 36
                        : Config.options.bar.style === "outline" ? Appearance.sizes.baseBarHeight - 4
                        : Appearance.sizes.baseBarHeight + (Config.options.bar.cornerStyle === 1 ? Appearance.sizes.hyprlandGapsOut : 0))
                WlrLayershell.namespace: "quickshell:bar"
                // Ashura: with pills or the island the sidebars run up to the top
                // of the screen and the bar must stay above them, so it lives on
                // the overlay layer (newer surfaces win within a layer, and a
                // sidebar maps after the bar). The overlay is above fullscreen
                // windows too, so there the bar hides itself (barContent below).
                readonly property bool floatingLook: ["outline", "island"].includes(Config.options.bar.style)
                readonly property bool fullscreenHere: Hyprland.monitorFor(barRoot.screen)?.activeWorkspace?.hasFullscreen ?? false
                WlrLayershell.layer: floatingLook ? WlrLayer.Overlay : WlrLayer.Top
                implicitHeight: Appearance.sizes.barHeight + Appearance.rounding.screenRounding
                mask: Region {
                    // nothing to click while it hides over a fullscreen window;
                    // in the island look only the island (the sidebars run up
                    // under the rest of the bar, and their buttons must get the clicks)
                    item: barRoot.floatingLook && barRoot.fullscreenHere ? noBarInput
                        : (barContent.islandInput ?? hoverMaskRegion)
                }
                color: "transparent"

                // Positioning
                anchors {
                    top: !Config.options.bar.bottom
                    bottom: Config.options.bar.bottom
                    left: true
                    right: true
                }

                margins {
                    right: (Config.options.interactions.deadPixelWorkaround.enable && barRoot.anchors.right) * -1
                    bottom: (Config.options.interactions.deadPixelWorkaround.enable && barRoot.anchors.bottom) * -1
                }

                // Include in focus grab
                Component.onCompleted: {
                    GlobalFocusGrab.addPersistent(barRoot);
                }
                Component.onDestruction: {
                    GlobalFocusGrab.removePersistent(barRoot);
                }

                MouseArea  {
                    id: hoverRegion
                    hoverEnabled: true
                    anchors {
                        fill: parent
                        rightMargin: (Config.options.interactions.deadPixelWorkaround.enable && barRoot.anchors.right) * 1
                        bottomMargin: (Config.options.interactions.deadPixelWorkaround.enable && barRoot.anchors.bottom) * 1
                    }

                    Item { id: noBarInput; width: 0; height: 0 }
                    Item {
                        id: hoverMaskRegion
                        // Ashura: the outermost 3 px along the screen's edge are not
                        // the bar's: the dashboard's and the music bar's trigger
                        // strips live there, and a bar on the same layer drawn
                        // above them would swallow the pointer. (Auto-hide keeps
                        // the edge: it reveals the bar from there.)
                        readonly property real edgeGap: Config.options.bar.autoHide.enable ? -Config.options.bar.autoHide.hoverRegionWidth : 3
                        anchors {
                            fill: barContent
                            topMargin: Config.options.bar.bottom ? -Config.options.bar.autoHide.hoverRegionWidth : hoverMaskRegion.edgeGap
                            bottomMargin: Config.options.bar.bottom ? hoverMaskRegion.edgeGap : -Config.options.bar.autoHide.hoverRegionWidth
                        }
                    }

                    BarContent {
                        id: barContent
                        visible: !(barRoot.floatingLook && barRoot.fullscreenHere)
                        tucked: barRoot.idleHidden || (Config.options.bar.autoHide.enable && !barRoot.mustShow)

                        implicitHeight: Appearance.sizes.barHeight
                        anchors {
                            right: parent.right
                            left: parent.left
                            top: parent.top
                            bottom: undefined
                            topMargin: (barRoot.idleHidden || (Config?.options.bar.autoHide.enable && !mustShow)) ? -Appearance.sizes.barHeight : 0
                            bottomMargin: (Config.options.interactions.deadPixelWorkaround.enable && barRoot.anchors.bottom) * -1
                            rightMargin: (Config.options.interactions.deadPixelWorkaround.enable && barRoot.anchors.right) * -1
                        }
                        Behavior on anchors.topMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }
                        Behavior on anchors.bottomMargin {
                            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
                        }

                        states: State {
                            name: "bottom"
                            when: Config.options.bar.bottom
                            AnchorChanges {
                                target: barContent
                                anchors {
                                    right: parent.right
                                    left: parent.left
                                    top: undefined
                                    bottom: parent.bottom
                                }
                            }
                            PropertyChanges {
                                target: barContent
                                anchors.topMargin: 0
                                anchors.bottomMargin: (barRoot.idleHidden || (Config?.options.bar.autoHide.enable && !mustShow)) ? -Appearance.sizes.barHeight : 0
                            }
                        }
                    }

                    // Round decorators
                    Loader {
                        id: roundDecorators
                        anchors {
                            left: parent.left
                            right: parent.right
                            top: barContent.bottom
                            bottom: undefined
                        }
                        height: Appearance.rounding.screenRounding
                        active: showBarBackground && Config.options.bar.cornerStyle === 0 // Hug
                        opacity: barRoot.idleHidden ? 0 : 1
                        Behavior on opacity { NumberAnimation { duration: 150 } }

                        states: State {
                            name: "bottom"
                            when: Config.options.bar.bottom
                            AnchorChanges {
                                target: roundDecorators
                                anchors {
                                    right: parent.right
                                    left: parent.left
                                    top: undefined
                                    bottom: barContent.top
                                }
                            }
                        }

                        sourceComponent: Item {
                            implicitHeight: Appearance.rounding.screenRounding
                            RoundCorner {
                                id: leftCorner
                                anchors {
                                    top: parent.top
                                    bottom: parent.bottom
                                    left: parent.left
                                }

                                implicitSize: Appearance.rounding.screenRounding
                                color: showBarBackground ? barContent.fillColour : "transparent"   // follows the bar (frosted or solid)

                                corner: RoundCorner.CornerEnum.TopLeft
                                states: State {
                                    name: "bottom"
                                    when: Config.options.bar.bottom
                                    PropertyChanges {
                                        leftCorner.corner: RoundCorner.CornerEnum.BottomLeft
                                    }
                                }
                            }
                            RoundCorner {
                                id: rightCorner
                                anchors {
                                    right: parent.right
                                    top: !Config.options.bar.bottom ? parent.top : undefined
                                    bottom: Config.options.bar.bottom ? parent.bottom : undefined
                                }
                                implicitSize: Appearance.rounding.screenRounding
                                color: showBarBackground ? barContent.fillColour : "transparent"   // follows the bar (frosted or solid)

                                corner: RoundCorner.CornerEnum.TopRight
                                states: State {
                                    name: "bottom"
                                    when: Config.options.bar.bottom
                                    PropertyChanges {
                                        rightCorner.corner: RoundCorner.CornerEnum.BottomRight
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "bar"

        function toggle(): void {
            GlobalStates.barOpen = !GlobalStates.barOpen
        }

        function close(): void {
            GlobalStates.barOpen = false
        }

        function open(): void {
            GlobalStates.barOpen = true
        }
    }

    GlobalShortcut {
        name: "barToggle"
        description: "Toggles bar on press"

        onPressed: {
            GlobalStates.barOpen = !GlobalStates.barOpen;
        }
    }

    GlobalShortcut {
        name: "barOpen"
        description: "Opens bar on press"

        onPressed: {
            GlobalStates.barOpen = true;
        }
    }

    GlobalShortcut {
        name: "barClose"
        description: "Closes bar on press"

        onPressed: {
            GlobalStates.barOpen = false;
        }
    }
}
