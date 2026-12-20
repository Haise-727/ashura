import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Effects

// A justified wall: rows as wide as the screen, every picture in its own shape (not cropped
// to one size), like a gallery (after skwd-wall v2's Wall look, MIT, github.com/liixini/skwd-wall).
// Up and down move between rows (to the picture nearest across), the wall scrolls with a spring.
Item {
    id: view
    clip: true
    property var items: []
    property int currentIndex: 0
    readonly property string currentPath: items[currentIndex] ?? ""
    signal applyRequested(string path)
    signal detailsRequested(string path)
    Spring { id: scroll; duration: 0.36 }

    readonly property real gap: 8
    readonly property real rowH: Math.max(150, Math.min(260, height / 3.4))

    // the layout: [{x, y, w, h, row}] for each item, rows filled to the width
    property var boxes: []
    property real totalH: 0
    function layout() {
        const W = view.width, out = [];
        let row = [], sum = 0, y = 0, rowNo = 0;
        const asp = i => { const it = WallIndex.byPath[view.items[i]]; return it && it.w > 0 && it.h > 0 ? Math.max(0.6, Math.min(2.6, it.w / it.h)) : 16 / 9; };
        const flush = last => {
            if (row.length === 0) return;
            const gaps = (row.length - 1) * view.gap;
            let h = view.rowH;
            const natural = sum * h + gaps;
            if (!last || natural > W * 0.8) h = (W - gaps) / sum;     // a short last row stays at the natural height
            h = Math.min(h, view.rowH * 1.5);
            let x = 0;
            if (last && natural <= W * 0.8) x = 0;
            for (const i of row) { const w = asp(i) * h; out[i] = { x: x, y: y, w: w, h: h, row: rowNo }; x += w + view.gap; }
            y += h + view.gap; rowNo++; row = []; sum = 0;
        };
        for (let i = 0; i < view.items.length; i++) {
            row.push(i); sum += asp(i);
            if (sum * view.rowH + (row.length - 1) * view.gap >= W) flush(false);
        }
        flush(true);
        view.boxes = out; view.totalH = y;
        view.reveal(false);
    }
    onWidthChanged: Qt.callLater(layout)
    onHeightChanged: Qt.callLater(layout)

    // bring the chosen picture's row into the middle
    function reveal(animate) {
        const b = view.boxes[view.currentIndex];
        if (!b) return;
        const maxS = Math.max(0, view.totalH - view.height);
        const want = Math.max(0, Math.min(maxS, b.y + b.h / 2 - view.height / 2));
        if (animate) scroll.target = want; else scroll.snap(want);
    }
    function go(i) {
        i = Math.max(0, Math.min(view.items.length - 1, i));
        view.currentIndex = i;
        view.reveal(true);
    }
    function step(dx, dy) {
        const n = view.items.length;
        if (n === 0) return;
        if (dy === 0) { view.go(view.currentIndex + dx); return; }
        const b = view.boxes[view.currentIndex];
        if (!b) return;
        const wantRow = b.row + dy, cx = b.x + b.w / 2;
        let best = -1, bd = 1e9;
        for (let i = 0; i < n; i++) {
            const o = view.boxes[i];
            if (!o || o.row !== wantRow) continue;
            const d = Math.abs(o.x + o.w / 2 - cx);
            if (d < bd) { bd = d; best = i; }
        }
        if (best >= 0) view.go(best);
    }
    function toIndex(path) {
        const i = view.items.indexOf(path);
        view.currentIndex = i >= 0 ? i : 0;
        view.reveal(false);
    }
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        view.layout();
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.currentIndex = i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1));
        view.reveal(false);
    }
    // For the QA script (ashura/qa)
    function probe() {
        const b = view.boxes[view.currentIndex];
        if (!b) return { ok: false, index: view.currentIndex };
        const c = holder.mapToItem(null, b.x + b.w / 2, b.y + b.h / 2);
        return { ok: true, index: view.currentIndex, cx: c.x, cy: c.y, w: b.w, top: scroll.value };
    }

    Item {
        id: holder
        width: view.width
        x: 0
        y: -scroll.value
        Repeater {
            model: view.items
            delegate: Item {
                id: d
                required property string modelData
                required property int index
                readonly property var box: view.boxes[index] ?? null
                readonly property var entry: WallIndex.byPath[modelData] ?? WallIndex.blank
                readonly property bool cur: index === view.currentIndex
                readonly property bool onScreen: box !== null && box.y + box.h > scroll.value - 80 && box.y < scroll.value + view.height + 80
                visible: onScreen
                x: box ? box.x : 0; y: box ? box.y : 0
                width: box ? box.w : 0; height: box ? box.h : 0
                scale: cur ? 1.03 : (hover.containsMouse ? 1.015 : 1)
                z: cur ? 10 : 0
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }
                ThumbCard {
                    anchors.fill: parent
                    item: d.entry
                    radius: 10
                    chosen: d.cur
                    showName: d.cur || hover.containsMouse
                    dim: d.cur ? 0 : (hover.containsMouse ? 0.05 : 0.22)
                    badgeSize: 20
                }
                MouseArea {
                    id: hover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: e => {
                        view.go(d.index);
                        if (e.button === Qt.RightButton) view.detailsRequested(d.modelData);
                        else view.applyRequested(d.modelData);
                    }
                }
            }
        }
    }
}
