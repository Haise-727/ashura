import qs
import qs.services
import qs.modules.common
import QtQuick

// The photo cutout's box: a colour-coded selection box that closes in round the character
// (corner and edge handles pop up one after another, a scan line sweeps down it, a label
// names the wallpaper and the box's size), holds while the character steps out, then fades.
// Drawn over the shader; the time is the change's own (AshuraWallpapers.t).
Item {
    id: box
    // the box in px (x, y, w, h), already mapped to the screen
    property rect target: Qt.rect(0, 0, 0, 0)
    property real t: 0
    property color base: "orange"
    // the colour code: the palette's colour, pushed to a vivid, mid-light tone so it reads on any picture
    readonly property color tone: Qt.hsla(base.hslHue, 0.92, 0.56, 1)
    property string label: ""

    // how far each part has got
    readonly property real close: ease((t - 0.06) / 0.30)          // the box closes in
    readonly property real handles: (t - 0.20) / 0.20               // the handles pop up in turn
    readonly property real fadeOut: 1 - ease((t - 0.80) / 0.12)
    function ease(x) { x = Math.max(0, Math.min(1, x)); return x * x * (3 - 2 * x); }
    function overshoot(x) { x = Math.max(0, Math.min(1, x)); const c = 1.9; return 1 + (c + 1) * Math.pow(x - 1, 3) + c * Math.pow(x - 1, 2); }

    visible: t > 0.05 && t < 0.93 && target.width > 8
    opacity: Math.min(1, close * 2) * fadeOut

    // the box starts wide and settles onto the character
    readonly property real grow: (1 - close) * 0.20
    readonly property real bx: target.x - target.width * grow / 2
    readonly property real by: target.y - target.height * grow / 2
    readonly property real bw: target.width * (1 + grow)
    readonly property real bh: target.height * (1 + grow)

    // a dark line outside the coloured one, so it shows on light and dark pictures alike
    Rectangle {
        x: box.bx - 2; y: box.by - 2; width: box.bw + 4; height: box.bh + 4
        color: "transparent"
        border.width: 2
        border.color: Qt.rgba(0, 0, 0, 0.55)
    }
    Rectangle {
        x: box.bx; y: box.by; width: box.bw; height: box.bh
        color: Qt.rgba(box.tone.r, box.tone.g, box.tone.b, 0.10 * box.close)
        border.width: 3
        border.color: box.tone
    }
    // the sweep: a bright line going down the box once
    Rectangle {
        readonly property real sweep: box.ease((box.t - 0.14) / 0.30)
        visible: sweep > 0 && sweep < 1
        x: box.bx; width: box.bw; height: 3
        y: box.by + box.bh * sweep
        color: box.tone
        opacity: 0.85 * Math.sin(Math.PI * sweep)
    }
    // eight handles: the corners and the middle of each side
    Repeater {
        model: 8
        delegate: Rectangle {
            required property int index
            readonly property real fx: [0, 0.5, 1, 1, 1, 0.5, 0, 0][index]
            readonly property real fy: [0, 0, 0, 0.5, 1, 1, 1, 0.5][index]
            readonly property real pop: box.overshoot(box.handles * 1.8 - index * 0.14)
            width: 16 * Math.max(0, pop); height: width
            x: box.bx + box.bw * fx - width / 2
            y: box.by + box.bh * fy - height / 2
            color: "white"
            border.width: 3; border.color: box.tone
        }
    }
    // the label: the name and the size of the box, on a chip in the colour of the box
    Rectangle {
        readonly property real show: box.ease(box.handles * 1.4)
        // above the box; inside its top edge when there is no room above
        readonly property bool room: box.by - height - 4 > 40
        x: box.bx + (room ? -1 : 6); y: room ? box.by - height - 4 : box.by + 6
        width: tag.implicitWidth + 24; height: tag.implicitHeight + 12
        color: box.tone
        opacity: show
        scale: 0.9 + 0.1 * show
        transformOrigin: room ? Item.BottomLeft : Item.TopLeft
        Text {
            id: tag
            anchors.centerIn: parent
            text: (box.label + "   " + Math.round(box.target.width) + " × " + Math.round(box.target.height)).toUpperCase()
            color: (box.tone.r * 0.299 + box.tone.g * 0.587 + box.tone.b * 0.114) > 0.55 ? "#111" : "white"
            font.family: Appearance.font.family.monospace
            font.pixelSize: 17
            font.weight: Font.DemiBold
        }
    }
}
