import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// What BatteryGlyph writes through the battery: its number, big, or the bolt.
// (A file of its own: inline components break the shell's hot reload.)
Item {
    id: root
    property string label: ""
    property bool showNumber: true
    property bool showBolt: false
    property real size: 17                 // the battery body's height
    property color colour: "white"

    StyledText {
        visible: root.showNumber
        anchors.centerIn: parent
        anchors.verticalCenterOffset: root.size * 0.04
        text: root.label
        font.pixelSize: root.size * 1.3
        font.weight: Font.Black
        font.letterSpacing: -root.size * 0.03
        color: root.colour
    }
    MaterialSymbol {
        visible: root.showBolt
        anchors.centerIn: parent
        text: "bolt"
        fill: 1
        iconSize: root.size * 1.35
        color: root.colour
    }
}
