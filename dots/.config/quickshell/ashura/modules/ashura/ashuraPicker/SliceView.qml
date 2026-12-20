import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Effects
import QtMultimedia

// Slanted slices side by side; the chosen one widens to show its picture (after
// skwd-wall's slice carousel, MIT, github.com/liixini/skwd-wall, whose geometry
// this keeps: slices overlap by their slant). Right click flips the chosen slice
// to its details (file, favourite, tags).
Item {
    id: view
    property var items: []
    property bool flipped: false
    signal applyRequested(string path)
    signal recolourRequested(string path)

    readonly property real sliceH: Math.min(height, 520)
    readonly property real sliceW: 128
    readonly property real expandedW: Math.min(width * 0.48, 880)
    readonly property real slant: 36                     // how far the top leans over the bottom
    readonly property real k: slant / sliceH
    readonly property real stepW: sliceW - slant + 4     // one slice to the next (they overlap by the slant)
    readonly property real grow: expandedW - sliceW

    // The strip is laid out from ONE number, `pos`: where the focus is, in items
    // (2.0 = the third slice, 2.5 = halfway to the fourth). Every slice's place and
    // width follow from it, so going right and going left are the same motion, and
    // a new key press only moves the aim: the movement carries on, no jolt.
    property int currentIndex: 0
    readonly property real pos: spring.value
    readonly property int count: items.length
    readonly property string currentPath: items[currentIndex] ?? ""
    Spring { id: spring }

    function go(i) {
        i = Math.max(0, Math.min(view.count - 1, i));
        view.currentIndex = i;
        // a very long way: straight there, without sliding past everything between
        if (Math.abs(i - spring.value) > 30) spring.snap(i); else spring.target = i;
    }
    function step(dx, dy) {
        if (view.count < 2) return;
        view.flipped = false;
        const next = view.currentIndex + dx;
        if (next >= 0 && next < view.count) { view.go(next); return; }
        view.jump((next + view.count) % view.count);   // past either end: round to the other end
    }
    // Straight to an item, without sliding.
    function jump(i) {
        view.currentIndex = Math.max(0, Math.min(view.count - 1, i));
        spring.snap(view.currentIndex);
    }
    // For the QA script (scripts/qa): where the chosen card really is, on the screen
    function probe() {
        const d = list.itemAtIndex(view.currentIndex);
        if (!d) return { ok: false, pos: view.pos, index: view.currentIndex };
        const c = d.cardRef.mapToItem(null, d.cardRef.width / 2, d.cardRef.height / 2);
        return { ok: true, pos: view.pos, index: view.currentIndex, cx: c.x, cy: c.y, w: d.cardRef.width };
    }
    function flip() { if (view.count > 0) view.flipped = !view.flipped; }
    function toIndex(path) {
        const i = view.items.indexOf(path);
        view.jump(i >= 0 ? i : 0);
    }
    onCurrentIndexChanged: view.flipped = false

    // A new list (a filter, a thumbnail that arrived): the same wallpaper stays chosen.
    function setItems(arr) {
        const keep = view.currentPath;
        view.items = arr;
        list.model = arr;
        view.flipped = false;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.jump(i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1)));
    }

    ListView {
        id: list
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: view.sliceH
        orientation: ListView.Horizontal
        interactive: false
        cacheBuffer: 2400
        clip: false
        // room on both sides, so the first and the last can stand in the middle
        leftMargin: width; rightMargin: width
        // every cell is the same width; the card inside it moves and widens by `pos`
        contentX: originX + view.pos * view.stepW + view.expandedW / 2 - width / 2
        // see HexView: put the binding back if the list's own bounds handling overwrote it
        function anchorView() { list.contentX = Qt.binding(() => list.originX + view.pos * view.stepW + view.expandedW / 2 - list.width / 2); }
        onContentWidthChanged: anchorView()
        onOriginXChanged: anchorView()      // the list moves its origin while it makes delegates
        // changing a margin makes the Flickable shift contentX by itself, after the fact
        onLeftMarginChanged: Qt.callLater(anchorView)
        onRightMarginChanged: Qt.callLater(anchorView)
        onWidthChanged: Qt.callLater(anchorView)
        onCountChanged: anchorView()
        Component.onCompleted: anchorView()

        delegate: Item {
            id: d
            required property string modelData
            required property int index
            readonly property var item: WallIndex.byPath[modelData] ?? WallIndex.blank
            readonly property real dist: index - view.pos
            readonly property real near: Math.max(0, 1 - Math.abs(dist))      // 1 = the focus is on it
            readonly property bool cur: index === view.currentIndex
            readonly property real cardW: view.sliceW + view.grow * near
            width: view.stepW
            height: list.height
            z: 200 - Math.abs(dist)

            // true once the chosen slice has stood still for a moment (for the video)
            property bool rested: false
            Timer { interval: 450; running: d.near > 0.99 && d.cur; onTriggered: d.rested = true }
            onNearChanged: if (near < 0.99) rested = false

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

            property alias cardRef: card
            Item {
                id: card
                x: view.grow * Math.max(0, Math.min(1, d.dist))
                width: d.cardW
                height: parent.height
                transform: Matrix4x4 { matrix: Qt.matrix4x4(1, -view.k, 0, view.k * d.height / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }

                Rectangle {
                    anchors.fill: parent
                    color: Appearance.colors.colLayer0
                    border.width: d.near > 0.5 ? 3 : 1
                    border.color: d.near > 0.5 ? Appearance.colors.colPrimary : Appearance.colors.colLayer0Border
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
                        width: d.cardW + view.slant + 12
                        height: face.height
                        fillMode: Image.PreserveAspectCrop
                        source: WallIndex.thumbOf(d.item)
                        asynchronous: true; cache: true; mipmap: true
                        sourceSize: Qt.size(view.expandedW + view.slant + 12, view.sliceH)
                        // keep the picture upright inside the slanted frame
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, view.k, 0, -view.k * view.sliceH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                    }
                    // The chosen slice plays its video (Settings: off by default). It waits until the
                    // strip has come to rest, so nothing is decoded while you scroll past.
                    Item {
                        id: vidHolder
                        visible: !d.showBack
                        anchors.centerIn: parent
                        width: pic.width; height: pic.height
                        transform: Matrix4x4 { matrix: Qt.matrix4x4(1, view.k, 0, -view.k * view.sliceH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                        Loader {
                            anchors.fill: parent
                            active: AshuraWallpapers.videoPreview && d.near > 0.99 && d.item.type === "video" && d.rested && !d.showBack
                            sourceComponent: Item {
                                MediaPlayer {
                                    id: player
                                    source: "file://" + d.modelData
                                    videoOutput: out
                                    loops: MediaPlayer.Infinite
                                    audioOutput: AudioOutput { muted: true; volume: 0 }
                                    Component.onCompleted: play()
                                }
                                VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
                            }
                        }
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
                        if (e.button === Qt.RightButton) { view.go(d.index); view.flipped = true; return; }
                        if (d.cur) view.applyRequested(d.modelData); else view.go(d.index);
                    }
                }
            }
        }
    }
}
