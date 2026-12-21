import qs
import qs.services
import qs.modules.common
import QtQuick
import QtQuick.Effects

// Where you are in the colours: a thin line made of the colours of the wallpapers in the
// list, in the list's order (so, sorted by colour, it is a spectrum; sorted by name or date it
// is the mix it really is), with a marker that glides to the wallpaper in use. It replaces
// the old colour filter: nothing is hidden, you just see which colour you are standing in.
Item {
    id: rail
    property var paths: []
    property int currentIndex: 0
    readonly property int segs: Math.max(1, Math.min(paths.length, 96))
    implicitWidth: 560
    implicitHeight: 34
    signal indexRequested(int index)       // clicked or dragged to this wallpaper

    property string sortMode: WallIndex.sortMode
    function colourOf(path) { sortMode; WallIndex._stats; return WallIndex.railColourOf(path); }
    // one colour per segment (a bucket of the list is read at its middle)
    readonly property var cols: {
        sortMode; WallIndex._stats;
        const n = paths.length, s = segs, out = [];
        for (let i = 0; i < s; i++) out.push(colourOf(paths[Math.min(n - 1, Math.floor((i + 0.5) * n / s))]));
        return out;
    }
    // Not sorted by colour: boxes, one for each group (a letter, a month, a use count), as wide as the
    // wallpapers in it; the one you are in is lit. Clicking a box goes into it.
    readonly property bool boxed: sortMode !== "colour" && paths.length > 0
    readonly property var groups: {
        if (!boxed) return [];
        WallIndex.version;
        const n = paths.length, out = [];
        for (let i = 0; i < n; i++) {
            const g = WallIndex.groupOf(paths[i]);
            if (out.length > 0 && out[out.length - 1].label === g) out[out.length - 1].count++;
            else out.push({ label: g, start: i, count: 1 });
        }
        const gap = 3, minW = 22;
        let w = out.map(o => Math.max(minW, o.count / n * width));
        const tot = w.reduce((a, b) => a + b, 0) + gap * (out.length - 1);
        const k = tot > width ? (width - gap * (out.length - 1)) / (tot - gap * (out.length - 1)) : 1;
        let x = 0;
        for (let j = 0; j < out.length; j++) { out[j].w = w[j] * k; out[j].x = x; x += out[j].w + gap; }
        return out;
    }
    function groupIndexOf(i) {
        for (let j = groups.length - 1; j >= 0; j--) if (i >= groups[j].start) return j;
        return 0;
    }
    // where an index (it may be between two) sits along the rail
    function posOf(v) {
        if (!boxed) return (v + 0.5) / Math.max(1, paths.length) * width;
        const g = groups[groupIndexOf(Math.max(0, Math.min(paths.length - 1, Math.floor(v))))];
        if (!g) return width / 2;
        return g.x + Math.max(0, Math.min(1, (v - g.start + 0.5) / g.count)) * g.w;
    }
    function indexAtX(x) {
        if (!boxed) return Math.max(0, Math.min(paths.length - 1, Math.floor(x / width * paths.length)));
        let g = groups[0];
        for (const q of groups) if (x >= q.x) g = q;
        if (!g) return 0;
        return g.start + Math.max(0, Math.min(g.count - 1, Math.floor((x - g.x) / g.w * g.count)));
    }
    readonly property color here: paths.length > 0 ? colourOf(paths[Math.min(currentIndex, paths.length - 1)]) : "white"

    Spring { id: glide; duration: 0.32 }
    onCurrentIndexChanged: glide.target = currentIndex
    onPathsChanged: glide.snap(Math.min(currentIndex, Math.max(0, paths.length - 1)))
    readonly property real markX: paths.length > 1 ? posOf(glide.value) : width / 2

    // the line
    Item {
        id: line
        visible: !rail.boxed
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: 6
        Item {
            anchors.fill: parent
            Repeater {
                model: rail.cols
                delegate: Rectangle {
                    required property color modelData
                    required property int index
                    x: index * line.width / rail.segs
                    width: line.width / rail.segs + 0.6
                    color: modelData
                    // the segments near the marker swell a little, like a wave following it
                    readonly property real dist: Math.abs((index + 0.5) * line.width / rail.segs - rail.markX)
                    y: -Math.max(0, 1 - dist / 70) * 2.2
                    height: line.height + Math.max(0, 1 - dist / 70) * 4.4
                }
            }
        }
        // round the ends
        layer.enabled: true
        layer.smooth: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: ends; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
    }
    Item { id: ends; visible: false; layer.enabled: true
        anchors.fill: line
        Rectangle { anchors.fill: parent; radius: height / 2 } }
    // the boxes
    Repeater {
        model: rail.boxed ? rail.groups : []
        delegate: Rectangle {
            required property var modelData
            required property int index
            readonly property bool lit: rail.groupIndexOf(rail.currentIndex) === index
            x: modelData.x; width: modelData.w
            y: line.y - 7; height: 20
            radius: 6
            color: lit ? Appearance.colors.colPrimary : Qt.rgba(0, 0, 0, 0.5)
            border.width: lit ? 0 : 1; border.color: Qt.rgba(1, 1, 1, 0.22)
            Behavior on color { ColorAnimation { duration: 160 } }
            Text {
                anchors.centerIn: parent
                visible: parent.width >= 15
                text: modelData.label
                color: parent.lit ? Appearance.colors.colOnPrimary : "white"
                opacity: parent.lit ? 1 : 0.75
                font.pixelSize: 11
                font.weight: parent.lit ? Font.DemiBold : Font.Normal
            }
        }
    }
    // where it starts and where it ends, under the rail
    Text {
        visible: rail.boxed
        x: 0; y: line.y - 24
        text: "\u2190 " + WallIndex.sortEnds[0]
        color: "white"; opacity: 0.8; font.pixelSize: 11; style: Text.Outline; styleColor: "#99000000"
    }
    Text {
        visible: rail.boxed
        x: rail.width - width; y: line.y - 24
        text: WallIndex.sortEnds[1] + " \u2192"
        color: "white"; opacity: 0.8; font.pixelSize: 11; style: Text.Outline; styleColor: "#99000000"
    }
    // a faint glow of the colour under the marker
    Rectangle {
        visible: !rail.boxed
        x: rail.markX - 26; y: line.y - 7
        width: 52; height: 20; radius: 10
        color: rail.here; opacity: 0.28
    }
    // the marker: a ring in the colour you are at, on a pin through the line
    Rectangle {
        visible: !rail.boxed
        x: rail.markX - 1.5; y: line.y - 9; width: 3; height: 24; radius: 1.5
        color: "white"; opacity: 0.9
    }
    Rectangle {
        visible: !rail.boxed
        x: rail.markX - 9; y: line.y - 21
        width: 18; height: 18; radius: 9
        color: rail.here
        border.width: 3; border.color: "white"
    }

    // Click or drag along the line to go there. A faint tick follows the pointer, with the colour under it.
    MouseArea {
        anchors { fill: parent; topMargin: -8; bottomMargin: -8 }
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        function at(x) { return rail.indexAtX(x); }
        onPressed: e => rail.indexRequested(at(e.x))
        onPositionChanged: e => { if (pressed) rail.indexRequested(at(e.x)); }
        Rectangle {
            visible: parent.containsMouse && !parent.pressed && !rail.boxed
            x: parent.mouseX - 1; y: 4; width: 2; height: parent.height - 8; radius: 1
            color: rail.colourOf(rail.paths[parent.at(parent.mouseX)] ?? "")
            opacity: 0.9
        }
    }
}
