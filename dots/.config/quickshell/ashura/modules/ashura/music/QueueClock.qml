pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts

// Ashura: the queue along real time. Each block is as wide as its song is long and
// says when it starts; the line at the left is now. Drag a block to a new place and
// the others make room, every start time and the end of the music with them. A
// click plays a song now, the cross takes it out. With a block focused, the arrow
// keys move it and Delete removes it. The song playing can be taken out too: the
// next one starts. Spotify's queue shows the same way, but only Spotify can
// change it.
Item {
    id: root
    property real pxPerSecond: 1
    property real nowX: 84
    property real blockHeight: 96
    signal closeRequested

    readonly property bool editable: PlayQueue.kind === "ours"
    implicitHeight: head.height + 6 + flick.height

    // ---- the songs, the one playing first: {key, index, title, sub, art, dur}
    readonly property var current: {
        const p = MprisController.activePlayer;
        if (PlayQueue.kind === "ours" && PlayQueue.at >= 0 && PlayQueue.at < PlayQueue.items.length) {
            const it = PlayQueue.items[PlayQueue.at];
            return { key: it.key, index: PlayQueue.at, title: it.title, sub: it.artist || (p && PlayQueue.isOurs ? (p.trackArtist ?? "") : ""), art: PlayQueue.artOf(it), dur: it.dur };
        }
        if (PlayQueue.kind === "spotify" && p)
            return { key: "now", index: -1, title: p.trackTitle ?? "", sub: p.trackArtist ?? "", art: MusicExtras.artFor(p), dur: p.length ?? 0 };
        return null;
    }
    readonly property var songs: root.current ? [root.current].concat(PlayQueue.upcoming) : []

    // ---- where the song playing is
    property real elapsed: 0
    property real playingLength: 0
    property double nowMs: Date.now()
    property bool paused: false
    function tick() {
        const p = MprisController.activePlayer;
        root.nowMs = Date.now();
        root.elapsed = MprisController.timesKnown(p) ? Math.max(0, p.position) : 0;
        root.playingLength = MprisController.timesKnown(p) ? p.length : 0;
        root.paused = !(p?.isPlaying ?? false);
    }
    onVisibleChanged: if (visible) Qt.callLater(root.tick)
    onCurrentChanged: Qt.callLater(root.tick)
    Component.onCompleted: root.tick()
    Timer { interval: 200; repeat: true; running: root.visible; onTriggered: root.tick() }

    // ---- dragging: the order shown while a block is held
    property string dragKey: ""
    property var dragOrder: []
    property real dragX: 0
    readonly property var shown: root.dragKey !== "" ? root.dragOrder : root.songs

    // ---- the layout: x, width and start time of every block, and the end
    readonly property var layout: {
        const out = { boxes: ({}), spans: [], endX: root.nowX, endT: root.nowMs, approx: false };
        let x = root.nowX - root.elapsed * root.pxPerSecond;
        let t = root.nowMs - root.elapsed * 1000;
        let approx = false;
        for (let i = 0; i < root.shown.length; i++) {
            const s = root.shown[i];
            const known = i === 0 && root.playingLength > 0 ? root.playingLength : s.dur;
            const d = known > 0 ? known : 210;      // not known: drawn as three and a half minutes
            const w = Math.max(i === 0 ? 180 : 150, d * root.pxPerSecond);
            out.boxes[s.key] = { x: x, w: w, start: t, approx: approx, first: i === 0, known: known > 0 };
            out.spans.push({ t0: t, t1: t + d * 1000, x0: x, x1: x + w });
            x += w;
            t += d * 1000;
            if (!(known > 0)) approx = true;
        }
        out.endX = x;
        out.endT = t;
        out.approx = approx;
        return out;
    }
    function xAt(t) {
        for (const s of root.layout.spans)
            if (t <= s.t1) return s.x0 + (s.x1 - s.x0) * Math.max(0, (t - s.t0) / (s.t1 - s.t0));
        return root.layout.endX + (t - root.layout.endT) / 1000 * root.pxPerSecond;
    }
    readonly property var ticks: {
        const out = [];
        const step = 300000;
        for (let t = Math.ceil(root.nowMs / step) * step; out.length < 80; t += step) {
            const x = root.xAt(t);
            if (x > flick.contentWidth - 30) break;
            if (x > root.nowX + 26) out.push({ x: x, label: root.clock(t) });
        }
        return out;
    }
    function clock(ms) { return Qt.formatDateTime(new Date(ms), AshuraSettings.clock24h ? "HH:mm" : "h:mm ap"); }

    // Blocks keep their items while the order changes, so they slide: the model
    // only knows which songs there are, the layout says where each one stands.
    ListModel { id: blocks }
    function syncBlocks() {
        const keys = root.songs.map(s => s.key);
        for (let i = blocks.count - 1; i >= 0; i--)
            if (keys.indexOf(blocks.get(i).key) < 0) blocks.remove(i);
        const have = {};
        for (let i = 0; i < blocks.count; i++) have[blocks.get(i).key] = true;
        for (const k of keys)
            if (!have[k]) blocks.append({ key: k });
    }
    onSongsChanged: root.syncBlocks()
    function songOf(key) { return root.shown.find(s => s.key === key) ?? null; }

    function startDrag(key) {
        root.dragOrder = root.songs.slice();
        root.dragX = root.layout.boxes[key].x;
        root.dragKey = key;
    }
    function moveDrag(x) {
        root.dragX = x;
        // the place: after every block whose middle the dragged block's left edge has passed
        const others = root.dragOrder.filter(s => s.key !== root.dragKey);
        const me = root.songOf(root.dragKey);
        let edge = root.layout.boxes[others[0].key].x + root.layout.boxes[others[0].key].w;
        let to = 1;
        for (let i = 1; i < others.length; i++) {
            const w = root.layout.boxes[others[i].key].w;
            if (x > edge + w / 2) to = i + 1;
            edge += w;
        }
        if (root.dragOrder[to]?.key !== root.dragKey) {
            const next = others.slice();
            next.splice(to, 0, me);
            root.dragOrder = next;
        }
    }
    function endDrag() {
        const key = root.dragKey;
        if (key === "") return;
        const before = root.songs.findIndex(s => s.key === key);
        const after = root.dragOrder.findIndex(s => s.key === key);
        if (before > 0 && after > 0 && before !== after)
            PlayQueue.move(PlayQueue.at + before, PlayQueue.at + after);
        root.dragKey = "";
    }
    function shift(key, by) {
        const i = root.songs.findIndex(s => s.key === key);
        if (i > 0 && i + by > 0 && i + by < root.songs.length) PlayQueue.move(PlayQueue.at + i, PlayQueue.at + i + by);
    }

    RowLayout {
        id: head
        width: parent.width
        height: 28
        spacing: 10
        StyledText {
            text: Translation.tr("Queue on a clock")
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            animateChange: false
            elide: Text.ElideRight
            readonly property string about: root.layout.approx ? Translation.tr("around %1").arg(root.clock(root.layout.endT)) : root.clock(root.layout.endT)
            text: root.songs.length === 0 ? "" : root.paused
                ? Translation.tr("Paused, %1 min of music left").arg(Math.max(0, Math.round((root.layout.endT - root.nowMs) / 60000)))
                : Translation.tr("Music ends at %1").arg(about)
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        StyledText {
            visible: PlayQueue.kind === "spotify"
            text: Translation.tr("Spotify's queue, read only")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
        RippleButton {
            visible: root.editable && root.songs.length > 1
            implicitHeight: 26
            implicitWidth: clearText.implicitWidth + 18
            buttonRadius: 13
            colBackground: "transparent"
            colBackgroundHover: Appearance.colors.colLayer1Hover
            onClicked: PlayQueue.clear()
            contentItem: StyledText { id: clearText; anchors.centerIn: parent; text: Translation.tr("Clear"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
        }
        RippleButton {
            implicitWidth: 26
            implicitHeight: 26
            buttonRadius: 13
            colBackground: "transparent"
            colBackgroundHover: Appearance.colors.colLayer1Hover
            onClicked: root.closeRequested()
            contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "expand_more"; iconSize: 18; color: Appearance.colors.colSubtext }
            StyledToolTip { text: Translation.tr("Hide the clock") }
        }
    }

    StyledText {
        visible: root.songs.length === 0
        anchors.centerIn: flick
        text: PlayQueue.kind === "none" ? Translation.tr("This player does not share its queue") : Translation.tr("Play a song to start the clock")
        color: Appearance.colors.colSubtext
    }

    Flickable {
        id: flick
        anchors { top: head.bottom; topMargin: 6; left: parent.left; right: parent.right }
        height: 26 + root.blockHeight + 4
        clip: true
        contentWidth: Math.max(width, root.layout.endX + 40)
        boundsBehavior: Flickable.StopAtBounds
        interactive: root.dragKey === ""
        // a wheel notch glides; a touchpad already moves finely, so it is followed as is
        NumberAnimation { id: glide; target: flick; property: "contentX"; duration: 280; easing.type: Easing.OutCubic }
        function within(x) { return Math.max(0, Math.min(flick.contentWidth - flick.width, x)); }
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                const d = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y;
                if (Math.abs(d) >= 120) {
                    const from = glide.running ? glide.to : flick.contentX;
                    glide.stop();
                    glide.to = flick.within(from - d * 1.4);
                    glide.start();
                } else {
                    glide.stop();
                    const px = Math.abs(event.pixelDelta.x) > Math.abs(event.pixelDelta.y) ? event.pixelDelta.x : event.pixelDelta.y;
                    flick.contentX = flick.within(flick.contentX - (px !== 0 ? px * 1.6 : d));
                }
            }
        }
        onMovementStarted: glide.stop()
        // dragging against an edge scrolls
        Timer {
            id: edgeScroll
            property real pointerX: 0
            interval: 16; repeat: true; running: root.dragKey !== ""
            onTriggered: {
                const x = pointerX - flick.contentX;
                const by = x > flick.width - 50 ? 9 : x < 50 ? -9 : 0;
                const to = Math.max(0, Math.min(flick.contentWidth - flick.width, flick.contentX + by));
                if (to === flick.contentX) return;
                const moved = to - flick.contentX;
                flick.contentX = to;
                pointerX += moved;
                root.moveDrag(root.dragX + moved);
            }
        }

        Repeater {
            model: root.ticks
            delegate: Item {
                required property var modelData
                x: modelData.x
                y: 0
                Rectangle { width: 1; height: 18; color: Appearance.colors.colOutlineVariant }
                StyledText {
                    x: 6
                    y: 1
                    animateChange: false
                    text: parent.modelData.label
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: Appearance.font.family.numbers
                    color: Appearance.colors.colSubtext
                }
            }
        }

        Repeater {
            model: blocks
            delegate: Item {
                id: block
                required property string key
                readonly property var box: root.layout.boxes[block.key] ?? null
                readonly property var song: root.songOf(block.key)
                readonly property bool playingNow: block.box?.first ?? false
                readonly property bool held: root.dragKey === block.key
                readonly property color ink: block.playingNow ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                // the part of the playing block that has scrolled past the left edge
                readonly property real hidden: Math.max(0, flick.contentX - block.x)
                x: block.held ? root.dragX : (block.box?.x ?? 0)
                y: 24
                z: block.held ? 5 : block.playingNow ? 0 : 1
                width: (block.box?.w ?? 64) - 4
                height: root.blockHeight
                visible: block.box !== null
                activeFocusOnTab: root.editable && !block.playingNow
                Behavior on x {
                    enabled: !block.held && root.visible
                    NumberAnimation { duration: 190; easing.type: Easing.OutCubic }
                }
                Keys.onPressed: event => {
                    if (!root.editable || block.playingNow) return;
                    if (event.key === Qt.Key_Left) root.shift(block.key, -1);
                    else if (event.key === Qt.Key_Right) root.shift(block.key, 1);
                    else if (event.key === Qt.Key_Delete) PlayQueue.remove(block.song.index);
                    else if (event.key === Qt.Key_Return) PlayQueue.jump(block.song.index);
                    else return;
                    event.accepted = true;
                }

                Rectangle {
                    anchors.fill: parent
                    radius: Appearance.rounding.small
                    color: block.playingNow ? Appearance.colors.colPrimary
                        : block.held ? Appearance.colors.colSecondaryContainer
                        : hover.hovered ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2
                    border.width: block.held || block.activeFocus ? 2 : 0
                    border.color: Appearance.colors.colOnLayer0
                }
                // what has played of the current one
                Rectangle {
                    visible: block.playingNow
                    width: Math.max(0, Math.min(block.width, root.nowX - block.x))
                    height: block.height
                    radius: Appearance.rounding.small
                    color: Qt.alpha(Appearance.colors.colOnPrimary, 0.16)
                }
                Column {
                    x: 12 + (block.playingNow ? block.hidden : 0)
                    y: 9
                    width: Math.max(0, block.width - x - 10)
                    spacing: 1
                    StyledText {
                        // room for the cross, while it shows
                        width: parent.width - (cross.visible ? 24 : 0)
                        wrapMode: Text.WrapAtWordBoundaryOrAnywhere
                        maximumLineCount: 2
                        elide: Text.ElideRight
                        animateChange: false
                        lineHeight: 0.95
                        text: StringUtils.cleanMusicTitle(block.song?.title ?? "")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.DemiBold
                        color: block.ink
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        animateChange: false
                        readonly property real seconds: block.playingNow && root.playingLength > 0 ? root.playingLength : block.song?.dur ?? 0
                        text: [block.song?.sub ?? "", seconds > 0 ? StringUtils.friendlyTimeForSeconds(seconds) : ""].filter(x => x).join("  ·  ") || Translation.tr("length not known")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Qt.alpha(block.ink, 0.75)
                    }
                }
                StyledText {
                    x: 12 + (block.playingNow ? block.hidden : 0)
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: 8
                    animateChange: false
                    text: block.playingNow ? Translation.tr("now") : (block.box?.approx ? "~" : "") + root.clock(block.box?.start ?? 0)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: Appearance.font.family.numbers
                    color: block.ink
                }

                HoverHandler { id: hover }
                MouseArea {
                    id: grab
                    anchors.fill: parent
                    enabled: root.editable && !block.playingNow
                    preventStealing: true
                    cursorShape: !enabled ? Qt.ArrowCursor : block.held ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    property real fromPointer: 0
                    property real fromX: 0
                    property bool moved: false
                    onPressed: e => {
                        fromPointer = mapToItem(flick.contentItem, e.x, e.y).x;
                        fromX = block.x;
                        moved = false;
                    }
                    onPositionChanged: e => {
                        if (!pressed) return;
                        const at = mapToItem(flick.contentItem, e.x, e.y).x;
                        if (!moved && Math.abs(at - fromPointer) < 6) return;
                        if (!moved) { moved = true; root.startDrag(block.key); }
                        edgeScroll.pointerX = at;
                        root.moveDrag(fromX + at - fromPointer);
                    }
                    onReleased: {
                        if (moved) root.endDrag();
                        else PlayQueue.jump(block.song.index);
                    }
                    onCanceled: root.dragKey = ""
                }
                RippleButton {
                    id: cross
                    // (not there at all until pointed at: an unseen button could still be hit)
                    visible: root.editable && !block.held && (hover.hovered || block.activeFocus)
                    anchors { right: parent.right; top: parent.top; margins: 7 }
                    implicitWidth: 22
                    implicitHeight: 22
                    padding: 0
                    buttonRadius: 11
                    colBackground: Qt.alpha(block.ink, 0.1)
                    colBackgroundHover: Qt.alpha(block.ink, 0.22)
                    onClicked: PlayQueue.remove(block.song.index)
                    contentItem: MaterialSymbol {
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: "close"
                        iconSize: 15
                        color: block.ink
                    }
                }
            }
        }

        // now
        Rectangle {
            x: root.nowX - 1
            visible: root.songs.length > 0
            width: 3
            height: 26
            radius: 1.5
            color: Appearance.colors.colPrimary
            z: 6
        }
    }
}
