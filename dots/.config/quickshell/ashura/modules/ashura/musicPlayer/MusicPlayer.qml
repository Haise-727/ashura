pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris

// Ashura: the full music player (F1 "Studio"). Opens from the music bar's
// expand button, a click on its cover, or a click on the bottom screen edge.
//   left    sources: Playing now, Liked, YouTube, Playlists (yours, through
//           Firefox's sign-in), Local files, Spotify, plus any added with +
//           (SoundCloud, Internet radio); right click an added one to remove
//   middle  the list for that source with a search field; each song has
//           "add to queue" next to it
//   right   the stage: cover or the song's video (muted, kept in step),
//           title, progress, controls, like, volume, and the queue
// Songs play inside Ashura through scripts/ashura/ashura-play: one mpv with
// no window and a real queue, so changing songs does not stutter and the
// next song is fetched before the current one ends.
Scope {
    id: root
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string playScript: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-play`
    property string source: "playing"
    property string query: ""
    property var results: ({})        // source -> rows from a search
    property bool busy: false
    property var localFiles: []
    property var openPlaylist: null   // {id, title} while a playlist is open
    property string pendingTitle: ""
    property var queueItems: []
    property int queuePos: -1
    property bool videoMode: false
    property bool lyricsMode: false
    property string videoSource: ""   // the stage's video stream, when shown
    // The window is only built while open (and a minute after), so these reach into it
    signal clearSearch()
    signal focusSearch()
    // YouTube shows your playlists until you search (then the results; clearing brings them back)
    readonly property bool searching: (root.results[root.source]?.length ?? 0) > 0 || (root.busy && searchProc.forSource === root.source)
    readonly property bool showPlaylistGrid: root.source === "youtube" && !root.openPlaylist && !root.searching
    readonly property var extraSources: Config.options.musicPlayer.extraSources
    readonly property var allExtras: [
        { key: "soundcloud", symbol: "cloud", label: "SoundCloud", dot: "#ff7700" },
        { key: "radio", symbol: "radio", label: Translation.tr("Internet radio"), dot: "#b388ff" },
    ]
    // The ashura-play song now playing, when the active player is ours
    readonly property var currentItem: (root.queuePos >= 0 && root.queuePos < root.queueItems.length
        && (root.player?.trackTitle ?? "") === root.queueItems[root.queuePos].title) ? root.queueItems[root.queuePos] : null
    readonly property bool currentIsYoutube: root.currentItem !== null && /^[A-Za-z0-9_-]{11}$/.test(root.currentItem.ref)

    function close() { GlobalStates.musicPlayerOpen = false; }
    function time(s) { return StringUtils.friendlyTimeForSeconds(Math.max(0, s || 0)); }
    function run(args) { Quickshell.execDetached([root.playScript].concat(args)); statusPoll.restart(); }
    function play(ref, title, thumb) {
        root.pendingTitle = title;
        if (thumb) MusicExtras.rememberArt(title, thumb);
        MusicExtras.rememberRef(title, ref);
        root.run(["play", ref, title, thumb || ""]);
        pendingClear.restart();
    }
    function enqueue(ref, title, thumb) {
        if (thumb) MusicExtras.rememberArt(title, thumb);
        MusicExtras.rememberRef(title, ref);
        root.run(["queue", ref, title, thumb || ""]);
        root.toast(Translation.tr("Added to the queue: %1").arg(title));
    }
    function search(q) {
        if (q.trim() === "") return;
        const src = root.source;
        root.busy = true;
        searchProc.forSource = src;
        searchProc.buffer = [];
        searchProc.command = src === "radio"
            ? ["curl", "-s", "--max-time", "10", "-A", "Ashura", `https://de1.api.radio-browser.info/json/stations/search?name=${encodeURIComponent(q)}&limit=30&hidebroken=true&order=votes&reverse=true`]
            : [root.playScript, "search", q, src === "soundcloud" ? "soundcloud" : "youtube"];
        searchProc.running = true;
    }
    function loadPlaylists() {
        if (searchProc.running) return;
        root.busy = true;
        searchProc.forSource = "playlists";
        searchProc.buffer = [];
        searchProc.command = [root.playScript, "playlists"];
        searchProc.running = true;
    }
    function openList(pl) {
        root.openPlaylist = pl;
        root.busy = true;
        searchProc.forSource = "playlist";
        searchProc.buffer = [];
        searchProc.command = [root.playScript, "list", pl.id];
        searchProc.running = true;
    }
    function playAll(rows) {
        if (rows.length === 0) return;
        root.play(rows[0].ref, rows[0].title, rows[0].art);
        // the rest join the queue; mpv fetches each one shortly before it plays
        queueAllTimer.rows = rows.slice(1);
        queueAllTimer.restart();
    }
    Timer {
        id: queueAllTimer
        property var rows: []
        interval: 1500
        onTriggered: {
            for (const r of rows) MusicExtras.rememberArt(r.title, r.art);
            // one process adds them in order, each looked up ahead (no gaps)
            Quickshell.execDetached([root.playScript, "queue-json",
                JSON.stringify(rows.map(r => ({ ref: r.ref, title: r.title, thumb: r.art || "" })))]);
            root.toast(Translation.tr("%1 songs join the queue").arg(rows.length));
        }
    }
    function playLiked(item) {
        const url = String(item.url ?? "");
        if (url.startsWith("file://")) { root.play(decodeURIComponent(url.slice(7)), item.title, item.art); return; }
        if (item.ref) { root.play(item.ref, item.title, item.art); return; }
        likedFind.item = item;
        likedFind.play = true;
        likedFind.command = [root.playScript, "first", `${item.artist} ${item.title}`];
        likedFind.running = true;
        root.pendingTitle = item.title;
    }
    property string toastText: ""
    function toast(t) { root.toastText = t; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 2500; onTriggered: root.toastText = "" }
    Timer { id: pendingClear; interval: 15000; onTriggered: root.pendingTitle = "" }

    Process {
        id: searchProc
        property string forSource
        property var buffer: []
        stdout: SplitParser {
            onRead: line => {
                if (searchProc.forSource === "radio") { searchProc.buffer.push(line); return; }
                try { searchProc.buffer.push(JSON.parse(line)); } catch (e) {}
            }
        }
        onExited: {
            let rows = searchProc.buffer;
            if (searchProc.forSource === "radio") {
                try {
                    rows = JSON.parse(searchProc.buffer.join("\n")).map(st => ({
                        id: `radio:${st.url_resolved || st.url}`, title: st.name.trim(),
                        channel: [st.country, st.tags].filter(x => x).join(" · ").slice(0, 80),
                        duration: 0, thumb: st.favicon || "" }));
                } catch (e) { rows = []; }
            }
            const r = Object.assign({}, root.results);
            r[searchProc.forSource] = rows;
            root.results = r;
            root.busy = false;
        }
    }
    // Finds a liked song's YouTube match: to play it, or just its cover
    Process {
        id: likedFind
        property var item
        property bool play: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text.split("\n")[0]);
                    MusicExtras.setLikedMatch(likedFind.item.title, likedFind.item.artist, r.thumb, r.id);
                    if (likedFind.play) root.play(r.id, likedFind.item.title, r.thumb);
                } catch (e) {}
                likedFind.play = false;
                coverFill.next();
            }
        }
    }
    // Liked songs without a cover get one, a few at a time while Liked is open
    QtObject {
        id: coverFill
        function next() {
            if (root.source !== "liked" || likedFind.running) return;
            // local files keep their own sound; only songs heard elsewhere get a YouTube match
            const missing = MusicExtras.likedSongs.find(it => !it.art && !String(it.url ?? "").startsWith("file://"));
            if (!missing) return;
            likedFind.item = missing;
            likedFind.play = false;
            likedFind.command = [root.playScript, "first", `${missing.artist} ${missing.title}`];
            likedFind.running = true;
        }
    }
    Process {
        id: localScan
        command: ["bash", "-c", "find \"$HOME/Music\" -type f \\( -iname '*.mp3' -o -iname '*.flac' -o -iname '*.m4a' -o -iname '*.opus' -o -iname '*.ogg' -o -iname '*.wav' \\) 2>/dev/null | sort | head -2000"]
        property var buffer: []
        stdout: SplitParser { onRead: line => localScan.buffer.push(line) }
        onRunningChanged: if (running) buffer = []
        onExited: root.localFiles = localScan.buffer.slice()
    }
    // The queue, while the player is open
    Process {
        id: statusProc
        command: [root.playScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const st = JSON.parse(text);
                    root.queueItems = st.items ?? [];
                    root.queuePos = st.pos ?? -1;
                } catch (e) {}
            }
        }
    }
    Timer {
        id: statusPoll
        interval: 2000; repeat: true; triggeredOnStart: true
        running: GlobalStates.musicPlayerOpen
        onTriggered: if (!statusProc.running) statusProc.running = true
    }
    // The video for the stage
    Process {
        id: videoProc
        property string forRef
        stdout: StdioCollector { onStreamFinished: { if (videoProc.forRef === root.currentItem?.ref) root.videoSource = text.trim(); } }
    }
    function loadVideo() {
        if (!root.videoMode || !root.currentIsYoutube) { root.videoSource = ""; return; }
        if (videoProc.forRef === root.currentItem.ref && root.videoSource !== "") return;
        videoProc.forRef = root.currentItem.ref;
        root.videoSource = "";
        videoProc.command = [root.playScript, "video", root.currentItem.ref];
        videoProc.running = true;
    }
    onVideoModeChanged: loadVideo()
    onCurrentItemChanged: loadVideo()

    onSourceChanged: {
        root.clearSearch();
        root.openPlaylist = null;
        if (source === "local" && !localScan.running) localScan.running = true;
        if (source === "youtube" && !(root.results["playlists"]?.length > 0)) root.loadPlaylists();
        if (source === "liked") coverFill.next();
    }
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

    // The rows of the list in the middle, for every source
    readonly property var rows: {
        const q = root.query.toLowerCase();
        const has = s => q === "" || s.toLowerCase().includes(q);
        const yt = MusicExtras.sourceColour("youtube");
        switch (root.source) {
        case "playing":
            return MprisController.players.map(p => ({ kind: "player", player: p, art: MusicExtras.artFor(p),
                title: StringUtils.cleanMusicTitle(p.trackTitle) || Translation.tr("Unknown track"),
                sub: `${MusicExtras.sourceName(MusicExtras.sourceOf(p))} · ${p.identity ?? ""}${p.isPlaying ? " · " + Translation.tr("playing") : ""}`,
                dot: MusicExtras.sourceColour(MusicExtras.sourceOf(p)), current: p === root.player }));
        case "liked":
            return MusicExtras.likedSongs.slice().reverse().filter(it => has(`${it.title} ${it.artist}`)).map(it => ({
                kind: "liked", item: it, title: it.title, sub: it.artist, art: it.art ?? "",
                ref: String(it.url ?? "").startsWith("file://") ? decodeURIComponent(String(it.url).slice(7)) : (it.ref ?? ""),
                wideArt: (it.art ?? "").includes("ytimg"), dot: "transparent",
                queueable: !!it.ref || String(it.url ?? "").startsWith("file://"),
                current: (root.player?.trackTitle ?? "") === it.title }));
        case "local":
            return root.localFiles.filter(f => has(f)).map(f => {
                const name = f.split("/").pop();
                return { kind: "song", ref: f, title: name.replace(/\.[^.]+$/, ""), sub: f.replace(/^.*\/Music\//, "Music/").replace("/" + name, ""),
                         art: "", dot: MusicExtras.sourceColour("local"), queueable: true,
                         current: (root.player?.trackTitle ?? "") === name.replace(/\.[^.]+$/, "") };
            });
        case "youtube":
            if (root.openPlaylist) return (root.results["playlist"] ?? []).map(r => ({
                kind: "song", ref: r.id, title: r.title, sub: `${r.channel}  ·  ${root.time(r.duration)}`, art: r.thumb, wideArt: true,
                dot: yt, queueable: true, current: (root.player?.trackTitle ?? "") === r.title }));
            if (!root.searching) return [];   // the playlist grid shows instead
            // fall through to the search results
        default: // youtube search, soundcloud, radio
            return (root.results[root.source] ?? []).map(r => ({
                kind: "song", ref: r.id, title: r.title,
                sub: root.source === "radio" ? r.channel : `${r.channel}  ·  ${root.time(r.duration)}`,
                art: r.thumb, wideArt: root.source !== "radio", queueable: root.source !== "radio",
                dot: root.source === "radio" ? "#b388ff" : root.source === "soundcloud" ? "#ff7700" : yt,
                current: root.pendingTitle === r.title || (root.player?.trackTitle ?? "") === r.title }));
        }
    }
    function activate(row) {
        if (row.kind === "player") MprisController.setActivePlayer(row.player);
        else if (row.kind === "playlist") root.openList({ id: row.ref, title: row.title });
        else if (row.kind === "liked") root.playLiked(row.item);
        else root.play(row.ref, row.title, row.art);
    }

    // Built when opened and dropped a minute after closing: the player (and
    // Qt's video engine in it) costs about 60 MB only while it is in use.
    Timer { id: keepBuilt; interval: 60000 }
    Connections {
        target: GlobalStates
        function onMusicPlayerOpenChanged() { if (!GlobalStates.musicPlayerOpen) keepBuilt.restart(); }
    }
    LazyLoader {
        active: GlobalStates.musicPlayerOpen || keepBuilt.running
        component: PanelWindow {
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
            width: Math.min(1280, win.width - 80)
            height: 640
            anchors.horizontalCenter: parent.horizontalCenter
            property bool up: false   // set after creation so a new window still slides in
            Component.onCompleted: Qt.callLater(() => sheet.up = Qt.binding(() => GlobalStates.musicPlayerOpen))
            y: sheet.up ? win.height - height : win.height + 10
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
                    Repeater {
                        model: root.allExtras.filter(x => root.extraSources.includes(x.key))
                        delegate: SourceRow {
                            required property var modelData
                            key: modelData.key; symbol: modelData.symbol; label: modelData.label; dot: modelData.dot
                            removable: true
                        }
                    }
                    // + more services
                    Rectangle {
                        id: addSource
                        property bool open: false
                        visible: root.allExtras.some(x => !root.extraSources.includes(x.key))
                        Layout.fillWidth: true
                        implicitHeight: open ? addCol.implicitHeight + 12 : 40
                        radius: 20
                        color: open ? Appearance.colors.colLayer1 : addMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                        border.width: open ? 0 : 1
                        border.color: Appearance.colors.colOutlineVariant
                        clip: true
                        MouseArea {
                            id: addMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: addSource.open = !addSource.open
                        }
                        ColumnLayout {
                            id: addCol
                            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 6 }
                            spacing: 2
                            RowLayout {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 28
                                Layout.leftMargin: 8
                                spacing: 8
                                MaterialSymbol { text: addSource.open ? "close" : "add"; iconSize: 20; color: Appearance.colors.colOnLayer0 }
                                StyledText { text: addSource.open ? Translation.tr("Add a service") : Translation.tr("More services"); color: Appearance.colors.colOnLayer0 }
                            }
                            Repeater {
                                model: addSource.open ? root.allExtras.filter(x => !root.extraSources.includes(x.key)) : []
                                delegate: RippleButton {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    implicitHeight: 36
                                    buttonRadius: 18
                                    colBackground: Appearance.colors.colLayer2
                                    onClicked: {
                                        Config.options.musicPlayer.extraSources = root.extraSources.concat([modelData.key]);
                                        addSource.open = false;
                                        root.source = modelData.key;
                                    }
                                    contentItem: RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 12
                                        spacing: 8
                                        MaterialSymbol { text: modelData.symbol; iconSize: 18; color: Appearance.colors.colOnLayer2 }
                                        StyledText { Layout.fillWidth: true; text: modelData.label; color: Appearance.colors.colOnLayer2 }
                                    }
                                }
                            }
                        }
                    }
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
                            spacing: 8
                            RippleButton {
                                visible: root.openPlaylist !== null
                                implicitWidth: 34; implicitHeight: 34; buttonRadius: 17
                                onClicked: root.openPlaylist = null
                                contentItem: MaterialSymbol { anchors.centerIn: parent; text: "arrow_back"; iconSize: 20; color: Appearance.colors.colOnLayer1 }
                            }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: root.openPlaylist ? root.openPlaylist.title
                                    : ({ playing: Translation.tr("Playing now"), liked: Translation.tr("Liked songs"), youtube: "YouTube",
                                         playlists: Translation.tr("Your YouTube playlists"), local: Translation.tr("Local files"),
                                         spotify: "Spotify", soundcloud: "SoundCloud", radio: Translation.tr("Internet radio") })[root.source] ?? ""
                                font.pixelSize: Appearance.font.pixelSize.larger
                                font.weight: Font.DemiBold
                                color: Appearance.colors.colOnLayer1
                            }
                            RippleButton {
                                visible: root.openPlaylist !== null && root.rows.length > 0
                                implicitHeight: 34
                                implicitWidth: playAllText.implicitWidth + 44
                                buttonRadius: 17
                                colBackground: Appearance.colors.colPrimary
                                colBackgroundHover: Appearance.colors.colPrimaryHover
                                onClicked: root.playAll(root.rows)
                                contentItem: RowLayout {
                                    anchors.centerIn: parent
                                    spacing: 4
                                    MaterialSymbol { text: "play_arrow"; fill: 1; iconSize: 20; color: Appearance.colors.colOnPrimary }
                                    StyledText { id: playAllText; text: Translation.tr("Play all"); color: Appearance.colors.colOnPrimary }
                                }
                            }
                            // Search field
                            Rectangle {
                                visible: !["playing", "spotify"].includes(root.source)
                                Layout.preferredWidth: 280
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
                                    MaterialSymbol { text: root.busy ? "hourglass_top" : "search"; iconSize: 20; color: Appearance.colors.colSubtext }
                                    TextInput {
                                        id: search
                                        Connections {
                                            target: root
                                            function onClearSearch() { search.text = ""; }
                                            function onFocusSearch() { search.forceActiveFocus(); }
                                        }
                                        Layout.fillWidth: true
                                        clip: true
                                        font.family: Appearance.font.family.main
                                        font.pixelSize: Appearance.font.pixelSize.normal
                                        color: Appearance.colors.colOnLayer2
                                        readonly property bool searches: ["youtube", "soundcloud", "radio"].includes(root.source)
                                        onTextChanged: {
                                            if (!searches) root.query = text;
                                            else {
                                                root.query = "";
                                                // cleared: back to the playlists / an empty search
                                                if (text === "" && root.results[root.source]) {
                                                    const r = Object.assign({}, root.results);
                                                    delete r[root.source];
                                                    root.results = r;
                                                }
                                            }
                                        }
                                        onAccepted: if (searches) root.search(text)
                                        Keys.onPressed: event => {
                                            if (event.key === Qt.Key_Escape) {
                                                if (text !== "") text = "";
                                                else root.close();
                                                event.accepted = true;
                                            }
                                        }
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            visible: search.text === ""
                                            text: search.searches ? Translation.tr("Search, then Enter") : Translation.tr("Filter")
                                            color: Appearance.colors.colSubtext
                                        }
                                    }
                                }
                            }
                        }

                        // Every list source
                        // YouTube without a search: your playlists as big cards
                        GridView {
                            id: playlistGrid
                            visible: root.showPlaylistGrid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            readonly property int cols: Math.max(2, Math.floor(width / 190))
                            cellWidth: width / cols
                            cellHeight: cellWidth * 9 / 16 + 54
                            model: root.results["playlists"] ?? []
                            delegate: Item {
                                id: plCard
                                required property var modelData
                                width: playlistGrid.cellWidth
                                height: playlistGrid.cellHeight
                                Rectangle {
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    radius: Appearance.rounding.normal
                                    color: plMouse.containsMouse ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2
                                    clip: true
                                    ColumnLayout {
                                        anchors.fill: parent
                                        spacing: 6
                                        Rectangle {
                                            Layout.fillWidth: true
                                            Layout.preferredHeight: (parent.width) * 9 / 16
                                            color: Appearance.colors.colLayer3
                                            topLeftRadius: Appearance.rounding.normal
                                            topRightRadius: Appearance.rounding.normal
                                            clip: true
                                            MaterialSymbol { anchors.centerIn: parent; visible: plArt.status !== Image.Ready; text: "playlist_play"; iconSize: 40; color: Appearance.colors.colOnLayer2 }
                                            Image { id: plArt; anchors.fill: parent; source: plCard.modelData.thumb; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 400 }
                                            Rectangle {
                                                anchors { right: parent.right; bottom: parent.bottom; margins: 8 }
                                                visible: plMouse.containsMouse
                                                width: 40; height: 40; radius: 20
                                                color: Appearance.colors.colPrimary
                                                MaterialSymbol { anchors.centerIn: parent; anchors.horizontalCenterOffset: -1; text: "play_arrow"; fill: 1; iconSize: 26; color: Appearance.colors.colOnPrimary }
                                            }
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            Layout.leftMargin: 10
                                            Layout.rightMargin: 10
                                            elide: Text.ElideRight
                                            text: plCard.modelData.title
                                            font.weight: Font.DemiBold
                                            color: Appearance.colors.colOnLayer2
                                        }
                                        Item { Layout.fillHeight: true }
                                    }
                                }
                                MouseArea {
                                    id: plMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openList({ id: plCard.modelData.id, title: plCard.modelData.title })
                                }
                            }
                            Empty {
                                area: playlistGrid
                                visible: (root.results["playlists"] ?? []).length === 0
                                symbol: root.busy ? "hourglass_top" : "playlist_play"
                                text: root.busy ? Translation.tr("Loading your playlists…")
                                    : Translation.tr("Search YouTube above. Your playlists show here once Firefox is signed in to YouTube.")
                            }
                        }

                        ListView {
                            id: list
                            visible: root.source !== "spotify" && !root.showPlaylistGrid
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 6
                            model: root.rows
                            delegate: SongRow {
                                required property var modelData
                                width: ListView.view.width
                                row: modelData
                                onActivated: root.activate(modelData)
                                onQueued: root.enqueue(modelData.ref, modelData.title, modelData.art)
                            }
                            Empty {
                                area: list
                                visible: root.rows.length === 0
                                symbol: root.busy ? "hourglass_top" : ({ playing: "music_off", liked: "favorite", youtube: "smart_display",
                                    playlists: "playlist_play", local: "folder_open", soundcloud: "cloud", radio: "radio" })[root.source] ?? "music_note"
                                text: root.busy ? Translation.tr("Loading…") : ({
                                    playing: Translation.tr("Nothing is playing. Pick a song from YouTube or your files."),
                                    liked: Translation.tr("Songs you heart in the music bar show up here."),
                                    youtube: Translation.tr("Type a song and press Enter. It plays here, with no browser."),
                                    playlists: Translation.tr("No playlists found. They come from your YouTube account, through Firefox's sign-in."),
                                    local: Translation.tr("No music in ~/Music yet. Put mp3, flac, m4a, opus or ogg files there."),
                                    soundcloud: Translation.tr("Search SoundCloud and press Enter."),
                                    radio: Translation.tr("Search a station by name, like \"lofi\" or \"jazz\".")
                                })[root.source] ?? ""
                            }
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
                            Item { Layout.fillHeight: true }
                        }

                        // A short note (added to the queue, ...)
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            visible: root.toastText !== ""
                            text: root.toastText
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colPrimary
                        }
                    }
                }

                // ---------------- The stage
                ColumnLayout {
                    Layout.preferredWidth: 340
                    Layout.maximumWidth: 340
                    Layout.fillWidth: false
                    Layout.fillHeight: true
                    spacing: 8

                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: root.lyricsMode || (root.videoMode && root.currentIsYoutube) ? 340 : 250
                        implicitHeight: root.lyricsMode ? 250 : root.videoMode && root.currentIsYoutube ? 191 : 250
                        Behavior on implicitWidth { NumberAnimation { duration: 200 } }
                        Behavior on implicitHeight { NumberAnimation { duration: 200 } }
                        radius: Appearance.rounding.large
                        color: root.videoMode && root.currentIsYoutube ? "black" : Appearance.colors.colSecondaryContainer
                        clip: true
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: stageArt.status !== Image.Ready && !stageVideoOut.visible && !root.lyricsMode
                            text: "album"
                            iconSize: 90
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                        Image {
                            id: stageArt
                            anchors.fill: parent
                            visible: !stageVideoOut.visible && !root.lyricsMode
                            source: MusicExtras.artFor(root.player)
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        VideoOutput {
                            id: stageVideoOut
                            anchors.fill: parent
                            visible: root.videoMode && !root.lyricsMode && root.currentIsYoutube && root.videoSource !== ""
                            fillMode: VideoOutput.PreserveAspectFit
                        }
                        // No audio output: the sound comes from the player, this is picture only
                        MediaPlayer {
                            id: stageVideo
                            videoOutput: stageVideoOut
                            source: root.videoSource
                            onMediaStatusChanged: {
                                if (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) {
                                    stageVideo.setPosition(Math.round((root.player?.position ?? 0) * 1000));
                                    if (root.player?.isPlaying) stageVideo.play();
                                }
                            }
                        }
                        // Keep the video in step with the sound
                        Timer {
                            interval: 1500; repeat: true
                            running: stageVideoOut.visible
                            onTriggered: {
                                const want = (root.player?.position ?? 0) * 1000;
                                if (Math.abs(stageVideo.position - want) > 700) stageVideo.setPosition(Math.round(want));
                                if (root.player?.isPlaying && stageVideo.playbackState !== MediaPlayer.PlayingState) stageVideo.play();
                                if (!root.player?.isPlaying && stageVideo.playbackState === MediaPlayer.PlayingState) stageVideo.pause();
                            }
                        }
                        // the source, on the cover
                        Rectangle {
                            visible: root.player !== null
                            anchors { left: parent.left; top: parent.top; margins: 8 }
                            implicitWidth: srcRow.implicitWidth + 16
                            implicitHeight: 24
                            radius: 12
                            color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
                            RowLayout {
                                id: srcRow
                                anchors.centerIn: parent
                                spacing: 6
                                Rectangle { width: 8; height: 8; radius: 4; color: MusicExtras.sourceColour(MusicExtras.source) }
                                StyledText { text: MusicExtras.sourceName(MusicExtras.source); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colOnLayer0 }
                            }
                        }
                        // Lyrics over the stage: synced lines (LRCLIB), the current one bright;
                        // click a line to jump there
                        Rectangle {
                            anchors.fill: parent
                            visible: root.lyricsMode
                            color: Appearance.colors.colLayer1Base
                            ListView {
                                id: lyricList
                                anchors.fill: parent
                                anchors.margins: 14
                                anchors.topMargin: 40
                                clip: true
                                spacing: 6
                                model: Lyrics.lines
                                currentIndex: Lyrics.index
                                highlightRangeMode: ListView.ApplyRange
                                preferredHighlightBegin: height * 0.35
                                preferredHighlightEnd: height * 0.5
                                highlightMoveDuration: 300
                                delegate: StyledText {
                                    required property var modelData
                                    required property int index
                                    width: ListView.view.width
                                    wrapMode: Text.Wrap
                                    horizontalAlignment: Text.AlignHCenter
                                    text: modelData.text
                                    font.pixelSize: index === Lyrics.index ? Appearance.font.pixelSize.larger : Appearance.font.pixelSize.normal
                                    font.weight: index === Lyrics.index ? Font.DemiBold : Font.Normal
                                    color: index === Lyrics.index ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                                    opacity: Math.abs(index - Lyrics.index) > 3 ? 0.5 : 1
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: if (root.player?.canSeek) root.player.position = parent.modelData.t
                                    }
                                }
                            }
                            StyledText {
                                anchors.centerIn: parent
                                visible: Lyrics.lines.length === 0
                                width: parent.width - 40
                                horizontalAlignment: Text.AlignHCenter
                                wrapMode: Text.Wrap
                                text: Lyrics.status === "searching" ? Translation.tr("Looking for lyrics…") : Translation.tr("No synced lyrics found for this song")
                                color: Appearance.colors.colSubtext
                            }
                        }
                        // lyrics switch
                        RippleButton {
                            visible: root.player !== null
                            anchors { right: videoSwitch.visible ? videoSwitch.left : parent.right; top: parent.top; margins: 6 }
                            implicitWidth: 30; implicitHeight: 30; buttonRadius: 15
                            toggled: root.lyricsMode
                            colBackground: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
                            onClicked: { root.lyricsMode = !root.lyricsMode; if (root.lyricsMode) root.videoMode = false; }
                            contentItem: MaterialSymbol { anchors.centerIn: parent; text: "lyrics"; iconSize: 18; color: root.lyricsMode ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0 }
                            StyledToolTip { text: root.lyricsMode ? Translation.tr("Hide the lyrics") : Translation.tr("Show the lyrics") }
                        }
                        // cover / video switch
                        RippleButton {
                            id: videoSwitch
                            visible: root.currentIsYoutube
                            anchors { right: parent.right; top: parent.top; margins: 6 }
                            implicitWidth: 30; implicitHeight: 30; buttonRadius: 15
                            colBackground: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
                            onClicked: { root.videoMode = !root.videoMode; if (root.videoMode) root.lyricsMode = false; }
                            contentItem: MaterialSymbol { anchors.centerIn: parent; text: root.videoMode ? "image" : "videocam"; iconSize: 18; color: Appearance.colors.colOnLayer0 }
                            StyledToolTip { text: root.videoMode ? Translation.tr("Show the cover") : Translation.tr("Show the video") }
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
                        Layout.topMargin: -6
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
                        spacing: 6
                        IconButton {
                            visible: MprisController.shuffleSupported
                            symbol: "shuffle"; on: MprisController.hasShuffle
                            onActivated: MprisController.setShuffle(!MprisController.hasShuffle)
                        }
                        IconButton { symbol: "skip_previous"; size: 44; onActivated: root.player?.previous() }
                        RippleButton {
                            implicitWidth: 60; implicitHeight: 60
                            buttonRadius: Appearance.rounding.large
                            colBackground: Appearance.colors.colPrimary
                            colBackgroundHover: Appearance.colors.colPrimaryHover
                            onClicked: root.player?.togglePlaying()
                            contentItem: Item {
                                MaterialSymbol {
                                    readonly property bool playing: root.player?.isPlaying ?? false
                                    anchors.centerIn: parent
                                    // the play glyph sits right of centre; measured, -1 px centres it
                                    anchors.horizontalCenterOffset: playing ? 0 : -1
                                    text: playing ? "pause" : "play_arrow"
                                    fill: 1; iconSize: 32
                                    color: Appearance.colors.colOnPrimary
                                }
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
                        spacing: 6
                        IconButton { symbol: "favorite"; on: MusicExtras.liked; onActivated: MusicExtras.toggleLike() }
                        MaterialSymbol { text: "volume_up"; iconSize: 20; color: Appearance.colors.colSubtext }
                        StyledSlider {
                            Layout.fillWidth: true
                            configuration: StyledSlider.Configuration.XS
                            enabled: MprisController.canChangeVolume
                            from: 0; to: 1
                            value: root.player?.volume ?? 1
                            onMoved: if (root.player) root.player.volume = value
                        }
                        IconButton { symbol: "close_fullscreen"; onActivated: root.close() }
                    }

                    // The queue
                    Rectangle {
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Appearance.rounding.normal
                        color: Appearance.colors.colLayer1
                        clip: true
                        readonly property var upcoming: root.queueItems.map((it, i) => Object.assign({ index: i }, it)).filter(it => it.index > root.queuePos)
                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 10
                            spacing: 4
                            RowLayout {
                                Layout.fillWidth: true
                                StyledText {
                                    Layout.fillWidth: true
                                    text: Translation.tr("Up next") + (parent.parent.parent.upcoming.length > 0 ? `  ·  ${parent.parent.parent.upcoming.length}` : "")
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colSubtext
                                }
                                RippleButton {
                                    visible: parent.parent.parent.upcoming.length > 0
                                    implicitHeight: 24
                                    implicitWidth: clearText.implicitWidth + 16
                                    buttonRadius: 12
                                    colBackground: "transparent"
                                    colBackgroundHover: Appearance.colors.colLayer1Hover
                                    onClicked: root.run(["clear"])
                                    contentItem: StyledText { id: clearText; anchors.centerIn: parent; text: Translation.tr("Clear"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                                }
                            }
                            StyledText {
                                visible: parent.parent.upcoming.length === 0 // (parent: the column, its parent: the queue box)
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: MusicExtras.nextTitle !== "" ? `${MusicExtras.nextTitle}  ·  ${MusicExtras.nextArtist}`
                                    : Translation.tr("Nothing queued. Use + on a song to add it.")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                            ListView {
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                spacing: 2
                                model: parent.parent.upcoming
                                delegate: RippleButton {
                                    id: qRow
                                    required property var modelData
                                    width: ListView.view.width
                                    implicitHeight: 40
                                    buttonRadius: Appearance.rounding.small
                                    colBackground: "transparent"
                                    colBackgroundHover: Appearance.colors.colLayer1Hover
                                    onClicked: root.run(["jump", String(qRow.modelData.index)])
                                    contentItem: RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 4
                                        spacing: 8
                                        Rectangle {
                                            implicitWidth: 48; implicitHeight: 28; radius: 4; clip: true
                                            color: Appearance.colors.colLayer2
                                            Image { anchors.fill: parent; source: qRow.modelData.thumb || MusicExtras.artByTitle[qRow.modelData.title] || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 120 }
                                        }
                                        StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: qRow.modelData.title; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
                                        // move up / down, remove (shown on hover)
                                        Repeater {
                                            model: qRow.hovered ? [
                                                { s: "arrow_upward", a: ["move", String(qRow.modelData.index), "up"], ok: qRow.modelData.index > root.queuePos + 1 },
                                                { s: "arrow_downward", a: ["move", String(qRow.modelData.index), "down"], ok: qRow.modelData.index < root.queueItems.length - 1 },
                                                { s: "close", a: ["remove", String(qRow.modelData.index)], ok: true } ] : []
                                            delegate: RippleButton {
                                                required property var modelData
                                                implicitWidth: 26; implicitHeight: 26; buttonRadius: 13
                                                enabled: modelData.ok
                                                colBackground: "transparent"
                                                colBackgroundHover: Appearance.colors.colLayer2Hover
                                                onClicked: root.run(modelData.a)
                                                contentItem: MaterialSymbol { anchors.centerIn: parent; text: modelData.s; iconSize: 16; color: parent.enabled ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext }
                                            }
                                        }
                                    }
                                }
                            }
                        }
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
        property bool removable: false
        readonly property bool here: root.source === key
        Layout.fillWidth: true
        implicitHeight: 40
        radius: 20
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
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: event => {
                if (event.button === Qt.RightButton) {
                    if (!srcItem.removable) return;
                    Config.options.musicPlayer.extraSources = root.extraSources.filter(k => k !== srcItem.key);
                    if (root.source === srcItem.key) root.source = "playing";
                    return;
                }
                root.source = srcItem.key;
                if (!["playing", "spotify"].includes(srcItem.key)) root.focusSearch();
            }
        }
        StyledToolTip { extraVisibleCondition: srcMouse.containsMouse && srcItem.removable; text: Translation.tr("Right click to remove") }
    }

    component SongRow: Rectangle {
        id: song
        property var row
        signal activated()
        signal queued()
        readonly property bool current: row?.current ?? false
        implicitHeight: 58
        radius: Appearance.rounding.normal
        color: current ? Appearance.colors.colSecondaryContainer : songMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        MouseArea {
            id: songMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: song.activated()
        }
        // Resting on a song looks it up ahead, so a click starts it at once
        Timer {
            readonly property string ref: String(song.row?.ref ?? "")
            interval: 350
            running: songMouse.containsMouse && ref !== "" && !ref.startsWith("radio:") && !ref.startsWith("/")
                && (song.row?.kind === "song" || song.row?.kind === "liked")
            onTriggered: Quickshell.execDetached([root.playScript, "prefetch", ref])
        }
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 8
            anchors.rightMargin: 8
            spacing: 12
            Rectangle {
                implicitWidth: (song.row?.wideArt ?? false) ? 76 : 44
                implicitHeight: 44
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                clip: true
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: songArt.status !== Image.Ready
                    text: song.row?.kind === "playlist" ? "playlist_play" : song.row?.kind === "liked" ? "favorite" : "music_note"
                    iconSize: 22
                    color: Appearance.colors.colOnLayer2
                }
                Image { id: songArt; anchors.fill: parent; source: song.row?.art ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 160 }
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: song.row?.title ?? ""; color: song.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1 }
                RowLayout {
                    spacing: 6
                    Rectangle { visible: (song.row?.dot ?? "transparent") !== "transparent"; width: 7; height: 7; radius: 4; color: song.row?.dot ?? "transparent" }
                    StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: song.row?.sub ?? ""; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                }
            }
            // add to queue
            RippleButton {
                visible: (song.row?.queueable ?? false) && (songMouse.containsMouse || queueHover.hovered)
                implicitWidth: 34; implicitHeight: 34; buttonRadius: 17
                colBackground: Appearance.colors.colLayer2
                onClicked: song.queued()
                HoverHandler { id: queueHover }
                contentItem: MaterialSymbol { anchors.centerIn: parent; text: "playlist_add"; iconSize: 20; color: Appearance.colors.colOnLayer2 }
                StyledToolTip { text: Translation.tr("Add to the queue") }
            }
            MaterialSymbol {
                text: song.current ? "graphic_eq" : song.row?.kind === "playlist" ? "chevron_right" : "play_arrow"
                iconSize: 22
                fill: 1
                visible: song.current || songMouse.containsMouse || queueHover.hovered
                color: Appearance.colors.colPrimary
            }
        }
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
