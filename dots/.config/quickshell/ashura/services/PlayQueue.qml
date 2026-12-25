pragma Singleton

import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris

/*
 * Ashura: what plays, what played and what comes next, for the music bar, the
 * full player and the queue on a clock.
 *
 * The queue of the full player (scripts/ashura/ashura-play) can be changed:
 * jump, remove, move, clear. Spotify's can only be read. Other players do not
 * share one; then only the song before (remembered here) is known.
 * It asks only while something shows it (wantBar, wantPlayer).
 */
Singleton {
    id: root
    property bool wantBar: false
    property bool wantPlayer: false
    readonly property bool wanted: root.wantBar || root.wantPlayer

    readonly property string script: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-play`
    readonly property MprisPlayer player: MprisController.activePlayer
    readonly property bool isOurs: String(root.player?.dbusName ?? "").includes("ashura-play")

    property var items: []      // ours: [{ref, title, thumb, dur, artist, key}], dur 0 when not known
    property int pos: -1        // the one playing, as last asked
    // The one playing right now: a new title shows up before the queue is asked
    // again, so a neighbour with that title is taken as the new position
    readonly property int at: {
        if (!root.isOurs || root.pos < 0) return root.pos;
        const t = root.player?.trackTitle ?? "";
        for (const i of [root.pos, root.pos + 1, root.pos - 1])
            if (root.items[i]?.title === t) return i;
        return root.pos;
    }

    // Which queue to show: "ours" (can be edited), "spotify" (read only) or "none"
    readonly property string kind: MusicExtras.isSpotify ? "spotify"
        : root.items.length > 0 && (root.isOurs || !(root.player?.isPlaying ?? false)) ? "ours" : "none"

    // The songs after the one playing, as rows: {key, index, title, sub, art, dur}
    readonly property var upcoming: root.kind === "ours"
        ? root.items.slice(root.at + 1).map((it, i) => ({ key: it.key, index: root.at + 1 + i, title: it.title, sub: it.artist, art: root.artOf(it), dur: it.dur }))
        : root.kind === "spotify" ? MusicExtras.spotifyQueue.map((t, i) => ({ key: `${t.id}#${i}`, index: -1, title: t.title, sub: t.channel ?? "", art: t.thumb ?? "", dur: t.duration ?? 0 }))
        : []
    function artOf(it) { return it ? (it.thumb || MusicExtras.artByTitle[it.title] || "") : ""; }

    // ---- The three covers: the song before, this one, the one after
    property var nowTrack: null     // {title, artist, art}
    property var lastTrack: null
    // the queue's own picture first: the same song then has the same cover in
    // all three places
    readonly property var now: root.player && (root.player.trackTitle ?? "") !== ""
        ? { title: root.player.trackTitle, artist: MusicExtras.artistFor(root.player),
            art: (root.isOurs && root.items[root.at]?.title === root.player.trackTitle ? root.artOf(root.items[root.at]) : "") || MusicExtras.artFor(root.player) } : null
    readonly property var last: root.kind === "ours" && root.isOurs && root.at > 0 && root.at < root.items.length
        ? { title: root.items[root.at - 1].title, artist: root.items[root.at - 1].artist, art: root.artOf(root.items[root.at - 1]) }
        // (the song just left counts at once, not only once the new one has settled)
        : root.nowTrack && root.now && root.nowTrack.title !== root.now.title ? root.nowTrack : root.lastTrack
    readonly property var next: root.kind === "ours" && root.at >= 0 && root.at + 1 < root.items.length
        ? { title: root.items[root.at + 1].title, artist: root.items[root.at + 1].artist, art: root.artOf(root.items[root.at + 1]) }
        : root.kind === "spotify" && MusicExtras.spotifyQueue.length > 0
        ? { title: MusicExtras.spotifyQueue[0].title, artist: MusicExtras.spotifyQueue[0].channel ?? "", art: MusicExtras.spotifyQueue[0].thumb ?? "" }
        : null

    // Players send the title first and the cover a little later: settle, then remember
    onNowChanged: settle.restart()
    Timer {
        id: settle
        interval: 400
        onTriggered: {
            const n = root.now;
            if (!n || PaperMusic.isOurs(root.player)) return;
            if (root.nowTrack && root.nowTrack.title !== n.title) root.lastTrack = root.nowTrack;
            root.nowTrack = n;
            if (root.wanted) root.refresh();
        }
    }

    // ---- Changing our queue: shown at once, then checked against the player
    property double editedAt: 0
    function run(args) {
        root.editedAt = Date.now();
        Quickshell.execDetached([root.script].concat(args));
        recheck.restart();
    }
    function jump(index) { root.run(["jump", String(index)]); }
    // Back one song. At the start of our own queue there is nothing behind in the
    // player, so the song heard before is played again, and failing that this
    // one starts over.
    function previous() {
        if (root.kind === "ours" && root.isOurs) {
            if (root.at > 0) { root.jump(root.at - 1); return; }
            const before = root.lastTrack;
            const ref = before ? (MusicExtras.refByTitle[before.title] ?? "") : "";
            if (ref !== "" && before.title !== root.player?.trackTitle)
                root.run(["play", ref, before.title, before.art ?? "", "", before.artist ?? ""]);
            else if (root.player?.canSeek) root.player.position = 0;
            return;
        }
        MprisController.previous();
    }
    // (removing the song playing moves straight on to the next one)
    function remove(index) {
        if (index < 0 || index >= root.items.length) return;
        const a = root.items.slice();
        a.splice(index, 1);
        if (index < root.pos) root.pos -= 1;
        root.items = a;
        root.run(["remove", String(index)]);
    }
    function move(from, to) {
        if (from === to || from < 0 || to < 0 || from >= root.items.length || to >= root.items.length) return;
        const a = root.items.slice();
        a.splice(to, 0, a.splice(from, 1)[0]);
        root.items = a;
        root.run(["moveto", String(from), String(to)]);
    }
    function clear() {
        root.items = root.items.slice(0, root.at + 1);
        root.run(["clear"]);
    }
    function refresh() {
        if (statusProc.running) return;
        statusProc.startedAt = Date.now();
        statusProc.running = true;
    }
    Timer { id: recheck; interval: 600; onTriggered: root.refresh() }
    Timer {
        interval: 2000; repeat: true; triggeredOnStart: true
        running: root.wanted
        onTriggered: root.refresh()
    }
    Process {
        id: statusProc
        property double startedAt: 0
        command: [root.script, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                // an answer asked for before the last change would undo it
                if (statusProc.startedAt < root.editedAt + 300) { recheck.restart(); return; }
                try {
                    const st = JSON.parse(text);
                    const seen = {};
                    const items = (st.items ?? []).map(it => {
                        const id = it.ref || it.title;
                        seen[id] = (seen[id] ?? 0) + 1;
                        MusicExtras.rememberArtist(it.title, it.artist ?? "");
                        return { ref: it.ref ?? "", title: it.title ?? "", thumb: it.thumb ?? "", dur: it.dur ?? 0, artist: it.artist ?? "", key: `${id}#${seen[id]}` };
                    });
                    const pos = st.pos ?? -1;
                    // only when something changed, so views keep their state
                    if (JSON.stringify(items) !== JSON.stringify(root.items)) root.items = items;
                    if (pos !== root.pos) root.pos = pos;
                } catch (e) {}
            }
        }
    }
}
