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
 * It only asks Spotify while something shows it (`wanted`, the music bar).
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
            root.spotifyLiked = !root.spotifyLiked;          // show it at once
            likeProc.command = [root.script, root.spotifyLiked ? "like" : "unlike", root.spotifyId];
            likeProc.running = true;
            return;
        }
        if (root.liked) {
            localAdapter.items = localAdapter.items.filter(it => !(it.title === root.title && it.artist === root.artist));
        } else {
            localAdapter.items = localAdapter.items.concat([{
                title: root.title, artist: root.artist,
                art: root.artFor(root.player), ref: root.refByTitle[root.title] ?? "",
                url: String(root.player?.metadata?.["xesam:url"] ?? ""),
                from: root.player?.identity ?? "", at: new Date().toISOString()
            }]);
        }
    }

    // ---- Where a song comes from (the music bar's source dot)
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
        if (!root.wanted || !root.isSpotify || !root.spotifySignedIn) {
            root.nextTitle = ""; root.nextArtist = ""; root.spotifyQueue = [];
            return;
        }
        if (!queueProc.running) queueProc.running = true;
        if (root.spotifyId !== "" && !likedProc.running) {
            likedProc.command = [root.script, "liked", root.spotifyId];
            likedProc.running = true;
        }
    }
    onWantedChanged: { if (wanted) root.recheck(); root.refresh(); }
    // Ask again whether Spotify is signed in (after "ashura-spotify login",
    // the player opening, or picking the Spotify source)
    function recheck() { if (!statusProc.running) statusProc.running = true; }
    onSpotifyIdChanged: root.refresh()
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
        stdout: StdioCollector { onStreamFinished: { try { const r = JSON.parse(text); if (r.liked !== undefined) root.spotifyLiked = r.liked; } catch (e) {} } }
    }
    Process { id: likeProc }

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
