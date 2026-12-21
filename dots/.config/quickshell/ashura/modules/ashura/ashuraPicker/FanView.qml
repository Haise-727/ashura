import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

// Pictures as wedges that radiate from a hub on the edge of the screen, the chosen one
// opened wide and the rest narrow on either side, like a fan (the idea is the radial
// selector people post on r/unixporn; the angles work like the slices: the chosen wedge is
// wider by a fixed amount and the whole fan turns on one spring number, so left and right
// move alike). The hub can sit at eight places (Settings, or H); the fan always points
// at the middle of the screen, so the angles change with the hub.
Item {
    id: view
    clip: true
    property var items: []
    property int currentIndex: 0
    readonly property real pos: spring.value
    readonly property int count: items.length
    readonly property string currentPath: items[currentIndex] ?? ""
    signal applyRequested(string path)
    signal detailsRequested(string path)
    Spring { id: spring }

    // ---- the hub
    readonly property string hubName: AshuraWallpapers.fanHub
    readonly property bool corner: hubName.indexOf("-") >= 0
    // where each hub sits, as fractions of the screen
    readonly property var hubFracs: ({
        "right": [1, 0.5], "left": [0, 0.5], "top": [0.5, 0], "bottom": [0.5, 1],
        "top-right": [1, 0], "top-left": [0, 0], "bottom-right": [1, 1], "bottom-left": [0, 1]
    })
    // the hub and its direction move to a new place with springs of their own
    Spring { id: hx; duration: 0.5 }
    Spring { id: hy; duration: 0.5 }
    Spring { id: hd; duration: 0.5 }
    property bool ready: false
    property real hubTx: 0
    property real hubTy: 0
    // Which way the index runs round the hub: always down the screen (for a fan that points
    // sideways) or to the right (for one that points up or down), so the wheel and the arrow
    // keys move the way they look like they should, whichever hub it is.
    property int sgn: 1
    property bool dragging: false
    // Worked out from the name itself, not from properties that depend on it: a handler for
    // the name changing can run before those have been updated.
    function placeHub(snap) {
        const f = view.hubFracs[AshuraWallpapers.fanHub] ?? [1, 0.5];
        // a little inside the screen, so most of the dial shows (the wedges still meet under it)
        let tx = f[0] * view.width, ty = f[1] * view.height;
        const vx = view.width / 2 - tx, vy = view.height / 2 - ty, vl = Math.max(1, Math.hypot(vx, vy));
        tx += vx / vl * 58; ty += vy / vl * 58;
        if (ty < 118) ty = 118;               // clear of the shell's own bar along the top
        view.hubTx = tx; view.hubTy = ty;
        // the fan points at the middle of the screen
        let d = Math.atan2(view.height / 2 - ty, view.width / 2 - tx);
        view.sgn = view.signFor(d);
        const cur = ready ? hd.value : d;
        // the nearest equivalent angle, so the fan never spins the long way round
        while (d - cur > Math.PI) d -= 2 * Math.PI;
        while (d - cur < -Math.PI) d += 2 * Math.PI;
        if (snap) { hx.snap(tx); hy.snap(ty); hd.snap(d); }
        else { hx.target = tx; hy.target = ty; hd.target = d; }
        ready = true;
    }
    function signFor(d) {
        // the direction the index grows along the axis is (-sin d, cos d)
        return Math.abs(Math.cos(d)) >= Math.abs(Math.sin(d)) ? (Math.cos(d) >= 0 ? 1 : -1) : (-Math.sin(d) >= 0 ? 1 : -1);
    }
    onHubNameChanged: if (!dragging) placeHub(false)
    onWidthChanged: placeHub(true)
    onHeightChanged: placeHub(true)
    Component.onCompleted: placeHub(true)

    // ---- the wedges
    readonly property real wSmall: corner ? 0.15 : 0.21      // radians, one narrow wedge
    readonly property real wFocus0: corner ? 0.70 : 0.95      // the chosen one
    // when a wallpaper is applied the chosen wedge opens out over the screen (the fan's own change)
    Spring { id: open; duration: 0.62 }
    property bool applying: false
    property string applyPath: ""
    readonly property real wFocus: wFocus0 + (1.95 - wFocus0) * open.value
    readonly property real grow: wFocus - wSmall
    readonly property real gap: 0.010
    readonly property real limit: corner ? 0.95 : 1.45          // how far from the axis they stay
    readonly property real radius: Math.hypot(Math.max(hubTx, width - hubTx), Math.max(hubTy, height - hubTy)) * 1.05

    function widthOf(i) { return wSmall + grow * Math.max(0, 1 - Math.abs(i - pos)); }
    function centreOf(i) {
        const rel = (i * wSmall + grow * Math.max(0, Math.min(1, i - pos))) - (pos * wSmall + wFocus / 2) + widthOf(i) / 2;
        return hd.value + sgn * rel;
    }
    function leftEdge(i) { return centreOf(i) - widthOf(i) / 2; }

    // Apply: the chosen wedge opens out over the whole screen, then the wallpaper changes with
    // no other drawn change (this is the fan's own). The host closes the picker a moment after.
    function requestApply(path) {
        if (view.applying || path === "") return;
        view.applying = true; view.applyPath = path;
        open.target = 1;
    }
    Connections {
        target: open
        function onValueChanged() {
            if (view.applying && open.value > 0.97) { view.applying = false; view.applyRequested(view.applyPath); }
        }
    }

    function go(i) {
        i = Math.max(0, Math.min(view.count - 1, i));
        view.currentIndex = i;
        if (Math.abs(i - spring.value) > 30) spring.snap(i); else spring.target = i;
    }
    function step(dx, dy) {
        if (view.count < 2) return;
        const d = dx + dy;
        const n = view.currentIndex + d;
        if (n >= 0 && n < view.count) view.go(n);
        else view.jumpTo((n + view.count) % view.count);
    }
    function jumpTo(i) {
        view.currentIndex = Math.max(0, Math.min(view.count - 1, i));
        spring.snap(view.currentIndex);
    }
    function toIndex(path) { const i = view.items.indexOf(path); view.jumpTo(i >= 0 ? i : 0); }
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.jumpTo(i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1)));
    }
    // For the QA script (ashura/qa): the middle of the chosen wedge, on the screen
    function probe() {
        const a = view.centreOf(view.currentIndex), r = view.radius * 0.45;
        const p = fan.mapToItem(null, hx.value + Math.cos(a) * r, hy.value + Math.sin(a) * r);
        // and the middle of the next wedge (where "next" lies: the QA script checks it is down or to the right)
        const an = view.centreOf(view.currentIndex + 1);
        const pn = fan.mapToItem(null, hx.value + Math.cos(an) * r, hy.value + Math.sin(an) * r);
        return { ok: view.count > 0, pos: view.pos, index: view.currentIndex, cx: p.x, cy: p.y, nx: pn.x, ny: pn.y, w: view.widthOf(view.currentIndex), hub: view.hubName, dir: hd.value };
    }
    // which wedge is under a point
    function indexAt(x, y) {
        let a = Math.atan2(y - hy.value, x - hx.value);
        const lo = Math.max(0, Math.floor(view.pos) - 14), hi = Math.min(view.count - 1, Math.ceil(view.pos) + 14);
        for (let i = lo; i <= hi; i++) {
            let l = view.leftEdge(i);
            let d = a - l;
            while (d < 0) d += 2 * Math.PI;
            while (d >= 2 * Math.PI) d -= 2 * Math.PI;
            if (d <= view.widthOf(i)) return i;
        }
        return -1;
    }

    Item {
        id: fan
        anchors.fill: parent
        Repeater {
            model: view.items
            delegate: Item {
                id: w
                required property string modelData
                required property int index
                readonly property real n: index - view.pos
                readonly property real wd: view.widthOf(index)
                readonly property real ctr: view.centreOf(index)
                readonly property real off: Math.abs(ctr - hd.value)
                readonly property real fade: Math.max(0, Math.min(1, (view.limit - off) / 0.25))
                readonly property real near: Math.max(0, 1 - Math.abs(n))
                readonly property var entry: WallIndex.byPath[modelData] ?? WallIndex.blank
                // the wedges near the chosen one show the real picture (a still; a video keeps its thumbnail)
                readonly property bool sharp: entry.type === "image" && Math.abs(index - view.currentIndex) <= 2
                visible: fade > 0.01 && wd > 0.001
                x: hx.value; y: hy.value
                width: 1; height: 1
                rotation: ctr * 180 / Math.PI
                transformOrigin: Item.TopLeft
                z: 100 - Math.abs(n) * 2
                opacity: fade

                Loader {
                    active: w.visible
                    sourceComponent: Item {
                        // the wedge: from the hub out along +x, `half` either side
                        readonly property real half: Math.max(0.0005, (w.wd - view.gap) / 2)
                        // long enough that the far edge, a straight chord, still reaches the farthest corner
                        readonly property real r: view.radius / Math.cos(Math.min(half, 1.2))
                        readonly property real ex: r * Math.cos(half)
                        readonly property real ey: r * Math.sin(half)
                        x: 0; y: -ey
                        width: r; height: 2 * ey

                        Item {
                            id: clipped
                            anchors.fill: parent
                            layer.enabled: true
                            layer.effect: MultiEffect { maskEnabled: true; maskSource: maskShape; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                            Rectangle { anchors.fill: parent; color: Appearance.colors.colLayer0 }
                            // the picture is upright when the wedge points along the fan's axis,
                            // and turns with the wedge as it moves off it
                            Item {
                                x: Math.hypot(view.width / 2 - hx.value, view.height / 2 - hy.value); y: ey
                                width: 0; height: 0
                                rotation: -hd.value * 180 / Math.PI
                                // the thumbnail at once; the picture itself (decoded to the screen's size)
                                // for the wedges you are looking at, so it is sharp
                                Image {
                                    id: thumbImg
                                    x: -view.width * 0.6; y: -view.height * 0.6
                                    width: view.width * 1.2; height: view.height * 1.2
                                    fillMode: Image.PreserveAspectCrop
                                    source: WallIndex.thumbOf(w.entry)
                                    asynchronous: true; cache: true; mipmap: true
                                    sourceSize: Qt.size(1600, 900)
                                }
                                Image {
                                    x: thumbImg.x; y: thumbImg.y; width: thumbImg.width; height: thumbImg.height
                                    fillMode: Image.PreserveAspectCrop
                                    source: w.sharp ? "file://" + w.modelData : ""
                                    asynchronous: true; cache: true; mipmap: true
                                    sourceSize: Qt.size(Math.ceil(view.width * 1.2), Math.ceil(view.height * 1.2))
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 220 } }
                                }
                            }
                        }
                        Shape {
                            id: maskShape
                            anchors.fill: parent
                            visible: false
                            layer.enabled: true
                            ShapePath {
                                fillColor: "white"; strokeWidth: 0
                                startX: 0; startY: ey
                                PathLine { x: ex; y: ey - ey }
                                PathLine { x: ex; y: ey + ey }
                                PathLine { x: 0; y: ey }
                            }
                        }
                        // the thin line along the edges
                        Shape {
                            anchors.fill: parent
                            ShapePath {
                                fillColor: "transparent"
                                strokeColor: w.near > 0.5 ? Appearance.colors.colPrimary : Qt.rgba(1, 1, 1, 0.35)
                                strokeWidth: w.near > 0.5 ? 3 : 1.2
                                startX: ex; startY: 0
                                PathLine { x: 0; y: ey }
                                PathLine { x: ex; y: 2 * ey }
                            }
                        }
                    }
                }
            }
        }
    }

    // name of the chosen one, set in the corner farthest from the hub
    StyledText {
        readonly property var it: WallIndex.byPath[view.currentPath] ?? null
        visible: it !== null && open.value < 0.2
        text: it ? it.name.replace(/\.[^.]+$/, "") : ""
        color: "white"
        font.pixelSize: Appearance.font.pixelSize.huge
        font.weight: Font.DemiBold
        style: Text.Outline; styleColor: "#99000000"
        anchors {
            left: view.hubTx > view.width / 2 ? parent.left : undefined
            right: view.hubTx > view.width / 2 ? undefined : parent.right
            bottom: view.hubTy > view.height / 2 ? undefined : parent.bottom
            top: view.hubTy > view.height / 2 ? parent.top : undefined
            margins: 28
        }
    }

    // ---- the hub: a ring of the wallpapers' colours round a dial, with the number of the
    // chosen one. The marker on the ring glides round as you go through the list. Drag the hub
    // anywhere: it follows the pointer and settles at the nearest of the eight places.
    function dragTo(x, y) {
        x = Math.max(0, Math.min(view.width, x)); y = Math.max(0, Math.min(view.height, y));
        view.dragging = true;
        hx.snap(x); hy.snap(y); view.hubTx = x; view.hubTy = y;
        let d = Math.atan2(view.height / 2 - y, view.width / 2 - x);
        view.sgn = view.signFor(d);
        while (d - hd.value > Math.PI) d -= 2 * Math.PI;
        while (d - hd.value < -Math.PI) d += 2 * Math.PI;
        hd.snap(d);
    }
    function dropHub() {
        let best = view.hubName, bd = 1e9;
        for (const k in view.hubFracs) {
            const f = view.hubFracs[k];
            const dx = hx.value / view.width - f[0], dy = hy.value / view.height - f[1];
            if (dx * dx + dy * dy < bd) { bd = dx * dx + dy * dy; best = k; }
        }
        view.dragging = false;
        AshuraWallpapers.fanHub = best;
        view.placeHub(false);                 // settles there (the name may be the same as before)
    }
    readonly property int ringSegs: Math.max(1, Math.min(count, 72))
    readonly property var ringCols: {
        const n = items.length, s = ringSegs, out = [];
        for (let i = 0; i < s; i++) out.push(n > 0 ? WallIndex.colourOf(items[Math.min(n - 1, Math.floor((i + 0.5) * n / s))]) : "gray");
        return out;
    }
    Item {
        id: hub
        x: hx.value - 84; y: hy.value - 84
        width: 168; height: 168
        z: 1000
        opacity: Math.max(0, 1 - open.value * 1.6)
        scale: hubMouse.pressed ? 1.04 : (hubMouse.containsMouse ? 1.06 : 1)
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
        readonly property color here: view.count > 0 ? WallIndex.colourOf(view.currentPath) : "white"
        readonly property real frac: view.count > 1 ? view.pos / (view.count - 1) : 0

        // a soft glow of the colour you are at
        Rectangle {
            anchors.centerIn: parent
            width: 150; height: 150; radius: 75
            color: hub.here; opacity: hubMouse.containsMouse || hubMouse.pressed ? 0.30 : 0.16
            Behavior on opacity { NumberAnimation { duration: 200 } }
        }
        // the ring: one little bar for each stretch of the list, in its colour
        Repeater {
            model: view.ringCols
            delegate: Rectangle {
                required property color modelData
                required property int index
                readonly property real a: -Math.PI / 2 + (index + 0.5) / view.ringSegs * 2 * Math.PI
                readonly property real dist: Math.abs(((index + 0.5) / view.ringSegs) - hub.frac)
                readonly property real lift: Math.max(0, 1 - Math.min(dist, 1 - dist) * 9)      // swells near the marker
                width: 4.5; height: 10 + lift * 9; radius: 2.2
                color: modelData
                x: 84 + Math.cos(a) * 75 - width / 2
                y: 84 + Math.sin(a) * 75 - height / 2
                rotation: a * 180 / Math.PI + 90
            }
        }
        // the marker
        Rectangle {
            readonly property real a: -Math.PI / 2 + hub.frac * 2 * Math.PI
            width: 15; height: 15; radius: 7.5
            color: hub.here
            border.width: 3; border.color: "white"
            x: 84 + Math.cos(a) * 75 - width / 2
            y: 84 + Math.sin(a) * 75 - height / 2
        }
        // the dial
        Rectangle {
            anchors.centerIn: parent
            width: 118; height: 118; radius: 59
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.lighter(Appearance.colors.colLayer1, 1.15) }
                GradientStop { position: 1; color: Appearance.colors.colLayer0 }
            }
            border.width: 2; border.color: Qt.rgba(hub.here.r, hub.here.g, hub.here.b, 0.65)
        }
        Item {
            anchors.centerIn: parent
            width: 104; height: 104
            rotation: -view.pos * 7
            Repeater {
                model: 48
                delegate: Rectangle {
                    required property int index
                    width: index % 6 === 0 ? 8 : 3; height: 1.6
                    color: Appearance.colors.colSubtext
                    opacity: index % 6 === 0 ? 0.85 : 0.45
                    x: 52 + Math.cos(index * Math.PI / 24) * 48 - width / 2
                    y: 52 + Math.sin(index * Math.PI / 24) * 48 - height / 2
                    rotation: index * 7.5
                }
            }
        }
        Column {
            // on the half of the disc that is on the screen
            x: 84 - width / 2 + Math.cos(hd.value) * 6
            y: 84 - height / 2 + Math.sin(hd.value) * 6
            spacing: -2
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(view.currentIndex + 1).padStart(2, "0")
                font.pixelSize: 34; font.weight: Font.Bold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Translation.tr("of %1").arg(view.count)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        MouseArea {
            id: hubMouse
            anchors.centerIn: parent
            width: 150; height: 150
            hoverEnabled: true
            preventStealing: true
            cursorShape: pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
            onPositionChanged: e => { if (pressed) { const p = mapToItem(view, e.x, e.y); view.dragTo(p.x, p.y); } }
            onReleased: if (view.dragging) view.dropHub()
        }
    }

    // the picture that fills the screen as the wedge opens out
    Image {
        anchors.fill: parent
        z: 900
        fillMode: Image.PreserveAspectCrop
        source: view.applyPath === "" ? "" : ((WallIndex.byPath[view.applyPath]?.type ?? "image") === "image" ? "file://" + view.applyPath : WallIndex.thumbOf(WallIndex.byPath[view.applyPath] ?? WallIndex.blank))
        sourceSize: Qt.size(1920, 1080)
        asynchronous: true
        opacity: Math.max(0, Math.min(1, (open.value - 0.5) / 0.4))
        visible: opacity > 0.01
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: view.indexAt(mouseX, mouseY) >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: e => {
            const i = view.indexAt(e.x, e.y);
            if (i < 0 || view.applying) return;
            if (e.button === Qt.RightButton) { view.go(i); view.detailsRequested(view.items[i]); return; }
            if (i === view.currentIndex) view.requestApply(view.items[i]); else view.go(i);
        }
    }
}
