import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Tall cards held in a fan, the chosen one raised in front (after skwd-wall v2's Hand look,
// MIT, github.com/liixini/skwd-wall). The hand follows the chosen one with the spring; each
// card turns about a point far below it, so the fan opens like a hand of playing cards.
Item {
    id: view
    property var items: []
    property int currentIndex: 0
    readonly property real pos: spring.value
    readonly property int count: items.length
    readonly property string currentPath: items[currentIndex] ?? ""
    signal applyRequested(string path)
    signal detailsRequested(string path)
    Spring { id: spring }

    readonly property real cardH: Math.min(height * 0.80, 520)
    readonly property real cardW: cardH * 0.56
    readonly property real fan: 8.5                      // degrees between neighbours
    readonly property real pivot: cardH * 1.9            // how far below the card the fan turns
    readonly property int reach: 4

    function go(i) {
        i = Math.max(0, Math.min(view.count - 1, i));
        view.currentIndex = i;
        if (Math.abs(i - spring.value) > 30) spring.snap(i); else spring.target = i;
    }
    function step(dx, dy) {
        if (view.count < 2) return;
        const n = view.currentIndex + dx;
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
    // For the QA script (ashura/qa)
    function probe() {
        const c = hand.mapToItem(null, 0, 0);
        return { ok: view.count > 0, pos: view.pos, index: view.currentIndex, cx: c.x, cy: c.y, w: view.cardW };
    }

    Item {
        id: hand
        anchors { horizontalCenter: parent.horizontalCenter; verticalCenter: parent.verticalCenter }
        width: 1; height: 1
        Repeater {
            model: view.items
            delegate: Item {
                id: d
                required property string modelData
                required property int index
                readonly property real n: index - view.pos
                readonly property real a: Math.abs(n)
                readonly property real fade: Math.max(0, Math.min(1, view.reach + 1 - a))
                readonly property real lift: Math.max(0, 1 - a)            // 1 on the chosen one
                readonly property var entry: WallIndex.byPath[modelData] ?? WallIndex.blank
                visible: fade > 0.001
                width: view.cardW; height: view.cardH
                // sit on the fan: turn about a point `pivot` below the card's middle
                x: -width / 2
                y: -height / 2 - lift * 34
                opacity: fade * fade * (3 - 2 * fade)
                z: 100 - a
                scale: 1 + lift * 0.10
                transform: Rotation {
                    origin.x: d.width / 2; origin.y: d.height / 2 + view.pivot
                    angle: d.n * view.fan * (1 - d.lift * 0.35)
                }
                ThumbCard {
                    anchors.fill: parent
                    item: d.entry
                    radius: 20
                    chosen: d.lift > 0.5
                    showName: d.lift > 0.5
                    dim: (1 - d.lift) * 0.30
                    badgeSize: 20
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
