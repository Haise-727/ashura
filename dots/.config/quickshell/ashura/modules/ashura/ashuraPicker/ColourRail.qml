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
    // Not sorted by colour: one black and white ramp, white where the list starts and black where it
    // ends, with the two ends named (a letter, a date, a use count) and nothing else written on it.
    readonly property bool boxed: sortMode !== "colour" && paths.length > 0
    function posOf(v) { return (v + 0.5) / Math.max(1, paths.length) * width; }
    function indexAtX(x) { return Math.max(0, Math.min(paths.length - 1, Math.floor(x / width * paths.length))); }
    readonly property color here: boxed ? Appearance.colors.colPrimary : (paths.length > 0 ? colourOf(paths[Math.min(currentIndex, paths.length - 1)]) : "white")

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
    // the ramp
    Rectangle {
        visible: rail.boxed
        anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter }
        height: 8; radius: 4
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0; color: "#ffffff" }
            GradientStop { position: 1; color: "#0d0d0d" }
        }
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.25)
    }
    // the two ends, named
    Text {
        visible: rail.boxed
        x: 0; y: line.y - 26
        text: WallIndex.endLabel(rail.paths[0] ?? "", true)
        color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold; style: Text.Outline; styleColor: "#aa000000"
    }
    Text {
        visible: rail.boxed
        x: rail.width - width; y: line.y - 26
        text: WallIndex.endLabel(rail.paths[rail.paths.length - 1] ?? "", false)
        color: "white"; font.pixelSize: 12; font.weight: Font.DemiBold; style: Text.Outline; styleColor: "#aa000000"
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
