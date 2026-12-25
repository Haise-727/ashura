import QtQuick

// A line on one row in a fixed width: a long one slides left, just enough to keep
// the word being sung in sight. Centred while it fits (or left, with `centred` off).
Item {
    id: slot
    property alias text: line.text
    property alias progress: line.progress
    property alias leaving: line.leaving
    property alias full: line.full
    property alias pale: line.pale
    property alias pixelSize: line.pixelSize
    property alias weight: line.weight
    property bool centred: true

    implicitHeight: line.implicitHeight
    clip: true

    FillText {
        id: line
        readonly property real extra: Math.max(0, line.implicitWidth - slot.width)
        anchors.verticalCenter: parent.verticalCenter
        x: line.extra > 0 ? -Math.max(0, Math.min(line.extra, line.progress * line.implicitWidth - slot.width * 0.6))
            : slot.centred ? Math.round((slot.width - line.implicitWidth) / 2) : 0
    }
}
