import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Shapes
import QtQuick.Effects

// Hexagons in offset columns, curving away at the sides (after skwd-wall's hex
// style, MIT, github.com/liixini/skwd-wall, itself after Horizon0427's hexagon selector).
// Left and right move a column, up and down a row; the wheel moves a column.
Item {
    id: view
    property var items: []
    property int currentIndex: 0
    readonly property string currentPath: items[currentIndex] ?? "" ?? ""
    signal applyRequested(string path)
    signal detailsRequested(string path)

    readonly property int rows: 3
    readonly property real r: Math.min(130, height / 4.2)       // the hexagon's radius
    readonly property real hexW: r * 2
    readonly property real hexH: Math.ceil(r * 1.73205)
    readonly property real gap: 6
    readonly property real stepX: 1.5 * r + gap
    readonly property real stepY: hexH + gap
    readonly property int colCount: Math.ceil(items.length / rows)

    function step(dx, dy) {
        const n = view.items.length;
        if (n === 0) return;
        let col = Math.floor(view.currentIndex / rows), row = view.currentIndex % rows;
        col = Math.max(0, Math.min(colCount - 1, col + dx));
        row = Math.max(0, Math.min(rows - 1, row + dy));
        view.currentIndex = Math.min(n - 1, col * rows + row);
    }
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.currentIndex = i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1));
    }
    function toIndex(path) {
        const i = view.items.indexOf(path);
        view.currentIndex = i >= 0 ? i : 0;
        cols.positionViewAtIndex(Math.floor(view.currentIndex / rows), ListView.Center);
    }
    onCurrentIndexChanged: cols.currentIndex = Math.floor(currentIndex / rows)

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

    ListView {
        id: cols
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: (view.rows - 1) * view.stepY + view.hexH + view.hexH / 2 + 40
        orientation: ListView.Horizontal
        model: view.colCount
        cacheBuffer: 900
        clip: false
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - view.stepX) / 2
        preferredHighlightEnd: (width + view.stepX) / 2
        highlightMoveDuration: 320
        boundsBehavior: Flickable.StopAtBounds
        onCurrentIndexChanged: view.currentIndex = Math.min(view.items.length - 1, currentIndex * view.rows + view.currentIndex % view.rows)

        delegate: Item {
            id: col
            required property int index
            width: view.stepX
            height: cols.height
            // how far this column is from the middle, -1 to 1 at the edges
            readonly property real away: ((x + width / 2 - cols.contentX) - cols.width / 2) / (cols.width / 2)
            readonly property real lift: Math.pow(Math.abs(away), 2) * 46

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
                        Rectangle { anchors.fill: parent; color: "black"; opacity: cell.cur ? 0 : (hover.containsMouse ? 0.05 : 0.25)
                            Behavior on opacity { NumberAnimation { duration: 140 } } }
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
                            view.currentIndex = cell.flat;
                            if (e.button === Qt.RightButton) view.detailsRequested(cell.entryPath);
                            else view.applyRequested(cell.entryPath);
                        }
                    }
                }
            }
        }
    }
}
