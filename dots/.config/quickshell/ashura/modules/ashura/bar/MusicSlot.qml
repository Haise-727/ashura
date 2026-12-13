import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Services.Mpris
import Quickshell.Hyprland

// The song on the bar, in a fixed slot. The slot is its own capsule and the
// capsule is the progress: it fills from the left in the accent colour as the
// song plays. In the outlined bar the capsule has the pills' outline and fill
// (`pill`); in the line bar it is only a faint capsule.
//
//   the play/pause icon   plays or pauses
//   the text              left: toggles the music bar; middle: play/pause;
//                         right or forward: next; back: previous
//   resting on it         the music bar peeks up (EdgeHovers)
//
// At rest the title (and the artist, if there is room) end in an ellipsis;
// under the pointer a long line slides to show its end. Nothing at all while
// no player is around.
Item {
    id: root
    property real slotWidth: 250
    property bool pill: false            // draw the outlined pill around it
    property bool solid: false           // passed to the pill's fill (BarFill)
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string title: StringUtils.cleanMusicTitle(player?.trackTitle) ?? ""
    readonly property string artist: player?.trackArtist ?? ""
    readonly property real progress: Math.max(0, Math.min(1, (player?.length ?? 0) > 0 ? player.position / player.length : 0))
    visible: player !== null && title.length > 0
    implicitWidth: visible ? slotWidth : 0
    implicitHeight: Appearance.sizes.baseBarHeight

    Timer {
        running: root.visible && root.player?.playbackState === MprisPlaybackState.Playing
        interval: Config.options.resources.updateInterval
        repeat: true
        onTriggered: root.player.positionChanged()
    }

    // The capsule: the same box as the other pills (4 px in from the bar's edges)
    Item {
        id: capsule
        anchors.fill: parent
        anchors.topMargin: 4
        anchors.bottomMargin: 4

        BarFill {
            anchors.fill: parent
            visible: root.pill
            solid: root.solid
            radius: Config.options.bar.cornerStyle === 2 ? 8 : height / 2
            border.width: 1
            border.color: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.65)
        }
        Rectangle {           // the line bar: a faint track instead
            anchors.fill: parent
            visible: !root.pill
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.94)
        }
        // the progress, inside the capsule's outline
        Rectangle {
            x: 1
            y: 1
            height: parent.height - 2
            width: Math.max(height, (parent.width - 2) * root.progress)
            radius: root.pill && Config.options.bar.cornerStyle === 2 ? 7 : height / 2
            color: ColorUtils.transparentize(Appearance.colors.colBarAccent, 0.72)
            opacity: root.progress > 0 ? 1 : 0
            Behavior on width { NumberAnimation { duration: 300 } }
        }
    }

    // Resting on it for a moment brings the music bar up (EdgeHovers).
    Timer {
        running: area.containsMouse || playButton.containsMouse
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

    // Play or pause: a button of its own, above the text's click area.
    MouseArea {
        id: playButton
        anchors { left: parent.left; leftMargin: 6; verticalCenter: parent.verticalCenter }
        width: 26
        height: 26
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.player?.togglePlaying()
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: ColorUtils.transparentize(Appearance.colors.colBarInk, playButton.containsMouse ? 0.88 : 1)
        }
        MaterialSymbol {
            anchors.centerIn: parent
            fill: 1
            text: root.player?.isPlaying ? "pause" : "play_arrow"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colBarInk
        }
    }

    // The text window. It sits on the same line as the text of the other
    // pills (centred in the bar, no offset).
    Item {
        id: window
        anchors { left: playButton.right; leftMargin: 6; right: parent.right; rightMargin: 14; verticalCenter: parent.verticalCenter }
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
}
