pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris

// Ashura: the full music player (F1 "Studio"), opened from the music bar's
// expand button or a click on its cover. It rises from the bottom edge.
//   left    sources: what is playing now (every player, with its source
//           dot), Liked, YouTube, Local files, Spotify
//   middle  the list for that source, with a search field where it helps
//   right   the stage: big cover, title, progress, controls, volume, up next
// YouTube and local files play inside Ashura (scripts/ashura/ashura-play: an
// mpv with no window); Spotify is controlled while its app or a Connect
// device plays, and browsing it needs the Spotify sign-in (ashura-spotify).
Scope {
    id: root
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string playScript: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-play`
    property string source: "playing" // playing, liked, youtube, local, spotify
    property string query: ""
    property var ytResults: []
    property bool ytBusy: false
    property var localFiles: []
    property string pendingTitle: "" // shown while a YouTube song starts

    function close() { GlobalStates.musicPlayerOpen = false; }
    function playYoutube(id, title, thumb) {
        root.pendingTitle = title;
        if (thumb) MusicExtras.rememberArt(title, thumb);
        Quickshell.execDetached([root.playScript, "youtube", id, title]);
        pendingClear.restart();
    }
    function playFile(path) { Quickshell.execDetached([root.playScript, "file", path]); }
    function searchYoutube(q) {
        if (q.trim() === "") return;
        root.ytBusy = true;
        root.ytResults = [];
        ytSearch.buffer = [];
        ytSearch.command = [root.playScript, "search", q];
        ytSearch.running = true;
    }
    // A liked song: find it on YouTube and play the best match
    function playLiked(item) {
        likedSearch.title = `${item.title}`;
        likedSearch.command = [root.playScript, "search", `${item.artist} ${item.title}`];
        likedSearch.running = true;
        root.pendingTitle = item.title;
    }
    function time(s) { return StringUtils.friendlyTimeForSeconds(Math.max(0, s || 0)); }

    Timer { id: pendingClear; interval: 15000; onTriggered: root.pendingTitle = "" }

    Process {
        id: ytSearch
        property var buffer: []
        stdout: SplitParser {
            onRead: line => { try { ytSearch.buffer.push(JSON.parse(line)); } catch (e) {} }
        }
        onExited: { root.ytResults = ytSearch.buffer.slice(); root.ytBusy = false; }
    }
    Process {
        id: likedSearch
        property string title
        property string first: ""
        property string thumb: ""
        stdout: SplitParser {
            onRead: line => { if (likedSearch.first === "") { try { const r = JSON.parse(line); likedSearch.first = r.id; likedSearch.thumb = r.thumb; } catch (e) {} } }
        }
        onRunningChanged: if (running) first = ""
        onExited: if (likedSearch.first !== "") root.playYoutube(likedSearch.first, likedSearch.title, likedSearch.thumb)
    }
    Process {
        id: localScan
        command: ["bash", "-c", "find \"$HOME/Music\" -type f \\( -iname '*.mp3' -o -iname '*.flac' -o -iname '*.m4a' -o -iname '*.opus' -o -iname '*.ogg' -o -iname '*.wav' \\) 2>/dev/null | sort | head -2000"]
        property var buffer: []
        stdout: SplitParser { onRead: line => localScan.buffer.push(line) }
        onRunningChanged: if (running) buffer = []
        onExited: root.localFiles = localScan.buffer.slice()
    }
    onSourceChanged: {
        search.text = ""; // each source starts with an empty search
        if (source === "local" && !localScan.running) localScan.running = true;
    }
    // Ask for the heart and the next song while open
    Connections {
        target: GlobalStates
        function onMusicPlayerOpenChanged() { if (GlobalStates.musicPlayerOpen) MusicExtras.wanted = true; }
    }

    IpcHandler {
        target: "musicPlayer"
        function toggle(): void { GlobalStates.musicPlayerOpen = !GlobalStates.musicPlayerOpen; }
        function open(): void { GlobalStates.musicPlayerOpen = true; }
        function close(): void { GlobalStates.musicPlayerOpen = false; }
    }

    PanelWindow {
        id: win
        visible: GlobalStates.musicPlayerOpen || sheet.y < win.height
        screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { bottom: true; left: true; right: true }
        implicitHeight: 680
        exclusionMode: ExclusionMode.Ignore
        color: "transparent"
        WlrLayershell.namespace: "quickshell:musicPlayer"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: GlobalStates.musicPlayerOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
        mask: Region { item: GlobalStates.musicPlayerOpen ? sheet : null }

        onVisibleChanged: {
            if (GlobalStates.musicPlayerOpen) GlobalFocusGrab.addDismissable(win);
            else GlobalFocusGrab.removeDismissable(win);
        }
        Connections {
            target: GlobalFocusGrab
            function onDismissed() { root.close(); }
        }

        Rectangle {
            id: sheet
            width: Math.min(1260, win.width - 80)
            height: 640
            anchors.horizontalCenter: parent.horizontalCenter
            y: GlobalStates.musicPlayerOpen ? win.height - height : win.height + 10
            Behavior on y { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
            topLeftRadius: Appearance.rounding.verylarge
            topRightRadius: Appearance.rounding.verylarge
            color: Appearance.colors.colLayer0
            border.width: 1
            border.color: Appearance.colors.colLayer0Border
            focus: GlobalStates.musicPlayerOpen
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Escape) { root.close(); event.accepted = true; }
                else if (event.key === Qt.Key_Space && !search.activeFocus) { root.player?.togglePlaying(); event.accepted = true; }
            }

            RowLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 18

                // ---------------- Sources
                ColumnLayout {
                    Layout.preferredWidth: 220
                    Layout.maximumWidth: 220
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    spacing: 4

                    StyledText {
                        Layout.leftMargin: 8
                        Layout.bottomMargin: 6
                        text: Translation.tr("Music")
                        font.pixelSize: Appearance.font.pixelSize.title
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    SourceRow { key: "playing"; symbol: "graphic_eq"; label: Translation.tr("Playing now"); count: MprisController.players.length }
                    SourceRow { key: "liked"; symbol: "favorite"; label: Translation.tr("Liked"); count: MusicExtras.likedSongs.length }
                    SourceRow { key: "youtube"; symbol: "smart_display"; label: "YouTube"; dot: MusicExtras.sourceColour("youtube") }
                    SourceRow { key: "local"; symbol: "folder_open"; label: Translation.tr("Local files"); dot: MusicExtras.sourceColour("local") }
                    SourceRow { key: "spotify"; symbol: "library_music"; label: "Spotify"; dot: MusicExtras.sourceColour("spotify") }
                    Item { Layout.fillHeight: true }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.leftMargin: 8
                        wrapMode: Text.Wrap
                        text: Translation.tr("Space plays or pauses · Esc closes")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }

                // ---------------- The list
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 600
                    Layout.fillHeight: true
                    radius: Appearance.rounding.large
                    color: Appearance.colors.colLayer1

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 14
                        spacing: 10

                        RowLayout {
                            Layout.fillWidth: true
                            spacing: 10
                            StyledText {
                                text: ({ playing: Translation.tr("Playing now"), liked: Translation.tr("Liked songs"), youtube: "YouTube",
                                         local: Translation.tr("Local files"), spotify: "Spotify" })[root.source]
                                font.pixelSize: Appearance.font.pixelSize.larger
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer1
                            }
                            Item { Layout.fillWidth: true }
                            // Search field (YouTube, local, liked)
                            Rectangle {
                                visible: root.source === "youtube" || root.source === "local" || root.source === "liked"
                                Layout.preferredWidth: 300
                                implicitHeight: 38
                                radius: 19
                                color: Appearance.colors.colLayer2
                                border.width: search.activeFocus ? 2 : 0
                                border.color: Appearance.colors.colPrimary
                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 14
                                    anchors.rightMargin: 14
                                    spacing: 8
                                    MaterialSymbol { text: root.ytBusy ? "hourglass_top" : "search"; iconSize: 20; color: Appearance.colors.colSubtext }
                                    TextInput {
                                        id: search
                                        Layout.fillWidth: true
                                        clip: true
                                        font.family: Appearance.font.family.main
                                        font.pixelSize: Appearance.font.pixelSize.normal
                                        color: Appearance.colors.colOnLayer2
                                        onTextChanged: root.query = text
                                        onAccepted: if (root.source === "youtube") root.searchYoutube(text)
                                        Keys.onPressed: event => {
                                            if (event.key === Qt.Key_Escape) {
                                                if (text !== "") { text = ""; event.accepted = true; }
                                                else { root.close(); event.accepted = true; }
                                            }
                                        }
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: search.text === ""
                                            text: root.source === "youtube" ? Translation.tr("Search YouTube, Enter to go") : Translation.tr("Filter")
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                }
                            }
                        }

                        // Playing now: every player
                        ListView {
                            id: list_playing
                            visible: root.source === "playing"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: MprisController.players
                            delegate: SongRow {
                                required property var modelData
                                width: ListView.view.width
                                art: MusicExtras.artFor(modelData)
                                title: StringUtils.cleanMusicTitle(modelData.trackTitle) || Translation.tr("Unknown track")
                                sub: `${MusicExtras.sourceName(MusicExtras.sourceOf(modelData))} · ${modelData.identity ?? ""}${modelData.isPlaying ? " · " + Translation.tr("playing") : ""}`
                                dot: MusicExtras.sourceColour(MusicExtras.sourceOf(modelData))
                                current: modelData === root.player
                                onActivated: MprisController.setActivePlayer(modelData)
                            }
                            Empty { area: list_playing; visible: MprisController.players.length === 0; symbol: "music_off"; text: Translation.tr("Nothing is playing. Pick a song from YouTube or your files.") }
                        }

                        // Liked
                        ListView {
                            id: list_liked
                            visible: root.source === "liked"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: MusicExtras.likedSongs.slice().reverse().filter(it => root.query === "" || `${it.title} ${it.artist}`.toLowerCase().includes(root.query.toLowerCase()))
                            delegate: SongRow {
                                required property var modelData
                                width: ListView.view.width
                                title: modelData.title
                                sub: modelData.artist + (modelData.from ? `  ·  ${Translation.tr("liked from")} ${modelData.from}` : "")
                                symbol: "favorite"
                                current: root.player && modelData.title === root.player.trackTitle
                                hint: Translation.tr("Click to play it from YouTube")
                                onActivated: root.playLiked(modelData)
                            }
                            Empty { area: list_liked; visible: MusicExtras.likedSongs.length === 0; symbol: "favorite"; text: Translation.tr("Songs you heart in the music bar show up here.") }
                        }

                        // YouTube
                        ListView {
                            id: list_youtube
                            visible: root.source === "youtube"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: root.ytResults
                            delegate: SongRow {
                                required property var modelData
                                width: ListView.view.width
                                art: modelData.thumb
                                wideArt: true
                                title: modelData.title
                                sub: `${modelData.channel}  ·  ${root.time(modelData.duration)}`
                                dot: MusicExtras.sourceColour("youtube")
                                current: root.pendingTitle === modelData.title || (root.player?.trackTitle ?? "") === modelData.title
                                onActivated: root.playYoutube(modelData.id, modelData.title, modelData.thumb)
                            }
                            Empty { area: list_youtube;
                                visible: root.ytResults.length === 0
                                symbol: root.ytBusy ? "hourglass_top" : "smart_display"
                                text: root.ytBusy ? Translation.tr("Searching…") : Translation.tr("Type a song and press Enter. It plays here, with no browser.")
                            }
                        }

                        // Local files
                        ListView {
                            id: list_local
                            visible: root.source === "local"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: root.localFiles.filter(f => root.query === "" || f.toLowerCase().includes(root.query.toLowerCase()))
                            delegate: SongRow {
                                required property var modelData
                                width: ListView.view.width
                                readonly property string name: modelData.split("/").pop()
                                title: name.replace(/\.[^.]+$/, "")
                                sub: modelData.replace(/^.*\/Music\//, "Music/").replace("/" + name, "")
                                symbol: "music_note"
                                current: (root.player?.trackTitle ?? "") === title
                                onActivated: root.playFile(modelData)
                            }
                            Empty { area: list_local; visible: root.localFiles.length === 0; symbol: "folder_open"; text: Translation.tr("No music in ~/Music yet. Put mp3, flac, m4a, opus or ogg files there.") }
                        }

                        // Spotify
                        ColumnLayout {
                            visible: root.source === "spotify"
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            spacing: 10
                            InfoCard {
                                symbol: MusicExtras.spotifySignedIn ? "check_circle" : "key"
                                title: MusicExtras.spotifySignedIn ? Translation.tr("Signed in to Spotify") : Translation.tr("Sign in to browse Spotify here")
                                text: MusicExtras.spotifySignedIn
                                    ? Translation.tr("Likes go to your Spotify library and the next song shows in the bar. Play from the Spotify app or any Connect device; the controls here work on it.")
                                    : Translation.tr("1. Make an app at developer.spotify.com (redirect URI http://127.0.0.1:8898/callback).\n2. Put its client id in ~/.config/ashura/spotify.json as {\"client_id\": \"...\"}.\n3. Run: ashura-spotify login\nUntil then, Spotify still plays and is controlled here when its app is open.")
                            }
                            InfoCard {
                                visible: MusicExtras.isSpotify
                                symbol: "queue_music"
                                title: Translation.tr("Up next")
                                text: MusicExtras.nextTitle !== "" ? `${MusicExtras.nextTitle}  ·  ${MusicExtras.nextArtist}` : Translation.tr("Shows after sign-in")
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }

                // ---------------- The stage
                ColumnLayout {
                    Layout.preferredWidth: 340
                    Layout.maximumWidth: 340
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    spacing: 10

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 290
                        implicitHeight: 290
                        radius: Appearance.rounding.large
                        color: Appearance.colors.colSecondaryContainer
                        clip: true
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: stageArt.status !== Image.Ready
                            text: "album"
                            iconSize: 96
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                        Image {
                            id: stageArt
                            anchors.fill: parent
                            source: MusicExtras.artFor(root.player)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        // the source, on the cover
                        Rectangle {
                            visible: root.player !== null
                            anchors { left: parent.left; top: parent.top; margins: 10 }
                            implicitWidth: srcRow.implicitWidth + 16
                            implicitHeight: 26
                            radius: 13
                            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
                            RowLayout {
                                id: srcRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle { width: 9; height: 9; radius: 5; color: MusicExtras.sourceColour(MusicExtras.source) }
                                StyledText { text: MusicExtras.sourceName(MusicExtras.source); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer0 }
                            }
                        }
                    }

                    StyledText {
                        Layout.fillWidth: true
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.player ? (StringUtils.cleanMusicTitle(root.player.trackTitle) || Translation.tr("Unknown track"))
                            : root.pendingTitle !== "" ? root.pendingTitle : Translation.tr("Nothing playing")
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        Layout.topMargin: -8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.pendingTitle !== "" && (root.player?.trackTitle ?? "") !== root.pendingTitle ? Translation.tr("Starting…") : (root.player?.trackArtist ?? "")
                        color: Appearance.colors.colSubtext
                    }

                    // Progress
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        StyledText { text: root.time(root.player?.position); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                        StyledSlider {
                            Layout.fillWidth: true
                            configuration: StyledSlider.Configuration.XS
                            enabled: root.player?.canSeek ?? false
                            from: 0; to: 1
                            value: (root.player?.length ?? 0) > 0 ? root.player.position / root.player.length : 0
                            onMoved: if (root.player?.canSeek) root.player.position = value * root.player.length
                        }
                        StyledText { text: root.time(root.player?.length); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                    }
                    Timer {
                        interval: 500; repeat: true
                        running: GlobalStates.musicPlayerOpen && (root.player?.isPlaying ?? false)
                        onTriggered: root.player?.positionChanged()
                    }

                    // Controls
                    RowLayout {
                        Layout.alignment: Qt.AlignHCenter
                        spacing: 8
                        IconButton {
                            visible: MprisController.shuffleSupported
                            symbol: "shuffle"; on: MprisController.hasShuffle
                            onActivated: MprisController.setShuffle(!MprisController.hasShuffle)
                        }
                        IconButton { symbol: "skip_previous"; size: 44; onActivated: root.player?.previous() }
                        RippleButton {
                            implicitWidth: 64; implicitHeight: 64
                            buttonRadius: Appearance.rounding.large
                            colBackground: Appearance.colors.colPrimary
                            colBackgroundHover: Appearance.colors.colPrimaryHover
                            onClicked: root.player?.togglePlaying()
                            contentItem: MaterialSymbol {
                                anchors.centerIn: parent
                                text: (root.player?.isPlaying ?? false) ? "pause" : "play_arrow"
                                fill: 1; iconSize: 34
                                color: Appearance.colors.colOnPrimary
                            }
                        }
                        IconButton { symbol: "skip_next"; size: 44; onActivated: root.player?.next() }
                        IconButton {
                            visible: MprisController.loopSupported
                            symbol: MprisController.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                            on: MprisController.loopState !== MprisLoopState.None
                            onActivated: MprisController.setLoopState(MprisController.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                                : MprisController.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
                        }
                    }

                    // Like and the player's own volume
                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 8
                        IconButton {
                            symbol: "favorite"; on: MusicExtras.liked
                            onActivated: MusicExtras.toggleLike()
                        }
                        MaterialSymbol { text: "volume_up"; iconSize: 20; color: Appearance.colors.colSubtext }
                        StyledSlider {
                            Layout.fillWidth: true
                            configuration: StyledSlider.Configuration.XS
                            enabled: MprisController.canChangeVolume
                            from: 0; to: 1
                            value: root.player?.volume ?? 1
                            onMoved: if (root.player) root.player.volume = value
                        }
                        IconButton {
                            symbol: "close_fullscreen"
                            onActivated: root.close()
                        }
                    }

                    // Up next
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 12
                            spacing: 2
                            StyledText { text: Translation.tr("Up next"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: MusicExtras.nextTitle !== "" ? `${MusicExtras.nextTitle}  ·  ${MusicExtras.nextArtist}`
                                    : MusicExtras.isSpotify ? Translation.tr("Sign in to Spotify to see the queue")
                                    : Translation.tr("This player does not share its queue")
                                color: MusicExtras.nextTitle !== "" ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
                            }
                            Item { Layout.fillHeight: true }
                        }
                    }
                }
            }

        }
    }

    component SourceRow: Rectangle {
        id: srcItem
        property string key
        property string symbol
        property string label
        property int count: -1
        property color dot: "transparent"
        readonly property bool here: root.source === key
        Layout.fillWidth: true
        implicitHeight: 42
        radius: 21
        color: here ? Appearance.colors.colSecondaryContainer : srcMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 14
            spacing: 10
            MaterialSymbol {
                text: srcItem.symbol; iconSize: 20; fill: srcItem.here ? 1 : 0
                color: srcItem.here ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                text: srcItem.label
                font.weight: srcItem.here ? Font.DemiBold : Font.Normal
                color: srcItem.here ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
            }
            Rectangle { visible: srcItem.dot.a > 0; width: 8; height: 8; radius: 4; color: srcItem.dot }
            StyledText {
                visible: srcItem.count > 0
                text: srcItem.count
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        MouseArea {
            id: srcMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: { root.source = srcItem.key; if (["youtube", "local", "liked"].includes(srcItem.key)) search.forceActiveFocus(); }
        }
    }

    component SongRow: Rectangle {
        id: song
        property string art: ""
        property bool wideArt: false
        property string title
        property string sub
        property string symbol: "music_note"
        property color dot: "transparent"
        property bool current: false
        property string hint: ""
        signal activated()
        implicitHeight: 58
        radius: Appearance.rounding.normal
        color: current ? Appearance.colors.colSecondaryContainer : songMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 12
            spacing: 12
            Rectangle {
                implicitWidth: song.wideArt ? 76 : 44
                implicitHeight: 44
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                clip: true
                MaterialSymbol { anchors.centerIn: parent; visible: songArt.status !== Image.Ready; text: song.symbol; iconSize: 22; color: Appearance.colors.colOnLayer2 }
                Image { id: songArt; anchors.fill: parent; source: song.art; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 160 }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: song.title; color: song.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1 }
                RowLayout {
                    spacing: 6
                    Rectangle { visible: song.dot.a > 0; width: 7; height: 7; radius: 4; color: song.dot }
                    StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: song.sub; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                }
            }
            MaterialSymbol {
                text: song.current ? "graphic_eq" : "play_arrow"
                iconSize: 22
                fill: 1
                visible: song.current || songMouse.containsMouse
                color: Appearance.colors.colPrimary
            }
        }
        MouseArea {
            id: songMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: song.activated()
        }
        StyledToolTip { extraVisibleCondition: songMouse.containsMouse && song.hint !== ""; text: song.hint }
    }

    component IconButton: RippleButton {
        id: ib
        property string symbol
        property bool on: false
        property int size: 38
        signal activated()
        implicitWidth: size; implicitHeight: size
        buttonRadius: size / 2
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer1Hover
        onClicked: ib.activated()
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            text: ib.symbol
            fill: ib.on ? 1 : 0
            iconSize: ib.size > 40 ? 28 : 22
            color: ib.on ? Appearance.colors.colPrimary : Appearance.colors.colOnLayer0
        }
    }

    component Empty: ColumnLayout {
        id: empty
        property string symbol
        property string text
        property Item area
        x: ((area?.width ?? 400) - width) / 2
        y: (area?.height ?? 300) * 0.3
        width: (area?.width ?? 400) - 60
        spacing: 8
        MaterialSymbol { Layout.alignment: Qt.AlignHCenter; text: empty.symbol; iconSize: 40; color: Appearance.colors.colSubtext }
        StyledText { Layout.fillWidth: true; horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap; text: empty.text; color: Appearance.colors.colSubtext }
    }

    component InfoCard: Rectangle {
        id: info
        property string symbol
        property string title
        property string text
        Layout.fillWidth: true
        implicitHeight: infoCol.implicitHeight + 24
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer2
        RowLayout {
            id: infoCol
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
            spacing: 12
            MaterialSymbol { Layout.alignment: Qt.AlignTop; text: info.symbol; iconSize: 26; color: Appearance.colors.colPrimary }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 4
                StyledText { text: info.title; font.weight: Font.DemiBold; color: Appearance.colors.colOnLayer2 }
                StyledText { Layout.fillWidth: true; wrapMode: Text.Wrap; text: info.text; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer2 }
            }
        }
    }
}
