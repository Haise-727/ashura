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
    // a ring: past the last comes the first, sliding round (see SliceView)
    property int cur: 0
    readonly property int count: items.length
    readonly property int currentIndex: count > 0 ? ((cur % count) + count) % count : 0
    readonly property real pos: spring.value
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
    function startPlace() {                      // the hub starts alone in the middle of the screen
        placeHub(true);
        if (!slid) { hx.snap(view.width / 2); hy.snap(view.height / 2); }
    }
    onWidthChanged: startPlace()
    onHeightChanged: startPlace()
    Component.onCompleted: startPlace()

    // ---- the wedges
    readonly property real wSmall: corner ? 0.15 : 0.21      // radians, one narrow wedge
    readonly property real wFocus0: corner ? 0.70 : 0.95      // the chosen one
    // when a wallpaper is applied the chosen wedge opens out over the screen (the fan's own change)
    Spring { id: open; duration: 0.80 }
    // Opening: the hub appears alone in the middle of the screen, then slides to its place while
    // the wedges unfold from it (intro runs 0 to 1)
    Spring { id: intro; duration: 1.0 }
    property bool slid: false
    readonly property real fo: { const x = Math.max(0, Math.min(1, (intro.value - 0.30) / 0.70)); return x * x * (3 - 2 * x); }
    Timer { id: startIntro; interval: 60; running: true; onTriggered: intro.target = 1 }
    Connections {
        target: intro
        function onValueChanged() { if (!view.slid && intro.value > 0.26) { view.slid = true; view.placeHub(false); } }
    }
    property bool applying: false
    property bool applied: false          // an apply has begun: the rest of the picker steps aside
    property string applyPath: ""
    readonly property real wFocus: wFocus0 + (2.4 - wFocus0) * open.value
    readonly property real grow: wFocus - wSmall
    readonly property real gap: 0.010
    readonly property real limit: corner ? 0.95 : 1.45          // how far from the axis they stay
    readonly property real radius: Math.hypot(Math.max(hubTx, width - hubTx), Math.max(hubTy, height - hubTy)) * 1.05

    function wrap(d) { return count > 1 ? d - count * Math.round(d / count) : d; }
    // the fan unfolds when it opens: the wedges' widths grow from nothing (fo 0 to 1)
    readonly property real wS: wSmall * fo
    readonly property real gr: grow * fo
    function widthOf(i) { return wS + gr * Math.max(0, 1 - Math.abs(wrap(i - pos))); }
    function centreOf(i) {
        const d = wrap(i - pos);
        const rel = d * wS + gr * Math.max(0, Math.min(1, d)) - (wS + gr) / 2 + widthOf(i) / 2;
        return hd.value + sgn * rel;
    }
    function leftEdge(i) { return centreOf(i) - widthOf(i) / 2; }

    // Apply: the chosen wedge opens out over the whole screen, then the wallpaper changes with
    // no other drawn change (this is the fan's own). The host closes the picker a moment after.
    function requestApply(path) {
        if (view.applying || path === "") return;
        view.applying = true; view.applied = true; view.applyPath = path;
        open.target = 1;
    }
    Connections {
        target: open
        function onValueChanged() {
            if (view.applying && open.value > 0.97) { view.applying = false; view.applyRequested(view.applyPath); }
        }
    }

    function go(i) {
        if (count < 1) return;
        view.cur += wrap(i - view.currentIndex);
        spring.target = view.cur;
        settle.restart();
    }
    function step(dx, dy) {
        if (count < 2) return;
        view.cur += dx + dy;
        spring.target = view.cur;
        settle.restart();
    }
    function jumpTo(i) {
        view.cur = Math.max(0, Math.min(count - 1, i));
        spring.snap(view.cur);
    }
    Timer { id: settle; interval: 700; onTriggered: if (!spring.moving) view.renormalise(); else settle.restart() }
    function renormalise() {
        if (count < 1) return;
        const k = Math.floor(view.cur / count);
        if (k !== 0) { view.cur -= k * count; spring.snap(view.cur); }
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
        if (view.count < 1) return -1;
        let a = Math.atan2(y - hy.value, x - hx.value);
        for (let k = -14; k <= 14; k++) {
            const i = ((view.currentIndex + k) % view.count + view.count) % view.count;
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
                readonly property real n: view.wrap(index - view.pos)
                readonly property real wd: view.widthOf(index)
                readonly property real ctr: view.centreOf(index)
                readonly property real off: Math.abs(ctr - hd.value)
                readonly property real fade: Math.max(0, Math.min(1, (view.limit - off) / 0.25))
                readonly property real near: Math.max(0, 1 - Math.abs(n))
                readonly property var entry: WallIndex.byPath[modelData] ?? WallIndex.blank
                // the wedges near the chosen one show the real picture (a still; a video keeps its thumbnail)
                readonly property int ring: Math.abs(view.wrap(index - view.currentIndex))      // how far from the chosen one
                readonly property bool sharp: entry.type === "image" && ring <= 1
                visible: fade > 0.01 && wd > 0.001
                x: hx.value; y: hy.value
                width: 1; height: 1
                rotation: ctr * 180 / Math.PI
                transformOrigin: Item.TopLeft
                z: 100 - Math.abs(n) * 2
                opacity: fade

                Loader {
                    active: w.visible
                    asynchronous: true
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
                            // The screen's picture, framed exactly as the wallpaper is (ScreenPicture), set
                            // so that the chosen wedge shows it at its true place and size: opening the fan
                            // to apply it is then no jump. Every wedge is a window on its own still picture:
                            // opening a wedge reveals more of it, nothing moves or turns inside.
                            Item {
                                x: 0; y: ey
                                width: 0; height: 0
                                rotation: -w.ctr * 180 / Math.PI      // upright: the wedge is a window on a still picture
                                transformOrigin: Item.TopLeft
                                ScreenPicture {
                                    id: thumbPic
                                    x: -hx.value; y: -hy.value
                                    width: view.width; height: view.height
                                    source: WallIndex.thumbOf(w.entry)
                                    video: w.entry.type === "video"
                                    // far wedges are slivers: decoded at half size (a quarter of the memory), and
                                    // swapped for the full size as they come near (the old one stays until the new is there)
                                    decodeW: w.ring <= 2 ? 1600 : 800; decodeH: w.ring <= 2 ? 900 : 450
                                }
                                // the picture itself, decoded to the screen's size, for the wedges you are looking at
                                ScreenPicture {
                                    x: -hx.value; y: -hy.value
                                    width: view.width; height: view.height
                                    source: w.sharp ? "file://" + w.modelData : ""
                                    decodeW: 1920; decodeH: 1080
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
        width: Math.min(implicitWidth, view.width - 56)
        elide: Text.ElideRight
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
    // One entry for each bar of the ring: its colour (sorted by colour) or, for the other sorts, the
    // group it is in (a letter, a month, a use count) with the groups alternating in tone.
    readonly property var ringCols: {
        WallIndex.sortMode; WallIndex._stats;
        const n = items.length, s = ringSegs, out = [];
        let par = 0, last = "";
        for (let i = 0; i < s; i++) {
            const it = n > 0 ? items[Math.min(n - 1, Math.floor((i + 0.5) * n / s))] : "";
            if (!WallIndex.boxed) { out.push({ c: n > 0 ? WallIndex.railColourOf(it) : "gray", g: "", par: 0 }); continue; }
            const g = WallIndex.groupOf(it);
            if (g !== last) { par = 1 - par; last = g; }
            out.push({ c: "white", g: g, par: par });
        }
        return out;
    }
    Item {
        id: hub
        x: hx.value - 84; y: hy.value - 84
        width: 168; height: 168
        z: 1000
        opacity: Math.max(0, 1 - open.value * 1.6) * Math.min(1, intro.value * 4)
        scale: (hubMouse.pressed ? 1.04 : (hubMouse.containsMouse ? 1.06 : 1)) * (0.55 + 0.45 * Math.min(1, intro.value * 3))
        Behavior on scale { NumberAnimation { duration: 180; easing.type: Easing.OutBack } }
        readonly property string groupHere: view.count > 0 && WallIndex.boxed ? WallIndex.groupOf(view.currentPath) : ""
        readonly property color here: WallIndex.boxed ? Appearance.colors.colPrimary : (view.count > 0 ? WallIndex.railColourOf(view.currentPath) : "white")
        readonly property real frac: view.count > 0 ? (((view.pos % view.count) + view.count) % view.count) / view.count : 0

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
                required property var modelData
                required property int index
                readonly property bool lit: WallIndex.boxed && modelData.g === hub.groupHere
                readonly property real a: -Math.PI / 2 + (index + 0.5) / view.ringSegs * 2 * Math.PI
                readonly property real dist: Math.abs(((index + 0.5) / view.ringSegs) - hub.frac)
                readonly property real lift: Math.max(0, 1 - Math.min(dist, 1 - dist) * 9)      // swells near the marker
                width: 4.5; height: 10 + (WallIndex.boxed ? (lit ? 6 : 0) : lift * 9); radius: 2.2
                color: !WallIndex.boxed ? modelData.c : lit ? Appearance.colors.colPrimary : Qt.rgba(1, 1, 1, modelData.par ? 0.34 : 0.16)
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
                text: hub.groupHere !== "" ? hub.groupHere : Translation.tr("of %1").arg(view.count)
                font.pixelSize: hub.groupHere !== "" ? Appearance.font.pixelSize.small : Appearance.font.pixelSize.smaller
                font.weight: hub.groupHere !== "" ? Font.DemiBold : Font.Normal
                color: hub.groupHere !== "" ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
        }
        MouseArea {
            id: hubMouse
            anchors.centerIn: parent
            width: 164; height: 164
            hoverEnabled: true
            preventStealing: true
            property bool scrub: false
            // the rim (the ring of colours) scrubs through the list; the dial drags the whole hub
            cursorShape: pressed ? (scrub ? Qt.PointingHandCursor : Qt.ClosedHandCursor)
                : (Math.hypot(mouseX - 82, mouseY - 82) > 62 ? Qt.PointingHandCursor : Qt.OpenHandCursor)
            function scrubTo(x, y) {
                const frac = (Math.atan2(y - 82, x - 82) + Math.PI / 2) / (2 * Math.PI);
                const f = ((frac % 1) + 1) % 1;
                if (view.count > 0) view.go(Math.min(view.count - 1, Math.floor(f * view.count)));
            }
            onPressed: e => { scrub = Math.hypot(e.x - 82, e.y - 82) > 62; if (scrub) scrubTo(e.x, e.y); }
            onPositionChanged: e => {
                if (!pressed) return;
                if (scrub) scrubTo(e.x, e.y);
                else { const p = mapToItem(view, e.x, e.y); view.dragTo(p.x, p.y); }
            }
            onReleased: { if (view.dragging) view.dropHub(); scrub = false; }
        }
    }

    // the picture that fills the screen as the wedge opens out: framed as the wallpaper will be
    ScreenPicture {
        anchors.fill: parent
        z: 900
        readonly property var ent: WallIndex.byPath[view.applyPath] ?? null
        source: view.applyPath === "" ? "" : (ent && ent.type === "image" ? "file://" + view.applyPath : WallIndex.thumbOf(ent ?? WallIndex.blank))
        video: ent ? ent.type === "video" : false
        decodeW: 1920; decodeH: 1080
        opacity: Math.max(0, Math.min(1, (open.value - 0.35) / 0.35))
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
