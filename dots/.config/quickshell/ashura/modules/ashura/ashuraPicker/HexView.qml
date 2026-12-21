import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

// Hexagons in offset columns, curving away at the sides (after skwd-wall's hex
// style, MIT, github.com/liixini/skwd-wall, itself after Horizon0427's hexagon selector).
// Left and right move a column, up and down a row; the wheel moves a column. The columns are a
// ring: past the last comes the first, sliding round.
Item {
    id: view
    property var items: []
    signal applyRequested(string path)
    signal detailsRequested(string path)

    readonly property int rows: 3
    readonly property real r: Math.min(130, height / 4.2)       // the hexagon's radius
    readonly property real hexW: r * 2
    readonly property real hexH: Math.ceil(r * 1.73205)
    readonly property real gap: 6
    readonly property real stepX: 1.5 * r + gap
    readonly property real stepY: hexH + gap
    readonly property int count: items.length
    readonly property int colCount: Math.ceil(count / rows)
    readonly property real colH: (rows - 1) * stepY + hexH + hexH / 2 + 40
    readonly property int colRange: Math.ceil(width / stepX / 2) + 2

    // As in the slices: one number, `colPos` (the column in the middle, fractional while it moves),
    // lays everything out; the keys only move the aim, which is not kept inside the list (a ring).
    property int curCol: 0
    property int wantRow: 0               // the row you were on is kept through a short last column
    readonly property int currentCol: colCount > 0 ? ((curCol % colCount) + colCount) % colCount : 0
    readonly property int currentIndex: count > 0 ? Math.min(count - 1, currentCol * rows + Math.min(wantRow, rowsIn(currentCol) - 1)) : 0
    readonly property string currentPath: items[currentIndex] ?? ""
    readonly property real colPos: spring.value
    Spring { id: spring }

    function rowsIn(c) { return Math.max(1, Math.min(rows, count - c * rows)); }
    function wrapC(d) { return colCount > 1 ? d - colCount * Math.round(d / colCount) : d; }
    function colDist(c) { return wrapC(c - colPos); }

    function step(dx, dy) {
        if (count === 0) return;
        if (dy !== 0) view.wantRow = Math.max(0, Math.min(rowsIn(currentCol) - 1, currentIndex % rows + dy));
        if (dx !== 0 && colCount > 1) { view.curCol += dx; spring.target = view.curCol; settle.restart(); }
    }
    function _aim(i) {                                    // to the item i, the short way round
        const c = Math.floor(i / rows);
        view.curCol += wrapC(c - currentCol);
        view.wantRow = i % rows;
        spring.target = view.curCol;
        settle.restart();
    }
    function go(i) { view._aim(i); }
    function jumpTo(i) {
        view.curCol = Math.max(0, Math.floor(i / rows));
        view.wantRow = i % rows;
        spring.snap(view.curCol);
    }
    Timer { id: settle; interval: 700; onTriggered: if (!spring.moving) view.renormalise(); else settle.restart() }
    function renormalise() {
        if (colCount < 1) return;
        const k = Math.floor(view.curCol / colCount);
        if (k !== 0) { view.curCol -= k * colCount; spring.snap(view.curCol); }
    }
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.jumpTo(i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1)));
    }
    function toIndex(path) {
        const i = view.items.indexOf(path);
        view.jumpTo(i >= 0 ? i : 0);
    }
    // For the QA script (ashura/qa): where the chosen hexagon really is, on the screen
    function probe() {
        const col = colRep.itemAt(currentCol);
        if (!col) return { ok: false, pos: view.colPos, index: view.currentIndex };
        const c = col.mapToItem(null, view.hexW / 2, 0);
        return { ok: true, pos: view.colPos, index: view.currentIndex, cx: c.x, w: view.hexW };
    }

    // one mask for every hexagon
    Shape {
        id: hexMask
        width: view.hexW; height: view.hexH
        visible: false
        layer.enabled: true
        ShapePath {
            fillColor: "white"; strokeWidth: 0
            startX: view.r / 2; startY: 0
            PathLine { x: view.r * 1.5; y: 0 }
            PathLine { x: view.r * 2; y: view.hexH / 2 }
            PathLine { x: view.r * 1.5; y: view.hexH }
            PathLine { x: view.r / 2; y: view.hexH }
            PathLine { x: 0; y: view.hexH / 2 }
            PathLine { x: view.r / 2; y: 0 }
        }
    }

    Repeater {
        id: colRep
        model: view.colCount
        delegate: Item {
            id: col
            required property int index
            readonly property real dcol: view.colDist(index)
            // how far this column is from the middle, -1 to 1 at the edges
            readonly property real away: dcol * view.stepX / (view.width / 2)
            readonly property real lift: Math.pow(Math.abs(away), 2) * 46
            readonly property bool shown: Math.abs(dcol) < view.colRange
            visible: shown
            x: (view.width - view.hexW) / 2 + dcol * view.stepX
            y: (view.height - view.colH) / 2
            width: view.hexW; height: view.colH

            Loader {
                anchors.fill: parent
                active: col.shown
                sourceComponent: Item {
                    Repeater {
                        model: view.rows
                        delegate: Item {
                            id: cell
                            required property int index
                            readonly property int flat: col.index * view.rows + index
                            readonly property string entryPath: view.items[flat] ?? ""
                            readonly property var entry: entryPath !== "" ? (WallIndex.byPath[entryPath] ?? WallIndex.blank) : null
                            readonly property bool cur: flat === view.currentIndex
                            visible: entry !== null
                            width: view.hexW; height: view.hexH
                            x: 0
                            y: index * view.stepY + (col.index % 2 === 1 ? view.stepY / 2 : 0) + 20 + col.lift
                            opacity: Math.max(0.15, 1 - Math.pow(Math.abs(col.away), 3) * 0.9)
                            scale: cur ? 1.1 : (hover.containsMouse ? 1.04 : 1)
                            z: cur ? 10 : 0
                            Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                    Item {
                                anchors.fill: parent
                                layer.enabled: true
                                layer.effect: MultiEffect { maskEnabled: true; maskSource: hexMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                                Rectangle { anchors.fill: parent; color: Appearance.colors.colLayer0 }
                                Image {
                                    anchors.centerIn: parent
                                    width: view.hexW; height: view.hexH
                                    fillMode: Image.PreserveAspectCrop
                                    source: cell.entry ? WallIndex.thumbOf(cell.entry) : ""
                                    asynchronous: true; cache: true
                                    sourceSize: Qt.size(Math.ceil(view.hexW * 1.3), Math.ceil(view.hexH * 1.3))
                                }
                            }
                            Shape {
                                anchors.fill: parent
                                ShapePath {
                                    fillColor: "transparent"
                                    strokeColor: cell.cur ? Appearance.colors.colPrimary : "transparent"
                                    strokeWidth: 4
                                    joinStyle: ShapePath.RoundJoin
                                    startX: view.r / 2; startY: 0
                                    PathLine { x: view.r * 1.5; y: 0 }
                                    PathLine { x: view.r * 2; y: view.hexH / 2 }
                                    PathLine { x: view.r * 1.5; y: view.hexH }
                                    PathLine { x: view.r / 2; y: view.hexH }
                                    PathLine { x: 0; y: view.hexH / 2 }
                                    PathLine { x: view.r / 2; y: 0 }
                                }
                            }
                            ItemBadges {
                                item: cell.entry
                                size: 22
                                anchors { top: parent.top; horizontalCenter: parent.horizontalCenter; topMargin: 10 }
                            }
                            MouseArea {
                                id: hover
                                anchors.fill: parent
                                hoverEnabled: true
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: e => {
                                    view._aim(cell.flat);
                                    if (e.button === Qt.RightButton) view.detailsRequested(cell.entryPath);
                                    else view.applyRequested(cell.entryPath);
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
