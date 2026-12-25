pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/*
 * Ashura: what the music bar knows beyond MPRIS.
 *
 *   nextTitle / nextArtist   what plays next. Spotify only, through
 *                            scripts/ashura/ashura-spotify (Web API sign-in);
 *                            other players do not share their queue, so it
 *                            stays empty for them.
 *   liked / toggleLike()     Spotify songs: the Spotify library (when signed
 *                            in). Anything else, or Spotify without sign-in:
 *                            Ashura's own list, ~/.config/ashura/liked.json.
 *
 * It asks Spotify for the queue on every new song, so "next" is already there when
 * the bar comes up, and again every so often while something shows it (`wanted`).
 */
Singleton {
    id: root
    property bool wanted: false
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property string script: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-spotify`

    readonly property bool isSpotify: {
        const p = root.player;
        if (!p) return false;
        return `${p.identity ?? ""} ${p.desktopEntry ?? ""} ${p.dbusName ?? ""}`.toLowerCase().includes("spotify");
    }
    // "/com/spotify/track/<id>" or "spotify:track:<id>" -> "<id>"
    readonly property string spotifyId: {
        if (!root.isSpotify) return "";
        const raw = String(root.player?.metadata?.["mpris:trackid"] ?? "");
        const m = raw.match(/track[\/:]([A-Za-z0-9]+)$/);
        return m ? m[1] : "";
    }
    property bool spotifySignedIn: false
    property bool spotifyConfigured: true   // a client id is in ~/.config/ashura/spotify.json

    property var spotifyQueue: []   // what Spotify plays next (it lets apps read and add, not edit)
    property string nextTitle: ""
    property string nextArtist: ""
    property bool spotifyLiked: false

    readonly property string title: root.player?.trackTitle ?? ""
    readonly property string artist: root.player?.trackArtist ?? ""
    readonly property bool useSpotifyLibrary: root.isSpotify && root.spotifySignedIn && root.spotifyId !== ""
    readonly property bool liked: root.useSpotifyLibrary ? root.spotifyLiked
        : localAdapter.items.some(it => it.title === root.title && it.artist === root.artist)

    function toggleLike() {
        if (root.title === "") return;
        if (root.useSpotifyLibrary) {
            if (likeProc.running) return;
            root.spotifyLiked = !root.spotifyLiked;          // show it at once
            likeProc.forId = root.spotifyId;
            likeProc.command = [root.script, root.spotifyLiked ? "like" : "unlike", root.spotifyId];
            likeProc.running = true;
            return;
        }
        if (root.liked) {
            localAdapter.items = localAdapter.items.filter(it => !(it.title === root.title && it.artist === root.artist));
        } else {
            localAdapter.items = localAdapter.items.concat([{
                title: root.title, artist: root.artistFor(root.player),
                art: root.artFor(root.player), ref: root.refByTitle[root.title] ?? "",
                url: String(root.player?.metadata?.["xesam:url"] ?? ""),
                from: root.player?.identity ?? "", at: new Date().toISOString()
            }]);
        }
    }

    // ---- Where a song comes from (the music bar's source mark)
    // "spotify", "youtube", "local", or "web" / "other"
    function sourceOf(player) {
        if (!player) return "other";
        const who = `${player.identity ?? ""} ${player.desktopEntry ?? ""} ${player.dbusName ?? ""}`.toLowerCase();
        const url = String(player.metadata?.["xesam:url"] ?? "").toLowerCase();
        if (who.includes("spotify")) return "spotify";
        if (url.includes("youtube.com") || url.includes("youtu.be") || url.includes("googlevideo.com")) return "youtube";
        if (url.startsWith("file://") || url.startsWith("/")) return "local";
        if (who.includes("firefox") || who.includes("chrom") || who.includes("brave")) return "web";
        return "other";
    }
    function sourceColour(source) {
        return source === "spotify" ? "#1ed760" : source === "youtube" ? "#ff4e45"
            : source === "local" ? "#4fa3ff" : "#9e9e9e";
    }
    function sourceName(source) {
        return source === "spotify" ? "Spotify" : source === "youtube" ? "YouTube"
            : source === "local" ? Translation.tr("Local file") : source === "web" ? Translation.tr("Browser") : Translation.tr("Player");
    }
    readonly property string source: root.sourceOf(root.player)
    // Cover art for songs whose player has none (YouTube audio played by
    // ashura-play): the full player remembers the video thumbnail by title.
    property var artByTitle: ({})
    function rememberArt(title, url) {
        const m = Object.assign({}, root.artByTitle);
        m[title] = url;
        root.artByTitle = m;
    }
    // The full player's YouTube id (or page / file) by title, for likes
    property var refByTitle: ({})
    function rememberRef(title, ref) {
        const m = Object.assign({}, root.refByTitle);
        m[title] = ref;
        root.refByTitle = m;
    }
    // The channel by title, for the same songs: mpv plays a bare audio stream, so
    // its player never says who made it
    property var artistByTitle: ({})
    function rememberArtist(title, artist) {
        if (!title || !artist || root.artistByTitle[title] === artist) return;
        const m = Object.assign({}, root.artistByTitle);
        m[title] = artist;
        root.artistByTitle = m;
    }
    // the same three for a whole list at once
    function rememberSongs(rows) {
        const art = Object.assign({}, root.artByTitle), ref = Object.assign({}, root.refByTitle), by = Object.assign({}, root.artistByTitle);
        for (const r of rows) {
            if (r.art) art[r.title] = r.art;
            if (r.ref) ref[r.title] = r.ref;
            if (r.artist) by[r.title] = r.artist;
        }
        root.artByTitle = art; root.refByTitle = ref; root.artistByTitle = by;
    }
    function artistFor(player) {
        if (!player) return "";
        return player.trackArtist || (root.artistByTitle[player.trackTitle] ?? "");
    }
    // Fill in a liked song's cover and YouTube id once found
    function setLikedMatch(title, artist, art, ref) {
        localAdapter.items = localAdapter.items.map(it => (it.title === title && it.artist === artist)
            ? Object.assign({}, it, { art: it.art || art, ref: it.ref || ref }) : it);
    }
    function artFor(player) {
        if (!player) return "";
        return player.trackArtUrl || (root.artByTitle[player.trackTitle] ?? "");
    }
    readonly property var likedSongs: localAdapter.items

    // ---- Spotify
    function refresh() {
        if (!root.isSpotify || !root.spotifySignedIn) {
            root.nextTitle = ""; root.nextArtist = ""; root.spotifyQueue = [];
            return;
        }
        // one already on its way is for the song before: ask again after it
        if (queueProc.running) again.restart();
        else queueProc.running = true;
        if (root.spotifyId !== "") {
            if (likedProc.running) again.restart();
            else {
                likedProc.forId = root.spotifyId;
                likedProc.command = [root.script, "liked", root.spotifyId];
                likedProc.running = true;
            }
        }
    }
    Timer { id: again; interval: 900; onTriggered: root.refresh() }
    onWantedChanged: { if (wanted) root.recheck(); root.refresh(); }
    Component.onCompleted: root.recheck()
    // Ask again whether Spotify is signed in (after "ashura-spotify login",
    // the player opening, or picking the Spotify source)
    function recheck() { if (!statusProc.running) statusProc.running = true; }
    onSpotifyIdChanged: {
        root.spotifyLiked = false;
        // the one that was next is playing now: drop it at once, then ask
        const at = root.spotifyQueue.findIndex(t => String(t.id).endsWith(root.spotifyId));
        if (root.spotifyId !== "" && at >= 0) root.spotifyQueue = root.spotifyQueue.slice(at + 1);
        root.refresh();
        again.restart();
    }
    onIsSpotifyChanged: root.refresh()
    onSpotifySignedInChanged: root.refresh()
    Timer { interval: 15000; repeat: true; running: root.wanted && root.isSpotify && root.spotifySignedIn; onTriggered: root.refresh() }

    Process {
        id: statusProc
        command: [root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    root.spotifySignedIn = s.signedIn === true;
                    root.spotifyConfigured = s.configured !== false;
                } catch (e) {}
            }
        }
    }
    Process {
        id: queueProc
        command: [root.script, "queue"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const q = JSON.parse(text);
                    const n = (q.next ?? [])[0];
                    root.nextTitle = n?.title ?? "";
                    root.nextArtist = n?.artist ?? "";
                    root.spotifyQueue = q.upcoming ?? [];
                } catch (e) {}
            }
        }
    }
    Process {
        id: likedProc
        property string forId
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.liked !== undefined && likedProc.forId === root.spotifyId) root.spotifyLiked = r.liked; } catch (e) {} } }
    }
    Process {
        id: likeProc
        property string forId
        stdout: StdioCollector {
            onStreamFinished: {
                let r = {};
                try { r = JSON.parse(text); } catch (e) { r = { error: "no answer" }; }
                if (r.error === undefined) return;
                // it did not take: the heart goes back, and say why
                if (likeProc.forId === root.spotifyId) root.spotifyLiked = !root.spotifyLiked;
                Quickshell.execDetached(["notify-send", "-a", "Ashura", Translation.tr("Spotify did not save that"), String(r.error)]);
            }
        }
    }

    // ---- Ashura's own liked list
    FileView {
        path: `${FileUtils.trimFileProtocol(Directories.home)}/.config/ashura/liked.json`
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: localAdapter
            property list<var> items: []
        }
    }
}
