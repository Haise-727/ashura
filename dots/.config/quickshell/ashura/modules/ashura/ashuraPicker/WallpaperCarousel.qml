import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura wallpaper picker (Super+Shift+W): wallpapers over the desktop in one of
// six looks (slanted slices, a grid, hexagons, a depth stack, a hand of cards, a justified wall), with filters by kind, colour,
// folder, favourites, tags and a search box. The list is services/WallIndex.
//
// The slices' card engine is pocket-dots' WallpaperPicker.qml (GPL-3.0,
// github.com/diegoMalagrida/pocket-dots), itself after ilyamiro's coverflow. The
// looks, the filter bar and the details card follow skwd-wall (MIT,
// github.com/liixini/skwd-wall); see licenses/. Choosing a wallpaper goes through
// the drawn transition (AshuraWallpapers.apply).
//
// Keys: arrows move (up and down too in the grid and the hexagons), Enter applies,
// Tab changes the kind (Shift+Tab back), Shift+Left/Right the colour, Shift+Down the
// tag strip, / search, F favourite, I or a right click the details, 1-6 the look,
// Esc closes (first the search, the tags, the details).
Scope {
    id: root
    property bool open: false
    readonly property string style: AshuraWallpapers.pickerStyle
    readonly property var list: WallIndex.filteredPaths
    readonly property var view: ({ grid: gridLoader, hex: hexLoader, depth: depthLoader, hand: handLoader, wall: wallLoader })[style]?.item ?? sliceLoader.item
    property string detailsPath: ""
    property string recolourPath: ""
    property bool needCenter: false

    onListChanged: if (root.view) root.view.setItems(root.list)

    function apply(path) {
        root.open = false;
        AshuraWallpapers.apply(path);
    }
    function setStyle(name) {
        if (["slices", "grid", "hex", "depth", "hand", "wall"].indexOf(name) < 0) return;
        AshuraWallpapers.pickerStyle = name;
        Qt.callLater(root.center);
    }
    // The chosen one is the wallpaper in use, when the list has it; else the first.
    function center() {
        if (!root.view) return;
        root.view.toIndex(Config.options.background.wallpaperPath);
    }

    onOpenChanged: {
        if (!open) { root.detailsPath = ""; root.recolourPath = ""; return; }
        WallIndex.scan();
        PaperMusic.refreshLinks();            // the note badges
        root.needCenter = true;
        Qt.callLater(root.center);
    }
    // Items arrive while the first scan runs: centre once they are there.
    Connections {
        target: WallIndex
        function onFilteredPathsChanged() {
            if (root.open && root.needCenter && WallIndex.filteredPaths.length > 0) {
                root.needCenter = false;
                Qt.callLater(root.center);
            }
        }
        // Another filter or sorting: back to the wallpaper in use, or the start.
        function onTypeFilterChanged() { Qt.callLater(root.center); }
        function onColorFilterChanged() { Qt.callLater(root.center); }
        function onFolderFilterChanged() { Qt.callLater(root.center); }
        function onFavOnlyChanged() { Qt.callLater(root.center); }
        function onSearchChanged() { Qt.callLater(root.center); }
        function onTagFilterChanged() { Qt.callLater(root.center); }
        function onSortModeChanged() { Qt.callLater(root.center); }
    }

    GlobalShortcut {
        name: "ashuraWallpaperPicker"
        description: "Ashura wallpaper picker"
        onPressed: root.open = !root.open
    }
    GlobalShortcut {
        name: "ashuraWallpaperRandom"
        description: "Random wallpaper: a picture, a video or a shader (with the drawn transition)"
        onPressed: AshuraWallpapers.random("")
    }
    IpcHandler {
        target: "ashuraPicker"
        function toggle(): void { root.open = !root.open; }
        function show(): void { root.open = true; }
        function hide(): void { root.open = false; }
        function style(name: string): void { root.setStyle(name); }
        // For the QA script (scripts/qa): what the picker is showing, as JSON, and a
        // per-frame record of where the chosen item is while it moves.
        function state(): string {
            return JSON.stringify({ open: root.open, style: root.style, count: root.list.length,
                current: root.view?.currentPath ?? "", inUse: Config.options.background.wallpaperPath,
                screenW: win.width, screenH: win.height, view: root.view?.probe() ?? null,
                detail: root.detailsPath !== "", recolour: root.recolourPath !== "",
                flipped: root.view?.flipped ?? false,
                type: WallIndex.typeFilter, colour: WallIndex.colorFilter, search: WallIndex.search });
        }
        function trace(on: bool): void { if (on) root.traceLog = []; root.tracing = on; }
        function traceDump(): string { return JSON.stringify(root.traceLog); }
    }
    property bool tracing: false
    property var traceLog: []
    FrameAnimation {
        running: root.tracing
        onTriggered: { const p = root.view?.probe(); if (p) { p.ms = Date.now(); root.traceLog.push(p); } }
    }
    HyprlandFocusGrab { windows: [win]; active: root.open; onCleared: root.open = false }

    PanelWindow {
        id: win
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        visible: root.open || stage.opacity > 0
        anchors { top: true; bottom: true; left: true; right: true }
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: root.open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
        WlrLayershell.namespace: "quickshell:ashuraPicker"

        Item {
            id: stage
            anchors.fill: parent
            focus: true
            opacity: root.open ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: root.open ? 210 : 110; easing.type: root.open ? Easing.OutCubic : Easing.InCubic } }
            onVisibleChanged: if (visible) forceActiveFocus()
            Connections { target: root; function onOpenChanged() { if (root.open) stage.forceActiveFocus(); } }

            function move(dx, dy) {
                if (root.recolourPath !== "") { if (dx + dy !== 0) recolour.stepChoice(dx + dy); return; }
                if (root.view) root.view.step(dx, dy);
            }
            function applyCurrent() {
                if (root.recolourPath !== "") { recolour.save(true); return; }
                const p = root.view?.currentPath ?? "";
                if (p !== "") root.apply(p);
            }
            function showDetails() {
                if (!root.view || root.view.currentPath === "") return;
                if (root.style === "slices") root.view.flip();
                else root.detailsPath = root.view.currentPath;
            }
            function back() {
                if (root.recolourPath !== "") { root.recolourPath = ""; return; }
                if (root.detailsPath !== "") { root.detailsPath = ""; return; }
                if (root.style === "slices" && root.view?.flipped) { root.view.flipped = false; return; }
                if (filterBar.tagsOpen) { filterBar.tagsOpen = false; return; }
                if (WallIndex.search !== "") { WallIndex.search = ""; filterBar.searchField.text = ""; return; }
                root.open = false;
            }

            Keys.onEscapePressed: back()
            Keys.onLeftPressed: e => { if (e.modifiers & Qt.ShiftModifier) WallIndex.stepColour(-1); else move(-1, 0); }
            Keys.onRightPressed: e => { if (e.modifiers & Qt.ShiftModifier) WallIndex.stepColour(1); else move(1, 0); }
            Keys.onUpPressed: e => move(0, -1)
            Keys.onDownPressed: e => { if (e.modifiers & Qt.ShiftModifier) filterBar.tagsOpen = !filterBar.tagsOpen; else move(0, 1); }
            Keys.onReturnPressed: applyCurrent()
            Keys.onEnterPressed: applyCurrent()
            Keys.onTabPressed: WallIndex.stepType(1)
            Keys.onBacktabPressed: WallIndex.stepType(-1)
            Keys.onPressed: e => {
                if (e.modifiers & (Qt.ControlModifier | Qt.AltModifier)) return;
                switch (e.key) {
                case Qt.Key_Slash: filterBar.searchField.forceActiveFocus(); e.accepted = true; break;
                case Qt.Key_F: if (root.view?.currentPath) WallIndex.toggleFav(root.view.currentPath); e.accepted = true; break;
                case Qt.Key_I: case Qt.Key_Space: showDetails(); e.accepted = true; break;
                case Qt.Key_C: {
                    const it = WallIndex.itemAt(root.view?.currentPath ?? "");
                    if (it && it.type === "image") root.recolourPath = it.path;
                    e.accepted = true; break;
                }
                case Qt.Key_1: root.setStyle("slices"); e.accepted = true; break;
                case Qt.Key_2: root.setStyle("grid"); e.accepted = true; break;
                case Qt.Key_3: root.setStyle("hex"); e.accepted = true; break;
                case Qt.Key_4: root.setStyle("depth"); e.accepted = true; break;
                case Qt.Key_5: root.setStyle("hand"); e.accepted = true; break;
                case Qt.Key_6: root.setStyle("wall"); e.accepted = true; break;
                }
            }
            // Wheel and touchpad. A mouse notch is 120 and a touchpad sends many small
            // ones, so the movement is added up and a step is taken per ~100: the
            // touchpad does not fly through the list. Both directions work: the
            // slices and hexagons are a row, so a sideways swipe moves them as well
            // as the wheel; the grid scrolls by rows (the wheel) and ignores sideways.
            property real wheelAcc: 0
            Timer { id: wheelIdle; interval: 220; onTriggered: stage.wheelAcc = 0 }
            function scroll(ax, ay, pad) {
                if (root.recolourPath !== "" || root.detailsPath !== "") return;
                const grid = root.style === "grid" || root.style === "wall";
                const d = grid ? ay : (Math.abs(ax) > Math.abs(ay) ? ax : ay);
                if (d === 0) return;
                wheelIdle.restart();
                // reversing the direction starts over
                if (stage.wheelAcc * d < 0) stage.wheelAcc = 0;
                stage.wheelAcc += d;
                let n = 0;
                // a wheel notch (120) is a step; a touchpad swipe needs a longer drag per step
                const per = pad ? 300 : 100;
                while (Math.abs(stage.wheelAcc) >= per && n < 3) {     // at most 3 a event
                    const dir = stage.wheelAcc > 0 ? -1 : 1;           // wheel up / swipe right: back
                    stage.wheelAcc -= (stage.wheelAcc > 0 ? per : -per);
                    if (grid) move(0, dir); else move(dir, 0);
                    n++;
                }
            }

            // A veil so the cards read over any desktop; a click on it closes.
            Rectangle { anchors.fill: parent; color: "#000000"; opacity: AshuraWallpapers.pickerVeil }
            MouseArea {
                anchors.fill: parent
                onClicked: root.open = false
                // The wheel and the touchpad: the whole screen is this area (nothing
                // on top of it takes the wheel), and it gets both directions at once.
                onWheel: e => { stage.scroll(e.angleDelta.x, e.angleDelta.y, e.phase !== Qt.NoScrollPhase || Math.max(Math.abs(e.angleDelta.x), Math.abs(e.angleDelta.y)) < 60); e.accepted = true }
            }

            PickerFilterBar {
                id: filterBar
                anchors { top: parent.top; topMargin: Appearance.sizes.barHeight + 26; horizontalCenter: parent.horizontalCenter }
                style: root.style
                shown: root.list.length
                onStyleChosen: name => root.setStyle(name)
                searchField.onActiveFocusChanged: if (!searchField.activeFocus) stage.forceActiveFocus()
            }

            // The three looks; only the chosen one is loaded.
            Item {
                id: body
                anchors {
                    top: filterBar.bottom; topMargin: 18
                    bottom: parent.bottom; bottomMargin: 56
                    left: parent.left; right: parent.right
                }
                Loader {
                    id: sliceLoader
                    anchors.fill: parent
                    active: root.style === "slices"
                    sourceComponent: SliceView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onRecolourRequested: path => root.recolourPath = path
                    }
                }
                Loader {
                    id: gridLoader
                    anchors { fill: parent; leftMargin: 90; rightMargin: 90 }
                    active: root.style === "grid"
                    sourceComponent: WallGrid {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: depthLoader
                    anchors.fill: parent
                    active: root.style === "depth"
                    sourceComponent: DepthView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: handLoader
                    anchors.fill: parent
                    active: root.style === "hand"
                    sourceComponent: HandView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: wallLoader
                    anchors { fill: parent; leftMargin: 60; rightMargin: 60 }
                    active: root.style === "wall"
                    sourceComponent: WallView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: hexLoader
                    anchors.fill: parent
                    active: root.style === "hex"
                    sourceComponent: HexView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                onVisibleChanged: if (visible) Qt.callLater(root.center)
            }
            // The slices' card turning back over takes the text field with it:
            // the keys go back to the picker.
            Connections {
                target: root.view
                ignoreUnknownSignals: true
                function onFlippedChanged() { if (!root.view.flipped) stage.forceActiveFocus(); }
            }
            // a style change loads a new view: centre it once it exists
            Connections {
                target: root
                function onStyleChanged() { Qt.callLater(root.center); }
            }

            // What the keys are, small, at the bottom
            StyledText {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
                color: "white"; opacity: 0.7
                font.pixelSize: Appearance.font.pixelSize.small
                text: Translation.tr("Enter apply   ·   F favourite   ·   I details   ·   / search   ·   Tab kind   ·   Shift+←/→ colour   ·   C recolour   ·   1-6 look")
            }

            StyledText {
                anchors.centerIn: parent
                visible: root.list.length === 0 && !WallIndex.scanning
                text: WallIndex.items.length > 0
                    ? Translation.tr("Nothing matches (the filters, or Settings, System, Hidden pictures)")
                    : Translation.tr("No wallpapers in %1").arg(AshuraWallpapers.normalFolder)
                color: "white"
                font.pixelSize: Appearance.font.pixelSize.huge
            }

            // Recolour: a palette or an effect over the chosen wallpaper (gowall)
            RecolourPanel {
                id: recolour
                anchors.fill: parent
                path: root.recolourPath
                onCloseRequested: root.recolourPath = ""
                onUseRequested: p => { root.recolourPath = ""; root.apply(p); }
            }

            // The details of one wallpaper, for the grid and the hexagons
            // (the slices turn the card over instead).
            Item {
                anchors.fill: parent
                visible: root.detailsPath !== ""
                Rectangle { anchors.fill: parent; color: "#99000000" }
                MouseArea { anchors.fill: parent; onClicked: root.detailsPath = "" }
                Rectangle {
                    anchors.centerIn: parent
                    width: 640; height: 520
                    radius: 24
                    color: Appearance.colors.colLayer0
                    border.width: 1; border.color: Appearance.colors.colLayer0Border
                    clip: true
                    MouseArea { anchors.fill: parent }
                    CardBack {
                        id: popupBack
                        anchors.fill: parent
                        radius: 24
                        path: root.detailsPath
                        onCloseRequested: root.detailsPath = ""
                        onRecolourRequested: { root.recolourPath = root.detailsPath; root.detailsPath = ""; }
                    }
                }
                onVisibleChanged: if (visible) popupBack.focusInput(); else stage.forceActiveFocus()
            }
        }
    }
}
