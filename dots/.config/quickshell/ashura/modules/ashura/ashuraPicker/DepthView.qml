import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Cards receding into the distance on both sides of the chosen one, each smaller,
// smaller and closer to its neighbour than the last (after skwd-wall v2's Depth look, MIT,
// github.com/liixini/skwd-wall: the spacing falls off with a logarithm, so far cards bunch up).
// Left and right move one; the spring carries the whole stack.
Item {
    id: view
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

    readonly property real cardH: Math.min(height * 0.92, 560)
    readonly property real cardW: Math.min(cardH * 16 / 11, width * 0.46)
    readonly property real falloff: 0.55                 // how fast cards shrink with distance
    readonly property real spacing: cardW * 0.62         // sideways travel of the first neighbour
    readonly property int reach: 5                       // cards seen on each side
    readonly property real cell: 40                      // list cells are uniform and small; the cards are placed by `dist`

    function offsetOf(n) { return Math.sign(n) * Math.log(1 + falloff * Math.abs(n)) / falloff; }

    function wrap(d) { return count > 1 ? d - count * Math.round(d / count) : d; }
    function go(i) {
        if (count < 1) return;
        view.cur += wrap(i - view.currentIndex);
        spring.target = view.cur;
        settle.restart();
    }
    function step(dx, dy) {
        if (count < 2) return;
        view.cur += dx;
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
    // For the QA script (ashura/qa): where the chosen card really is, on the screen
    function probe() {
        const c = stack.mapToItem(null, stack.width / 2, stack.height / 2);
        return { ok: view.count > 0, pos: view.pos, index: view.currentIndex, cx: c.x + view.offsetOf(view.wrap(view.currentIndex - view.pos)) * view.spacing, cy: c.y, w: view.cardW };
    }

    Item {
        id: stack
        anchors.centerIn: parent
        width: 1; height: 1
        Repeater {
            model: view.items
            delegate: Item {
                id: d
                required property string modelData
                required property int index
                readonly property real n: view.wrap(index - view.pos)
                readonly property real a: Math.abs(n)
                readonly property real sc: 1 / (1 + view.falloff * a)
                readonly property real fade: Math.max(0, Math.min(1, view.reach + 1 - a))
                readonly property var entry: WallIndex.byPath[modelData] ?? WallIndex.blank
                visible: fade > 0.001
                width: view.cardW; height: view.cardH
                x: view.offsetOf(n) * view.spacing - width / 2
                y: -height / 2
                scale: sc
                opacity: fade * fade * (3 - 2 * fade)
                z: 100 - a
                // far cards slant a little toward the middle
                transform: Rotation { origin.x: d.width / 2; origin.y: d.height / 2; axis { x: 0; y: 1; z: 0 }
                                      angle: -Math.max(-1, Math.min(1, d.n)) * 24 * Math.min(1, d.a) }

                Loader {
                    anchors.fill: parent
                    active: d.fade > 0.001
                    sourceComponent: ThumbCard {
                        item: d.entry
                        radius: 18
                        chosen: d.a < 0.5
                        showName: d.a < 0.5
                        dim: 0
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: d.fade > 0.2
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: e => {
                        if (e.button === Qt.RightButton) { view.go(d.index); view.detailsRequested(d.modelData); return; }
                        if (d.index === view.currentIndex) view.applyRequested(d.modelData); else view.go(d.index);
                    }
                }
            }
        }
    }
}
