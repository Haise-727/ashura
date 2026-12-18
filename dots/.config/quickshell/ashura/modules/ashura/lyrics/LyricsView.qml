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
//   ride     the line before and the next one, small, round the current one, which
//            fills with the visualizer's colours as it is sung (the waves pass behind)
//   sticker  the current line on a tilted dark sticker tinted with the first colour,
//            filling in white as it is sung; it pops in with each new line. The next
//            line waits in a tag above
// During a stretch with no singing (an intro, a solo, a drop) a music note stands in
// for the words (interlude).
// The text is dark over a light wallpaper and light over a dark one, and the colours
// of the fill follow (VisualizerPalette), so nothing is lost against the picture.
// The fill follows the singer's words (Lyrics.lineProgress) or, for lyrics timed by
// line only, an estimate.
Item {
    id: view
    property string style: "ride"
    property string previous: ""
    property string current: ""
    property string next: ""
    property bool showNext: true
    property real progress: 0                     // 0..1 of the current line sung
    property real scaleFactor: 1                  // smaller in the Settings preview
    property bool interlude: false                // no singing now: the note instead of the words
    // room round the words for the shadow and the tilted sticker, which the layer would
    // cut: a long sticker's ends rise and fall by half its width times sin 3 degrees
    readonly property real padX: 18 * view.scaleFactor
    readonly property real pad: 18 * view.scaleFactor + (view.sticker ? stickerItem.implicitWidth * 0.5 * 0.0524 : 0)
    readonly property var palette: VisualizerPalette.colors
    readonly property bool bright: VisualizerPalette.onBright
    readonly property color ink: view.bright ? Qt.rgba(0.07, 0.05, 0.12, 1) : Qt.rgba(1, 1, 1, 1)
    readonly property color halo: view.bright ? Qt.rgba(1, 1, 1, 0.5) : Qt.rgba(0.04, 0.03, 0.07, 0.5)
    readonly property bool sticker: view.style === "sticker"
    implicitWidth: (sticker ? stickerCol.implicitWidth : rideCol.implicitWidth) + 2 * view.padX
    implicitHeight: (sticker ? stickerCol.implicitHeight : rideCol.implicitHeight) + 2 * view.pad

    layer.enabled: true
    layer.effect: DropShadow {
        radius: 12
        samples: 25
        color: view.bright ? Qt.rgba(1, 1, 1, 0.6) : Qt.rgba(0, 0, 0, 0.7)
        verticalOffset: 1
    }

    // ---- ride
    ColumnLayout {
        id: rideCol
        visible: !view.sticker
        // a new line (or the note) rises a little and fades in instead of cutting in
        transform: Translate { id: rideShift }
        SequentialAnimation {
            id: rideIn
            ParallelAnimation {
                PropertyAction { target: rideCol; property: "opacity"; value: 0 }
                PropertyAction { target: rideShift; property: "y"; value: 10 * view.scaleFactor }
            }
            ParallelAnimation {
                NumberAnimation { target: rideCol; property: "opacity"; to: 1; duration: 240; easing.type: Easing.OutCubic }
                NumberAnimation { target: rideShift; property: "y"; to: 0; duration: 300; easing.type: Easing.OutCubic }
            }
        }
        Connections {
            target: view
            function onCurrentChanged() { if (!view.sticker && !view.interlude) rideIn.restart(); }
            function onInterludeChanged() { if (!view.sticker) rideIn.restart(); }
        }
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: view.pad
        spacing: 4 * view.scaleFactor
        StyledText {
            visible: !view.interlude
            Layout.alignment: Qt.AlignHCenter
            text: view.previous
            font.pixelSize: 15 * view.scaleFactor
            color: Qt.alpha(view.ink, 0.75)
        }
        // the note, in the place of the words
        Item {
            visible: view.interlude
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: 80 * view.scaleFactor
            implicitHeight: 84 * view.scaleFactor
            MaterialSymbol {
                anchors.centerIn: parent
                text: "music_note"
                fill: 1
                iconSize: 46 * view.scaleFactor
                color: view.ink
            }
        }
        Item {
            id: rideLine
            visible: !view.interlude
            Layout.alignment: Qt.AlignHCenter
            implicitWidth: rideBase.implicitWidth
            implicitHeight: rideBase.implicitHeight
            // not sung yet: the text colour, see-through, with a thin halo of the other tone
            StyledText {
                id: rideBase
                text: view.current
                font.family: Appearance.font.family.expressive
                font.pixelSize: 34 * view.scaleFactor
                font.weight: Font.DemiBold
                color: Qt.alpha(view.ink, view.bright ? 0.5 : 0.55)
                style: Text.Outline
                styleColor: view.halo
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
                        GradientStop { position: 0; color: view.palette[1] }
                        GradientStop { position: 1; color: view.palette[0] }
                    }
                }
            }
        }
        StyledText {
            visible: view.showNext && view.next.length > 0 && !view.interlude
            Layout.alignment: Qt.AlignHCenter
            text: view.next
            font.pixelSize: 15 * view.scaleFactor
            color: Qt.alpha(view.ink, 0.65)
        }
    }

    // ---- sticker
    ColumnLayout {
        id: stickerCol
        visible: view.sticker
        anchors.left: parent.left
        anchors.leftMargin: view.padX
        anchors.bottom: parent.bottom
        anchors.bottomMargin: view.pad
        spacing: 10 * view.scaleFactor
        Rectangle {
            visible: view.showNext && view.next.length > 0 && !view.interlude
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
            implicitWidth: view.interlude ? 84 * view.scaleFactor : stickerText.implicitWidth + 36 * view.scaleFactor
            implicitHeight: stickerText.implicitHeight + 22 * view.scaleFactor
            // the box grows or shrinks to the new line (or to the note) instead of jumping
            Behavior on implicitWidth { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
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
                // dark, with the first colour's hue: white words read on it over any wallpaper
                color: Qt.hsla(view.palette[0].hslHue, Math.max(0.5, view.palette[0].hslSaturation), 0.3, 1)
                border.width: 3 * view.scaleFactor
                border.color: "white"
            }
            // what is on the sticker, cut to the box while it changes size, fading in
            Item {
                id: stickerContent
                anchors.fill: parent
                clip: true
                MaterialSymbol {
                    visible: view.interlude
                    anchors.horizontalCenter: parent.horizontalCenter
                    anchors.verticalCenter: parent.verticalCenter
                    text: "music_note"
                    fill: 1
                    iconSize: 34 * view.scaleFactor
                    color: "white"
                }
                StyledText {
                    id: stickerText
                    visible: !view.interlude
                    anchors.centerIn: parent
                    text: view.current.toUpperCase()
                    font.family: Appearance.font.family.expressive
                    font.pixelSize: 30 * view.scaleFactor
                    font.weight: Font.Bold
                    color: Qt.rgba(1, 1, 1, 0.42)
                }
                Item {
                    visible: !view.interlude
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
            }
            // each new line (and the note) lands with a little bounce, its words fading in
            NumberAnimation on scale { id: pop; from: 0.86; to: 1; duration: 280; easing.type: Easing.OutBack; easing.overshoot: 2.2 }
            SequentialAnimation {
                id: contentIn
                PropertyAction { target: stickerContent; property: "opacity"; value: 0 }
                PauseAnimation { duration: 70 }
                NumberAnimation { target: stickerContent; property: "opacity"; to: 1; duration: 200; easing.type: Easing.OutCubic }
            }
            Connections {
                target: view
                function onCurrentChanged() { if (view.sticker && !view.interlude) { pop.restart(); contentIn.restart(); } }
                function onInterludeChanged() { if (view.sticker) { pop.restart(); contentIn.restart(); } }
            }
        }
    }
}
