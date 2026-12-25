pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// The outline line: one line at the bottom of an empty desktop, its words outlines
// that turn solid as they are sung, the next one small below. A thin rule under the
// words counts in, shows a break running out, and stays through a chorus. At the
// end the words leave one by one and the song is named.
Item {
    id: view
    property var m: Lyrics                      // what to show (the Settings preview makes one up)
    property real scaleFactor: 1
    property real maxWidth: 1200
    property bool showNext: AshuraSettings.lyricsShowNext
    // outlines and the rule in the wallpaper's colour; the filled words near black
    // or near white, whichever reads on what is behind them. Over windows that is
    // the theme's ground, not the wallpaper.
    property bool onWindows: false
    readonly property bool brightGround: view.onWindows ? !Appearance.m3colors.darkmode : VisualizerPalette.onBright
    readonly property bool brightBehind: view.onWindows ? !Appearance.m3colors.darkmode : VisualizerPalette.wordsOnBright
    readonly property color accent: VisualizerPalette.tone(Appearance.colors.colPrimary, 0, view.brightGround)
    readonly property color ink: VisualizerPalette.tone(Appearance.colors.colPrimary, 0.16, view.brightBehind)
    readonly property color under: view.brightBehind ? Qt.rgba(1, 1, 1, 0.55) : Qt.rgba(0, 0, 0, 0.55)
    readonly property bool live: view.m.phase === "live"
    readonly property bool counting: view.m.phase === "count"
    readonly property bool ending: view.m.phase === "end"
    // the words on show: the line being sung, the one about to be, or the last one leaving
    readonly property string line: view.live || view.ending ? view.m.current : view.counting ? view.m.waiting : ""

    implicitWidth: view.maxWidth
    implicitHeight: words.height + 34 * view.scaleFactor + nextText.height
    // how wide the words themselves are (the item is as wide as they may ever get)
    readonly property real inkWidth: Math.max(text.implicitWidth, nextText.width, 200 * view.scaleFactor)
    opacity: view.m.playing ? 1 : 0.5
    Behavior on opacity { NumberAnimation { duration: 300 } }
    Item {
        id: words
        anchors { bottom: rule.top; bottomMargin: 4 * view.scaleFactor; horizontalCenter: parent.horizontalCenter }
        width: parent.width
        height: Math.max(text.implicitHeight, 40 * view.scaleFactor)
        FillText {
            id: text
            anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
            text: view.line
            progress: view.live ? view.m.sung : view.ending ? 1 : 0
            leaving: view.ending ? view.m.over : -1
            hollow: true
            full: view.ink
            outline: view.accent
            under: view.under
            pixelSize: 32 * view.scaleFactor
            maxWidth: view.maxWidth
            // waiting words stand back a little
            opacity: view.counting ? 0.85 : 1
            onTextChanged: arrive.restart()
        }
        NumberAnimation { id: arrive; target: words; property: "opacity"; from: 0; to: 1; duration: 220; easing.type: Easing.OutCubic }
    }

    Rectangle {
        id: rule
        anchors { bottom: nextText.top; bottomMargin: 8 * view.scaleFactor; horizontalCenter: parent.horizontalCenter }
        height: 3 * view.scaleFactor
        radius: height / 2
        color: view.accent
        // a beat drop: drawn once across, then gone
        readonly property bool dropping: !view.live && view.m.dropGlow > 0
        opacity: rule.dropping ? Math.min(1, view.m.dropGlow * 2) : 1
        // a break running out, over its whole length, or the chorus
        readonly property real share: rule.dropping ? Math.min(1, (1 - view.m.dropGlow) * 3)
            : view.live ? (view.m.inChorus ? 1 : 0)
            : view.ending ? 0
            : view.m.gapLeft
        width: 200 * view.scaleFactor * Math.max(0, share)
        Behavior on width { enabled: view.live; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    }

    StyledText {
        id: nextText
        anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
        width: Math.min(implicitWidth, view.maxWidth)
        height: 20 * view.scaleFactor
        elide: Text.ElideRight
        text: view.showNext && view.live ? view.m.next : " "
        font.pixelSize: 15 * view.scaleFactor
        color: Qt.alpha(view.ink, 0.9)
        style: Text.Raised
        styleColor: view.under
    }

    SongStamp {
        anchors { horizontalCenter: parent.horizontalCenter; bottom: words.bottom }
        ink: view.ink
        scaleFactor: view.scaleFactor
        m: view.m
    }
}
