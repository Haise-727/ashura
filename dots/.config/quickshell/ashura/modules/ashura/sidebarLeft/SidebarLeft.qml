import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Io
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

Scope { // Scope
    id: root
    property bool detach: false
    property bool pin: false
    // Ashura: the gallery tabs (Booru, Images) ask for the wide sidebar
    property bool wide: false
    property Component contentComponent: SidebarLeftContent {}
    property Item sidebarContent

    function toggleDetach() {
        root.detach = !root.detach;
    }

    Process { // Dodge cursor away, pin, move cursor back
        id: pinWithFunnyHyprlandWorkaroundProc
        property var hook: null
        property int cursorX;
        property int cursorY;
        function doIt() {
            command = ["hyprctl", "cursorpos"]
            hook = (output) => {
                cursorX = parseInt(output.split(",")[0]);
                cursorY = parseInt(output.split(",")[1]);
                doIt2();
            }
            running = true;
        }
        function doIt2(output) {
            command = ["bash", "-c", "hyprctl dispatch 'hl.dsp.cursor.move({x=9999,y=9999})'"];
            hook = () => {
                doIt3();
            }
            running = true;
        }
        function doIt3(output) {
            root.pin = !root.pin;
            command = ["bash", "-c", `sleep 0.01; hyprctl dispatch 'hl.dsp.cursor.move({x=${cursorX},y=${cursorY}})'`];
            hook = null
            running = true;
        }
        stdout: StdioCollector {
            onStreamFinished: {
                pinWithFunnyHyprlandWorkaroundProc.hook(text);
            }
        }
    }

    function togglePin() {
        if (!root.pin) pinWithFunnyHyprlandWorkaroundProc.doIt()
        else root.pin = !root.pin;
    }

    Component.onCompleted: {
        root.sidebarContent = contentComponent.createObject(null, {
            "scopeRoot": root,
        });
        sidebarLoader.item.contentParent.children = [root.sidebarContent];
    }

    onDetachChanged: {
        if (root.detach) {
            GlobalFocusGrab.removeDismissable(sidebarLoader.item) // Remove sidebar from the focus grab system
            sidebarContent.parent = null; // Detach content from sidebar
            sidebarLoader.active = false; // Unload sidebar
            detachedSidebarLoader.active = true; // Load detached window
            detachedSidebarLoader.item.contentParent.children = [sidebarContent];
        } else {
            sidebarContent.parent = null; // Detach content from window
            detachedSidebarLoader.active = false; // Unload detached window
            sidebarLoader.active = true; // Load sidebar
            sidebarLoader.item.contentParent.children = [sidebarContent];
        }
    }

    Loader {
        id: sidebarLoader
        active: true
        
        sourceComponent: PanelWindow { // Window
            id: panelWindow
            visible: GlobalStates.sidebarLeftOpen
            
            property bool extend: false
            // Ashura: + 58 for the icon rail, so the tools keep their old width
            property real sidebarWidth: (panelWindow.extend || root.wide) ? Appearance.sizes.sidebarWidthExtended : Appearance.sizes.sidebarWidth + 58
            property var contentParent: sidebarLeftBackground

            function hide() {
                GlobalStates.sidebarLeftOpen = false
            }

            // Ashura: under a full bar (line, classic) it starts below the bar and joins
            // it; with only pills or the island it runs to the very top of the screen.
            // (pinned it keeps Normal: Ignore would stop it pushing windows aside)
            // Set by hand, zone first and mode second: setting exclusiveZone
            // switches the mode back to Normal, so as plain bindings the zone
            // (re-set when pinning) silently undid Ignore.
            readonly property int wantZone: root.pin ? sidebarWidth : 0
            readonly property int wantMode: !root.pin && ["outline", "island"].includes(Config.options.bar.style) ? ExclusionMode.Ignore : ExclusionMode.Normal
            function applyExclusion() {
                panelWindow.exclusiveZone = panelWindow.wantZone;
                panelWindow.exclusionMode = panelWindow.wantMode;
            }
            onWantZoneChanged: applyExclusion()
            onWantModeChanged: applyExclusion()
            Component.onCompleted: applyExclusion()
            implicitWidth: Appearance.sizes.sidebarWidthExtended + Appearance.sizes.elevationMargin
            WlrLayershell.namespace: "quickshell:sidebarLeft"
            // Hyprland 0.49: OnDemand is Exclusive, Exclusive just breaks click-outside-to-close
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            color: "transparent"

            anchors {
                top: true
                left: true
                bottom: true
            }

            mask: Region {
                item: sidebarLeftBackground
            }

            onVisibleChanged: {
                if (visible) applyExclusion();
                if (visible && !root.pin) {
                    GlobalFocusGrab.addDismissable(panelWindow);
                } else {
                    GlobalFocusGrab.removeDismissable(panelWindow);
                }
            }
            // Ashura: pinned = out of the click-outside-to-close group
            Connections {
                target: root
                function onPinChanged() {
                    if (root.pin) GlobalFocusGrab.removeDismissable(panelWindow);
                    else if (panelWindow.visible) GlobalFocusGrab.addDismissable(panelWindow);
                }
            }
            Connections {
                target: GlobalFocusGrab
                // Ashura: a pinned sidebar stays when you click elsewhere
                function onDismissed() {
                    if (!root.pin) panelWindow.hide();
                }
            }

            // Ashura: inverted corners joining the sidebar to the bar above and
            // the screen edge below.
            RoundCorner {
                anchors { left: sidebarLeftBackground.right; top: sidebarLeftBackground.top }
                implicitSize: Appearance.rounding.screenRounding
                color: Appearance.colors.colLayer0
                corner: RoundCorner.CornerEnum.TopLeft
            }
            RoundCorner {
                anchors { left: sidebarLeftBackground.right; bottom: sidebarLeftBackground.bottom }
                implicitSize: Appearance.rounding.screenRounding
                color: Appearance.colors.colLayer0
                corner: RoundCorner.CornerEnum.BottomLeft
            }

            // Content
            StyledRectangularShadow {
                target: sidebarLeftBackground
                visible: false // Ashura: attached to the edge, no shadow
                radius: sidebarLeftBackground.radius
            }
            Rectangle {
                id: sidebarLeftBackground
                anchors.top: parent.top
                anchors.left: parent.left
                // Ashura: hugs the left edge, top to bottom; inner corners round.
                anchors.topMargin: 0
                anchors.leftMargin: 0
                width: panelWindow.sidebarWidth - Appearance.sizes.elevationMargin
                height: parent.height
                color: Appearance.colors.colLayer0
                radius: 0   // square; joined by inverted corners (below)

                Behavior on width {
                    animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
                }

                Keys.onPressed: (event) => {
                    if (event.key === Qt.Key_Escape) {
                        panelWindow.hide();
                    }
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_O) {
                            panelWindow.extend = !panelWindow.extend;
                        } else if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        } else if (event.key === Qt.Key_P) {
                            root.togglePin();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    Loader {
        id: detachedSidebarLoader
        active: false

        sourceComponent: FloatingWindow {
            id: detachedSidebarRoot
            property var contentParent: detachedSidebarBackground
            color: "transparent"

            visible: GlobalStates.sidebarLeftOpen
            onVisibleChanged: {
                if (!visible) GlobalStates.sidebarLeftOpen = false;
            }
            
            Rectangle {
                id: detachedSidebarBackground
                anchors.fill: parent
                color: Appearance.colors.colLayer0

                Keys.onPressed: (event) => {
                    if (event.modifiers === Qt.ControlModifier) {
                        if (event.key === Qt.Key_D) {
                            root.toggleDetach();
                        }
                        event.accepted = true;
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "sidebarLeft"

        function toggle(): void {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen
        }

        function close(): void {
            GlobalStates.sidebarLeftOpen = false
        }

        function open(): void {
            GlobalStates.sidebarLeftOpen = true
        }
    }

    GlobalShortcut {
        name: "sidebarLeftToggle"
        description: "Toggles left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = !GlobalStates.sidebarLeftOpen;
        }
    }

    GlobalShortcut {
        name: "sidebarLeftOpen"
        description: "Opens left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = true;
        }
    }

    GlobalShortcut {
        name: "sidebarLeftClose"
        description: "Closes left sidebar on press"

        onPressed: {
            GlobalStates.sidebarLeftOpen = false;
        }
    }

    GlobalShortcut {
        name: "sidebarLeftToggleDetach"
        description: "Detach left sidebar into a window/Attach it back"

        onPressed: {
            root.detach = !root.detach;
        }
    }

}
