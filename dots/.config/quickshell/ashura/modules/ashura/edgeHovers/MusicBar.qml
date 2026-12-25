pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ashura.music
import qs.modules.ashura.lyrics
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

// Ashura: the music bar that rises from the bottom edge (EdgeHovers). The song
// before, this one and the one after as covers (the side ones are previous and
// next), the title as the progress bar, and play. Below: where it plays from, the
// queue, like, shuffle, repeat and the rest. The queue button opens a small list
// of what comes next, on the side away from the edge. Scroll to seek 5 s;
// Ctrl+scroll for the volume (Super+scroll belongs to the workspaces). With
// lyrics on the music edge, the line stands above the covers, where the tab had it.
Item {
    id: root
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool hasPlayer: root.player !== null
    readonly property bool atTop: Config.options.bar.bottom
    property bool shown: false          // up on screen (EdgeHovers)
    property bool queueOpen: false
    readonly property real mainHeight: 132
    readonly property bool lyricRow: root.hasPlayer && Lyrics.desktopStyle === "edge" && Lyrics.desktopEnabled
        && Lyrics.status === "found" && Lyrics.synced
    readonly property real lyricHeight: root.lyricRow ? 34 : 0
    implicitWidth: 820
    implicitHeight: !root.hasPlayer ? 64 : root.mainHeight + root.lyricHeight + (root.queueOpen ? peek.implicitHeight + 8 : 0)
    Behavior on implicitHeight {
        enabled: root.shown
        NumberAnimation { duration: 220; easing.type: Easing.OutCubic }
    }

    // The heart, the next song and the queue are asked for only while the bar is up.
    Binding { target: MusicExtras; property: "wanted"; value: true; when: root.shown }
    Binding { target: PlayQueue; property: "wantBar"; value: root.shown }
    // the list folds away once the bar is out of sight
    onShownChanged: if (!shown) foldAway.restart(); else foldAway.stop()
    Timer { id: foldAway; interval: 300; onTriggered: root.queueOpen = false }

    // The bar sits over the bottom edge while it is up, so a click on its
    // empty space (anything but a button or the title) opens the full player,
    // the same as a click on the edge itself.
    MouseArea {
        anchors.fill: parent
        z: -1
        cursorShape: Qt.PointingHandCursor
        onClicked: GlobalStates.musicPlayerOpen = true
    }

    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            const up = event.angleDelta.y > 0 || event.pixelDelta.y > 0;
            if (event.modifiers & Qt.ControlModifier) {
                const a = Audio.sink?.audio;
                if (a) a.volume = Math.max(0, Math.min(2, a.volume + (up ? 0.05 : -0.05)));
            } else {
                title.seek(title.position + (up ? 5 : -5));
            }
        }
    }

    HoverHandler { id: barHover }

    RowLayout {
        visible: !root.hasPlayer
        anchors.centerIn: parent
        spacing: 8
        MaterialSymbol { text: "music_off"; iconSize: Appearance.font.pixelSize.huge; color: Appearance.colors.colSubtext }
        StyledText { text: Translation.tr("Nothing playing"); color: Appearance.colors.colSubtext }
        RippleButton {
            implicitHeight: 32
            implicitWidth: pickText.implicitWidth + 24
            buttonRadius: 16
            colBackground: Appearance.colors.colLayer2
            onClicked: GlobalStates.musicPlayerOpen = true
            contentItem: StyledText { id: pickText; anchors.centerIn: parent; text: Translation.tr("Pick something"); color: Appearance.colors.colOnLayer2 }
        }
    }

    // A small quiet button of the row under the title
    component Small: RippleButton {
        id: small
        property string symbol
        property bool on: false
        property bool filled: false
        property string tip
        implicitWidth: 40
        implicitHeight: 40
        buttonRadius: 20
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer1Hover
        contentItem: MaterialSymbol {
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            text: small.symbol
            fill: small.filled ? 1 : 0
            iconSize: 25
            color: small.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
        }
        StyledToolTip { text: small.tip }
    }

    // What comes next, above the bar (below it when the bar hangs from the top).
    // Cut to the space the bar has grown by, so it slides into view with it.
    Item {
        x: 16
        width: root.width - 32
        y: root.atTop ? root.mainHeight + root.lyricHeight : 0
        height: Math.max(0, root.height - root.mainHeight - root.lyricHeight)
        clip: true
        visible: root.hasPlayer && height > 0
        QueuePeek {
            id: peek
            width: parent.width
            y: root.atTop ? 0 : parent.height - implicitHeight - 4
            onOpenClock: {
                AshuraSettings.queueClock = true;
                GlobalStates.musicPlayerOpen = true;
            }
        }
    }

    SlidingLine {
        visible: root.lyricRow
        x: 16
        width: root.width - 32
        height: 28
        y: root.atTop ? root.mainHeight : root.height - root.mainHeight - height
        text: Lyrics.phase === "live" || Lyrics.phase === "end" ? Lyrics.current : Lyrics.phase === "count" ? Lyrics.waiting : ""
        progress: Lyrics.phase === "live" ? Lyrics.sung : Lyrics.phase === "end" ? 1 : 0
        leaving: Lyrics.phase === "end" ? Lyrics.over : -1
        pixelSize: 16
        full: Appearance.colors.colOnLayer0
        pale: Appearance.colors.colSubtext
    }

    Item {
        visible: root.hasPlayer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: root.atTop ? parent.top : undefined
        anchors.bottom: root.atTop ? undefined : parent.bottom
        anchors.leftMargin: 16
        anchors.rightMargin: 16
        height: root.mainHeight

        RowLayout {
            id: songRow
            anchors { left: parent.left; right: parent.right; top: parent.top; topMargin: 12 }
            height: 64
            spacing: 12

            TripleCovers {
                big: 64
                small: 46
                last: PlayQueue.last
                now: PlayQueue.now
                next: PlayQueue.next
                hovering: barHover.hovered
                onLastClicked: PlayQueue.previous()
                onNextClicked: MprisController.next()
                onNowClicked: GlobalStates.musicPlayerOpen = true
            }
            TitleSlider {
                id: title
                Layout.fillWidth: true
                Layout.preferredHeight: 64
                titleSize: 26
                live: root.shown
                tipBelow: root.atTop && !root.queueOpen
                player: root.player
                title: StringUtils.cleanMusicTitle(root.player?.trackTitle) || Translation.tr("Unknown track")
                subtitle: MusicExtras.artistFor(root.player)
            }
            RippleButton {
                Layout.preferredWidth: 64
                Layout.preferredHeight: 64
                buttonRadius: Appearance.rounding.normal
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                onClicked: root.player?.togglePlaying()
                contentItem: MaterialSymbol {
                    readonly property bool playing: root.player?.isPlaying ?? false
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    // the play glyph sits 2 px left of centre at this size
                    leftPadding: playing ? 0 : 4
                    text: playing ? "pause" : "play_arrow"
                    fill: 1
                    iconSize: 32
                    color: Appearance.colors.colOnPrimary
                }
            }
        }

        RowLayout {
            anchors { left: parent.left; right: parent.right; top: songRow.bottom; topMargin: 8 }
            height: 40
            spacing: 2

            // A1: where it plays from
            SourceIcon {
                Layout.leftMargin: 4
                Layout.rightMargin: 6
                source: MusicExtras.source
                size: 18
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: MusicExtras.sourceName(MusicExtras.source)
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colSubtext
            }

            // Wallpaper music (PaperMusic): keep this song across wallpapers,
            // how it fades under other sound, and off. Only while it plays.
            Rectangle {
                visible: PaperMusic.playing
                Layout.rightMargin: 6
                implicitWidth: paperChip.implicitWidth + 8
                implicitHeight: 40
                radius: 20
                color: Appearance.colors.colLayer2
                RowLayout {
                    id: paperChip
                    anchors.centerIn: parent
                    spacing: 0
                    Small {
                        symbol: "push_pin"; on: PaperMusic.pinned; filled: PaperMusic.pinned
                        onClicked: PaperMusic.togglePin()
                        tip: PaperMusic.pinned ? Translation.tr("Kept across wallpapers (click to follow the wallpaper again)") : Translation.tr("Keep this song when the wallpaper changes")
                    }
                    Small {
                        symbol: Config.options.background.music.duck === "silence" ? "volume_off" : Config.options.background.music.duck === "quieter" ? "volume_down" : "volume_up"
                        onClicked: PaperMusic.cycleDuck()
                        tip: Config.options.background.music.duck === "silence" ? Translation.tr("Other sound fades it to silence (click: quieter)")
                            : Config.options.background.music.duck === "quieter" ? Translation.tr("Other sound makes it quieter (click: keep playing)")
                            : Translation.tr("It keeps playing under other sound (click: fade to silence)")
                    }
                    Small {
                        symbol: "music_off"
                        onClicked: PaperMusic.turnOff()
                        tip: Translation.tr("Turn wallpaper music off (Settings, Wallpaper music turns it on)")
                    }
                }
            }

            Small {
                symbol: "queue_music"; on: root.queueOpen
                onClicked: root.queueOpen = !root.queueOpen
                tip: Translation.tr("What comes next")
            }
            // Auto-resume (AutoPause): whether music paused for a video comes
            // back when it ends. Accent while a song is waiting to come back;
            // crossed out when it is off. A click only flips it.
            Small {
                visible: Config.options.media.priorityPause
                symbol: AutoPause.autoResume ? "resume" : "play_disabled"
                on: AutoPause.resumePending; filled: AutoPause.resumePending
                onClicked: AutoPause.toggleAutoResume()
                tip: !AutoPause.autoResume ? Translation.tr("Music paused by a video stays paused (click: resume it again)")
                    : AutoPause.resumePending ? Translation.tr("A song comes back when this sound ends (click: keep it paused)")
                    : Translation.tr("Music paused by a video comes back when it ends (click: keep it paused)")
            }
            // Like: the Spotify library for Spotify songs (when signed in),
            // Ashura's own list for everything else.
            Small {
                symbol: "favorite"; on: MusicExtras.liked; filled: MusicExtras.liked
                onClicked: MusicExtras.toggleLike()
                tip: MusicExtras.useSpotifyLibrary ? Translation.tr("Like on Spotify") : Translation.tr("Like (kept in Ashura)")
            }
            Small {
                visible: MprisController.shuffleSupported
                symbol: "shuffle"; on: MprisController.hasShuffle
                onClicked: MprisController.setShuffle(!MprisController.hasShuffle)
                tip: Translation.tr("Shuffle")
            }
            // Repeat: off, the whole list, this song.
            Small {
                visible: MprisController.loopSupported
                symbol: MprisController.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                on: MprisController.loopState !== MprisLoopState.None
                onClicked: MprisController.setLoopState(MprisController.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                    : MprisController.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
                tip: Translation.tr("Repeat")
            }
            // A5: open the full player
            Small {
                symbol: "open_in_full"
                onClicked: GlobalStates.musicPlayerOpen = true
                tip: Translation.tr("Open the full player")
            }
        }
    }
}
