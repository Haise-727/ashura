import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.Mpris

// Ashura: the music bar that rises from the bottom edge (EdgeHovers): cover,
// title and artist, what plays next (Spotify, through MusicExtras), a heart,
// shuffle / previous / play-pause / next / repeat, and a progress bar you can
// drag to seek. Scroll on the bar to seek 5 s; Ctrl+scroll for the volume
// (Super+scroll belongs to the workspaces).
Item {
    id: root
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool hasPlayer: root.player !== null
    implicitWidth: 760
    implicitHeight: root.hasPlayer ? 116 : 64

    // The heart and the next song are asked for only while the bar is up.
    onVisibleChanged: MusicExtras.wanted = root.visible
    Component.onCompleted: MusicExtras.wanted = root.visible

    // The bar sits over the bottom edge while it is up, so a click on its
    // empty space (anything but a button or the progress bar) opens the full
    // player, the same as a click on the edge itself.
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
            } else if (root.player?.canSeek) {
                root.player.position = Math.max(0, Math.min(root.player.length, root.player.position + (up ? 5 : -5)));
                root.player.positionChanged();
            }
        }
    }

    // The position only updates when asked; ask while the bar is up, paused
    // or not (a seek while paused must show too).
    Timer {
        interval: 500; repeat: true
        running: root.visible && root.player !== null
        onTriggered: root.player?.positionChanged()
    }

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

    ColumnLayout {
        visible: root.hasPlayer
        anchors.fill: parent
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        anchors.topMargin: 14
        anchors.bottomMargin: 12
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 14

            Rectangle {   // cover
                Layout.preferredWidth: 58
                Layout.preferredHeight: 58
                radius: Appearance.rounding.small
                color: Appearance.colors.colSecondaryContainer
                clip: true
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: art.status !== Image.Ready
                    text: "music_note"
                    iconSize: 28
                    color: Appearance.colors.colOnSecondaryContainer
                }
                Image {
                    id: art
                    anchors.fill: parent
                    source: MusicExtras.artFor(root.player)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                }
                // A5: a click on the cover opens the full player
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: GlobalStates.musicPlayerOpen = true
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 1
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 8
                    // A1: where it plays from: green Spotify, red YouTube, blue local
                    Rectangle {
                        implicitWidth: 9; implicitHeight: 9; radius: 5
                        color: MusicExtras.sourceColour(MusicExtras.source)
                        StyledToolTip { extraVisibleCondition: dotHover.hovered; text: MusicExtras.sourceName(MusicExtras.source) }
                        HoverHandler { id: dotHover }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: StringUtils.cleanMusicTitle(root.player?.trackTitle) || Translation.tr("Unknown track")
                        font.pixelSize: Appearance.font.pixelSize.large
                        color: Appearance.colors.colOnLayer0
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: root.player?.trackArtist ?? ""
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                StyledText {   // what plays next, when the player shares it
                    Layout.fillWidth: true
                    visible: MusicExtras.nextTitle !== ""
                    elide: Text.ElideRight
                    text: Translation.tr("Next: %1").arg(MusicExtras.nextArtist !== ""
                        ? `${MusicExtras.nextTitle} · ${MusicExtras.nextArtist}` : MusicExtras.nextTitle)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colPrimary
                }
            }

            // Wallpaper music (PaperMusic): keep this song across wallpapers,
            // how it fades under other sound, and off. Only while it plays.
            Rectangle {
                visible: PaperMusic.playing
                implicitWidth: paperChip.implicitWidth + 8
                implicitHeight: 38
                radius: 19
                color: Appearance.colors.colLayer2
                RowLayout {
                    id: paperChip
                    anchors.centerIn: parent
                    spacing: 0
                    Repeater {
                        model: [
                            { icon: "push_pin", on: PaperMusic.pinned, act: () => PaperMusic.togglePin(),
                              tip: PaperMusic.pinned ? Translation.tr("Kept across wallpapers (click to follow the wallpaper again)") : Translation.tr("Keep this song when the wallpaper changes") },
                            { icon: Config.options.background.music.duck === "silence" ? "volume_off" : Config.options.background.music.duck === "quieter" ? "volume_down" : "volume_up",
                              on: false, act: () => PaperMusic.cycleDuck(),
                              tip: Config.options.background.music.duck === "silence" ? Translation.tr("Other sound fades it to silence (click: quieter)")
                                 : Config.options.background.music.duck === "quieter" ? Translation.tr("Other sound makes it quieter (click: keep playing)")
                                 : Translation.tr("It keeps playing under other sound (click: fade to silence)") },
                            { icon: "music_off", on: false, act: () => PaperMusic.turnOff(),
                              tip: Translation.tr("Turn wallpaper music off (Settings, Wallpaper music turns it on)") }
                        ]
                        delegate: RippleButton {
                            required property var modelData
                            implicitWidth: 32; implicitHeight: 32
                            buttonRadius: 16
                            colBackground: "transparent"
                            colBackgroundHover: Appearance.colors.colLayer1Hover
                            onClicked: modelData.act()
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: modelData.icon
                                fill: modelData.on ? 1 : 0
                                iconSize: Appearance.font.pixelSize.larger
                                color: modelData.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                            }
                            StyledToolTip { text: modelData.tip }
                        }
                    }
                }
            }

            // Auto-resume (AutoPause): whether music paused for a video comes
            // back when it ends. Accent while a song is waiting to come back;
            // crossed out when it is off. A click only flips it.
            RippleButton {
                visible: Config.options.media.priorityPause
                implicitWidth: 38; implicitHeight: 38
                buttonRadius: 19
                colBackground: "transparent"
                colBackgroundHover: Appearance.colors.colLayer1Hover
                onClicked: AutoPause.toggleAutoResume()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: AutoPause.autoResume ? "resume" : "play_disabled"
                    fill: AutoPause.resumePending ? 1 : 0
                    iconSize: Appearance.font.pixelSize.huge
                    color: AutoPause.resumePending ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                }
                StyledToolTip {
                    text: !AutoPause.autoResume ? Translation.tr("Music paused by a video stays paused (click: resume it again)")
                        : AutoPause.resumePending ? Translation.tr("A song comes back when this sound ends (click: keep it paused)")
                        : Translation.tr("Music paused by a video comes back when it ends (click: keep it paused)")
                }
            }

            // Like: the Spotify library for Spotify songs (when signed in),
            // Ashura's own list for everything else.
            RippleButton {
                implicitWidth: 38; implicitHeight: 38
                buttonRadius: 19
                colBackground: "transparent"
                colBackgroundHover: Appearance.colors.colLayer1Hover
                onClicked: MusicExtras.toggleLike()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "favorite"
                    fill: MusicExtras.liked ? 1 : 0
                    iconSize: Appearance.font.pixelSize.huge
                    color: MusicExtras.liked ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
                }
                StyledToolTip { text: MusicExtras.useSpotifyLibrary ? Translation.tr("Like on Spotify") : Translation.tr("Like (kept in Ashura)") }
            }

            RowLayout {
                spacing: 4
                // Shuffle, only when the player supports it.
                RippleButton {
                    visible: MprisController.shuffleSupported
                    implicitWidth: 32; implicitHeight: 32
                    buttonRadius: 16
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.colors.colLayer1Hover
                    onClicked: MprisController.setShuffle(!MprisController.hasShuffle)
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        text: "shuffle"
                        iconSize: Appearance.font.pixelSize.larger
                        color: MprisController.hasShuffle ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                }
                Repeater {
                    model: [
                        { icon: "skip_previous", big: false, act: () => root.player?.previous() },
                        { icon: (root.player?.isPlaying ?? false) ? "pause" : "play_arrow", big: true, act: () => root.player?.togglePlaying() },
                        { icon: "skip_next", big: false, act: () => root.player?.next() }
                    ]
                    delegate: RippleButton {
                        required property var modelData
                        implicitWidth: modelData.big ? 48 : 38
                        implicitHeight: modelData.big ? 48 : 38
                        buttonRadius: modelData.big ? Appearance.rounding.normal : 19
                        colBackground: modelData.big ? Appearance.colors.colPrimary : "transparent"
                        colBackgroundHover: modelData.big ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer1Hover
                        onClicked: modelData.act()
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            // the play glyph sits 2 px left of centre at this size; measured, +2 centres it
                            anchors.horizontalCenterOffset: modelData.icon === "play_arrow" ? 2 : 0
                            text: modelData.icon
                            fill: 1
                            iconSize: modelData.big ? 28 : Appearance.font.pixelSize.huge
                            color: modelData.big ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                        }
                    }
                }
                // Repeat: off, the whole list, this song.
                RippleButton {
                    visible: MprisController.loopSupported
                    implicitWidth: 32; implicitHeight: 32
                    buttonRadius: 16
                    colBackground: "transparent"
                    colBackgroundHover: Appearance.colors.colLayer1Hover
                    onClicked: MprisController.setLoopState(MprisController.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                        : MprisController.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        text: MprisController.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                        iconSize: Appearance.font.pixelSize.larger
                        color: MprisController.loopState === MprisLoopState.None ? Appearance.colors.colSubtext : Appearance.colors.colPrimary
                    }
                }
            }

            // A5: open the full player
            RippleButton {
                implicitWidth: 34; implicitHeight: 34
                buttonRadius: 17
                colBackground: "transparent"
                colBackgroundHover: Appearance.colors.colLayer1Hover
                onClicked: GlobalStates.musicPlayerOpen = true
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "open_in_full"
                    iconSize: Appearance.font.pixelSize.larger
                    color: Appearance.colors.colOnLayer0
                }
                StyledToolTip { text: Translation.tr("Open the full player") }
            }
        }

        RowLayout {   // progress
            Layout.fillWidth: true
            spacing: 10
            StyledText {
                visible: MprisController.timesKnown(root.player)
                // while you drag: where you would land
                text: StringUtils.friendlyTimeForSeconds(seekSlider.pressed ? seekSlider.value * (root.player?.length ?? 0) : (root.player?.position ?? 0))
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colSubtext
            }
            StyledSlider {
                id: seekSlider
                Layout.fillWidth: true
                configuration: StyledSlider.Configuration.XS
                enabled: (root.player?.canSeek ?? false) && MprisController.timesKnown(root.player)
                from: 0
                to: 1
                // Follows the song unless you are holding it. (A plain `value:`
                // binding is replaced by the first drag, and the slider then
                // never followed the song again.)
                Binding on value {
                    when: !seekSlider.pressed
                    value: MprisController.timesKnown(root.player) ? Math.min(1, root.player.position / root.player.length) : 0
                    restoreMode: Binding.RestoreNone
                }
                tooltipContent: StringUtils.friendlyTimeForSeconds(value * (root.player?.length ?? 0))
                // One seek when you let go, not one per pixel of the drag.
                onPressedChanged: if (!pressed && root.player?.canSeek) {
                    root.player.position = value * root.player.length;
                    root.player.positionChanged();
                }
            }
            StyledText {
                visible: MprisController.timesKnown(root.player)
                text: StringUtils.friendlyTimeForSeconds(root.player?.length ?? 0)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colSubtext
            }
        }
    }
}
