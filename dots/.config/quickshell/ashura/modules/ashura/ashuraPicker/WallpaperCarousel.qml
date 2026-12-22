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

// Ashura wallpaper picker (Super+W): wallpapers over the desktop in one of
// seven looks (slanted slices, hexagons, a depth stack, a justified wall, a fan, sand, a card drawer), with filters by kind, colour,
// folder, favourites, tags and a search box. The list is services/WallIndex.
//
// The slices' card engine is pocket-dots' WallpaperPicker.qml (GPL-3.0,
// github.com/diegoMalagrida/pocket-dots), itself after ilyamiro's coverflow. The
// looks, the filter bar and the details card follow skwd-wall (MIT,
// github.com/liixini/skwd-wall); see licenses/. Choosing a wallpaper goes through
// the drawn transition (AshuraWallpapers.apply).
//
// Keys: arrows move (up and down too in the grid and the hexagons), Enter applies,
// Shift+Down the
// tag strip, / search, F favourite, I or a right click the details, 1-7 the looks that are on (H moves the fan's hub),
// Esc closes (first the search, the tags, the details). The filter bar slides down when the
// pointer is near the top of the screen, or while you search.
Scope {
    id: root
    property bool open: false
    // the look in use: the one it was last left on, if that is still switched on
    readonly property string style: AshuraWallpapers.lookOn(AshuraWallpapers.pickerStyle) ? AshuraWallpapers.pickerStyle : (AshuraWallpapers.looksOn[0]?.key ?? "slices")
    readonly property var list: WallIndex.filteredPaths
    readonly property var view: ({ hex: hexLoader, depth: depthLoader, wall: wallLoader, fan: fanLoader, sandy: sandyLoader, collection: collectionLoader })[style]?.item ?? sliceLoader.item
    property string detailsPath: ""
    property string recolourPath: ""
    property bool needCenter: false
    property bool fanApplied: false                 // closing after the fan opened out: a slower, softer fade

    onListChanged: if (root.view) root.view.setItems(root.list)

    function apply(path) {
        // the fan opens the chosen wedge over the screen first, and changes the wallpaper itself
        if (root.style === "fan" && root.view?.requestApply) { root.view.requestApply(path); return; }
        root.open = false;
        AshuraWallpapers.apply(path);
    }
    // the fan has opened out over the screen: change at once (no other drawn change), and keep the
    // picture up a moment while the background loads it, so there is no flash of the old one
    function applyFromFan(path) {
        root.fanApplied = true;
        AshuraWallpapers.applyPlain(path);
        closeAfterFan.restart();
    }
    Timer { id: closeAfterFan; interval: 600; onTriggered: root.open = false }
    function setStyle(name) {
        if (!AshuraWallpapers.lookOn(name)) return;
        AshuraWallpapers.pickerStyle = name;
        Qt.callLater(root.center);
    }
    // The chosen one is the wallpaper in use, when the list has it; else the first.
    function center() {
        if (!root.view) return;
        root.view.toIndex(Config.options.background.wallpaperPath);
    }

    // A video wallpaper stands still while the picker is up (nothing is decoded and drawn behind it for
    // nothing); it goes on when the picker closes. Not when its song is playing: the song would run on
    // alone and be out of step with the picture afterwards.
    property bool videoPaused: false
    function pauseVideo(pause) {
        const rt = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
        const mon = Hyprland.focusedMonitor?.name ?? "";
        Quickshell.execDetached(["sh", "-c", `echo '{"command":["set_property","pause",${pause}]}' | socat - UNIX-CONNECT:${rt}/ashura-mpvpaper-${mon}.sock`]);
    }
    Component.onDestruction: if (videoPaused) pauseVideo(false)
    onOpenChanged: {
        if (open && !PaperMusic.playing && AshuraWallpapers.isVideo(Config.options.background.wallpaperPath)) { root.pauseVideo(true); root.videoPaused = true; }
        else if (!open && root.videoPaused) { root.pauseVideo(false); root.videoPaused = false; }
        if (!open) { WallIndex.frozen = false; filterBar.settingsOpen = false; filterBar.tagsOpen = false; root.detailsPath = ""; root.recolourPath = ""; WallIndex.incognito = false; WallIndex.search = ""; filterBar.searchField.text = ""; return; }
        root.fanApplied = false;
        WallIndex.frozen = true;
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
                flipped: root.view?.flipped ?? false, bar: stage.barOpen, looks: AshuraWallpapers.looksOn.map(l => l.key),
                type: WallIndex.typeFilter, search: WallIndex.search });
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
            Behavior on opacity { NumberAnimation { duration: root.open ? 210 : (root.fanApplied ? 380 : 110); easing.type: root.open ? Easing.OutCubic : Easing.InCubic } }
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
                if (root.style === "collection" && root.view?.close()) return;
                if (filterBar.tagsOpen) { filterBar.tagsOpen = false; return; }
                if (filterBar.settingsOpen) { filterBar.settingsOpen = false; return; }
                if (WallIndex.search !== "") { WallIndex.search = ""; filterBar.searchField.text = ""; return; }
                root.open = false;
            }

            Keys.onEscapePressed: back()
            Keys.onLeftPressed: e => move(-1, 0)
            Keys.onRightPressed: e => move(1, 0)
            Keys.onUpPressed: e => move(0, -1)
            Keys.onDownPressed: e => { if (e.modifiers & Qt.ShiftModifier) filterBar.tagsOpen = !filterBar.tagsOpen; else move(0, 1); }
            Keys.onReturnPressed: applyCurrent()
            Keys.onEnterPressed: applyCurrent()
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
                // 1 to 7: the looks that are switched on, in the bar's order
                case Qt.Key_1: case Qt.Key_2: case Qt.Key_3: case Qt.Key_4: case Qt.Key_5: case Qt.Key_6: case Qt.Key_7:
                    root.setStyle(AshuraWallpapers.looksOn[e.key - Qt.Key_1]?.key ?? ""); e.accepted = true; break;
                case Qt.Key_H: AshuraWallpapers.fanHub = AshuraWallpapers.hubList[(AshuraWallpapers.hubList.indexOf(AshuraWallpapers.fanHub) + 1) % AshuraWallpapers.hubList.length]; e.accepted = true; break;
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
                const grid = root.style === "wall";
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

        Loader {
            id: fanLoader
            anchors.fill: parent    // the whole screen: the hub sits on its edge
            active: root.style === "fan" && root.open     // fresh each time: no half-applied fan left behind
            sourceComponent: FanView {
                Component.onCompleted: setItems(root.list)
                onApplyRequested: path => root.applyFromFan(path)
                onDetailsRequested: path => root.detailsPath = path
            }
        }

            // The filter bar is out of the way until the pointer goes near the top, as the dashboard is:
            // it hangs from the very top edge (the shell's own bar cannot be used while the picker is
            // up, so it takes that place) and the looks dim a little behind it while it is down. It
            // also shows while you search, while the tag strip is open or a menu of it is. Hidden when
            // the picker opens.
            property bool nearTop: false
            HoverHandler {
                id: topHover
                target: stage
                // a thin strip at the top brings it down; once down, the pointer may roam over the bar
                function update() { stage.nearTop = topHover.hovered && topHover.point.position.y < (stage.nearTop ? dock.y + dock.height + 36 : 46); }
                onPointChanged: update()
                onHoveredChanged: update()
            }
            readonly property bool barOpen: nearTop || filterBar.searchField.activeFocus || filterBar.tagsOpen || filterBar.settingsOpen || filterBar.menuOpen

            // the looks dim a little while the bar is down
            Rectangle {
                anchors.fill: parent
                z: 40
                color: "black"
                opacity: stage.barOpen ? 0.36 : 0
                visible: opacity > 0.01
                Behavior on opacity { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }
            }
            Item {
                id: dock
                z: 50                              // over every look, or the wall and the cards cover it
                anchors.horizontalCenter: parent.horizontalCenter
                width: filterBar.width + 48; height: filterBar.height + 30
                y: stage.barOpen ? 10 : -height - 30
                opacity: stage.barOpen ? 1 : 0
                scale: stage.barOpen ? 1 : 0.94
                transformOrigin: Item.Top
                visible: opacity > 0.01
                Behavior on y { NumberAnimation { duration: 380; easing.type: Easing.OutBack; easing.overshoot: 0.9 } }
                Behavior on opacity { NumberAnimation { duration: 220 } }
                Behavior on scale { NumberAnimation { duration: 380; easing.type: Easing.OutCubic } }
                // a panel behind the bar, so its chips read over any picture
                Rectangle {
                    anchors.fill: parent
                    radius: 28
                    color: Appearance.colors.colLayer0
                    opacity: 0.95
                    border.width: 1; border.color: Appearance.colors.colLayer0Border
                }
                PickerFilterBar {
                    id: filterBar
                    anchors.centerIn: parent
                    style: root.style
                    shown: root.list.length
                    onStyleChosen: name => root.setStyle(name)
                    searchField.onActiveFocusChanged: if (!searchField.activeFocus) stage.forceActiveFocus()
                }
            }

            // The three looks; only the chosen one is loaded.
            Item {
                id: body
                anchors {
                    top: parent.top; topMargin: Appearance.sizes.barHeight + 36
                    bottom: parent.bottom; bottomMargin: 56
                    left: parent.left; right: parent.right
                }
                Loader {
                    id: sliceLoader
                    anchors.fill: parent
                    active: root.style === "slices" && win.visible      // nothing is kept once the picker has faded out
                    sourceComponent: SliceView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onRecolourRequested: path => root.recolourPath = path
                    }
                }
                Loader {
                    id: depthLoader
                    anchors.fill: parent
                    active: root.style === "depth" && win.visible      // nothing is kept once the picker has faded out
                    sourceComponent: DepthView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: wallLoader
                    anchors { fill: parent; leftMargin: 60; rightMargin: 60 }
                    active: root.style === "wall" && win.visible      // nothing is kept once the picker has faded out
                    sourceComponent: WallView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: hexLoader
                    anchors.fill: parent
                    active: root.style === "hex" && win.visible      // nothing is kept once the picker has faded out
                    sourceComponent: HexView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: sandyLoader
                    anchors.fill: parent
                    active: root.style === "sandy" && win.visible
                    sourceComponent: SandyView {
                        Component.onCompleted: setItems(root.list)
                        onApplyRequested: path => root.apply(path)
                        onDetailsRequested: path => root.detailsPath = path
                    }
                }
                Loader {
                    id: collectionLoader
                    anchors.fill: parent
                    active: root.style === "collection" && win.visible
                    sourceComponent: CollectionView {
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

            // The colour rail: where the wallpaper in use sits in the colours of the list
            ColourRail {
                id: rail
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 50 }
                width: Math.min(620, parent.width * 0.5)
                visible: root.style !== "fan" && root.list.length > 1 && AshuraWallpapers.pickerRail
                paths: root.list
                currentIndex: root.view?.currentIndex ?? 0
                onIndexRequested: i => root.view?.go(i)
                opacity: root.open && root.detailsPath === "" ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
            }

            // What the keys are, small, at the bottom
            StyledText {
                anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 20 }
                visible: AshuraWallpapers.pickerHints
                color: "white"; opacity: root.view?.applied ? 0 : 0.7
                Behavior on opacity { NumberAnimation { duration: 150 } }
                font.pixelSize: Appearance.font.pixelSize.small
                text: Translation.tr("Enter apply   ·   F favourite   ·   I details   ·   / search   ·   C recolour   ·   1-7 look   ·   H fan hub")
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
