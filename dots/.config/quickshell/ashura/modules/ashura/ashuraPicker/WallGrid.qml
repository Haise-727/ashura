import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Effects

// Thumbnails in rows (skwd-wall's "wall" style, MIT, github.com/liixini/skwd-wall).
Item {
    id: view
    property var items: []
    property alias currentIndex: grid.currentIndex
    readonly property string currentPath: items[grid.currentIndex] ?? "" ?? ""
    signal applyRequested(string path)
    signal detailsRequested(string path)

    readonly property int cols: Math.max(3, Math.round(width / 310))
    readonly property real cell: width / cols

    function step(dx, dy) {
        const n = grid.count;
        if (n === 0) return;
        let i = grid.currentIndex + dx + dy * view.cols;
        i = Math.max(0, Math.min(n - 1, i));
        grid.currentIndex = i;
        grid.positionViewAtIndex(i, GridView.Contain);
    }
    // For the QA script (scripts/qa): where the chosen tile really is, on the screen
    function probe() {
        const it = grid.itemAtIndex(grid.currentIndex);
        if (!it) return { ok: false, index: grid.currentIndex, rowsHidden: true };
        const c = it.mapToItem(null, it.width / 2, it.height / 2);
        return { ok: true, index: grid.currentIndex, cx: c.x, cy: c.y, w: it.width, top: grid.contentY };
    }
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        grid.model = arr;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        if (i >= 0) { grid.currentIndex = i; grid.positionViewAtIndex(i, GridView.Contain); }
    }
    function toIndex(path) {
        const i = view.items.indexOf(path);
        grid.currentIndex = i >= 0 ? i : 0;
        grid.positionViewAtIndex(grid.currentIndex, GridView.Center);
    }

    GridView {
        id: grid
        anchors.fill: parent
        cellWidth: view.cell
        cellHeight: view.cell * 9 / 16 + 14
        cacheBuffer: 900
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: false          // the host turns the wheel into row steps
        highlightMoveDuration: 0
        // wheel: three rows a notch, smooth
        flickDeceleration: 4000
        maximumFlickVelocity: 5000
        // The fade at the top and bottom edge
        layer.enabled: true
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: edgeMask
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        delegate: Item {
            id: c
            required property string modelData
            required property int index
            readonly property var item: WallIndex.byPath[modelData] ?? WallIndex.blank
            readonly property bool cur: GridView.isCurrentItem
            width: grid.cellWidth; height: grid.cellHeight

            Item {
                id: tile
                anchors { fill: parent; margins: 7 }
                scale: c.cur ? 1.04 : (hover.containsMouse ? 1.02 : 1)
                Behavior on scale { NumberAnimation { duration: 140; easing.type: Easing.OutCubic } }

                Item {
                    id: shot
                    anchors.fill: parent
                    layer.enabled: true
                    layer.effect: MultiEffect { maskEnabled: true; maskSource: round; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                    Rectangle { anchors.fill: parent; color: Appearance.colors.colLayer0 }
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        source: WallIndex.thumbOf(c.item)
                        asynchronous: true; cache: true
                        sourceSize: Qt.size(Math.ceil(c.width * 1.3), Math.ceil(c.height * 1.3))
                        opacity: status === Image.Ready ? 1 : 0
                        Behavior on opacity { NumberAnimation { duration: 180 } }
                    }
                    Rectangle {
                        anchors.fill: parent; color: "black"
                        opacity: c.cur ? 0 : (hover.containsMouse ? 0.05 : 0.22)
                        Behavior on opacity { NumberAnimation { duration: 140 } }
                    }
                    Rectangle {
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 46
                        visible: c.cur || hover.containsMouse
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 1; color: "#cc000000" }
                        }
                        StyledText {
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 10 }
                            elide: Text.ElideRight
                            text: c.item.name.replace(/\.[^.]+$/, "")
                            color: "white"
                        }
                    }
                }
                Item { id: round; anchors.fill: parent; visible: false; layer.enabled: true
                    Rectangle { anchors.fill: parent; radius: 14 } }
                Rectangle {
                    anchors.fill: parent; radius: 14; color: "transparent"
                    border.width: c.cur ? 3 : 0
                    border.color: Appearance.colors.colPrimary
                }
                ItemBadges {
                    item: c.item
                    size: 24
                    anchors { top: parent.top; right: parent.right; margins: 8 }
                }
                MouseArea {
                    id: hover
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: e => {
                        grid.currentIndex = c.index;
                        if (e.button === Qt.RightButton) view.detailsRequested(c.modelData);
                        else view.applyRequested(c.modelData);
                    }
                }
            }
        }
    }
    // opaque in the middle, fading to nothing at the top and bottom edges
    Item {
        id: edgeMask
        anchors.fill: grid
        visible: false
        layer.enabled: true
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                GradientStop { position: 0; color: "#00ffffff" }
                GradientStop { position: 0.05; color: "#ffffffff" }
                GradientStop { position: 0.95; color: "#ffffffff" }
                GradientStop { position: 1; color: "#00ffffff" }
            }
        }
    }
}
