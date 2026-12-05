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

    // Visualizers: soft spectrum bars rising behind the content, and the
    // cover breathing with the bass. They read the shared cava only while
    // the bar is up and something plays.
    Binding { target: CavaFeed; property: "wantMusic"; value: root.visible && root.hasPlayer }
    Row {
        id: spectrum
        anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 14; rightMargin: 14 }
        height: parent.height - 10
        z: -2
        spacing: 3
        readonly property int count: 64
        readonly property real barWidth: (width - spacing * (count - 1)) / count
        visible: root.hasPlayer && CavaFeed.running
        Repeater {
            model: spectrum.count
            delegate: Item {
                required property int index
                width: spectrum.barWidth
                height: spectrum.height
                // mirrored: bass in the middle, highs at both ends
                readonly property int src: Math.round(Math.abs((index / (spectrum.count - 1)) * 2 - 1) * 28)
                readonly property real level: Math.min(1, (CavaFeed.points[src] ?? 0) / CavaFeed.peak)
                Rectangle {
                    anchors.bottom: parent.bottom
                    width: parent.width
                    height: Math.max(2, parent.height * parent.level * 0.85)
                    radius: width / 2
                    color: Appearance.colors.colPrimary
                    opacity: 0.16 + parent.level * 0.14
                    Behavior on height { NumberAnimation { duration: 80 } }
                }
            }
        }
    }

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
            }
        }
    }

    // The position only updates when asked; ask while the bar is up.
    Timer {
        interval: 500; repeat: true
        running: root.visible && (root.player?.isPlaying ?? false)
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
                scale: 1 + (root.player?.isPlaying ? CavaFeed.bass * 0.08 : 0)   // breathes with the bass
                Behavior on scale { NumberAnimation { duration: 90 } }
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
                text: StringUtils.friendlyTimeForSeconds(root.player?.position ?? 0)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colSubtext
            }
            StyledSlider {
                Layout.fillWidth: true
                configuration: StyledSlider.Configuration.XS
                enabled: root.player?.canSeek ?? false
                from: 0
                to: 1
                value: (root.player?.length ?? 0) > 0 ? (root.player.position / root.player.length) : 0
                tooltipContent: StringUtils.friendlyTimeForSeconds(value * (root.player?.length ?? 0))
                onMoved: if (root.player?.canSeek) root.player.position = value * root.player.length
            }
            StyledText {
                text: StringUtils.friendlyTimeForSeconds(root.player?.length ?? 0)
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: Appearance.colors.colSubtext
            }
        }
    }
}
