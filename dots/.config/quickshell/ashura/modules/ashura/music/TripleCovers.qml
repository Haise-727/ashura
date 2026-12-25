pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Widgets

// Ashura: the song before, this one and the one after, as covers. A click on a
// side cover goes to it (that is previous and next); the glyph on it shows only
// while the surface around is pointed at. On a new song the covers move over by
// one and nothing else moves. A side cover that only becomes known (or changes)
// is filled in where it stands.
Item {
    id: root
    property var last: null       // {title, art} or null
    property var now: null
    property var next: null
    property real big: 64
    property real small: 44
    property real gap: 6
    property bool hovering: false // the bar is pointed at: show the previous / next glyphs
    signal lastClicked
    signal nowClicked
    signal nextClicked

    implicitWidth: root.small * 2 + root.big + root.gap * 2
    implicitHeight: root.big

    // Which tile is which: the same song keeps its tile, so it can slide
    ListModel { id: tiles }
    function keyOf(entry, side) { return entry ? entry.title : `none|${side}`; }
    property bool forward: true
    function sync() {
        const want = [
            { key: root.keyOf(root.last, "last"), slot: -1, art: root.last?.art ?? "", title: root.last?.title ?? "" },
            { key: root.keyOf(root.now, "now"), slot: 0, art: root.now?.art ?? "", title: root.now?.title ?? "" },
            { key: root.keyOf(root.next, "next"), slot: 1, art: root.next?.art ?? "", title: root.next?.title ?? "" },
        ];
        // the same song in two places (a queue of one): keep them apart
        for (let i = 1; i < want.length; i++)
            if (want.slice(0, i).some(w => w.key === want[i].key)) want[i].key += `#${i}`;

        // Only a change of song moves covers. The queue answering late, or a new
        // "next", changes a cover in its place: nothing slides.
        const moved = root.started && want[1].key !== root.nowKey;
        root.nowKey = want[1].key;

        const used = new Set();
        const stale = [];
        for (let t = 0; t < tiles.count; t++) {
            const tile = tiles.get(t);
            if (tile.leaving) continue;
            const found = want.find(w => !used.has(w.key) && w.key === tile.key);
            if (found) {
                used.add(found.key);
                tiles.set(t, { slot: found.slot, art: found.art, title: found.title, leaving: false });
            } else {
                stale.push(t);
            }
        }
        for (const t of stale) {
            const slot = tiles.get(t).slot;
            const same = moved ? null : want.find(w => !used.has(w.key) && w.slot === slot);
            if (same) {
                used.add(same.key);
                tiles.set(t, { key: same.key, art: same.art, title: same.title });
            } else {
                // goes out the side the others move towards
                tiles.set(t, { slot: root.forward ? -2 : 2, leaving: true });
            }
        }
        // a new one on the side the others come from slides in from outside
        const late = [];
        for (const w of want) {
            if (used.has(w.key)) continue;
            const outside = moved && w.slot === (root.forward ? 1 : -1);
            tiles.append({ key: w.key, slot: outside ? w.slot * 2 : w.slot, art: w.art, title: w.title, leaving: false });
            if (outside) late.push(w.key);
        }
        if (late.length > 0) Qt.callLater(() => {
            for (let t = 0; t < tiles.count; t++) {
                const tile = tiles.get(t);
                if (!tile.leaving && late.indexOf(tile.key) >= 0) tiles.set(t, { slot: root.forward ? 1 : -1 });
            }
        });
        started = true;
        sweep.restart();
    }
    property bool started: false
    property string nowKey: ""
    Timer {
        id: sweep
        interval: 420
        onTriggered: {
            for (let t = tiles.count - 1; t >= 0; t--)
                if (tiles.get(t).leaving) tiles.remove(t);
        }
    }
    // a new song comes from the right (next) or from the left (back)
    onNowChanged: {
        const title = root.now?.title ?? "";
        for (let t = 0; t < tiles.count; t++) {
            const tile = tiles.get(t);
            if (!tile.leaving && tile.title === title && tile.slot !== 0) root.forward = tile.slot > 0;
        }
        Qt.callLater(root.sync);
    }
    onLastChanged: Qt.callLater(root.sync)
    onNextChanged: Qt.callLater(root.sync)
    Component.onCompleted: root.sync()

    Repeater {
        model: tiles
        delegate: ClippingRectangle {
            id: tile
            required property string key
            required property int slot
            required property string art
            required property string title
            required property bool leaving
            readonly property bool centre: slot === 0
            readonly property real size: centre ? root.big : root.small
            property bool born: false
            width: size
            height: size
            y: (root.big - size) / 2
            x: slot <= -2 ? -root.small : slot === -1 ? 0 : slot === 0 ? root.small + root.gap
                : slot === 1 ? root.small + root.big + root.gap * 2 : root.small + root.big + root.gap * 2 + root.small / 2
            opacity: Math.abs(slot) > 1 || !born ? 0 : 1
            radius: centre ? Appearance.rounding.normal : Appearance.rounding.small
            color: Appearance.colors.colSecondaryContainer
            Component.onCompleted: Qt.callLater(() => tile.born = true)
            Behavior on x { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
            Behavior on width { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
            Behavior on height { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
            Behavior on y { animation: Appearance.animation.elementMove.numberAnimation.createObject(this) }
            Behavior on opacity { NumberAnimation { duration: 260 } }

            MaterialSymbol {
                anchors.centerIn: parent
                visible: picture.status !== Image.Ready
                text: tile.centre ? "music_note" : tile.slot < 0 ? "skip_previous" : "skip_next"
                fill: tile.centre ? 0 : 1
                iconSize: Math.round(tile.width * 0.44)
                color: Appearance.colors.colOnSecondaryContainer
            }
            Image {
                id: picture
                anchors.fill: parent
                source: tile.art
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: root.big * 2
                sourceSize.height: root.big * 2
                opacity: tile.centre ? 1 : hover.hovered ? 0.5 : 0.85
            }
            // previous / next, on the side covers
            Rectangle {
                anchors.fill: parent
                visible: !tile.centre && picture.status === Image.Ready
                color: Qt.rgba(0, 0, 0, 0.4)
                opacity: root.hovering && !tile.leaving ? (hover.hovered ? 1 : 0.6) : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
                MaterialSymbol {
                    anchors.centerIn: parent
                    text: tile.slot < 0 ? "skip_previous" : "skip_next"
                    fill: 1
                    iconSize: 20
                    color: "white"
                }
            }
            HoverHandler { id: hover; cursorShape: Qt.PointingHandCursor }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                enabled: !tile.leaving
                onClicked: tile.slot < 0 ? root.lastClicked() : tile.slot > 0 ? root.nextClicked() : root.nowClicked()
            }
            StyledToolTip {
                extraVisibleCondition: hover.hovered && !tile.centre
                text: tile.slot < 0 ? (tile.title ? Translation.tr("Last: %1").arg(tile.title) : Translation.tr("Previous"))
                    : (tile.title ? Translation.tr("Next: %1").arg(tile.title) : Translation.tr("Next"))
            }
        }
    }
}
