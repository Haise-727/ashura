pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Widgets

// Ashura: a small look at what comes next, in the music bar: up to five rows with
// the time each song starts and when the music ends. A click plays a song now,
// the cross takes it out (our own queue only). The clock button opens the queue
// on a clock in the full player, where songs are dragged into order.
Item {
    id: root
    property real rowHeight: 40
    property int rows: 5
    signal openClock

    readonly property var songs: PlayQueue.upcoming
    implicitHeight: head.height + 4 + (songs.length > 0 ? Math.min(songs.length, rows) * rowHeight : rowHeight)

    property real remaining: 0   // seconds left of the song playing
    property double nowMs: Date.now()
    function tick() {
        const p = MprisController.activePlayer;
        root.nowMs = Date.now();
        root.remaining = MprisController.timesKnown(p) ? Math.max(0, p.length - p.position) : -1;
    }
    onVisibleChanged: if (visible) Qt.callLater(root.tick)
    Component.onCompleted: root.tick()
    Timer { interval: 1000; repeat: true; running: root.visible; onTriggered: root.tick() }
    // when each song starts; "" once a length before it is not known
    readonly property var starts: {
        const out = [];
        let t = root.remaining < 0 ? -1 : root.nowMs + root.remaining * 1000;
        for (const s of root.songs) {
            out.push(t);
            t = t < 0 || !(s.dur > 0) ? -1 : t + s.dur * 1000;
        }
        out.push(t);     // the end
        return out;
    }
    function clock(ms) { return Qt.formatDateTime(new Date(ms), AshuraSettings.clock24h ? "HH:mm" : "h:mm ap"); }

    RowLayout {
        id: head
        width: parent.width
        height: 30
        spacing: 8
        StyledText {
            text: Translation.tr("Up next")
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            animateChange: false
            elide: Text.ElideRight
            text: PlayQueue.kind === "spotify" ? Translation.tr("Spotify's queue, read only")
                : root.songs.length > 0 && root.starts[root.songs.length] > 0 ? Translation.tr("Music ends at %1").arg(root.clock(root.starts[root.songs.length])) : ""
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
        RippleButton {
            visible: PlayQueue.kind === "ours" && root.songs.length > 0
            implicitHeight: 26
            implicitWidth: clockRow.implicitWidth + 20
            buttonRadius: 13
            colBackground: Appearance.colors.colLayer2
            colBackgroundHover: Appearance.colors.colLayer2Hover
            onClicked: root.openClock()
            contentItem: Item {
                Row {
                    id: clockRow
                    anchors.centerIn: parent
                    spacing: 4
                    MaterialSymbol { text: "schedule"; iconSize: 15; color: Appearance.colors.colOnLayer2; anchors.verticalCenter: parent.verticalCenter }
                    StyledText { text: Translation.tr("On a clock"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer2 }
                }
            }
            StyledToolTip { text: Translation.tr("Drag songs into order in the full player") }
        }
    }

    StyledText {
        visible: root.songs.length === 0
        anchors { top: head.bottom; topMargin: 4; left: parent.left; right: parent.right }
        height: root.rowHeight
        verticalAlignment: Text.AlignVCenter
        elide: Text.ElideRight
        text: PlayQueue.kind === "none" ? Translation.tr("This player does not share its queue")
            : Translation.tr("Nothing comes after this song")
        font.pixelSize: Appearance.font.pixelSize.small
        color: Appearance.colors.colSubtext
    }

    ListView {
        id: list
        anchors { top: head.bottom; topMargin: 4; left: parent.left; right: parent.right; bottom: parent.bottom }
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.songs.length
        delegate: Rectangle {
            id: row
            required property int index
            readonly property var song: root.songs[index]
            width: ListView.view.width
            height: root.rowHeight
            radius: Appearance.rounding.small
            color: rowHover.hovered ? Appearance.colors.colLayer1Hover : "transparent"
            HoverHandler { id: rowHover }
            MouseArea {
                anchors.fill: parent
                enabled: PlayQueue.kind === "ours"
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: PlayQueue.jump(row.song.index)
            }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 4
                anchors.rightMargin: 4
                spacing: 10
                ClippingRectangle {
                    implicitWidth: 32; implicitHeight: 32
                    radius: Appearance.rounding.verysmall
                    color: Appearance.colors.colSecondaryContainer
                    MaterialSymbol { anchors.centerIn: parent; visible: art.status !== Image.Ready; text: "music_note"; iconSize: 17; color: Appearance.colors.colOnSecondaryContainer }
                    Image { id: art; anchors.fill: parent; source: row.song?.art ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 64 }
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    animateChange: false
                    text: StringUtils.cleanMusicTitle(row.song?.title ?? "") + (row.song?.sub ? `  ·  ${row.song.sub}` : "")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer0
                }
                StyledText {
                    animateChange: false
                    text: root.starts[row.index] > 0 ? root.clock(root.starts[row.index]) : ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: Appearance.font.family.numbers
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.preferredWidth: 40
                    horizontalAlignment: Text.AlignRight
                    animateChange: false
                    text: row.song?.dur > 0 ? StringUtils.friendlyTimeForSeconds(row.song.dur) : ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.family: Appearance.font.family.numbers
                    color: Appearance.colors.colSubtext
                }
                RippleButton {
                    visible: PlayQueue.kind === "ours"
                    opacity: rowHover.hovered ? 1 : 0
                    implicitWidth: 26; implicitHeight: 26; buttonRadius: 13
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.colors.colLayer2Hover
                    onClicked: PlayQueue.remove(row.song.index)
                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "close"; iconSize: 15; color: Appearance.colors.colOnLayer0 }
                }
            }
        }
    }
}
