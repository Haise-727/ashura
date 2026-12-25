pragma Singleton

import qs.services
import qs.modules.common
import "chorus.js" as Chorus
import "lyricsMatch.js" as Match
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/*
 * Ashura: synced lyrics for whatever is playing, like SekaiPop's lyrics widget.
 *
 * A local song with a .lrc file beside it uses that file. Otherwise it
 * looks the track up once per track: first Better Lyrics (Apple Music's word-by-word
 * timing, for songs it has cached), then LRCLIB (free, no key) for line-synced
 * (LRC) lyrics, and follows the player's position to give the current line.
 * No synced lyrics: the YouTube video's own subtitles (songs played by the
 * full player), then LRCLIB's plain lyrics (t = -1, no current line).
 * YouTube-style titles ("Artist - Song (Official Video)") are cleaned up first.
 */
Singleton {
    id: root

    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool playing: player?.isPlaying ?? false
    property var lines: []            // [{ t: seconds, text, end?, words? }]; text "" is a gap in the singing
    property int index: -1
    property string status: ""        // "", "searching", "none", "found"
    property string trackKey: ""

    // Optional chaining: lines and index change in separate steps on a new track.
    // The lines before and after skip the gaps.
    readonly property string current: lines[index]?.text ?? ""
    readonly property string previous: root.sungNear(index - 1, -1)
    readonly property string next: index >= 0 ? root.sungNear(index + 1, 1) : ""
    function sungNear(i, step) {
        for (; i >= 0 && i < root.lines.length; i += step)
            if (root.lines[i].text.length > 0) return root.lines[i].text;
        return "";
    }

    // tagged: the player names the song and the artist properly (Spotify), so a dash
    // in the title is part of the song's name
    function clean(title, artist, tagged) {
        let t = (title ?? "").replace(/\s*[\(\[][^\)\]]*(official|video|audio|lyric|mv|hd|4k|visuali[sz]er)[^\)\]]*[\)\]]/gi, "").trim();
        let a = (artist ?? "").replace(/\s*-\s*Topic$/i, "").replace(/VEVO$/i, "").trim();
        // "Song - Remastered 2011": which cut it is, not an artist and a song
        t = t.replace(/\s+-\s+[^-]*\b(remaster(ed)?|version|edit|mix|mono|stereo|live)\b.*$/i, "");
        const dash = tagged && a ? -1 : t.indexOf(" - ");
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
            // an empty line is kept: it marks where the singing stops (a solo, a drop)
            if (m) out.push({ t: parseInt(m[1]) * 60 + parseFloat(m[2]), text: m[3].trim() });
        }
        while (out.length > 0 && out[0].text.length === 0) out.shift();
        return out.some(l => l.text.length > 0) ? out : [];
    }

    // Apple Music's TTML from Better Lyrics: <p begin end> per line, <span begin end>
    // per word (background vocals dropped). Lines get their end and their words, as
    // character ranges of the text; a line-timed TTML has no words.
    function parseTtml(ttml) {
        const secs = v => {
            if (!v) return NaN;
            if (v.endsWith("s")) return parseFloat(v);
            return v.split(":").reduce((a, x) => a * 60 + parseFloat(x), 0);
        };
        const attr = (a, n) => secs((a.match(new RegExp(`${n}="([^"]+)"`)) ?? [])[1]);
        const decode = t => t.replace(/&amp;/g, "&").replace(/&apos;|&#39;/g, "'").replace(/&quot;/g, '"').replace(/&lt;/g, "<").replace(/&gt;/g, ">");
        ttml = ttml.replace(/<span[^>]*ttm:role="x-bg"[^>]*>(?:[^<]|<span[^>]*>[^<]*<\/span>)*<\/span>/g, "");
        const out = [];
        const pRe = /<p\b([^>]*)>([\s\S]*?)<\/p>/g;
        let m;
        while ((m = pRe.exec(ttml)) !== null) {
            const words = [];
            let text = "";
            const partRe = /<span\b([^>]*)>([^<]*)<\/span>|([^<]+)|<[^>]*>/g;
            let w;
            while ((w = partRe.exec(m[2])) !== null) {
                if (w[3] !== undefined) { text += decode(w[3]); continue; }
                if (w[2] === undefined) continue;
                const from = text.length;
                text += decode(w[2]);
                const b = attr(w[1], "begin");
                if (!isNaN(b)) words.push({ b, e: isNaN(attr(w[1], "end")) ? b : attr(w[1], "end"), from, to: text.length });
            }
            const lead = text.length - text.replace(/^\s+/, "").length;   // (no trimStart in Qt's JS)
            const line = { t: attr(m[1], "begin"), end: attr(m[1], "end"), text: text.trim() };
            if (words.length > 0) line.words = words.map(x => ({ b: x.b, e: x.e, from: x.from - lead, to: x.to - lead }));
            if (!isNaN(line.t) && line.text.length > 0) out.push(line);
        }
        return out;
    }
    function betterLyrics(c, p, key, then) {
        const len = p.length > 0 ? Math.round(p.length) : 0;
        if (len === 0) { then(); return; }   // it is asked by length too; without one it needs a key
        const album = p.trackAlbum ?? "";
        const url = `https://api.betterlyrics.org/getLyrics?s=${encodeURIComponent(c.title)}&a=${encodeURIComponent(c.artist)}`
            + (album ? `&al=${encodeURIComponent(album)}` : "") + `&d=${len}`;
        const xhr = new XMLHttpRequest();
        xhr.open("GET", url);
        xhr.onreadystatechange = () => {
            if (xhr.readyState !== XMLHttpRequest.DONE || key !== root.trackKey) return;
            let lines = [];
            let ttml = "";
            try {
                ttml = xhr.status === 200 ? JSON.parse(xhr.responseText).ttml ?? "" : "";
                lines = root.parseTtml(ttml);
            } catch (e) {}
            if (lines.length > 3 && lines[lines.length - 1].t <= len + 3) {   // (else: a longer cut)
                root.namedChorus = Chorus.fromTtml(ttml);
                console.info(`[Lyrics] Better Lyrics: ${lines.length} lines, ${lines[0].words ? "word" : "line"} timing`);
                root.lines = lines; root.status = "found"; return;
            }
            console.info(`[Lyrics] Better Lyrics: none (${xhr.status}), asking LRCLIB`);
            then();
        };
        xhr.send();
    }

    // ---- The karaoke fill for lyrics timed by line only
    // How fast this song is sung, in seconds per letter: the usual time from one line
    // to the next, less a breath, over the line's letters. Most lines run straight into
    // the next, so the gaps before a solo or a drop are outliers the median leaves out.
    // Japanese, Chinese and Korean characters count double (each is a syllable or more).
    // Checked against Apple's word timing on six songs: lines end within 0.1..0.4 s, and
    // the ones before a break (where a drop comes) never run on past it.
    // On top of that, a build-up or a drop the analyzer hears ends the line there (cutLine).
    property real pace: 0.11
    // ---- The chorus and the beat drop (calm: Settings, "Chorus and drop")
    // The chorus comes from the lyrics (chorus.js): Apple's own label, or the lines
    // that come back. The drop comes from the sound.
    property var namedChorus: []    // [{from, to}] as the lyrics' source names it
    property var chorus: []         // [{from, to}] in seconds
    property bool inChorus: false
    property real dropGlow: 0       // 1 at a beat drop, gone two seconds later
    property real dropAt: 0
    function markChorus(now) {
        root.inChorus = AshuraSettings.chorusMode && root.chorus.some(c => now >= c.from - 0.2 && now < c.to);
    }
    function letters(t) {
        let w = 0;
        for (const ch of t) w += /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/.test(ch) ? 2
            : /[A-Za-z0-9\u00c0-\u024f\u0370-\u03ff\u0400-\u04ff]/.test(ch) ? 1 : 0.3;   // (no \p{L} in Qt's JS)
        return w;
    }
    function learnPace(lines) {
        const rs = [];
        for (let i = 0; i + 1 < lines.length; i++) {
            const w = root.letters(lines[i].text);
            if (w <= 0 || lines[i].t < 0) continue;
            const r = (lines[i + 1].t - lines[i].t - 0.15) / w;
            if (r >= 0.04 && r <= 0.45) rs.push(r);
        }
        if (rs.length < 4) return 0.11;
        rs.sort((a, b) => a - b);
        // a little under the middle: a line that runs on past a drop looks worse than one
        // that is done a moment early
        return Math.max(0.05, Math.min(0.35, rs[Math.floor(rs.length * 0.4)]));
    }
    onLinesChanged: {
        root.pace = root.learnPace(root.lines);
        // (not `synced`: this runs before that binding has seen the new lines)
        const timed = root.lines.length > 0 && root.lines[0].t >= 0;
        root.chorus = !timed ? [] : root.namedChorus.length > 0 ? root.namedChorus : Chorus.fromLines(root.lines);
        root.inChorus = false;
    }

    function fetch() {
        const p = root.player;
        // No player, or wallpaper music (its title is a file name, so a title
        // search finds some other song's words): no lyrics.
        if (!p || PaperMusic.isOurs(p)) { root.index = -1; root.lines = []; root.status = ""; root.trackKey = ""; return; }
        const c = root.clean(p.trackTitle, p.trackArtist, MusicExtras.source === "spotify");
        const key = `${c.artist}|${c.title}`;
        if (c.title.length === 0) { root.index = -1; root.lines = []; root.status = ""; root.trackKey = ""; return; }
        if (key === root.trackKey && root.status !== "none") return;
        root.trackKey = key;
        root.songName = c.title;
        root.songArtist = c.artist;
        root.namedChorus = [];
        root.dropGlow = 0;
        root.dropAt = 0;
        root.index = -1;
        root.lines = [];
        root.phase = "";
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
        root.titles = [c.title, bare, inner].filter(x => x);
        // online only with an artist to check an answer against (lyricsMatch.js):
        // a song nobody has written down shows no words, not another song's
        root.local(key, p, () => c.artist ? root.betterLyrics(c, p, key, () => root.ask(asks, key, p)) : root.youtubeSubs(key, p));
    }
    property var titles: []
    property string songName: ""
    property string songArtist: ""
    // A .lrc file beside a local song wins over anything online
    function local(key, p, then) {
        const url = `${p.metadata?.["xesam:url"] ?? ""}`;
        if (!url.startsWith("file://")) { then(); return; }
        const path = decodeURIComponent(url.slice(7)).replace(/\.[^./]+$/, ".lrc");
        lrcFile.key = key;
        lrcFile.then = then;
        if (lrcFile.path === path) lrcFile.reload();
        else lrcFile.path = path;
    }
    FileView {
        id: lrcFile
        property string key
        property var then
        printErrors: false
        onLoaded: {
            if (lrcFile.key !== root.trackKey) return;
            const lines = root.parseLrc(lrcFile.text());
            if (lines.length > 3) { root.lines = lines; root.status = "found"; }
            else lrcFile.then();
        }
        onLoadFailed: if (lrcFile.key === root.trackKey) lrcFile.then()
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
                const len = p.length > 0 ? p.length : 0;
                const all = JSON.parse(xhr.responseText).filter(r => Match.isSong(r, root.titles, root.songArtist, len));
                // a Japanese (or Chinese, Korean) title wants lyrics in that script
                // over a translation; then the closest length wins
                const cjk = /[\u3040-\u30ff\u3400-\u9fff\uac00-\ud7af]/;
                const wantCjk = cjk.test(p.trackTitle ?? "");
                const script = r => wantCjk && !cjk.test(r.syncedLyrics || r.plainLyrics || "") ? 1 : 0;
                const byLength = (x, y) => (script(x) - script(y)) * 1000 + Math.abs(x.duration - len) - Math.abs(y.duration - len);
                const synced = all.filter(r => r.syncedLyrics).sort(byLength);
                // known to have no words: stop looking
                const still = all.filter(r => r.instrumental).sort(byLength)[0];
                if (still && (synced.length === 0 || Math.abs(still.duration - len) < Math.abs(synced[0].duration - len) - 1)) {
                    root.fallback = [];
                    root.plain = "";
                    root.status = "none";
                    return;
                }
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
    // ---- On the desktop (DesktopLyrics, drawn with the edge visualizer by EdgeMusic).
    // `lyrics toggle` over IPC flips desktopEnabled.
    property bool desktopEnabled: true
    readonly property string desktopStyle: AshuraSettings.lyricsStyle === "lines" ? "ride" : AshuraSettings.lyricsStyle
    // Lyrics are there to show (timed ones: a plain list has no place to follow).
    // After a pause the words stay, pale, for ten seconds.
    readonly property bool desktopReady: root.desktopEnabled && root.desktopStyle !== "off" && (root.playing || root.lingering)
        && root.status === "found" && root.synced
    property bool lingering: false
    onPlayingChanged: {
        root.lingering = !root.playing;
        if (root.playing) linger.stop();
        else linger.restart();
    }
    Timer { id: linger; interval: 10000; onTriggered: root.lingering = false }

    // Timed lyrics (a line follows the song) or plain ones
    readonly property bool synced: root.lines.length > 0 && root.lines[0].t >= 0

    // ---- The moment: what the desktop lyrics have to show right now.
    // Whoever draws them calls tick() every frame.
    property string phase: ""       // "live" a line is sung, "count" the next words are near, "gap" nobody sings, "end" no more words
    property real sung: 0           // live: how much of the line, 0..1
    property string waiting: ""     // count, gap: the words that come next
    property real lead: 0           // count, gap: seconds until them
    property real gapLeft: 0        // gap, count: how much of the break is left, 0..1
    property bool intro: false      // count, gap: nothing has been sung yet
    property real over: 0           // end: seconds since the singing stopped
    function wordsFrom(i, step) {
        for (; i >= 0 && i < root.lines.length; i += step)
            if (root.lines[i].text.length > 0) return i;
        return -1;
    }
    function tick() {
        root.dropGlow = Math.max(0, 1 - (Date.now() - root.dropAt) / 2000);
        if (!root.synced) { root.phase = ""; return; }
        root.follow();
        const L = root.lines, i = root.index, now = root.songTime();
        // the ending starts a second after the last words, whatever follows them
        const last = root.wordsFrom(L.length - 1, -1);
        if (last >= 0 && i >= last && now >= root.sungEnd(last) + 1) {
            root.over = now - root.sungEnd(last) - 1;
            root.phase = "end";
            return;
        }
        if (i >= 0 && L[i].text.length > 0 && (i === last || !root.isInterlude())) {
            root.sung = root.lineProgress();
            root.phase = "live";
            return;
        }
        const before = root.wordsFrom(i, -1);
        const after = root.wordsFrom(i + 1, 1);
        const from = before >= 0 ? root.sungEnd(before) : 0;
        if (after < 0) { root.phase = ""; return; }
        root.waiting = L[after].text;
        root.intro = before < 0;
        root.lead = L[after].t - now;
        root.gapLeft = Math.max(0, Math.min(1, root.lead / Math.max(0.1, L[after].t - from)));
        root.phase = root.lead <= 3 ? "count" : "gap";
    }

    Connections {
        target: root.player
        function onTrackTitleChanged() { root.fetch(); }
        function onTrackArtistChanged() { root.fetch(); }
        // a seek while paused (the timer below reads the place only while playing)
        function onPositionChanged() {
            if (root.playing) return;
            root.pos = root.player.position;
            root.posStamp = Date.now();
        }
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
    // True in a stretch with nobody singing: the intro, a solo or a drop, the outro. The
    // line before has ended (by its own end, or by the time its words take), the next one is
    // a good way off, and the whole gap is long enough to be a break and not a breath.
    // (Blank lines in the lyrics are the same thing: a line with no words.)
    function isInterlude() {
        const L = root.lines;
        if (!root.synced || L.length === 0) return false;
        const now = root.songTime();
        const i = root.index;
        if (i < 0) return L[0].t >= 5 && now > 0.3;                                  // the intro
        if (root.cutIndex === i) return true;          // a build-up or a drop ended the line: at once
        const sung = root.sungEnd(i);
        if (L[i + 1] === undefined) return now > sung + 1.2;                          // the outro
        return now > sung + 0.4 && L[i + 1].t - sung >= 5;
    }
    // How far the current line has been sung, 0..1. Lines come with a start time
    // only; the time to the next line includes any pause after it, so the fill
    // takes at most what the words need (a steady pace, by letters).
    function lineProgress() {
        const line = root.lines[root.index];
        if (!line || line.t < 0 || line.text.length === 0) return 1;
        const now = root.songTime();
        // word timing: the letters of the words sung so far, and of the one being sung
        if (line.words) {
            let chars = 0;
            for (const w of line.words) {
                if (now >= w.e) { chars = w.to; continue; }
                if (now > w.b) chars = w.from + (w.to - w.from) * (now - w.b) / Math.max(0.05, w.e - w.b);
                break;
            }
            return Math.max(0, Math.min(1, chars / line.text.length));
        }
        // line timing: as long as the letters take at this song's pace, never past the
        // line's end (TTML) or the next line (a gap line too)
        const end = line.end ?? root.lines[root.index + 1]?.t ?? line.t + 6;
        const dur = Math.max(0.5, Math.min(end - line.t, root.letters(line.text) * root.pace + 0.25));
        if (root.cutIndex === root.index) return 1;          // a drop came: the line is over
        return Math.max(0, Math.min(1, (now - line.t) / dur));
    }

    // Where the singing ends in line i: its own end (Apple's timing), or the time its
    // letters take at this song's pace; never past the next line
    // The analyzer can only hear what plays now, but most drops are announced: the bass
    // falls away into a build-up a second or more before. When that (or the drop itself)
    // is heard while a line timed by its start only is still filling, and the lyrics say
    // a break follows (the next line is 3 s or more away), the singing is over: the line
    // ends there and the break starts. In a quiet verse the next line is close, so no.
    property int cutIndex: -1
    property real cutAt: 0
    onIndexChanged: root.cutIndex = -1
    function cutLine() {
        const line = root.lines[root.index];
        if (!line || line.words || line.text.length === 0) return;
        const now = root.songTime();
        const next = root.lines[root.index + 1]?.t ?? 1e9;
        if (now - line.t > 0.4 && next - now >= 3) { root.cutIndex = root.index; root.cutAt = now; }
    }
    Connections {
        target: CavaFeed
        function onDrop() {
            root.cutLine();
            if (AshuraSettings.chorusMode) root.dropAt = Date.now();
        }
        function onBreakdown() { root.cutLine(); }
    }
    function sungEnd(i) {
        const L = root.lines, cur = L[i];
        if (cur.text.length === 0) return cur.t;
        const est = Math.min(cur.end ?? (cur.t + root.letters(cur.text) * root.pace + 0.25), L[i + 1]?.t ?? 1e9);
        return root.cutIndex === i ? Math.min(est, root.cutAt) : est;
    }
    // The line to show: the last one that has started. After a break (a gap of 5 s or
    // more, where the note hops) the next line comes 0.55 s early, so the note gives way
    // to the coming words and never to the line that ended; elsewhere lines change when
    // they start.
    function follow() {
        const L = root.lines;
        if (!root.synced) return;
        const now = root.songTime();
        root.markChorus(now);
        let i = -1;
        for (let k = 0; k < L.length; k++) { if (L[k].t <= now) i = k; else break; }
        const j = i + 1;
        if (j < L.length && L[j].t - now <= 0.55 && L[j].t - (i >= 0 ? root.sungEnd(i) : 0) >= 5) i = j;
        if (i !== root.index) root.index = i;
    }

    // Follow the position while playing (MPRIS position has to be re-read); the desktop
    // lyrics call follow() every frame, so a line changes on time and not up to 250 ms late.
    Timer {
        interval: 250
        repeat: true
        running: root.playing && root.synced
        onTriggered: {
            root.player.positionChanged();
            root.pos = root.player.position;
            root.posStamp = Date.now();
            root.follow();
        }
    }
}
