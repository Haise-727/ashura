pragma Singleton

import qs.services
import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/*
 * Ashura: synced lyrics for whatever is playing, like SekaiPop's lyrics widget.
 *
 * Looks the track up on LRCLIB (free, no key) once per track, keeps the synced
 * (LRC) version, and follows the player's position to give the current line.
 * No synced lyrics: the YouTube video's own subtitles (songs played by the
 * full player), then LRCLIB's plain lyrics (t = -1, no current line).
 * YouTube-style titles ("Artist - Song (Official Video)") are cleaned up first.
 */
Singleton {
    id: root

    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    property var lines: []            // [{ t: seconds, text }]
    property int index: -1
    property string status: ""        // "", "searching", "none", "found"
    property string trackKey: ""

    // Optional chaining: lines and index change in separate steps on a new track.
    readonly property string current: lines[index]?.text ?? ""
    readonly property string previous: lines[index - 1]?.text ?? ""
    readonly property string next: index >= 0 ? (lines[index + 1]?.text ?? "") : ""

    function clean(title, artist) {
        let t = (title ?? "").replace(/\s*[\(\[][^\)\]]*(official|video|audio|lyric|mv|hd|4k|visuali[sz]er)[^\)\]]*[\)\]]/gi, "").trim();
        let a = (artist ?? "").replace(/\s*-\s*Topic$/i, "").replace(/VEVO$/i, "").trim();
        const dash = t.indexOf(" - ");
        const slash = t.search(/\s[／\/]\s/);
        if (dash > 0) {   // "Artist - Song" in the title wins over a channel name
            a = t.slice(0, dash).trim();
            t = t.slice(dash + 3).trim();
        } else if (slash > 0) {   // "Song ／ Artist", common on vocaloid uploads
            a = t.slice(slash + 3).trim();
            t = t.slice(0, slash).trim();
        }
        // "feat. Hatsune Miku" and the like are not part of the song's name
        t = t.replace(/\s*[\(\[]?\s*(feat\.?|ft\.|featuring)\s.*$/i, "")
             .replace(/\s*[\(\[]\s*vo\.?\s[^\)\]]*[\)\]]/i, "").trim();   // "(Vo. Kaai Yuki)"
        a = a.replace(/\s*(feat\.?|ft\.|featuring)\s.*$/i, "").trim();
        return { title: t, artist: a };
    }

    function parseLrc(text) {
        const out = [];
        for (const line of (text ?? "").split("\n")) {
            const m = line.match(/^\[(\d+):(\d+(?:\.\d+)?)\]\s*(.*)$/);
            if (m) out.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), text: m[3] });
        }
        return out.filter(l => l.text.length > 0);
    }

    function fetch() {
        const p = root.player;
        // No player, or wallpaper music (its title is a file name, so a title
        // search finds some other song's words): no lyrics.
        if (!p || PaperMusic.isOurs(p)) { root.index = -1; root.lines = []; root.status = ""; root.trackKey = ""; return; }
        const c = root.clean(p.trackTitle, p.trackArtist);
        const key = `${c.artist}|${c.title}`;
        if (c.title.length === 0) { root.index = -1; root.lines = []; root.status = ""; root.trackKey = ""; return; }
        if (key === root.trackKey && root.status !== "none") return;
        root.trackKey = key;
        root.index = -1;
        root.lines = [];
        root.plain = "";
        root.status = "searching";
        // LRCLIB queries, best first: title + artist, title alone, the title
        // without its bracketed part ("いますぐ輪廻（Retry Now）"), the part in brackets
        const bare = c.title.replace(/\s*[（(【\[][^）)】\]]*[）)】\]]\s*/g, " ").trim();
        const inner = (c.title.match(/[（(]([^）)]+)[）)]/) ?? [])[1] ?? "";
        const asks = [];
        if (c.artist) asks.push({ title: c.title, artist: c.artist });
        asks.push({ title: c.title, artist: "" });
        if (bare && bare !== c.title) { if (c.artist) asks.push({ title: bare, artist: c.artist }); asks.push({ title: bare, artist: "" }); }
        if (inner) asks.push({ title: inner, artist: c.artist });
        // keyword searches find songs filed under another name ("Retry Now")
        asks.push({ q: `${c.title} ${c.artist}`.trim() });
        if (c.artist) asks.push({ q: c.title });
        root.fallback = [];
        root.ask(asks, key, p);
    }
    property string plain: ""   // plain (untimed) lyrics, the last resort
    // Ask LRCLIB in turn until one gives synced lyrics; then the YouTube
    // video's own subtitles; then plain lyrics without timing.
    property var fallback: []   // synced lyrics in another script (a translation), kept while looking further
    function ask(asks, key, p) {
        if (asks.length === 0) {
            if (root.fallback.length > 0) { root.lines = root.fallback; root.status = "found"; return; }
            root.youtubeSubs(key, p);
            return;
        }
        const q = asks[0];
        const url = q.q !== undefined ? `https://lrclib.net/api/search?q=${encodeURIComponent(q.q)}`
            : `https://lrclib.net/api/search?track_name=${encodeURIComponent(q.title)}` + (q.artist ? `&artist_name=${encodeURIComponent(q.artist)}` : "");
        const xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || key !== root.trackKey) return;
            if (xhr.status !== 200) {
                // Offline or rate-limited: try again on the next track event.
                root.status = "";
                root.trackKey = "";
                return;
            }
            try {
                const all = JSON.parse(xhr.responseText);
                const len = p.length > 0 ? p.length : 0;
                // a Japanese (or Chinese, Korean) title wants lyrics in that script
                // over a translation; then the closest length wins
                const cjk = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/;
                const wantCjk = cjk.test(p.trackTitle ?? "");
                const script = r => wantCjk && !cjk.test(r.syncedLyrics || r.plainLyrics || "") ? 1 : 0;
                const byLength = (x, y) => (script(x) - script(y)) * 1000 + Math.abs(x.duration - len) - Math.abs(y.duration - len);
                const synced = all.filter(r => r.syncedLyrics).sort(byLength);
                if (synced.length > 0) {
                    if (script(synced[0]) === 0) root.lines = root.parseLrc(synced[0].syncedLyrics);
                    else if (root.fallback.length === 0) root.fallback = root.parseLrc(synced[0].syncedLyrics);
                }
                const plainOnes = all.filter(r => r.plainLyrics).sort(byLength);
                if (root.plain === "" && plainOnes.length > 0) root.plain = plainOnes[0].plainLyrics;
            } catch (e) {}
            if (root.lines.length > 0) { root.status = "found"; return; }
            root.ask(asks.slice(1), key, p);
        };
        xhr.send();
    }
    // The YouTube id of the track, when the full player started it
    function youtubeId(p) {
        const ref = MusicExtras.refByTitle[p?.trackTitle ?? ""] ?? "";
        return /^[A-Za-z0-9_-]{11}$/.test(ref) ? ref : "";
    }
    function youtubeSubs(key, p) {
        const id = root.youtubeId(p);
        if (id === "" || subsProc.running) { root.usePlain(); return; }
        subsProc.key = key;
        subsProc.command = [`${Directories.scriptPath.replace("file://", "")}/ashura/ashura-play`, "subs", id];
        subsProc.running = true;
    }
    function usePlain() {
        root.lines = root.plain.split("\n").filter(l => l.trim().length > 0).map(l => ({ t: -1, text: l.trim() }));
        root.status = root.lines.length > 0 ? "found" : "none";
    }
    Process {
        id: subsProc
        property string key
        stdout: StdioCollector {
            onStreamFinished: {
                if (subsProc.key !== root.trackKey) return;
                const lines = root.parseLrc(text);
                if (lines.length > 3) { root.lines = lines; root.status = "found"; }
                else root.usePlain();
            }
        }
    }
    // Timed lyrics (a line follows the song) or plain ones
    readonly property bool synced: root.lines.length > 0 && root.lines[0].t >= 0

    Connections {
        target: root.player
        function onTrackTitleChanged() { root.fetch(); }
        function onTrackArtistChanged() { root.fetch(); }
    }
    onPlayerChanged: fetch()
    Component.onCompleted: fetch()   // a track already playing when the shell starts

    // Where the song is, in seconds, between the 250 ms reads below (for a
    // karaoke fill that moves smoothly), with the Settings offset taken off:
    // a positive offset shows each line later.
    property real pos: 0
    property real posStamp: 0
    function songTime() {
        const run = root.playing ? (Date.now() - root.posStamp) / 1000 : 0;
        return root.pos + run - AshuraSettings.lyricsOffset;
    }
    // How far the current line has been sung, 0..1. Lines come with a start time
    // only; the time to the next line includes any pause after it, so the fill
    // takes at most what the words need (a steady pace, by letters).
    function lineProgress() {
        const line = root.lines[root.index];
        if (!line || line.t < 0) return 1;
        const end = root.lines[root.index + 1]?.t ?? line.t + 6;
        const dur = Math.max(0.6, Math.min(end - line.t, 0.8 + line.text.length * 0.09));
        return Math.max(0, Math.min(1, (root.songTime() - line.t) / dur));
    }

    // Follow the position while playing (MPRIS position has to be re-read).
    Timer {
        interval: 250
        repeat: true
        running: root.playing && root.synced
        onTriggered: {
            root.player.positionChanged();
            root.pos = root.player.position;
            root.posStamp = Date.now();
            const at = root.pos - AshuraSettings.lyricsOffset;
            let i = -1;
            for (let k = 0; k < root.lines.length; k++) {
                if (root.lines[k].t <= at) i = k; else break;
            }
            root.index = i;
        }
    }
}
