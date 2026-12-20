import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Effects

// Slanted slices side by side; the chosen one widens to show its picture (after
// skwd-wall's slice carousel, MIT, github.com/liixini/skwd-wall, whose geometry
// this keeps: slices overlap by their slant). Right click flips the chosen slice
// to its details (file, favourite, tags).
Item {
    id: view
    property var items: []
    property alias currentIndex: list.currentIndex
    readonly property string currentPath: items[list.currentIndex] ?? "" ?? ""
    property bool flipped: false
    signal applyRequested(string path)
    signal recolourRequested(string path)

    readonly property real sliceH: Math.min(height, 520)
    readonly property real sliceW: 128
    readonly property real expandedW: Math.min(width * 0.48, 880)
    readonly property real slant: 36                     // how far the top leans over the bottom
    readonly property real k: slant / sliceH

    function step(dx, dy) {
        if (list.count < 2) return;
        view.flipped = false;
        const next = list.currentIndex + dx;
        if (next >= 0 && next < list.count) { list.currentIndex = next; return; }
        // Past either end: round to the other end, straight there.
        view.jump((next + list.count) % list.count);
    }
    // Straight to an item, without sliding past the ones between.
    function jump(i) {
        list.jumping = true;
        list.currentIndex = i;
        Qt.callLater(() => list.jumping = false);
    }
    function flip() { if (list.count > 0) view.flipped = !view.flipped; }
    function toIndex(path) {
        const i = view.items.indexOf(path);
        view.jump(i >= 0 ? i : 0);
    }

    // A new list (a filter, a thumbnail that arrived): the same wallpaper stays chosen.
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        list.model = arr;
        view.flipped = false;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        if (i >= 0) view.jump(i);
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: view.sliceH
        orientation: ListView.Horizontal
        spacing: -view.slant + 4
        cacheBuffer: 1800
        clip: false
        highlightRangeMode: ListView.StrictlyEnforceRange
        preferredHighlightBegin: (width - view.expandedW) / 2
        preferredHighlightEnd: (width + view.expandedW) / 2
        property bool jumping: false
        highlightMoveDuration: jumping ? 0 : 360
        highlightMoveVelocity: jumping ? -1 : 4000
        snapMode: ListView.SnapToItem
        boundsBehavior: Flickable.StopAtBounds

        onCurrentIndexChanged: view.flipped = false

        delegate: Item {
            id: d
            required property string modelData
            required property int index
            readonly property var item: WallIndex.byPath[modelData] ?? WallIndex.blank
            readonly property bool cur: ListView.isCurrentItem
            width: cur ? view.expandedW : view.sliceW
            height: list.height
            z: cur ? 100 : 50 - Math.min(Math.abs(index - list.currentIndex), 50)
            Behavior on width { NumberAnimation { duration: list.jumping ? 0 : 340; easing.type: Easing.OutCubic } }

            // the flip: squeeze to nothing, swap the face, open again
            property real turn: 1
            property bool showBack: false
            Connections {
                target: view
                function onFlippedChanged() { if (d.cur) flipAnim.restart(); }
            }
            SequentialAnimation {
                id: flipAnim
                NumberAnimation { target: d; property: "turn"; to: 0; duration: 130; easing.type: Easing.InQuad }
                ScriptAction { script: { d.showBack = view.flipped; if (d.showBack) back.focusInput(); } }
                NumberAnimation { target: d; property: "turn"; to: 1; duration: 150; easing.type: Easing.OutQuad }
            }
            onCurChanged: if (!cur) { showBack = false; turn = 1; }

            Item {
                id: card
                anchors.fill: parent
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -view.k, 0, view.k * d.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.colors.colLayer0
                    border.width: d.cur ? 3 : 1
                    border.color: d.cur ? Appearance.colors.colPrimary : Appearance.colors.colLayer0Border
                }
                Item {
                    id: face
                    anchors { fill: parent; margins: 3 }
                    clip: true
                    transform: Scale { origin.x: face.width / 2; xScale: d.turn }

                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: pic.status !== Image.Ready
                        text: d.item.type === "video" ? "movie" : "image"
                        iconSize: 56; color: Appearance.colors.colSubtext
                    }
                    Image {
                        id: pic
                        visible: !d.showBack
                        anchors.centerIn: parent
                        width: d.width + view.slant + 12
                        height: face.height
                        fillMode: Image.PreserveAspectCrop
                        source: WallIndex.thumbOf(d.item)
                        asynchronous: true; cache: true; mipmap: true
                        sourceSize: Qt.size(view.expandedW + view.slant + 12, view.sliceH)
                        // keep the picture upright inside the slanted frame
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, view.k, 0, -view.k * view.sliceH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }
                    // dim the ones that are not chosen
                    Rectangle {
                        anchors.fill: parent; color: "black"
                        visible: !d.showBack
                        opacity: d.cur ? 0 : (hover.containsMouse ? 0.12 : 0.38)
                        Behavior on opacity { NumberAnimation { duration: 160 } }
                    }
                    // name and facts along the bottom of the chosen one
                    Rectangle {
                        visible: d.cur && !d.showBack
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                        height: 120
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 1; color: "#cc000000" }
                        }
                    }
                    Column {
                        visible: d.cur && !d.showBack
                        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: view.slant + 18; rightMargin: view.slant + 18; bottomMargin: 18 }
                        spacing: 3
                        StyledText {
                            width: parent.width; elide: Text.ElideRight
                            text: d.item.name.replace(/\.[^.]+$/, "")
                            color: "white"; font.pixelSize: Appearance.font.pixelSize.large; font.weight: Font.DemiBold
                        }
                        StyledText {
                            width: parent.width; elide: Text.ElideRight
                            color: "#d0ffffff"
                            text: {
                                const m = d.item, bits = [];
                                if (m.folder) bits.push(m.folder);
                                if (m.w > 0) bits.push(`${m.w}×${m.h}`);
                                const song = PaperMusic.links[m.path];
                                if (song) bits.push("♪ " + song);
                                return bits.join("  ·  ");
                            }
                        }
                    }
                    ItemBadges {
                        visible: d.cur && !d.showBack
                        item: d.item
                        anchors { top: parent.top; right: parent.right; topMargin: 14; rightMargin: view.slant + 14 }
                    }
                    CardBack {
                        id: back
                        visible: d.showBack
                        anchors { fill: parent; leftMargin: view.slant + 6; rightMargin: view.slant + 6 }
                        // upright inside the slanted frame, like the picture
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, view.k, 0, -view.k * view.sliceH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        path: d.modelData
                        onCloseRequested: view.flipped = false
                        onRecolourRequested: view.recolourRequested(d.modelData)
                    }
                }
                MouseArea {
                    id: hover
                    anchors.fill: parent
                    hoverEnabled: true
                    enabled: !d.showBack
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: e => {
                        if (e.button === Qt.RightButton) { list.currentIndex = d.index; view.flipped = true; return; }
                        if (d.cur) view.applyRequested(d.modelData); else list.currentIndex = d.index;
                    }
                }
            }
        }
    }
}
