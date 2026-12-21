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

    // The strip is laid out from ONE number, `pos`: where the focus is, in items. Every slice's
    // place and width follow from it, so going right and going left are the same motion, a new
    // key press only moves the aim, and the strip is a RING: past the last comes the first,
    // sliding round (the position is not kept inside 0..count, the slices are placed by their
    // distance round the ring).
    property int cur: 0                    // where the aim is, not kept inside the list
    readonly property int count: items.length
    readonly property int currentIndex: count > 0 ? ((cur % count) + count) % count : 0
    readonly property real pos: spring.value
    readonly property string currentPath: items[currentIndex] ?? ""
    Spring { id: spring }

    function wrap(d) { return count > 1 ? d - count * Math.round(d / count) : d; }
    function distOf(i) { return wrap(i - pos); }
    function go(i) {
        if (count < 1) return;
        view.cur += wrap(i - view.currentIndex);       // the short way round
        spring.target = view.cur;
        settle.restart();
    }
    function step(dx, dy) {
        if (count < 2) return;
        view.flipped = false;
        view.cur += dx;
        spring.target = view.cur;
        settle.restart();
    }
    // Straight to an item, without sliding.
    function jump(i) {
        view.cur = Math.max(0, Math.min(count - 1, i));
        spring.snap(view.cur);
    }
    // keep the numbers small once it has come to rest (the slices do not move: the ring repeats)
    Timer { id: settle; interval: 700; onTriggered: if (!spring.moving) view.renormalise(); else settle.restart() }
    function renormalise() {
        if (count < 1) return;
        const k = Math.floor(view.cur / count);
        if (k !== 0) { view.cur -= k * count; spring.snap(view.cur); }
    }
    // For the QA script (scripts/qa): where the chosen card really is, on the screen
    function probe() {
        const d = ring.itemAt(view.currentIndex);
        if (!d) return { ok: false, pos: view.pos, index: view.currentIndex };
        const c = d.mapToItem(null, d.width / 2, d.height / 2);
        return { ok: true, pos: view.pos, index: view.currentIndex, cx: c.x, cy: c.y, w: d.width };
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
        view.flipped = false;
        const i = keep !== "" ? arr.indexOf(keep) : -1;
        view.jump(i >= 0 ? i : Math.min(view.currentIndex, Math.max(0, arr.length - 1)));
    }

    readonly property int range: Math.ceil(width / stepW / 2) + 3

    Repeater {
        id: ring
        model: view.items
        delegate: Item {
            id: d
            required property string modelData
            required property int index
            readonly property var item: WallIndex.byPath[modelData] ?? WallIndex.blank
            readonly property real dist: view.distOf(index)
            readonly property real near: Math.max(0, 1 - Math.abs(dist))      // 1 = the focus is on it
            readonly property bool cur: index === view.currentIndex
            readonly property real cardW: view.sliceW + view.grow * near
            readonly property bool shown: Math.abs(dist) < view.range
            visible: shown
            x: (view.width - view.expandedW) / 2 + dist * view.stepW + view.grow * Math.max(0, Math.min(1, dist))
            y: (view.height - view.sliceH) / 2
            width: cardW
            height: view.sliceH
            z: 200 - Math.abs(dist)

            // only the slices in view are built
            Loader {
                anchors.fill: parent
                active: d.shown
                sourceComponent: Item {
                    id: inner
                    // true once the chosen slice has stood still for a moment (for the video)
                    property bool rested: false
                    Timer { interval: 450; running: d.near > 0.99 && d.cur; onTriggered: inner.rested = true }
                    Connections { target: d; function onNearChanged() { if (d.near < 0.99) inner.rested = false; } }

                    // the flip: squeeze to nothing, swap the face, open again
                    property real turn: 1
                    property bool showBack: false
                    Connections {
                        target: view
                        function onFlippedChanged() { if (d.cur) flipAnim.restart(); }
                    }
                    SequentialAnimation {
                        id: flipAnim
                        NumberAnimation { target: inner; property: "turn"; to: 0; duration: 130; easing.type: Easing.InQuad }
                        ScriptAction { script: { inner.showBack = view.flipped; if (inner.showBack) back.focusInput(); } }
                        NumberAnimation { target: inner; property: "turn"; to: 1; duration: 150; easing.type: Easing.OutQuad }
                    }
                    Connections { target: d; function onCurChanged() { if (!d.cur) { inner.showBack = false; inner.turn = 1; } } }

                    Item {
                        id: card
                        anchors.fill: parent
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
                        transform: Scale { origin.x: face.width / 2; xScale: inner.turn }

                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: pic.status !== Image.Ready
                            text: d.item.type === "video" ? "movie" : "image"
                            iconSize: 56; color: Appearance.colors.colSubtext
                        }
                        Image {
                            id: pic
                            visible: !inner.showBack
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
                            visible: !inner.showBack
                            anchors.centerIn: parent
                            width: pic.width; height: pic.height
                            transform: Matrix4x4 { matrix: Qt.matrix4x4(1, view.k, 0, -view.k * view.sliceH / 2, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1) }
                            Loader {
                                anchors.fill: parent
                                active: AshuraWallpapers.videoPreview && d.near > 0.99 && d.item.type === "video" && inner.rested && !inner.showBack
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
                            visible: d.cur && !inner.showBack
                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                            height: 120
                            gradient: Gradient {
                                GradientStop { position: 0; color: "transparent" }
                                GradientStop { position: 1; color: "#cc000000" }
                            }
                        }
                        Column {
                            visible: d.cur && !inner.showBack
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
                            visible: d.cur && !inner.showBack
                            item: d.item
                            anchors { top: parent.top; right: parent.right; topMargin: 14; rightMargin: view.slant + 14 }
                        }
                        CardBack {
                            id: back
                            visible: inner.showBack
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
                        enabled: !inner.showBack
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
    }
}
