import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A drawer of cards seen from above, leaning back. The chosen one stands up out of the row;
// open it (click it, or Up) and it rises to the middle as a large picture, and moving then
// flips through the drawer. After skwd-wall v2's Collection look (MIT,
// github.com/liixini/skwd-wall).
Item {
    id: view
    property var items: []
    property int cur: 0
    readonly property int count: items.length
    readonly property int currentIndex: count > 0 ? ((cur % count) + count) % count : 0
    readonly property real pos: spring.value
    readonly property string currentPath: items[currentIndex] ?? ""
    property bool opened: false
    signal applyRequested(string path)
    signal detailsRequested(string path)
    Spring { id: spring }
    Spring { id: lift; duration: 0.42 }
    onOpenedChanged: lift.target = opened ? 1 : 0

    readonly property real size: Math.min(height * 0.36, width * 0.2)   // a card is size x size before it leans
    readonly property real lean: 52                                       // degrees
    readonly property int reach: 8                                        // cards seen on each side
    readonly property real spread: Math.min(size * 0.46, (width - size) / (2 * reach))
    readonly property real foot: AshuraWallpapers.pickerRail ? 46 : 0      // room for the position bar under us
    readonly property real rowY: height - size * 0.45 - foot

    function wrap(d) { return count > 1 ? d - count * Math.round(d / count) : d; }
    function move(by) {
        if (count < 2 || by === 0) return;
        view.cur += by;
        spring.target = view.cur;
        settle.restart();
    }
    function go(i) { if (count > 0) move(wrap(i - view.currentIndex)); }
    function step(dx, dy) {
        if (dy < 0) view.opened = true;
        else if (dy > 0) view.opened = false;
        else move(dx);
    }
    function close() { if (!view.opened) return false; view.opened = false; return true; }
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
    function probe() {
        const c = view.mapToItem(null, view.width / 2, view.opened ? big.y + big.height / 2 : view.rowY);
        return { ok: view.count > 0, pos: view.pos, index: view.currentIndex, cx: c.x, cy: c.y, w: view.opened ? big.width : view.size, opened: view.opened };
    }

    Repeater {
        model: view.items
        delegate: Item {
            id: d
            required property string modelData
            required property int index
            readonly property real n: view.wrap(index - view.pos)
            readonly property real a: Math.abs(n)
            readonly property real chosen: Math.max(0, 1 - a)          // 1 for the one in the middle
            readonly property real fade: Math.max(0, Math.min(1, view.reach + 1 - a))
            readonly property bool current: index === view.currentIndex
            visible: fade > 0.001
            width: view.size; height: view.size
            // cards to the right are nearer: a little larger and in front
            scale: 1 + n * 0.018
            x: view.width / 2 - width / 2 + n * view.spread + Math.max(-1, Math.min(1, n)) * view.size * 0.22
            y: view.rowY - height / 2 - chosen * view.size * 0.22
            z: n + chosen * 12              // the chosen one stands in front of its neighbours
            opacity: fade * (current ? 1 - lift.value : 1)
            transform: Rotation {
                origin.x: d.width / 2; origin.y: d.height / 2
                axis { x: 1; y: 0; z: 0 }
                angle: view.lean * (1 - d.chosen * 0.7)
            }
            Loader {
                anchors.fill: parent
                active: d.fade > 0.001
                sourceComponent: ThumbCard {
                    item: WallIndex.byPath[d.modelData] ?? WallIndex.blank
                    radius: 14
                    chosen: d.a < 0.5
                    dim: Math.min(0.45, d.a * 0.06)
                    badgeSize: 18
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: d.fade > 0.2
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                cursorShape: Qt.PointingHandCursor
                onClicked: e => {
                    if (e.button === Qt.RightButton) { view.go(d.index); view.detailsRequested(d.modelData); return; }
                    if (d.current) view.opened = !view.opened; else view.go(d.index);
                }
            }
        }
    }

    // the chosen card, risen and standing straight
    Item {
        id: big
        readonly property var entry: WallIndex.byPath[view.currentPath] ?? WallIndex.blank
        readonly property real aspect: entry.w > 0 && entry.h > 0 ? Math.max(0.5, Math.min(2.4, entry.w / entry.h)) : 16 / 9
        readonly property real fullW: Math.min(view.width * 0.62, (view.height - view.size * 1.05 - view.foot) * aspect)
        readonly property real v: lift.value
        visible: v > 0.001
        width: view.size + (fullW - view.size) * v
        height: view.size + (fullW / aspect - view.size) * v
        x: (view.width - width) / 2
        y: (view.rowY - view.size * 0.72) * (1 - v)
        z: 100
        transform: Rotation { origin.x: big.width / 2; origin.y: big.height / 2; axis { x: 1; y: 0; z: 0 }
                              angle: view.lean * 0.3 * (1 - big.v) }
        Loader {
            anchors.fill: parent
            active: big.visible
            sourceComponent: ThumbCard { item: big.entry; radius: 20; chosen: true; showName: true; decodeW: view.width * 0.62 }
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: view.applyRequested(view.currentPath)
        }
    }
}
