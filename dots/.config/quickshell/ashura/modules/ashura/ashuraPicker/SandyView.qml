import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell

// One big picture over a strip of thumbnails. Moving along the strip turns the big picture
// to dust that drifts off the next one; a video plays once it has settled (after skwd-wall v2's Sandy look,
// MIT, github.com/liixini/skwd-wall; the grains are assets/ashura/shaders/sandy.frag).
Item {
    id: view
    property var items: []
    // a ring, as in the other looks
    property int cur: 0
    readonly property int count: items.length
    readonly property int currentIndex: count > 0 ? ((cur % count) + count) % count : 0
    readonly property real pos: spring.value
    readonly property string currentPath: items[currentIndex] ?? ""
    signal applyRequested(string path)
    signal detailsRequested(string path)
    Spring { id: spring }

    readonly property real stripH: Math.min(height * 0.2, 170)
    readonly property real tileW: stripH * 0.92
    readonly property real gap: 14
    readonly property real foot: AshuraWallpapers.pickerRail ? 46 : 0      // room for the position bar under us
    readonly property real heroH: Math.min(height - stripH - 56 - foot, width * 0.5 * 9 / 16)
    readonly property real heroW: heroH * 16 / 9
    readonly property int reach: Math.ceil(width / (tileW + gap) / 2) + 1

    function wrap(d) { return count > 1 ? d - count * Math.round(d / count) : d; }
    function move(by) {
        if (count < 2 || by === 0) return;
        sand.dir = by > 0 ? 1 : -1;
        view.cur += by;
        spring.target = view.cur;
        settle.restart();
    }
    function go(i) { if (count > 0) move(wrap(i - view.currentIndex)); }
    function step(dx, dy) { move(dx); }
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
    function toIndex(path) { const i = view.items.indexOf(path); view.jumpTo(i >= 0 ? i : 0); sand.showNow(); }
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.jumpTo(i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1)));
        sand.showNow();
    }
    function probe() {
        const c = heroArea.mapToItem(null, heroArea.width / 2, heroArea.height / 2);
        return { ok: view.count > 0, pos: view.pos, index: view.currentIndex, cx: c.x, cy: c.y, w: view.heroW };
    }
    function thumb(path) { return path !== "" ? WallIndex.thumbOf(WallIndex.byPath[path] ?? WallIndex.blank) : ""; }
    onCurrentPathChanged: sand.to(currentPath)

    Item {
        id: heroArea
        x: (view.width - width) / 2; y: (view.height - view.stripH - view.foot - height) / 2
        width: view.heroW; height: view.heroH
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: e => e.button === Qt.RightButton ? view.detailsRequested(view.currentPath) : view.applyRequested(view.currentPath)
        }
    }

    // The big picture: two textures and the grains between them
    Item {
        id: sand
        anchors.fill: parent
        property string fromPath: ""
        property string toPath: ""
        property real p: 1
        property int dir: 1
        property real seed: 0
        property bool fromLive: false       // the dust starts from the frame a video stopped on
        function showNow() { run.stop(); fromLive = false; fromPath = view.currentPath; toPath = view.currentPath; p = 1; }
        function to(path) {
            if (path === toPath) return;
            // early in a change the newest simply becomes its end; later it starts from there
            if (!run.running || p > 0.3) {
                fromLive = p >= 1 && live.up && live.source === toPath;
                if (fromLive) stopped.scheduleUpdate();
                fromPath = toPath; seed = Math.random() * 100; toPath = path; p = 0; run.restart();
            } else toPath = path;
        }
        NumberAnimation { id: run; target: sand; property: "p"; from: 0; to: 1; duration: 700 }

        Image { id: fromImg; visible: false; asynchronous: true; cache: true; mipmap: true; source: view.thumb(sand.fromPath) }
        Image { id: toImg; visible: false; asynchronous: true; cache: true; mipmap: true; source: view.thumb(sand.toPath) }
        ShaderEffectSource {
            id: stopped
            visible: false
            live: false
            sourceItem: live.picture
            width: heroArea.width; height: heroArea.height
        }
        // cover the 16:9 place with a picture of any shape
        function crop(img) {
            const a = Math.max(img.implicitWidth, 1) / Math.max(img.implicitHeight, 1), b = 16 / 9;
            const w = a > b ? b / a : 1, h = a > b ? 1 : a / b;
            return Qt.vector4d((1 - w) / 2, (1 - h) / 2, w, h);
        }
        ShaderEffect {
            anchors.fill: parent
            // (the picture being left stays up while the next thumbnail loads)
            readonly property bool toReady: toImg.status === Image.Ready
            visible: view.count > 0 && (toReady || sand.fromLive || fromImg.status === Image.Ready)
            property var fromTex: sand.fromLive ? stopped : fromImg.status === Image.Ready ? fromImg : toImg
            property var toTex: toReady ? toImg : fromTex
            property real p: sand.p
            property real dir: sand.dir
            property real seed: sand.seed
            property real sw: width
            property real sh: height
            property vector4d hero: Qt.vector4d(heroArea.x, heroArea.y, heroArea.width, heroArea.height)
            property vector4d cropA: sand.fromLive ? Qt.vector4d(0, 0, 1, 1) : sand.crop(fromImg.status === Image.Ready ? fromImg : toImg)
            property vector4d cropB: toReady ? sand.crop(toImg) : cropA
            fragmentShader: Quickshell.shellPath("assets/ashura/shaders/sandy.frag.qsb")
        }
    }
    // a video plays in the big picture once the dust is gone
    LivePreview {
        id: live
        x: heroArea.x; y: heroArea.y; width: heroArea.width; height: heroArea.height
        fadeMs: 0                           // the dust carries the frame on
        path: {
            const at = view.currentPath;     // (one value throughout: a picture's path never gets in)
            return WallIndex.byPath[at]?.type === "video" && sand.p >= 1 && sand.toPath === at ? at : "";
        }
    }
    StyledText {
        anchors { horizontalCenter: parent.horizontalCenter; top: heroArea.bottom; topMargin: 6 }
        width: heroArea.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
        text: (WallIndex.byPath[view.currentPath]?.name ?? "").replace(/\.[^.]+$/, "")
        color: "white"; style: Text.Outline; styleColor: "#66000000"
    }

    Item {
        id: strip
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: view.foot }
        height: view.stripH - 24
        Repeater {
            model: view.items
            delegate: Item {
                id: d
                required property string modelData
                required property int index
                readonly property real n: view.wrap(index - view.pos)
                readonly property bool near: Math.abs(n) <= view.reach
                visible: near
                width: view.tileW; height: strip.height
                x: strip.width / 2 - width / 2 + n * (view.tileW + view.gap)
                y: Math.abs(n) < 0.5 ? -8 : 0
                Behavior on y { NumberAnimation { duration: 160 } }
                Loader {
                    anchors.fill: parent
                    active: d.near
                    sourceComponent: ThumbCard {
                        item: WallIndex.byPath[d.modelData] ?? WallIndex.blank
                        radius: 12
                        chosen: Math.abs(d.n) < 0.5
                        dim: Math.abs(d.n) < 0.5 ? 0 : 0.4
                        badgeSize: 18
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: d.index === view.currentIndex ? view.applyRequested(d.modelData) : view.go(d.index)
                }
            }
        }
    }
}
