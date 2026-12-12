import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Services.Mpris
import Quickshell.Hyprland

// The song on the bar, in a fixed slot: a note, the title and artist, and a
// thin progress line under them in the accent colour. The text stays still
// and slides to show its end only while the pointer is on it. Nothing at all
// while no player is around. Clicks as the classic media pill: left toggles
// the music bar, middle plays or pauses, right and forward skip.
Item {
    id: root
    property real slotWidth: 240
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string title: StringUtils.cleanMusicTitle(player?.trackTitle) ?? ""
    readonly property string artist: player?.trackArtist ?? ""
    visible: player !== null && title.length > 0
    implicitWidth: visible ? slotWidth : 0
    implicitHeight: Appearance.sizes.baseBarHeight

    Timer {
        running: root.visible && root.player?.playbackState === MprisPlaybackState.Playing
        interval: Config.options.resources.updateInterval
        repeat: true
        onTriggered: root.player.positionChanged()
    }

    // Resting on the song for a moment brings the music bar up (EdgeHovers).
    Timer {
        running: area.containsMouse
        interval: 300
        onTriggered: GlobalStates.musicPeekRequests++
    }

    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.MiddleButton | Qt.BackButton | Qt.ForwardButton | Qt.RightButton | Qt.LeftButton
        onPressed: event => {
            if (event.button === Qt.MiddleButton) root.player.togglePlaying();
            else if (event.button === Qt.BackButton) root.player.previous();
            else if (event.button === Qt.ForwardButton || event.button === Qt.RightButton) root.player.next();
            else Hyprland.dispatch(`hl.dsp.global("quickshell:musicBarToggle")`);
        }
    }

    MaterialSymbol {
        id: icon
        anchors { left: parent.left; verticalCenter: parent.verticalCenter }
        fill: 1
        text: root.player?.isPlaying ? "music_note" : "pause"
        iconSize: Appearance.font.pixelSize.larger
        color: Appearance.colors.colBarInk
    }

    // The text window. At rest the title (and the artist, if there is room)
    // end in an ellipsis, never cut mid letter; under the pointer a long line
    // slides to show its end and back.
    Item {
        id: window
        anchors { left: icon.right; leftMargin: 10; right: parent.right; verticalCenter: parent.verticalCenter; verticalCenterOffset: -2 }
        height: titleText.implicitHeight
        clip: true
        readonly property real full: titleText.implicitWidth + (root.artist.length > 0 ? line.spacing + artistText.implicitWidth : 0)
        readonly property real overflow: Math.max(0, full - width)
        readonly property bool sliding: area.containsMouse && overflow > 0
        Row {
            id: line
            spacing: 6
            x: 0
            StyledText {
                id: titleText
                width: window.sliding ? implicitWidth : Math.min(implicitWidth, window.width)
                elide: window.sliding ? Text.ElideNone : Text.ElideRight
                text: root.title
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colBarInk
            }
            StyledText {
                id: artistText
                readonly property real room: window.width - titleText.width - line.spacing
                visible: root.artist.length > 0 && (window.sliding || room > 40)
                width: window.sliding ? implicitWidth : Math.max(0, Math.min(implicitWidth, room))
                elide: window.sliding ? Text.ElideNone : Text.ElideRight
                text: root.artist
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colBarQuiet
            }
            // slide to the end and back while hovered
            SequentialAnimation on x {
                running: window.sliding
                loops: Animation.Infinite
                onRunningChanged: if (!running) line.x = 0
                PauseAnimation { duration: 500 }
                NumberAnimation { to: -window.overflow; duration: Math.max(900, window.overflow * 25); easing.type: Easing.InOutSine }
                PauseAnimation { duration: 700 }
                NumberAnimation { to: 0; duration: Math.max(900, window.overflow * 25); easing.type: Easing.InOutSine }
            }
        }
    }

    // progress
    Rectangle {
        anchors { left: window.left; right: parent.right; bottom: parent.bottom; bottomMargin: 6 }
        height: 2
        radius: 1
        color: Appearance.colors.colBarQuiet
        opacity: 0.4
    }
    Rectangle {
        anchors { left: window.left; bottom: parent.bottom; bottomMargin: 6 }
        width: (parent.width - window.x) * Math.max(0, Math.min(1, (root.player?.length ?? 0) > 0 ? root.player.position / root.player.length : 0))
        height: 2
        radius: 1
        color: Appearance.colors.colBarAccent
    }
}
