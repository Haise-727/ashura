pragma Singleton

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

/*
 * Ashura: who plays when several things make sound.
 *
 * Every source has a tier, and a higher tier wins:
 *
 *   3  everything else: a browser tab, a video player, a game, a call
 *   2  music: Spotify and the music bar's own player (ashura-play)
 *   1  wallpaper music (PaperMusic). It fades itself under any other sound
 *      and is never paused or resumed here.
 *
 * The rules:
 *
 *   - Same tier: one at a time (Settings, Music, "Only one player plays").
 *     Starting a player pauses the others of its tier, for good: you switched.
 *   - Higher over lower (media.priorityPause): when a tier 3 source makes
 *     sound, playing music is paused and remembered. When tier 3 has been
 *     quiet for `grace`, the remembered music resumes, the way wallpaper
 *     music comes back.
 *   - A lower tier never pauses a higher one. Press play on Spotify during a
 *     video and both play: that was your choice.
 *   - Only music paused here is resumed, only if nothing of its tier started
 *     meanwhile, and only within `resumeWindowMs` (after a two hour film it
 *     stays paused).
 *
 * "Makes sound" means: a tier 3 MPRIS player that keeps playing (not muted)
 * for a moment, or any other audio stream (games, calls, a tab without media
 * controls) whose PipeWire peak meter stays up for 300 ms, so a notification
 * blip does not count.
 *
 * Auto-resume (media.autoResume, the music bar's resume button): off, held
 * music stays paused when the other sound ends. Nothing else changes: the
 * music still pauses for a video, and what plays now is never touched.
 * `resumePending` tells wallpaper music that a song is about to come back, so
 * it does not fade in for the few seconds before it does.
 */
Singleton {
    id: root

    function load() {   // called from shell.qml so the service starts at login
        console.log("[AutoPause] watching players");
    }

    readonly property bool onlyOne: Config.options.media.onlyOnePlays
    readonly property bool priority: Config.options.media.priorityPause ?? true
    readonly property bool autoResume: Config.options.media.autoResume ?? true
    function toggleAutoResume() { Config.options.media.autoResume = !root.autoResume; }
    // Music is held and will come back once the other sound ends.
    readonly property bool resumePending: root.priority && root.autoResume && root.held.length > 0
    readonly property int grace: 4000                 // quiet this long before music resumes
    readonly property int resumeWindowMs: 30 * 60 * 1000

    // ---------------------------------------------------------------- tiers
    function who(p) {
        return `${p?.identity ?? ""} ${p?.desktopEntry ?? ""} ${p?.dbusName ?? ""}`.toLowerCase();
    }
    function tierOf(player) {
        if (!player) return 3;
        if (PaperMusic.isOurs(player)) return 1;
        const w = root.who(player);
        if (w.includes("spotify") || w.includes("ashura-play")) return 2;
        return 3;
    }
    // An audio stream that belongs to tier 1 or 2 (its own player is watched
    // through MPRIS instead).
    function isMusicStream(node) {
        const app = (node.properties?.["application.name"] ?? "").toLowerCase();
        const name = (node.name ?? "").toLowerCase();
        return app.includes("spotify") || name.includes("spotify")
            || app.includes("ashura-play") || name.includes("ashura-play")
            || app === PaperMusic.clientName || name === PaperMusic.clientName;
    }

    // ---------------------------------------------------------------- state
    // Music paused here, waiting to come back: [{ player, at }]
    property var held: []
    // Players this service is resuming right now (so their "playing" is not
    // taken for you pressing play).
    property var resuming: []

    readonly property bool musicPlaying: Mpris.players.values.some(p => p.isPlaying && root.tierOf(p) === 2)

    function pauseTier(tier, except) {
        for (const p of Mpris.players.values) {
            if (p !== except && p.isPlaying && p.canPause && root.tierOf(p) === tier) p.pause();
        }
    }
    // Tier 3 started making sound: hold the music.
    function holdMusic() {
        if (!root.priority) return;
        const now = Date.now();
        let list = root.held.filter(h => Mpris.players.values.includes(h.player));
        for (const p of Mpris.players.values) {
            if (!p.isPlaying || !p.canPause || root.tierOf(p) !== 2) continue;
            root.fadeOutAndPause(p);
            if (!list.some(h => h.player === p)) list.push({ player: p, at: now });
        }
        root.held = list;
    }
    // Tier 3 has been quiet for the grace: bring back the newest held music,
    // unless you started other music meanwhile.
    function releaseMusic() {
        const now = Date.now();
        const list = root.held.filter(h => Mpris.players.values.includes(h.player));
        root.held = [];
        if (list.length === 0 || root.musicPlaying || !root.autoResume) return;
        const last = list[list.length - 1];
        if (now - last.at > root.resumeWindowMs) return;
        if (last.player.playbackState !== MprisPlaybackState.Paused || !last.player.canPlay) return;
        root.resuming = [last.player];
        root.playAndFadeIn(last.player);
        clearResuming.restart();
    }
    Timer { id: clearResuming; interval: 3000; onTriggered: root.resuming = [] }


    // ---------------------------------------------------------------- fades
    // Music paused or resumed here fades (the player's own volume, where it
    // has one) instead of cutting. After a fade out the volume is put back once
    // the player says it is paused, and a moment later: put back at once, it
    // reached the player before the pause took hold and the last fraction of a
    // second played out loud.
    readonly property int fadeOutMs: 500
    readonly property int fadeInMs: 900
    property var fades: []                  // [{ player, from, to, start, ms, done }]
    property var baseVolume: ({})           // dbus name -> its volume before a fade
    function canFade(p) { return p.volumeSupported && p.canControl; }
    function fadeTo(p, to, ms, done) {
        const list = root.fades.filter(f => f.player !== p);
        list.push({ player: p, from: p.volume, to: to, start: Date.now(), ms: ms, done: done });
        root.fades = list;
    }
    function fadeOutAndPause(p) {
        if (!root.canFade(p)) { p.pause(); return; }
        const key = p.dbusName;
        if (!(key in root.baseVolume)) root.baseVolume[key] = p.volume;
        root.fadeTo(p, 0, root.fadeOutMs, () => {
            p.pause();
            root.restores = root.restores.filter(r => r.player !== p).concat([{ player: p, key: key, pausedAt: 0, asked: Date.now() }]);
        });
    }
    function playAndFadeIn(p) {
        root.restores = root.restores.filter(r => r.player !== p);
        if (!root.canFade(p)) { p.play(); return; }
        const key = p.dbusName;
        const target = (key in root.baseVolume) ? root.baseVolume[key] : p.volume;
        root.baseVolume[key] = target;      // a hold during the fade in keeps the real volume
        p.volume = 0;
        p.play();
        root.fadeTo(p, target, root.fadeInMs, () => { delete root.baseVolume[key]; });
    }
    // Volumes waiting to be put back after a fade-out pause: [{ player, key, pausedAt, asked }]
    property var restores: []
    Timer {
        interval: 100
        repeat: true
        running: root.restores.length > 0
        onTriggered: {
            const now = Date.now(), keep = [];
            for (const r of root.restores) {
                if (!Mpris.players.values.includes(r.player)) { delete root.baseVolume[r.key]; continue; }
                const put = () => {
                    if (r.key in root.baseVolume) r.player.volume = root.baseVolume[r.key];
                    delete root.baseVolume[r.key];
                };
                if (!r.player.isPlaying) {
                    if (r.pausedAt === 0) r.pausedAt = now;
                    if (now - r.pausedAt >= 400) { put(); continue; }   // paused for a moment: safe
                } else if (r.pausedAt > 0 || now - r.asked > 3000) {
                    // playing again (you pressed play), or the pause never came
                    put();
                    continue;
                }
                keep.push(r);
            }
            root.restores = keep;
        }
    }
    Timer {
        interval: 50
        repeat: true
        running: root.fades.length > 0
        onTriggered: {
            const now = Date.now(), keep = [];
            for (const f of root.fades) {
                if (!Mpris.players.values.includes(f.player)) continue;     // gone mid-fade
                const t = Math.min(1, (now - f.start) / f.ms);
                f.player.volume = f.from + (f.to - f.from) * t;
                if (t < 1) keep.push(f);
                else if (f.done) f.done();
            }
            root.fades = keep;
        }
    }

    // ---------------------------------------------------------------- players
    // A player must keep playing for a moment before it counts, so a blip
    // during a seek or a muted autoplay preview changes nothing.
    function settled(player) {
        if (!player.isPlaying || player.volume === 0) return;
        const tier = root.tierOf(player);
        if (tier === 1) return;
        if (tier === 2 && root.resuming.includes(player)) return;     // our own resume
        // You started this music yourself: it is no longer waiting to resume.
        if (tier === 2) root.held = root.held.filter(h => h.player !== player);
        if (root.onlyOne) root.pauseTier(tier, player);
        if (tier === 3) root.holdMusic();
    }
    // One poll for all players: how long each has been playing. (Per-player
    // watchers made by an Instantiator inside this singleton were dropped
    // and never fired, so nothing used to happen here at all.)
    property var playingSince: ({})          // dbus name -> ms when it started playing
    property var counted: ({})               // dbus name -> already handled this play
    Timer {
        interval: 300
        repeat: true
        running: true
        onTriggered: {
            const now = Date.now();
            const since = root.playingSince, done = root.counted;
            const alive = {};
            for (const p of Mpris.players.values) {
                const key = p.dbusName;
                alive[key] = true;
                if (!p.isPlaying) { delete since[key]; delete done[key]; continue; }
                if (!(key in since)) since[key] = now;
                else if (!done[key] && now - since[key] >= 1200) { done[key] = true; root.settled(p); }
            }
            for (const key of Object.keys(since)) if (!alive[key]) { delete since[key]; delete done[key]; }
        }
    }

    // ---------------------------------------------------------------- other sound
    // Peak meters on every other output stream, only while there is music to
    // protect (playing or held), the way wallpaper music watches.
    readonly property bool watching: root.priority && (root.musicPlaying || root.held.length > 0)
    readonly property bool tier3Playing: Mpris.players.values.some(p => p.isPlaying && p.volume !== 0 && root.tierOf(p) === 3)
    // The tracker follows every output stream (tracking one fills in its
    // properties; tracking a list filtered by them was a binding loop).
    readonly property var streams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream)
    readonly property var others: root.streams.filter(n => !root.isMusicStream(n))
    // Quickshell's meter only reads streams with front left and right channels.
    readonly property var meterable: root.others.filter(n => {
        const ch = n.audio?.channels ?? [];
        return ch.includes(PwAudioChannel.FrontLeft) && ch.includes(PwAudioChannel.FrontRight);
    })
    PwObjectTracker { objects: root.watching ? root.streams : [] }
    Instantiator {
        id: meters
        model: root.watching ? root.meterable : []
        delegate: PwNodePeakMonitor {
            required property PwNode modelData
            node: modelData
            enabled: root.watching
        }
    }

    property bool loud: false                // tier 3 is making sound
    property int loudFor: 0
    property int quietFor: 0
    Timer {
        interval: 100
        repeat: true
        running: root.watching
        onTriggered: {
            let now = root.tier3Playing;
            for (let i = 0; i < meters.count && !now; i++)
                if ((meters.objectAt(i)?.peak ?? 0) > 0.02) now = true;
            if (now) { root.loudFor += 100; root.quietFor = 0; }
            else { root.quietFor += 100; if (root.quietFor > 1000) root.loudFor = 0; }

            if (!root.loud && root.loudFor >= 300) {
                root.loud = true;
                if (root.musicPlaying) root.holdMusic();
            } else if (root.loud && root.quietFor >= root.grace) {
                root.loud = false;
                root.releaseMusic();
            } else if (!root.loud && root.held.length > 0 && root.quietFor >= root.grace) {
                // held by a tier 3 player that has stopped (counted through MPRIS)
                root.releaseMusic();
            }
        }
    }
    onWatchingChanged: if (!watching) { root.loud = false; root.loudFor = 0; root.quietFor = 0; }
}
