pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell.Widgets

// Lyrics on the music edge: a short tab standing on the edge the music bar comes
// up from, with the cover and the line. Pointing at it brings the bar up
// (EdgeHovers), which keeps the line. A small ring counts down a break.
Item {
    id: tab
    property var m: Lyrics
    property string art: ""
    property bool atTop: false                  // hangs from the top edge instead
    readonly property bool live: tab.m.phase === "live"
    readonly property bool waitingWords: tab.m.phase === "count" || tab.m.phase === "gap"
    readonly property bool ending: tab.m.phase === "end"

    implicitWidth: 520
    implicitHeight: 44

    Rectangle {
        id: body
        anchors.fill: parent
        color: Appearance.colors.colLayer0
        topLeftRadius: tab.atTop ? 0 : Appearance.rounding.large
        topRightRadius: tab.atTop ? 0 : Appearance.rounding.large
        bottomLeftRadius: tab.atTop ? Appearance.rounding.large : 0
        bottomRightRadius: tab.atTop ? Appearance.rounding.large : 0
    }
    RoundCorner {
        anchors { right: parent.left; bottom: tab.atTop ? undefined : parent.bottom; top: tab.atTop ? parent.top : undefined }
        implicitSize: Appearance.rounding.screenRounding
        color: Appearance.colors.colLayer0
        corner: tab.atTop ? RoundCorner.CornerEnum.TopRight : RoundCorner.CornerEnum.BottomRight
    }
    RoundCorner {
        anchors { left: parent.right; bottom: tab.atTop ? undefined : parent.bottom; top: tab.atTop ? parent.top : undefined }
        implicitSize: Appearance.rounding.screenRounding
        color: Appearance.colors.colLayer0
        corner: tab.atTop ? RoundCorner.CornerEnum.TopLeft : RoundCorner.CornerEnum.BottomLeft
    }
    // the chorus: an accent line round the free edges
    Rectangle {
        anchors.fill: parent
        anchors.bottomMargin: tab.atTop ? 0 : -3
        anchors.topMargin: tab.atTop ? -3 : 0
        color: "transparent"
        border.width: 2
        border.color: Appearance.colors.colPrimary
        topLeftRadius: body.topLeftRadius
        topRightRadius: body.topRightRadius
        bottomLeftRadius: body.bottomLeftRadius
        bottomRightRadius: body.bottomRightRadius
        opacity: tab.m.inChorus && tab.live ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 350 } }
    }

    // the cover, framed for a moment at a drop
    Rectangle {
        x: 10
        anchors.verticalCenter: parent.verticalCenter
        width: 36
        height: 36
        radius: 9
        color: "transparent"
        border.width: 3
        border.color: Appearance.colors.colPrimary
        opacity: tab.m.dropGlow > 0 ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: 350 } }
    }
    ClippingRectangle {
        x: 14
        anchors.verticalCenter: parent.verticalCenter
        width: 28
        height: 28
        radius: 6
        color: Appearance.colors.colLayer2
        MaterialSymbol {
            anchors.centerIn: parent
            visible: tab.art === ""
            text: "music_note"
            iconSize: 18
            color: Appearance.colors.colSubtext
        }
        Image {
            anchors.fill: parent
            source: tab.art
            sourceSize: Qt.size(96, 96)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
        }
    }

    SlidingLine {
        anchors { left: parent.left; right: parent.right; leftMargin: 58; rightMargin: 52; top: parent.top; bottom: parent.bottom }
        text: tab.live || tab.ending ? tab.m.current : tab.m.phase === "count" ? tab.m.waiting : ""
        progress: tab.live ? tab.m.sung : tab.ending ? 1 : 0
        leaving: tab.ending ? tab.m.over : -1
        pixelSize: 16
        centred: false
        full: Appearance.colors.colOnLayer0
        pale: Appearance.colors.colSubtext
        opacity: tab.m.playing ? 1 : 0.55
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }
    SongStamp {
        anchors { left: parent.left; leftMargin: 58; verticalCenter: parent.verticalCenter }
        m: tab.m
        framed: false
        ink: Appearance.colors.colOnLayer0
    }

    CircularProgress {
        anchors { right: parent.right; rightMargin: 16; verticalCenter: parent.verticalCenter }
        implicitSize: 20
        lineWidth: 3
        gapAngle: 0
        enableAnimation: false
        value: tab.m.gapLeft
        colPrimary: Appearance.colors.colPrimary
        colSecondary: Appearance.colors.colLayer2
        visible: tab.waitingWords
    }
}
