import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts

// Ashura: the desktop lyrics in one of their styles (Settings: the music player's
// Settings tab). LyricsWidget shows it on the desktop, the tab's preview shows
// it with sample lines.
//   ride     the line before, small, and the current one big, filling with the
//            visualizer's colours as it is sung (the waves pass behind it)
//   sticker  the current line on a tilted sticker in the first colour, filling
//            in white as it is sung; it pops in with each new line. The next
//            line waits in a tag above
//   lines    before, current (in the accent) and next, centred
// The fill is estimated from the line's time (Lyrics.lineProgress): no word timing.
Item {
    id: view
    property string style: "ride"
    property string previous: ""
    property string current: ""
    property string next: ""
    property bool showNext: true
    property real progress: 0                     // 0..1 of the current line sung
    property real scaleFactor: 1                  // smaller in the Settings preview
    readonly property var palette: VisualizerPalette.colors
    readonly property bool sticker: view.style === "sticker"
    implicitWidth: sticker ? stickerCol.implicitWidth : rideCol.visible ? rideCol.implicitWidth : linesCol.implicitWidth
    implicitHeight: sticker ? stickerCol.implicitHeight : rideCol.visible ? rideCol.implicitHeight : linesCol.implicitHeight

    layer.enabled: true
    layer.effect: DropShadow {
        radius: 12
        samples: 25
        color: Qt.rgba(0, 0, 0, 0.7)
        verticalOffset: 1
    }

    // ---- ride
    ColumnLayout {
        id: rideCol
        visible: view.style === "ride"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        spacing: 4 * view.scaleFactor
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: view.previous
            font.pixelSize: 15 * view.scaleFactor
            color: Qt.rgba(1, 1, 1, 0.7)
        }
        Item {
            id: rideLine
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: rideBase.implicitWidth
            implicitHeight: rideBase.implicitHeight
            // not sung yet: white, see-through, with a thin dark edge to read on light pictures
            StyledText {
                id: rideBase
                text: view.current
                font.family: Appearance.font.family.expressive
                font.pixelSize: 34 * view.scaleFactor
                font.weight: Font.DemiBold
                color: Qt.rgba(1, 1, 1, 0.55)
                style: Text.Outline
                styleColor: Qt.rgba(0.05, 0.03, 0.08, 0.35)
            }
            // sung: the visualizer's colours, from the left up to the progress
            Item {
                width: rideBase.width * view.progress
                height: rideBase.height
                clip: true
                StyledText {
                    id: rideFill
                    visible: false
                    width: rideBase.width
                    text: view.current
                    font: rideBase.font
                    color: "white"
                }
                LinearGradient {
                    width: rideBase.width
                    height: rideBase.height
                    source: rideFill
                    start: Qt.point(0, 0)
                    end: Qt.point(rideBase.width, 0)
                    gradient: Gradient {
                        GradientStop { position: 0; color: Qt.lighter(view.palette[0], 1.5) }
                        GradientStop { position: 1; color: Qt.lighter(view.palette[1], 1.5) }
                    }
                }
            }
        }
    }

    // ---- sticker
    ColumnLayout {
        id: stickerCol
        visible: view.sticker
        anchors.left: parent.left
        anchors.bottom: parent.bottom
        spacing: 10 * view.scaleFactor
        Rectangle {
            visible: view.showNext && view.next.length > 0
            implicitWidth: nextTag.implicitWidth + 20 * view.scaleFactor
            implicitHeight: nextTag.implicitHeight + 8 * view.scaleFactor
            radius: height / 2
            color: Qt.rgba(0.04, 0.03, 0.06, 0.7)
            StyledText {
                id: nextTag
                anchors.centerIn: parent
                text: Translation.tr("Next · %1").arg(view.next).toUpperCase()
                font.pixelSize: 12 * view.scaleFactor
                font.weight: Font.Bold
                font.letterSpacing: 1.5
                color: "white"
            }
        }
        Item {
            id: stickerItem
            Layout.leftMargin: 6 * view.scaleFactor
            implicitWidth: stickerText.implicitWidth + 36 * view.scaleFactor
            implicitHeight: stickerText.implicitHeight + 22 * view.scaleFactor
            rotation: -3
            Rectangle {   // the drop under it
                anchors.fill: parent
                anchors.topMargin: 6 * view.scaleFactor
                anchors.bottomMargin: -6 * view.scaleFactor
                radius: 14 * view.scaleFactor
                color: Qt.rgba(0, 0, 0, 0.35)
            }
            Rectangle {
                anchors.fill: parent
                radius: 14 * view.scaleFactor
                color: view.palette[0]
                border.width: 3 * view.scaleFactor
                border.color: "white"
            }
            StyledText {
                id: stickerText
                anchors.centerIn: parent
                text: view.current.toUpperCase()
                font.family: Appearance.font.family.expressive
                font.pixelSize: 30 * view.scaleFactor
                font.weight: Font.Bold
                color: Qt.rgba(1, 1, 1, 0.42)
            }
            Item {
                x: stickerText.x
                y: stickerText.y
                width: stickerText.width * view.progress
                height: stickerText.height
                clip: true
                StyledText {
                    text: stickerText.text
                    font: stickerText.font
                    color: "white"
                }
            }
            // each new line lands with a little bounce
            NumberAnimation on scale { id: pop; from: 0.86; to: 1; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
            Connections {
                target: view
                function onCurrentChanged() { if (view.sticker) pop.restart(); }
            }
        }
    }

    // ---- lines (the first style)
    ColumnLayout {
        id: linesCol
        visible: view.style === "lines"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        spacing: 4 * view.scaleFactor
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: view.previous
            font.pixelSize: Appearance.font.pixelSize.larger * view.scaleFactor
            color: Qt.rgba(1, 1, 1, 0.55)
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: view.current
            font.family: Appearance.font.family.expressive
            font.pixelSize: 34 * view.scaleFactor
            font.weight: Font.DemiBold
            color: Appearance.colors.colPrimary
        }
        StyledText {
            visible: view.showNext
            Layout.alignment: Qt.AlignHCenter
            text: view.next
            font.pixelSize: Appearance.font.pixelSize.larger * view.scaleFactor
            color: Qt.rgba(1, 1, 1, 0.55)
        }
    }
}
