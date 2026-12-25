pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick

// The caption: one small flat plate, like film subtitles, the same on an empty
// desktop, over windows and in fullscreen. A long line wraps to two rows, the
// words take their full colour as they are sung, three dots count in, the plate is
// tinted through a chorus, and a small accent plate marks a beat drop.
Item {
    id: caption
    property var m: Lyrics
    property real scaleFactor: 1
    readonly property bool live: caption.m.phase === "live"
    readonly property bool counting: caption.m.phase === "count"
    readonly property bool ending: caption.m.phase === "end"
    readonly property bool stamped: caption.ending && caption.m.over >= 3.8
    readonly property bool dropping: !caption.live && caption.m.dropGlow > 0
    readonly property bool wanted: caption.live || caption.counting || caption.dropping
        || (caption.ending && (caption.m.over < 3.8 || (caption.m.over < 9.3 && (caption.m.songName ?? "") !== "")))
    readonly property alias plate: plate

    implicitWidth: plate.implicitWidth
    implicitHeight: plate.implicitHeight

    Rectangle {
        id: plate
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
        implicitWidth: Math.max(64 * caption.scaleFactor, content.implicitWidth + 36 * caption.scaleFactor)
        implicitHeight: Math.max(44 * caption.scaleFactor, content.implicitHeight + 12 * caption.scaleFactor)
        width: implicitWidth
        height: implicitHeight
        radius: 8 * caption.scaleFactor
        color: Appearance.colors.colLayer0
        border.width: 2
        border.color: ColorUtils.transparentize(Appearance.colors.colOnLayer0, 0.25)
        opacity: !caption.wanted ? 0 : caption.m.playing ? 1 : 0.6
        visible: opacity > 0
        Behavior on opacity { NumberAnimation { duration: 220 } }

        // the chorus (and the drop): the soft accent, under the words
        Rectangle {
            anchors.fill: parent
            anchors.margins: 2
            radius: plate.radius - 2
            color: Appearance.colors.colPrimaryContainer
            opacity: (caption.live && caption.m.inChorus) || caption.dropping ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 350 } }
        }

        Row {
            id: content
            anchors.centerIn: parent
            spacing: 14 * caption.scaleFactor
            // one dot goes each second
            Row {
                visible: caption.counting
                anchors.verticalCenter: parent.verticalCenter
                spacing: 8 * caption.scaleFactor
                Repeater {
                    model: 3
                    Rectangle {
                        required property int index
                        width: 9 * caption.scaleFactor
                        height: width
                        radius: width / 2
                        color: Appearance.colors.colPrimary
                        opacity: Math.max(0, Math.min(1, (caption.m.lead - (2 - index)) * 4))
                    }
                }
            }
            FillText {
                visible: !caption.stamped && (caption.live || caption.counting || caption.ending)
                anchors.verticalCenter: parent.verticalCenter
                text: caption.live || caption.ending ? caption.m.current : caption.counting ? caption.m.waiting : ""
                progress: caption.live ? caption.m.sung : caption.ending ? 1 : 0
                leaving: caption.ending ? caption.m.over : -1
                pixelSize: 22 * caption.scaleFactor
                weight: Font.Medium
                full: Appearance.colors.colOnLayer0
                pale: Appearance.colors.colSubtext
                maxWidth: 724 * caption.scaleFactor
            }
            SongStamp {
                visible: caption.stamped && opacity > 0
                anchors.verticalCenter: parent.verticalCenter
                m: caption.m
                framed: false
                ink: Appearance.colors.colOnLayer0
                scaleFactor: caption.scaleFactor
            }
        }
    }
}
