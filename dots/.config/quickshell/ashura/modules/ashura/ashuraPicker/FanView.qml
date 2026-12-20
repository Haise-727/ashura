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
    // Worked out from the name itself, not from properties that depend on it: a handler for
    // the name changing can run before those have been updated.
    function placeHub(snap) {
        const f = view.hubFracs[AshuraWallpapers.fanHub] ?? [1, 0.5];
        const tx = f[0] * view.width, ty = f[1] * view.height;
        view.hubTx = tx; view.hubTy = ty;
        // the fan points at the middle of the screen
        let d = Math.atan2(view.height / 2 - ty, view.width / 2 - tx);
        const cur = ready ? hd.value : d;
        // the nearest equivalent angle, so the fan never spins the long way round
        while (d - cur > Math.PI) d -= 2 * Math.PI;
        while (d - cur < -Math.PI) d += 2 * Math.PI;
        if (snap) { hx.snap(tx); hy.snap(ty); hd.snap(d); }
        else { hx.target = tx; hy.target = ty; hd.target = d; }
        ready = true;
    }
    onHubNameChanged: placeHub(false)
    onWidthChanged: placeHub(true)
    onHeightChanged: placeHub(true)
    Component.onCompleted: placeHub(true)

    // ---- the wedges
    readonly property real wSmall: corner ? 0.15 : 0.21      // radians, one narrow wedge
    readonly property real wFocus: corner ? 0.70 : 0.95       // the chosen one
    readonly property real grow: wFocus - wSmall
    readonly property real gap: 0.010
    readonly property real limit: corner ? 0.95 : 1.45          // how far from the axis they stay
    readonly property real radius: Math.hypot(Math.max(hubTx, width - hubTx), Math.max(hubTy, height - hubTy)) * 1.05

    function leftEdge(i) { return hd.value + (i * wSmall + grow * Math.max(0, Math.min(1, i - pos))) - (pos * wSmall + wFocus / 2); }
    function widthOf(i) { return wSmall + grow * Math.max(0, 1 - Math.abs(i - pos)); }
    function centreOf(i) { return leftEdge(i) + widthOf(i) / 2; }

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
        return { ok: view.count > 0, pos: view.pos, index: view.currentIndex, cx: p.x, cy: p.y, w: view.widthOf(view.currentIndex), hub: view.hubName, dir: hd.value };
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
                                Image {
                                    x: -view.width * 0.72; y: -view.height * 0.72
                                    width: view.width * 1.44; height: view.height * 1.44
                                    fillMode: Image.PreserveAspectCrop
                                    source: WallIndex.thumbOf(WallIndex.byPath[w.modelData] ?? WallIndex.blank)
                                    asynchronous: true; cache: true; mipmap: true
                                    sourceSize: Qt.size(1280, 720)
                                    opacity: status === Image.Ready ? 1 : 0
                                    Behavior on opacity { NumberAnimation { duration: 180 } }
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
        visible: it !== null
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

    // the hub: a disc on the edge with the number of the chosen wallpaper
    Item {
        id: hub
        x: hx.value - 62; y: hy.value - 62
        width: 124; height: 124
        z: 1000
        Rectangle { anchors.fill: parent; radius: width / 2; color: Appearance.colors.colLayer0; border.width: 1; border.color: Appearance.colors.colLayer0Border; opacity: 0.94 }
        Repeater {
            model: 36
            delegate: Rectangle {
                required property int index
                width: index % 9 === 0 ? 7 : 3; height: 1.5
                color: Appearance.colors.colSubtext
                opacity: 0.7
                x: 62 + Math.cos(index * Math.PI / 18) * 54 - width / 2
                y: 62 + Math.sin(index * Math.PI / 18) * 54 - height / 2
                rotation: index * 10
            }
        }
        Column {
            // on the half of the disc that is on the screen
            x: 62 - width / 2 + Math.cos(hd.value) * 22
            y: 62 - height / 2 + Math.sin(hd.value) * 22
            spacing: 0
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: String(view.currentIndex + 1).padStart(2, "0")
                font.pixelSize: 30; font.weight: Font.Bold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                text: Translation.tr("of %1").arg(view.count)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: view.indexAt(mouseX, mouseY) >= 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: e => {
            const i = view.indexAt(e.x, e.y);
            if (i < 0) return;
            if (e.button === Qt.RightButton) { view.go(i); view.detailsRequested(view.items[i]); return; }
            if (i === view.currentIndex) view.applyRequested(view.items[i]); else view.go(i);
        }
    }
}
