import QtQuick

// One of the island's three layers (rest, hover, news). It shows while the
// island's `showing` names it, and fades in or out; it never moves.
Row {
    id: root
    required property string name
    property string showing: ""
    readonly property bool on: showing === name
    anchors.centerIn: parent
    spacing: 18
    opacity: on ? 1 : 0
    visible: opacity > 0
    enabled: on
    Behavior on opacity { NumberAnimation { duration: root.on ? 180 : 110; easing.type: Easing.OutCubic } }
}
