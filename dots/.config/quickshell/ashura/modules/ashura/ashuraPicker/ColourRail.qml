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
    // sorted by name: the letter where it changes, under the line
    readonly property var letters: {
        if (sortMode !== "name") return [];
        const n = paths.length, out = []; let last = "";
        for (let i = 0; i < n; i++) {
            const l = WallIndex.letterOf(paths[i]);
            if (l !== last && /[A-Z0-9]/.test(l)) { out.push({ l: l, i: i }); last = l; }
        }
        return out;
    }
    readonly property color here: paths.length > 0 ? colourOf(paths[Math.min(currentIndex, paths.length - 1)]) : "white"

    Spring { id: glide; duration: 0.32 }
    onCurrentIndexChanged: glide.target = currentIndex
    onPathsChanged: glide.snap(Math.min(currentIndex, Math.max(0, paths.length - 1)))
    readonly property real markX: paths.length > 1 ? (glide.value + 0.5) / paths.length * width : width / 2

    // the line
    Item {
        id: line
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
    Repeater {
        model: rail.letters
        delegate: Text {
            required property var modelData
            x: (modelData.i + 0.5) / rail.paths.length * rail.width - width / 2
            y: line.y + 12
            text: modelData.l
            color: "white"; opacity: 0.55
            font.pixelSize: 10
        }
    }
    // a faint glow of the colour under the marker
    Rectangle {
        x: rail.markX - 26; y: line.y - 7
        width: 52; height: 20; radius: 10
        color: rail.here; opacity: 0.28
    }
    // the marker: a ring in the colour you are at, on a pin through the line
    Rectangle {
        x: rail.markX - 1.5; y: line.y - 9; width: 3; height: 24; radius: 1.5
        color: "white"; opacity: 0.9
    }
    Rectangle {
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
        function at(x) { return Math.max(0, Math.min(rail.paths.length - 1, Math.floor(x / width * rail.paths.length))); }
        onPressed: e => rail.indexRequested(at(e.x))
        onPositionChanged: e => { if (pressed) rail.indexRequested(at(e.x)); }
        Rectangle {
            visible: parent.containsMouse && !parent.pressed
            x: parent.mouseX - 1; y: 4; width: 2; height: parent.height - 8; radius: 1
            color: rail.colourOf(rail.paths[parent.at(parent.mouseX)] ?? "")
            opacity: 0.9
        }
    }
}
