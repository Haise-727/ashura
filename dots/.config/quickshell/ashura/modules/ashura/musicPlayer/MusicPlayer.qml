pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ashura.music
import QtQuick
import QtQuick.Layouts
import QtMultimedia
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Services.Mpris

// Ashura: the full music player (F1 "Studio"). Opens from the music bar's
// expand button, a click on its cover or empty space, or a click on the
// bottom screen edge.
//   left    a slim rail of sources that widens while the pointer is on it:
//           Playing now, Liked, YouTube, Local files, Spotify, plus any added
//           with + (SoundCloud, Internet radio; right click to remove), and at
//           the bottom Settings (MusicSettingsPage: visualizer, lyrics, players)
//   middle  the list for that source. YouTube and Spotify open on your
//           playlists as big cards; a search shows its results over whatever
//           is open, and clearing it brings that back
//   right   scrolls: the stage (cover, lyrics or the video, which can be made
//           big), title, progress, controls, like, volume, then the whole
//           queue (drag the handle to reorder, x to remove)
// YouTube, SoundCloud, radio and local files play inside Ashura through
// scripts/ashura/ashura-play (one mpv with no window and a real queue);
// Spotify plays on your Spotify device through scripts/ashura/ashura-spotify.
Scope {
    id: root
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string playScript: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-play`
    readonly property string spotifyScript: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-spotify`
    property string source: "playing"
    property string query: ""
    property var results: ({})        // key -> rows ("youtube", "spotify", "playlists", "sp-playlists", "playlist", ...)
    property bool busy: false
    property var localFiles: []
    property var openPlaylist: null   // {id, title, uri?} while a playlist is open
    property string pendingTitle: ""
    property var queueItems: []
    property int queuePos: -1
    property bool videoMode: false
    property bool videoBig: false
    property bool lyricsMode: false
    property string videoSource: ""
    signal clearSearch()
    signal focusSearch()

    readonly property bool searching: (root.results[root.source]?.length ?? 0) > 0 || (root.busy && searchProc.forSource === root.source)
    readonly property bool hasGrid: root.source === "youtube" || (root.source === "spotify" && MusicExtras.spotifySignedIn)
    readonly property bool showGrid: root.hasGrid && !root.openPlaylist && !root.searching
    readonly property string gridKey: root.source === "spotify" ? "sp-playlists" : "playlists"
    readonly property var extraSources: Config.options.musicPlayer.extraSources
    readonly property var allExtras: [
        { key: "soundcloud", symbol: "cloud", label: "SoundCloud" },
        { key: "radio", symbol: "radio", label: Translation.tr("Internet radio") },
    ]
    readonly property var currentItem: (root.queuePos >= 0 && root.queuePos < root.queueItems.length
        && (root.player?.trackTitle ?? "") === root.queueItems[root.queuePos].title) ? root.queueItems[root.queuePos] : null
    readonly property bool currentIsYoutube: root.currentItem !== null && /^[A-Za-z0-9_-]{11}$/.test(root.currentItem.ref)
    // Where the song now playing can be opened (YouTube page, Spotify page, ...)
    readonly property string openUrl: root.currentIsYoutube ? `https://www.youtube.com/watch?v=${root.currentItem.ref}`
        : (root.currentItem && /^https?:/.test(root.currentItem.ref)) ? root.currentItem.ref
        : (MusicExtras.isSpotify && MusicExtras.spotifyId !== "") ? `https://open.spotify.com/track/${MusicExtras.spotifyId}` : ""

    function close() { GlobalStates.musicPlayerOpen = false; }
    property var dismissed: ({})     // player bus name -> the song it had when taken off the list
    function dismiss(p) {
        if (String(p.dbusName).includes("ashura-play")) Quickshell.execDetached([root.playScript, "stop"]);
        else {
            if (p.isPlaying && p.canPause) p.pause();
            if (p.canControl) p.stop();
        }
        const d = Object.assign({}, root.dismissed);
        d[p.dbusName] = p.trackTitle;
        root.dismissed = d;
        if (p !== root.player) return;
        const other = MprisController.players.find(q => q && q !== p && d[q.dbusName] !== q.trackTitle);
        if (other) MprisController.setActivePlayer(other);
    }
    function time(s) { return StringUtils.friendlyTimeForSeconds(Math.max(0, s || 0)); }
    function run(args) { Quickshell.execDetached([root.playScript].concat(args)); statusPoll.restart(); }
    property string lastRef: ""   // the song just started (before the queue check confirms it)
    // What the window shows while a song is on its way
    function starting(ref, title) {
        root.pendingTitle = title;
        root.lastRef = ref;
        // with the video showing, fetch it now rather than when the queue check sees the new song
        if (root.videoMode && /^[A-Za-z0-9_-]{11}$/.test(ref)) {
            videoProc.forRef = ref;
            root.videoSource = "";
            videoProc.command = [root.playScript, "video", ref];
            videoProc.running = true;
        }
        pendingClear.restart();
    }
    function play(ref, title, thumb, duration, artist) {
        root.starting(ref, title);
        MusicExtras.rememberSongs([{ ref: ref, title: title, art: thumb, artist: artist }]);
        root.run(["play", ref, title, thumb || "", String(duration || ""), artist || ""]);
    }
    // the song `ref` of a list, with the rest of the list queued around it
    function playList(rows, ref) {
        const n = rows.findIndex(r => r.ref === ref);
        if (n < 0) return;
        const from = Math.max(0, n - 20);
        const around = rows.slice(from, n + 101);
        root.starting(ref, rows[n].title);
        MusicExtras.rememberSongs(around);
        root.run(["playlist", String(n - from), JSON.stringify(around.map(r => ({
            ref: r.ref, title: r.title, thumb: r.art || "", dur: r.dur || 0, artist: r.artist || "" })))]);
    }
    function enqueue(ref, title, thumb, duration, artist) {
        MusicExtras.rememberSongs([{ ref: ref, title: title, art: thumb, artist: artist }]);
        root.run(["queue", ref, title, thumb || "", String(duration || ""), artist || ""]);
        root.toast(Translation.tr("Added to the queue: %1").arg(title));
    }
    // Spotify: play on your Spotify device (inside its playlist when one is open)
    function spotify(args, note) {
        spotifyCmd.note = note;
        spotifyCmd.command = [root.spotifyScript].concat(args);
        spotifyCmd.running = true;
    }
    function startSearch(cmd, key) {
        root.busy = true;
        searchProc.forSource = key;
        searchProc.json = cmd[0] === root.spotifyScript;
        searchProc.buffer = [];
        searchProc.command = cmd;
        searchProc.running = true;
    }
    function search(q) {
        if (q.trim() === "") return;
        const src = root.source;
        if (src === "spotify") root.startSearch([root.spotifyScript, "search", q], src);
        else if (src === "radio") root.startSearch(["curl", "-s", "--max-time", "10", "-A", "Ashura",
            `https://de1.api.radio-browser.info/json/stations/search?name=${encodeURIComponent(q)}&limit=30&hidebroken=true&order=votes&reverse=true`], src);
        else root.startSearch([root.playScript, "search", q, src === "soundcloud" ? "soundcloud" : "youtube"], src);
    }
    function loadGrid() {
        if (searchProc.running) return;
        if (root.source === "youtube" && !(root.results["playlists"]?.length > 0)) root.startSearch([root.playScript, "playlists"], "playlists");
        if (root.source === "spotify" && MusicExtras.spotifySignedIn && !(root.results["sp-playlists"]?.length > 0)) root.startSearch([root.spotifyScript, "playlists"], "sp-playlists");
    }
    function openList(pl) {
        root.openPlaylist = pl;
        if (root.source === "spotify") root.startSearch([root.spotifyScript, "tracks", pl.id], "playlist");
        else root.startSearch([root.playScript, "list", pl.id], "playlist");
    }
    function playAll(rows) {
        if (rows.length === 0) return;
        if (root.source === "spotify") { root.activate(rows[0]); return; }   // Spotify plays on through the playlist
        root.playList(rows, rows[0].ref);
        if (rows.length > 1) root.toast(Translation.tr("%1 songs join the queue").arg(Math.min(100, rows.length - 1)));
    }
    function playLiked(item) {
        const url = String(item.url ?? "");
        if (url.startsWith("file://")) { root.play(decodeURIComponent(url.slice(7)), item.title, item.art, 0, item.artist); return; }
        if (item.ref) { root.play(item.ref, item.title, item.art, 0, item.artist); return; }
        likedFind.item = item;
        likedFind.play = true;
        likedFind.command = [root.playScript, "first", `${item.artist} ${item.title}`];
        likedFind.running = true;
        root.pendingTitle = item.title;
    }
    property string toastText: ""
    function toast(t) { root.toastText = t; toastTimer.restart(); }
    Timer { id: toastTimer; interval: 3000; onTriggered: root.toastText = "" }
    Timer { id: pendingClear; interval: 15000; onTriggered: root.pendingTitle = "" }

    Process {
        id: searchProc
        property string forSource
        property bool json: false
        property var buffer: []
        stdout: SplitParser {
            onRead: line => {
                if (searchProc.forSource === "radio" || searchProc.json) { searchProc.buffer.push(line); return; }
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
            } else if (searchProc.json) {
                try {
                    const d = JSON.parse(searchProc.buffer.join("\n"));
                    rows = Array.isArray(d) ? d : [];
                    if (!Array.isArray(d) && d.error) root.toast(`Spotify: ${d.error}`);
                } catch (e) { rows = []; }
            }
            const r = Object.assign({}, root.results);
            r[searchProc.forSource] = rows;
            root.results = r;
            root.busy = false;
            // look the top songs up ahead so the first click plays at once
            const ahead = rows.slice(0, 3).map(x => String(x.id ?? "")).filter(id => /^[A-Za-z0-9_-]{11}$/.test(id) || id.startsWith("http"));
            if (ahead.length > 0 && !searchProc.json) Quickshell.execDetached([root.playScript, "prefetch"].concat(ahead));
        }
    }
    // Spotify sign-in: ashura-spotify opens the browser and waits (up to 3
    // minutes) for Spotify to send it back; then this view loads the playlists.
    Process {
        id: spotifyLogin
        command: [root.spotifyScript, "login"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    if (d.error) root.toast(Translation.tr("Spotify sign-in: %1").arg(d.error));
                } catch (e) {}
                MusicExtras.recheck();
            }
        }
    }
    Process {
        id: spotifyCmd
        property string note
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const d = JSON.parse(text);
                    root.toast(d.error ? `Spotify: ${d.error}` : spotifyCmd.note);
                } catch (e) {}
            }
        }
    }
    Process {
        id: likedFind
        property var item
        property bool play: false
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text.split("\n")[0]);
                    MusicExtras.setLikedMatch(likedFind.item.title, likedFind.item.artist, r.thumb, r.id);
                    if (likedFind.play) root.play(r.id, likedFind.item.title, r.thumb, r.duration, likedFind.item.artist);
                } catch (e) {}
                likedFind.play = false;
                coverFill.next();
            }
        }
    }
    QtObject {
        id: coverFill
        function next() {
            if (root.source !== "liked" || likedFind.running) return;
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
    Process {
        id: videoProc
        property string forRef
        stdout: StdioCollector { onStreamFinished: { if (videoProc.forRef === root.currentItem?.ref || videoProc.forRef === root.lastRef) root.videoSource = text.trim(); } }
    }
    function loadVideo() {
        if (!root.videoMode || !root.currentIsYoutube) { root.videoSource = ""; root.videoBig = false; return; }
        if (videoProc.forRef === root.currentItem.ref && (root.videoSource !== "" || videoProc.running)) return;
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
        if (source === "liked") coverFill.next();
        if (source === "spotify") MusicExtras.recheck();
        root.loadGrid();
    }
    Connections {
        target: MusicExtras
        function onSpotifySignedInChanged() { if (root.source === "spotify") root.loadGrid(); }
    }
    Connections {
        target: GlobalStates
        function onMusicPlayerOpenChanged() {
            if (GlobalStates.musicPlayerOpen) { root.built = true; MusicExtras.wanted = true; MusicExtras.recheck(); root.loadVideo(); }
            else {
                keepBuilt.restart();
                // nobody sees the video while closed: stop it and let go of its stream
                root.videoSource = "";
                videoProc.forRef = "";
                root.videoBig = false;
            }
        }
    }

    IpcHandler {
        target: "musicPlayer"
        function toggle(): void { GlobalStates.musicPlayerOpen = !GlobalStates.musicPlayerOpen; }
        function open(): void { GlobalStates.musicPlayerOpen = true; }
        function close(): void { GlobalStates.musicPlayerOpen = false; }
    }

    // The rows of the list in the middle
    readonly property var rows: {
        const q = root.query.toLowerCase();
        const has = s => q === "" || s.toLowerCase().includes(q);
        const playingTitle = root.player?.trackTitle ?? "";
        const songRow = (r, mark, wide, queueable) => ({
            kind: "song", ref: r.id, title: r.title, art: r.thumb, wideArt: wide, mark: mark, queueable: queueable, dur: r.duration ?? 0, artist: r.channel ?? "",
            sub: r.channel !== undefined && r.duration !== undefined && r.duration > 0 ? `${r.channel}  ·  ${root.time(r.duration)}` : (r.channel ?? ""),
            current: root.pendingTitle === r.title || playingTitle === r.title });
        switch (root.source) {
        case "playing":
            // (a player that just quit can be null for a moment)
            return MprisController.players.filter(p => p && (p.isPlaying || root.dismissed[p.dbusName] !== p.trackTitle)).map(p => ({ kind: "player", player: p, art: MusicExtras.artFor(p),
                title: StringUtils.cleanMusicTitle(p.trackTitle) || Translation.tr("Unknown track"),
                sub: `${MusicExtras.sourceName(MusicExtras.sourceOf(p))} · ${p.identity ?? ""}${p.isPlaying ? " · " + Translation.tr("playing") : ""}`,
                mark: MusicExtras.sourceOf(p), current: p === root.player }));
        case "liked":
            return MusicExtras.likedSongs.slice().reverse().filter(it => has(`${it.title} ${it.artist}`)).map(it => ({
                kind: "liked", item: it, title: it.title, sub: it.artist, art: it.art ?? "",
                ref: String(it.url ?? "").startsWith("file://") ? decodeURIComponent(String(it.url).slice(7)) : (it.ref ?? ""),
                wideArt: (it.art ?? "").includes("ytimg"), mark: "", artist: it.artist,
                queueable: !!it.ref || String(it.url ?? "").startsWith("file://"),
                current: playingTitle === it.title }));
        case "local":
            return root.localFiles.filter(f => has(f)).map(f => {
                const name = f.split("/").pop();
                const title = name.replace(/\.[^.]+$/, "");
                return { kind: "song", ref: f, title: title, sub: f.replace(/^.*\/Music\//, "Music/").replace("/" + name, ""),
                         art: "", mark: "local", queueable: true, current: playingTitle === title };
            });
        case "youtube":
        case "spotify": {
            const mark = root.source;
            const wide = root.source !== "spotify";
            if (root.searching) return (root.results[root.source] ?? []).map(r => songRow(r, mark, wide, true));
            if (root.openPlaylist) return (root.results["playlist"] ?? []).filter(r => has(r.title)).map(r => songRow(r, mark, wide, true));
            return [];   // the playlist cards show instead
        }
        default: // soundcloud, radio
            return (root.results[root.source] ?? []).map(r => songRow(r, root.source,
                root.source !== "radio", root.source !== "radio"));
        }
    }
    // Songs that belong to a list (a playlist, the local files, your likes) play
    // with the rest of it around them, so next and previous follow the list.
    // A search result or a radio station plays alone.
    function activate(row) {
        const inList = !root.searching && (root.openPlaylist !== null || root.source === "local" || row.kind === "liked");
        if (row.kind === "player") MprisController.setActivePlayer(row.player);
        else if (row.kind === "liked" && !(row.queueable && row.ref)) root.playLiked(row.item);
        else if (String(row.ref).startsWith("spotify:")) {
            // a playlist has an address; Liked Songs does not, so its songs are sent along
            const ctx = !root.openPlaylist || root.searching ? []
                : root.openPlaylist.uri ? [root.openPlaylist.uri]
                : [JSON.stringify(root.rows.slice(Math.max(0, root.rows.findIndex(r => r.ref === row.ref) - 20)).slice(0, 100).map(r => r.ref))];
            root.toast(Translation.tr("Sending to Spotify… (it opens on a free workspace if it is closed)"));
            root.spotify(["play", row.ref].concat(ctx), Translation.tr("Playing on Spotify: %1").arg(row.title));
        }
        else if (inList) root.playList(root.rows.filter(r => r.ref && r.queueable), row.ref);
        else root.play(row.ref, row.title, row.art, row.dur, row.artist);
    }
    function queueRow(row) {
        if (String(row.ref).startsWith("spotify:")) root.spotify(["add", row.ref], Translation.tr("Added to the Spotify queue: %1").arg(row.title));
        else root.enqueue(row.ref, row.title, row.art, row.dur, row.artist);
    }

    // Built on opening, dropped a minute after closing. A plain flag (not
    // "open or timer running"): that dropped the window the moment it closed,
    // before its slide-down could play.
    property bool built: false
    Timer { id: keepBuilt; interval: 60000; onTriggered: if (!GlobalStates.musicPlayerOpen) root.built = false }
    LazyLoader {
        active: root.built
        component: PanelWindow {
            id: win
            // It comes from the music edge: the bottom, or the top when the
            // bar is at the bottom (the dashboard has that edge then).
            readonly property bool fromTop: Config.options.bar.bottom
            // (from how far it has slid, not from where it is: that depends on
            // the window's own height)
            visible: GlobalStates.musicPlayerOpen || sheet.away < 1
            screen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name) ?? Quickshell.screens[0]
            anchors { bottom: !fromTop; top: fromTop; left: true; right: true }
            implicitHeight: 860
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
                width: Math.min(1300, win.width - 80)
                // the queue on a clock stands under the columns and makes the sheet taller
                readonly property bool clockShown: AshuraSettings.queueClock && root.source !== "settings"
                    && PlayQueue.kind !== "none" && PlayQueue.upcoming.length > 0
                readonly property real baseHeight: 660
                height: sheet.baseHeight + (sheet.clockShown ? clockArea.clockHeight + 6 : 0)
                Behavior on height {
                    enabled: GlobalStates.musicPlayerOpen
                    NumberAnimation { duration: 240; easing.type: Easing.OutCubic }
                }
                anchors.horizontalCenter: parent.horizontalCenter
                property bool up: false
                Component.onCompleted: Qt.callLater(() => sheet.up = Qt.binding(() => GlobalStates.musicPlayerOpen))
                property real away: sheet.up ? 0 : 1     // 1: slid out past the edge
                Behavior on away { NumberAnimation { duration: 340; easing.type: Easing.OutCubic } }
                y: win.fromTop ? -sheet.away * (height + 10) : win.height - height + sheet.away * (height + 10)
                topLeftRadius: win.fromTop ? 0 : Appearance.rounding.verylarge
                topRightRadius: win.fromTop ? 0 : Appearance.rounding.verylarge
                bottomLeftRadius: win.fromTop ? Appearance.rounding.verylarge : 0
                bottomRightRadius: win.fromTop ? Appearance.rounding.verylarge : 0
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                focus: GlobalStates.musicPlayerOpen
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Escape) {
                        if (root.videoBig) root.videoBig = false; else root.close();
                        event.accepted = true;
                    }
                    else if (event.key === Qt.Key_Space && !search.activeFocus) { root.player?.togglePlaying(); event.accepted = true; }
                }

                // ---------------- The shared cava feed, only while open (the small
                // bars by the cover and the cover's beat pulse use it)
                Binding { target: CavaFeed; property: "wantMusic"; value: GlobalStates.musicPlayerOpen }
                Binding { target: PlayQueue; property: "wantPlayer"; value: GlobalStates.musicPlayerOpen }
                // ---------------- the queue on a clock, along the bottom
                Item {
                    id: clockArea
                    readonly property real clockHeight: queueClock.implicitHeight
                    x: 16 + 56 + 12
                    y: sheet.baseHeight - 10
                    width: sheet.width - x - 16
                    height: Math.max(0, sheet.height - y - 4)
                    clip: true
                    visible: sheet.height > sheet.baseHeight + 2
                    QueueClock {
                        id: queueClock
                        width: parent.width
                        onCloseRequested: AshuraSettings.queueClock = false
                    }
                }

                // ---------------- the middle and the right, beside the rail's resting width
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 16
                    anchors.leftMargin: 16 + 56 + 12
                    anchors.bottomMargin: 16 + sheet.height - sheet.baseHeight
                    spacing: 16

                    // ---------------- Settings (the gear at the bottom of the rail): in place of the list and the right side
                    Rectangle {
                        visible: root.source === "settings"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Appearance.rounding.large
                        color: Appearance.colors.colLayer1
                        clip: true
                        MusicSettingsPage {
                            anchors.fill: parent
                            anchors.margins: 14
                        }
                    }

                    // ---------------- The list
                    Rectangle {
                        visible: root.source !== "settings"
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: Appearance.rounding.large
                        color: Appearance.colors.colLayer1
                        clip: true

                        ColumnLayout {
                            anchors.fill: parent
                            anchors.margins: 14
                            spacing: 10

                            RowLayout {
                                Layout.fillWidth: true
                                spacing: 8
                                RippleButton {
                                    visible: root.openPlaylist !== null && !root.searching
                                    implicitWidth: 34; implicitHeight: 34; buttonRadius: 17
                                    onClicked: root.openPlaylist = null
                                    contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "arrow_back"; iconSize: 20; color: Appearance.colors.colOnLayer1 }
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: root.searching && root.hasGrid ? Translation.tr("Results")
                                        : root.openPlaylist ? root.openPlaylist.title
                                        : ({ playing: Translation.tr("Playing now"), liked: Translation.tr("Liked songs"),
                                             youtube: Translation.tr("YouTube · your playlists"), local: Translation.tr("Local files"),
                                             spotify: Translation.tr("Spotify · your playlists"), soundcloud: "SoundCloud",
                                             radio: Translation.tr("Internet radio") })[root.source] ?? ""
                                    font.pixelSize: Appearance.font.pixelSize.larger
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer1
                                }
                                RippleButton {
                                    visible: root.openPlaylist !== null && !root.searching && root.rows.length > 0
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
                                // Search
                                Rectangle {
                                    visible: root.source !== "playing" && !(root.source === "spotify" && !MusicExtras.spotifySignedIn)
                                    Layout.preferredWidth: 280
                                    implicitHeight: 38
                                    radius: 19
                                    color: Appearance.colors.colLayer2
                                    border.width: search.activeFocus ? 2 : 0
                                    border.color: Appearance.colors.colPrimary
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 14
                                        anchors.rightMargin: 10
                                        spacing: 8
                                        MaterialSymbol { text: root.busy ? "hourglass_top" : "search"; iconSize: 20; color: Appearance.colors.colSubtext }
                                        TextInput {
                                            id: search
                                            Layout.fillWidth: true
                                            clip: true
                                            font.family: Appearance.font.family.main
                                            font.pixelSize: Appearance.font.pixelSize.normal
                                            color: Appearance.colors.colOnLayer2
                                            Connections {
                                                target: root
                                                function onClearSearch() { search.text = ""; }
                                                function onFocusSearch() { search.forceActiveFocus(); }
                                            }
                                            readonly property bool searches: ["youtube", "spotify", "soundcloud", "radio"].includes(root.source)
                                            onTextChanged: {
                                                if (!searches) { root.query = text; return; }
                                                root.query = "";
                                                if (text === "" && root.results[root.source]) {
                                                    const r = Object.assign({}, root.results);
                                                    delete r[root.source];
                                                    root.results = r;   // back to what was open
                                                }
                                            }
                                            onAccepted: if (searches) root.search(text)
                                            Keys.onPressed: event => {
                                                if (event.key === Qt.Key_Escape) {
                                                    if (text !== "") text = ""; else root.close();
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
                                        RippleButton {
                                            visible: search.text !== ""
                                            implicitWidth: 24; implicitHeight: 24; buttonRadius: 12
                                            colBackground: "transparent"
                                            onClicked: search.text = ""
                                            contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "close"; iconSize: 16; color: Appearance.colors.colSubtext }
                                        }
                                    }
                                }
                            }

                            // Playlist cards (YouTube, Spotify)
                            GridView {
                                id: playlistGrid
                                visible: root.showGrid
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                clip: true
                                readonly property int cols: Math.max(2, Math.floor(width / 190))
                                cellWidth: width / cols
                                cellHeight: (root.source === "spotify" ? cellWidth : cellWidth * 9 / 16) + 54
                                model: root.results[root.gridKey] ?? []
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
                                                Layout.preferredHeight: root.source === "spotify" ? parent.width : parent.width * 9 / 16
                                                color: Appearance.colors.colLayer3
                                                topLeftRadius: Appearance.rounding.normal
                                                topRightRadius: Appearance.rounding.normal
                                                clip: true
                                                MaterialSymbol {
                                                    anchors.centerIn: parent
                                                    visible: plArt.status !== Image.Ready
                                                    text: plCard.modelData.id === "liked" ? "favorite" : "playlist_play"
                                                    fill: 1
                                                    iconSize: 40
                                                    color: Appearance.colors.colOnLayer2
                                                }
                                                Image { id: plArt; anchors.fill: parent; source: plCard.modelData.thumb ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 400 }
                                            }
                                            StyledText {
                                                Layout.fillWidth: true
                                                Layout.leftMargin: 10
                                                Layout.rightMargin: 10
                                                elide: Text.ElideRight
                                                text: plCard.modelData.title + ((plCard.modelData.count ?? null) !== null ? `  ·  ${plCard.modelData.count}` : "")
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
                                        onClicked: root.openList({ id: plCard.modelData.id, title: plCard.modelData.title, uri: plCard.modelData.uri ?? "" })
                                    }
                                }
                                Empty {
                                    area: playlistGrid
                                    visible: (root.results[root.gridKey] ?? []).length === 0
                                    symbol: root.busy ? "hourglass_top" : "playlist_play"
                                    text: root.busy ? Translation.tr("Loading your playlists…")
                                        : root.source === "spotify" ? Translation.tr("No Spotify playlists yet. Search above.")
                                        : Translation.tr("Search YouTube above. Your playlists show here once Firefox is signed in to YouTube.")
                                }
                            }

                            // Songs
                            ListView {
                                id: list
                                visible: !root.showGrid && !(root.source === "spotify" && !MusicExtras.spotifySignedIn)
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
                                    onQueued: root.queueRow(modelData)
                                    onRemoved: root.dismiss(modelData.player)
                                }
                                Empty {
                                    area: list
                                    visible: root.rows.length === 0
                                    symbol: root.busy ? "hourglass_top" : ({ playing: "music_off", liked: "favorite", local: "folder_open", soundcloud: "cloud", radio: "radio" })[root.source] ?? "music_note"
                                    text: root.busy ? Translation.tr("Loading…") : ({
                                        playing: Translation.tr("Nothing is playing. Pick a song from YouTube, Spotify or your files."),
                                        liked: Translation.tr("Songs you heart in the music bar show up here."),
                                        local: Translation.tr("No music in ~/Music yet. Put mp3, flac, m4a, opus or ogg files there."),
                                        soundcloud: Translation.tr("Search SoundCloud and press Enter."),
                                        radio: Translation.tr("Search a station by name, like \"lofi\" or \"jazz\".")
                                    })[root.source] ?? Translation.tr("Nothing here")
                                }
                            }

                            // Spotify before sign-in
                            InfoCard {
                                visible: root.source === "spotify" && !MusicExtras.spotifySignedIn
                                symbol: "key"
                                title: Translation.tr("Sign in to browse Spotify here")
                                text: !MusicExtras.spotifyConfigured
                                    ? Translation.tr("First make a Spotify app at developer.spotify.com/dashboard (any name, redirect URI http://127.0.0.1:8898/callback, Web API) and put its Client ID in ~/.config/ashura/spotify.json as {\"client_id\": \"...\"}. Until then Spotify still plays, and is controlled here, when its app is open.")
                                    : spotifyLogin.running
                                    ? Translation.tr("Say yes to Ashura in the browser tab that opened, then come back here. This waits up to 3 minutes.")
                                    : Translation.tr("Once, to see your playlists and liked songs here. Your browser opens on Spotify; say yes and come back. Until then Spotify still plays, and is controlled here, when its app is open.")
                                button: !MusicExtras.spotifyConfigured ? ""
                                    : spotifyLogin.running ? Translation.tr("Waiting for the browser…") : Translation.tr("Sign in")
                                buttonEnabled: !spotifyLogin.running
                                onButtonClicked: spotifyLogin.running = true
                            }
                            Item { visible: root.source === "spotify" && !MusicExtras.spotifySignedIn; Layout.fillHeight: true }

                            StyledText {
                                Layout.alignment: Qt.AlignHCenter
                                visible: root.toastText !== ""
                                text: root.toastText
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colPrimary
                            }
                        }
                    }

                    // ---------------- The right side: scrolls, so the whole queue is reachable
                    StyledFlickable {
                        id: rightSide
                        visible: root.source !== "settings"
                        Layout.preferredWidth: 340
                        Layout.maximumWidth: 340
                        Layout.fillWidth: false
                        Layout.fillHeight: true
                        clip: true
                        contentHeight: rightCol.implicitHeight
                        interactive: !queueList.dragging

                        ColumnLayout {
                            id: rightCol
                            width: rightSide.width
                            spacing: 8

                            // The stage
                            Rectangle {
                                id: stage
                                // the video or the lyrics; without them, the three covers
                                readonly property bool covers: !root.lyricsMode && !(root.videoMode && root.currentIsYoutube)
                                Layout.alignment: Qt.AlignHCenter
                                implicitWidth: 340
                                implicitHeight: root.lyricsMode ? 260 : stage.covers ? 200 : 191
                                Behavior on implicitHeight { NumberAnimation { duration: 200 } }
                                radius: Appearance.rounding.large
                                color: stage.covers ? "transparent" : root.videoMode && root.currentIsYoutube && !root.lyricsMode ? "black" : Appearance.colors.colSecondaryContainer
                                clip: true
                                TripleCovers {
                                    visible: stage.covers
                                    anchors.centerIn: parent
                                    big: 196
                                    small: 62
                                    gap: 8
                                    hovering: stageHover.hovered
                                    last: PlayQueue.last
                                    now: PlayQueue.now
                                    next: PlayQueue.next
                                    onLastClicked: {
                                        if (PlayQueue.kind === "ours" && PlayQueue.isOurs && PlayQueue.at > 0) PlayQueue.jump(PlayQueue.at - 1);
                                        else MprisController.previous();
                                    }
                                    onNextClicked: MprisController.next()
                                    onNowClicked: root.player?.togglePlaying()
                                }
                                HoverHandler { id: stageHover }
                                VideoOutput {
                                    id: stageVideoOut
                                    anchors.fill: parent
                                    visible: root.videoMode && !root.lyricsMode && !root.videoBig && root.currentIsYoutube && root.videoSource !== ""
                                    fillMode: VideoOutput.PreserveAspectFit
                                }
                                // Lyrics: synced lines, the current one bright; click a line to jump there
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
                                            opacity: Lyrics.synced && Math.abs(index - Lyrics.index) > 3 ? 0.5 : 1
                                            MouseArea {
                                                anchors.fill: parent
                                                enabled: parent.modelData.t >= 0
                                                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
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
                                        text: Lyrics.status === "searching" ? Translation.tr("Looking for lyrics…") : Translation.tr("No lyrics found for this song")
                                        color: Appearance.colors.colSubtext
                                    }
                                }
                                // Stage buttons: open the song's page, video big, video, lyrics
                                Row {
                                    anchors { right: parent.right; top: parent.top; margins: 6 }
                                    spacing: 4
                                    StageButton {
                                        visible: root.openUrl !== ""
                                        symbol: "open_in_new"
                                        tip: root.openUrl.includes("spotify") ? Translation.tr("Open in Spotify") : Translation.tr("Open the page (YouTube...)")
                                        onActivated: Qt.openUrlExternally(root.openUrl)
                                    }
                                    StageButton {
                                        visible: root.videoMode && root.currentIsYoutube && !root.lyricsMode
                                        symbol: "fullscreen"
                                        tip: Translation.tr("Make the video big")
                                        onActivated: root.videoBig = true
                                    }
                                    StageButton {
                                        visible: root.currentIsYoutube
                                        symbol: root.videoMode ? "image" : "videocam"
                                        on: root.videoMode
                                        tip: root.videoMode ? Translation.tr("Show the cover") : Translation.tr("Show the video")
                                        onActivated: { root.videoMode = !root.videoMode; if (root.videoMode) root.lyricsMode = false; }
                                    }
                                    StageButton {
                                        visible: root.player !== null
                                        symbol: "lyrics"
                                        on: root.lyricsMode
                                        tip: root.lyricsMode ? Translation.tr("Hide the lyrics") : Translation.tr("Show the lyrics")
                                        onActivated: { root.lyricsMode = !root.lyricsMode; if (root.lyricsMode) root.videoMode = false; }
                                    }
                                }
                            }

                            // Visualizer: bars mirrored up and down from a centre line
                            Row {
                                id: stageBars
                                Layout.alignment: Qt.AlignHCenter
                                Layout.preferredWidth: 260
                                Layout.preferredHeight: 30
                                spacing: 3
                                readonly property int count: 40
                                Repeater {
                                    model: stageBars.count
                                    delegate: Item {
                                        required property int index
                                        width: (stageBars.width - stageBars.spacing * (stageBars.count - 1)) / stageBars.count
                                        height: stageBars.height
                                        readonly property real level: CavaFeed.running ? Math.min(1, (CavaFeed.points[Math.round(index / stageBars.count * 30)] ?? 0) / CavaFeed.peak) : 0
                                        Rectangle {
                                            anchors.centerIn: parent
                                            width: parent.width
                                            height: Math.max(2, parent.height * parent.level)
                                            radius: width / 2
                                            color: Appearance.colors.colPrimary
                                            opacity: 0.5 + parent.level * 0.5
                                            Behavior on height { NumberAnimation { duration: 70 } }
                                        }
                                    }
                                }
                            }
                            TitleSlider {
                                Layout.fillWidth: true
                                Layout.preferredHeight: 74
                                Layout.topMargin: 4
                                titleSize: 26
                                wheelSeeks: true
                                live: GlobalStates.musicPlayerOpen
                                player: root.player
                                title: root.player ? (StringUtils.cleanMusicTitle(root.player.trackTitle) || Translation.tr("Unknown track"))
                                    : root.pendingTitle !== "" ? root.pendingTitle : Translation.tr("Nothing playing")
                                subtitle: root.pendingTitle !== "" && (root.player?.trackTitle ?? "") !== root.pendingTitle ? Translation.tr("Starting…") : MusicExtras.artistFor(root.player)
                            }

                            RowLayout {
                                Layout.alignment: Qt.AlignHCenter
                                spacing: 6
                                IconButton {
                                    visible: MprisController.shuffleSupported
                                    symbol: "shuffle"; on: MprisController.hasShuffle
                                    onActivated: MprisController.setShuffle(!MprisController.hasShuffle)
                                }
                                IconButton { symbol: "skip_previous"; size: 34; onActivated: PlayQueue.previous() }
                                RippleButton {
                                    implicitWidth: 56; implicitHeight: 56
                                    buttonRadius: Appearance.rounding.large
                                    colBackground: Appearance.colors.colPrimary
                                    colBackgroundHover: Appearance.colors.colPrimaryHover
                                    onClicked: root.player?.togglePlaying()
                                    contentItem: Item {
                                        MaterialSymbol {
                                            readonly property bool playing: root.player?.isPlaying ?? false
                                            anchors.centerIn: parent
                                            // the play glyph sits right of centre here; measured, -1 px centres it
                                            anchors.horizontalCenterOffset: playing ? 0 : -1
                                            text: playing ? "pause" : "play_arrow"
                                            fill: 1; iconSize: 32
                                            color: Appearance.colors.colOnPrimary
                                        }
                                    }
                                }
                                IconButton { symbol: "skip_next"; size: 34; onActivated: root.player?.next() }
                                IconButton {
                                    visible: MprisController.loopSupported
                                    symbol: MprisController.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                                    on: MprisController.loopState !== MprisLoopState.None
                                    onActivated: MprisController.setLoopState(MprisController.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                                        : MprisController.loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None)
                                }
                            }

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

                            // ---- The queue: every song, drag the handle to reorder
                            RowLayout {
                                visible: !sheet.clockShown
                                Layout.fillWidth: true
                                Layout.topMargin: 6
                                StyledText {
                                    Layout.fillWidth: true
                                    text: Translation.tr("Queue") + (queueList.count > 0 ? `  ·  ${queueList.count}` : "")
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colOnLayer0
                                }
                                IconButton {
                                    visible: PlayQueue.upcoming.length > 0
                                    size: 28
                                    symbol: "schedule"
                                    onActivated: AshuraSettings.queueClock = true
                                }
                                RippleButton {
                                    visible: queueList.count > 0
                                    implicitHeight: 26
                                    implicitWidth: clearText.implicitWidth + 18
                                    buttonRadius: 13
                                    colBackground: "transparent"
                                    colBackgroundHover: Appearance.colors.colLayer1Hover
                                    onClicked: root.run(["clear"])
                                    contentItem: StyledText { id: clearText; anchors.centerIn: parent; text: Translation.tr("Clear"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                                }
                            }
                            StyledText {
                                visible: queueList.count === 0 && !sheet.clockShown
                                Layout.fillWidth: true
                                wrapMode: Text.Wrap
                                text: MusicExtras.isSpotify && MusicExtras.spotifyQueue.length > 0
                                    ? Translation.tr("Spotify's queue. Spotify lets apps add songs here, but not move or remove them.")
                                    : Translation.tr("Nothing queued. Use the queue button on a song to add it.")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                            // Spotify's own queue, read only
                            Repeater {
                                model: queueList.count === 0 && MusicExtras.isSpotify && !sheet.clockShown ? MusicExtras.spotifyQueue : []
                                delegate: RowLayout {
                                    required property var modelData
                                    Layout.fillWidth: true
                                    Layout.preferredHeight: 44
                                    spacing: 8
                                    Rectangle {
                                        implicitWidth: 36; implicitHeight: 36; radius: 4; clip: true
                                        color: Appearance.colors.colLayer2
                                        Image { anchors.fill: parent; source: parent.parent.modelData.thumb ?? ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 80 }
                                    }
                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 0
                                        StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.parent.modelData.title; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
                                        StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: parent.parent.modelData.channel ?? ""; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                                    }
                                }
                            }
                            ListView {
                                id: queueList
                                visible: !sheet.clockShown
                                Layout.fillWidth: true
                                Layout.preferredHeight: contentHeight
                                interactive: false
                                spacing: 2
                                readonly property real rowHeight: 46
                                property int dragFrom: -1
                                property int dropAt: -1
                                readonly property bool dragging: dragFrom >= 0
                                model: root.queueItems.map((it, i) => Object.assign({ index: i }, it)).filter(it => it.index > root.queuePos)
                                delegate: Rectangle {
                                    id: qRow
                                    required property var modelData
                                    required property int index
                                    width: ListView.view.width
                                    height: queueList.rowHeight
                                    radius: Appearance.rounding.small
                                    readonly property bool dragged: queueList.dragFrom === index
                                    color: dragged ? Appearance.colors.colSecondaryContainer : qMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                                    opacity: dragged ? 0.6 : 1
                                    // where it lands
                                    Rectangle {
                                        visible: queueList.dragging && queueList.dropAt === qRow.index && !qRow.dragged
                                        anchors { left: parent.left; right: parent.right; top: queueList.dropAt < queueList.dragFrom ? parent.top : undefined; bottom: queueList.dropAt > queueList.dragFrom ? parent.bottom : undefined }
                                        height: 2
                                        color: Appearance.colors.colPrimary
                                    }
                                    MouseArea {
                                        id: qMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.run(["jump", String(qRow.modelData.index)])
                                    }
                                    RowLayout {
                                        anchors.fill: parent
                                        anchors.leftMargin: 2
                                        anchors.rightMargin: 4
                                        spacing: 6
                                        // drag handle
                                        Item {
                                            implicitWidth: 22
                                            Layout.fillHeight: true
                                            MaterialSymbol { anchors.centerIn: parent; text: "drag_indicator"; iconSize: 18; color: Appearance.colors.colSubtext }
                                            MouseArea {
                                                anchors.fill: parent
                                                cursorShape: qRow.dragged ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                                                preventStealing: true
                                                onPressed: { queueList.dragFrom = qRow.index; queueList.dropAt = qRow.index; }
                                                onPositionChanged: event => {
                                                    const p = mapToItem(queueList.contentItem, event.x, event.y);
                                                    queueList.dropAt = Math.max(0, Math.min(queueList.count - 1, Math.floor(p.y / (queueList.rowHeight + queueList.spacing))));
                                                }
                                                onReleased: {
                                                    const from = queueList.model[queueList.dragFrom]?.index;
                                                    const to = queueList.model[queueList.dropAt]?.index;
                                                    if (from !== undefined && to !== undefined && from !== to) root.run(["moveto", String(from), String(to)]);
                                                    queueList.dragFrom = -1;
                                                    queueList.dropAt = -1;
                                                }
                                            }
                                        }
                                        Rectangle {
                                            implicitWidth: 56; implicitHeight: 32; radius: 4; clip: true
                                            color: Appearance.colors.colLayer2
                                            Image { anchors.fill: parent; source: qRow.modelData.thumb || MusicExtras.artByTitle[qRow.modelData.title] || ""; fillMode: Image.PreserveAspectCrop; asynchronous: true; sourceSize.width: 120 }
                                        }
                                        StyledText {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: StringUtils.cleanMusicTitle(qRow.modelData.title)
                                            font.pixelSize: Appearance.font.pixelSize.small
                                            color: Appearance.colors.colOnLayer1
                                        }
                                        RippleButton {
                                            visible: qMouse.containsMouse || removeHover.hovered
                                            implicitWidth: 26; implicitHeight: 26; buttonRadius: 13
                                            colBackground: "transparent"
                                            colBackgroundHover: Appearance.colors.colLayer2Hover
                                            onClicked: root.run(["remove", String(qRow.modelData.index)])
                                            HoverHandler { id: removeHover }
                                            contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "close"; iconSize: 16; color: Appearance.colors.colOnLayer1 }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }

                // ---------------- The sources rail: slim, widens over the list while hovered
                Rectangle {
                    id: rail
                    x: 12
                    y: 16
                    z: 5
                    height: parent.height - 32
                    readonly property bool wide: railHover.hovered
                    width: wide ? 220 : 56
                    Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                    radius: Appearance.rounding.large
                    color: wide ? Appearance.colors.colLayer1Base : "transparent"
                    border.width: wide ? 1 : 0
                    border.color: Appearance.colors.colLayer0Border
                    clip: true
                    HoverHandler { id: railHover }

                    ColumnLayout {
                        anchors.fill: parent
                        anchors.margins: 4
                        spacing: 4
                        Item { implicitHeight: 4 }
                        SourceRow { wide: rail.wide; key: "playing"; symbol: "graphic_eq"; label: Translation.tr("Playing now"); count: MprisController.players.length }
                        SourceRow { wide: rail.wide; key: "liked"; symbol: "favorite"; label: Translation.tr("Liked"); count: MusicExtras.likedSongs.length }
                        SourceRow { wide: rail.wide; key: "youtube"; symbol: "smart_display"; label: "YouTube"; brand: "youtube" }
                        SourceRow { wide: rail.wide; key: "local"; symbol: "folder_open"; label: Translation.tr("Local files") }
                        SourceRow { wide: rail.wide; key: "spotify"; symbol: "library_music"; label: "Spotify"; brand: "spotify" }
                        Repeater {
                            model: root.allExtras.filter(x => root.extraSources.includes(x.key))
                            delegate: SourceRow {
                                required property var modelData
                                wide: rail.wide
                                key: modelData.key; symbol: modelData.symbol; label: modelData.label
                                removable: true
                            }
                        }
                        // + more services
                        Rectangle {
                            id: addSource
                            property bool open: false
                            visible: root.allExtras.some(x => !root.extraSources.includes(x.key))
                            Layout.fillWidth: true
                            implicitHeight: open && rail.wide ? addCol.implicitHeight + 8 : 40
                            radius: 20
                            color: open && rail.wide ? Appearance.colors.colLayer2 : addMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                            clip: true
                            onVisibleChanged: if (!rail.wide) open = false
                            MouseArea {
                                id: addMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: addSource.open = !addSource.open
                            }
                            ColumnLayout {
                                id: addCol
                                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 4 }
                                spacing: 2
                                RowLayout {
                                    Layout.preferredHeight: 32
                                    Layout.leftMargin: 12
                                    spacing: 12
                                    MaterialSymbol { text: addSource.open && rail.wide ? "close" : "add"; iconSize: 20; color: Appearance.colors.colOnLayer0 }
                                    StyledText { visible: rail.wide; text: Translation.tr("More services"); color: Appearance.colors.colOnLayer0 }
                                }
                                Repeater {
                                    model: addSource.open && rail.wide ? root.allExtras.filter(x => !root.extraSources.includes(x.key)) : []
                                    delegate: RippleButton {
                                        required property var modelData
                                        Layout.fillWidth: true
                                        implicitHeight: 34
                                        buttonRadius: 17
                                        colBackground: Appearance.colors.colLayer3
                                        onClicked: {
                                            Config.options.musicPlayer.extraSources = root.extraSources.concat([modelData.key]);
                                            addSource.open = false;
                                            root.source = modelData.key;
                                        }
                                        contentItem: RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            spacing: 8
                                            MaterialSymbol { text: modelData.symbol; iconSize: 18; color: Appearance.colors.colOnLayer3 }
                                            StyledText { Layout.fillWidth: true; text: modelData.label; color: Appearance.colors.colOnLayer3 }
                                        }
                                    }
                                }
                            }
                        }
                        Item { Layout.fillHeight: true }
                        SourceRow { wide: rail.wide; key: "settings"; symbol: "tune"; label: Translation.tr("Settings") }
                        Item { implicitHeight: 2 }
                    }
                }

                // ---------------- The video, big
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: 16
                    z: 10
                    visible: root.videoBig && root.videoMode && root.currentIsYoutube
                    radius: Appearance.rounding.large
                    color: "black"
                    VideoOutput {
                        id: bigVideoOut
                        anchors.fill: parent
                        fillMode: VideoOutput.PreserveAspectFit
                    }
                    StageButton {
                        anchors { right: parent.right; top: parent.top; margins: 10 }
                        symbol: "fullscreen_exit"
                        tip: Translation.tr("Make the video small (Esc)")
                        onActivated: root.videoBig = false
                    }
                }

                // One video stream; it shows in the small or the big frame. No
                // audio output: the sound comes from the player.
                MediaPlayer {
                    id: stageVideo
                    source: root.videoSource
                    videoOutput: root.videoBig ? bigVideoOut : stageVideoOut
                    onMediaStatusChanged: {
                        if (mediaStatus === MediaPlayer.LoadedMedia || mediaStatus === MediaPlayer.BufferedMedia) {
                            stageVideo.setPosition(Math.round((root.player?.position ?? 0) * 1000));
                            if (root.player?.isPlaying) stageVideo.play();
                        }
                    }
                }
                Timer {
                    interval: 1500; repeat: true
                    running: root.videoMode && root.videoSource !== ""
                    onTriggered: {
                        const want = (root.player?.position ?? 0) * 1000;
                        if (Math.abs(stageVideo.position - want) > 700) stageVideo.setPosition(Math.round(want));
                        if (root.player?.isPlaying && stageVideo.playbackState !== MediaPlayer.PlayingState) stageVideo.play();
                        if (!root.player?.isPlaying && stageVideo.playbackState === MediaPlayer.PlayingState) stageVideo.pause();
                    }
                }
            }
        }
    }

    component StageButton: RippleButton {
        id: sb
        property string symbol
        property string tip
        property bool on: false
        signal activated()
        implicitWidth: 30; implicitHeight: 30; buttonRadius: 15
        colBackground: on ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
        colBackgroundHover: on ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer1Hover
        onClicked: sb.activated()
        contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: sb.symbol; iconSize: 18; color: sb.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0 }
        StyledToolTip { text: sb.tip }
    }

    component SourceRow: Rectangle {
        id: srcItem
        property string key
        property string symbol
        property string label
        property int count: -1
        property string brand: ""   // "youtube" or "spotify": the logo stands for the icon
        property bool removable: false
        property bool wide: false   // the rail is open (passed in: the rail lives in the window)
        readonly property bool here: root.source === key
        Layout.fillWidth: true
        implicitHeight: 40
        radius: 20
        color: here ? Appearance.colors.colSecondaryContainer : srcMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 12
            spacing: 12
            Item {
                implicitWidth: 20
                implicitHeight: 20
                MaterialSymbol {
                    visible: srcItem.brand === ""
                    anchors.centerIn: parent
                    text: srcItem.symbol; iconSize: 20; fill: srcItem.here ? 1 : 0
                    color: srcItem.here ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
                }
                SourceIcon {
                    visible: srcItem.brand !== ""
                    anchors.centerIn: parent
                    source: srcItem.brand
                    size: 19
                }
            }
            StyledText {
                visible: srcItem.wide
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: srcItem.label
                font.weight: srcItem.here ? Font.DemiBold : Font.Normal
                color: srcItem.here ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
            }
            StyledText {
                visible: srcItem.wide && srcItem.count > 0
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
                if (srcItem.key !== "playing" && srcItem.key !== "settings") root.focusSearch();
            }
        }
        StyledToolTip { extraVisibleCondition: srcMouse.containsMouse && srcItem.removable; text: Translation.tr("Right click to remove") }
    }

    component SongRow: Rectangle {
        id: song
        property var row
        signal activated()
        signal queued()
        signal removed()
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
        Timer {
            readonly property string ref: String(song.row?.ref ?? "")
            interval: 350
            running: songMouse.containsMouse && ref !== "" && !ref.startsWith("radio:") && !ref.startsWith("/") && !ref.startsWith("spotify:")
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
                    text: song.row?.kind === "liked" ? "favorite" : "music_note"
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
                    SourceIcon { visible: (song.row?.mark ?? "") !== ""; source: song.row?.mark ?? ""; size: 12 }
                    StyledText { Layout.fillWidth: true; elide: Text.ElideRight; text: song.row?.sub ?? ""; font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                }
            }
            RippleButton {
                visible: (song.row?.queueable ?? false) && (songMouse.containsMouse || queueHover.hovered)
                implicitWidth: 34; implicitHeight: 34; buttonRadius: 17
                colBackground: Appearance.colors.colLayer2
                onClicked: song.queued()
                HoverHandler { id: queueHover }
                contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "playlist_add"; iconSize: 20; color: Appearance.colors.colOnLayer2 }
                StyledToolTip { text: Translation.tr("Add to the queue") }
            }
            // "Playing now": stop this one and take it off the list
            RippleButton {
                visible: song.row?.kind === "player" && (songMouse.containsMouse || dropHover.hovered)
                implicitWidth: 34; implicitHeight: 34; buttonRadius: 17
                colBackground: Appearance.colors.colLayer2
                onClicked: song.removed()
                HoverHandler { id: dropHover }
                contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "close"; iconSize: 18; color: Appearance.colors.colOnLayer2 }
                StyledToolTip { text: Translation.tr("Stop and remove") }
            }
            MaterialSymbol {
                text: song.current ? "graphic_eq" : "play_arrow"
                iconSize: 22
                fill: 1
                visible: song.current || songMouse.containsMouse || queueHover.hovered || dropHover.hovered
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
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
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
        property string button: ""          // a button under the text, when set
        property bool buttonEnabled: true
        signal buttonClicked()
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
                RippleButton {
                    visible: info.button !== ""
                    // Not "enabled: false": a disabled button loses its colour here.
                    Layout.topMargin: 4
                    implicitHeight: 34
                    implicitWidth: infoButtonText.implicitWidth + 32
                    buttonRadius: 17
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    opacity: info.buttonEnabled ? 1 : 0.7
                    onClicked: if (info.buttonEnabled) info.buttonClicked()
                    contentItem: StyledText {
                        id: infoButtonText
                        anchors.centerIn: parent
                        text: info.button
                        color: Appearance.colors.colOnPrimary
                    }
                }
            }
        }
    }
}
