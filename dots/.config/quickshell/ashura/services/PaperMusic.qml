pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Mpris
import Quickshell.Services.Pipewire

/*
 * Ashura: wallpaper music.
 *
 * The wallsong tool (wallsong/ submodule, on PATH) remembers which music belongs to
 * which wallpaper; this service only asks it (`wallsong resolve --json`) and plays
 * the answer. Everything about *how* it plays lives here:
 *
 *   - Nothing is looked up until a wallpaper has stayed `delay` ms (3 s), so
 *     flicking through wallpapers costs nothing. The song playing keeps playing
 *     meanwhile; then the new wallpaper's song crossfades in (or the old one
 *     fades out if the new wallpaper has none, or keeps going if it is the same).
 *   - It starts where the wallpaper is: a video's current time (read from its
 *     mpvpaper over the IPC socket switchwall.sh gives it), a still's time on
 *     screen. A video's own extracted sound (same length as the video) is nudged
 *     back in step every 15 s.
 *   - When any other app makes sound, it fades to silence (or to `quieter`) and
 *     comes back after a few quiet seconds. Two signals decide: any other MPRIS
 *     player that is playing (Spotify, the full player, a browser tab), and
 *     PipeWire peak meters for everything else (games, calls), so a paused
 *     player or a muted tab does not count.
 *   - It pauses while the screen is locked, and stays paused if you pause it
 *     yourself (it is an MPRIS player, so the music bar can).
 *   - Missing music gives one toast; no music is silence.
 *
 * Two mpv slots (Track below) make the crossfade: `active` plays the wallpaper's
 * song, `leaving` fades out. A new song becomes audible only once its mpv answers,
 * so a slow start never leaves a gap, and never more than two run: a song that
 * was still starting when an even newer one came is dropped instead.
 *
 * Other services ask `isOurs(player)` so it never pauses other players (AutoPause,
 * MprisController) and does not pop the music bar on every wallpaper.
 */
Singleton {
    id: root

    readonly property var cfg: Config.options.background.music
    readonly property string wallpaper: Config.options.background.wallpaperPath
    readonly property bool wallpaperIsVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(root.wallpaper)

    // ---------------------------------------------------------------- state
    property bool pinned: false             // keep this song across wallpaper changes
    property Track active: null             // plays the current wallpaper's song
    property Track leaving: null            // the song before, fading out
    readonly property var current: root.active?.res ?? null    // its resolve answer (+ paper, target)
    readonly property bool playing: root.active?.running ?? false
    readonly property real level: root.active?.level ?? 0
    property bool userPaused: false         // paused from the music bar: stays paused
    property bool toolMissing: false        // wallsong is not installed
    property double shownAt: Date.now()     // when the current wallpaper appeared
    property real duck: 1                   // other sound: 1, or down to silence / `quieter`

    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    readonly property string clientName: "ashura-wallsong"     // PipeWire node name of our mpv
    readonly property int crossfadeMs: 2500

    // Only the shell starts the engine. Other Quickshell processes (the Settings
    // window is one) get their own copy of every singleton; theirs stays inert so
    // the music never plays twice. They talk to the shell's copy over IPC.
    property bool engaged: false
    function load() {   // called from shell.qml at login
        if (root.engaged) return;
        root.engaged = true;
        trackA.clearLeftover();                              // players from an earlier shell
        trackB.clearLeftover();
        root.wallpaperSwitched();                            // the wallpaper already up at login
    }

    // mpv-mpris puts mpv's audio client name in its bus name:
    // org.mpris.MediaPlayer2.mpv.ashura-wallsong.instance-XXXX
    function isOurs(player) {
        return player?.dbusName?.startsWith(`org.mpris.MediaPlayer2.mpv.${root.clientName}`) ?? false;
    }

    // Run wallsong from PATH, or from ~/.local/bin when the session's PATH lacks it.
    // Links live in the wallpaper folder Ashura uses (Settings > Wallpapers).
    function wallsong(args) {
        const folder = AshuraWallpapers.normalFolder || `${root.home}/Pictures/Wallpapers`;
        return ["bash", "-c", 'if command -v wallsong >/dev/null; then exec wallsong "$@"; elif [ -x "$HOME/.local/bin/wallsong" ]; then exec "$HOME/.local/bin/wallsong" "$@"; else exit 127; fi',
            "wallsong", "--wallpapers", folder].concat(args);
    }

    function toast(text) {
        Quickshell.execDetached(["notify-send", Translation.tr("Wallpaper music"), text, "-a", "Shell"]);
    }

    // ---------------------------------------------------------------- wallpaper changes
    onWallpaperChanged: if (root.engaged) root.wallpaperSwitched()

    // The song playing keeps playing; the delay restarts on every change, so only
    // the wallpaper you stay on is looked up.
    function wallpaperSwitched() {
        if (!root.engaged) return;
        root.shownAt = Date.now();
        delay.stop();
        if (root.pinned && root.playing) return;
        if (!root.cfg.enabled || root.wallpaper === "") { root.stop(); return; }
        delay.interval = Math.max(0, root.cfg.delay);
        delay.restart();
    }

    // Fade everything out and quit (turned off, or a wallpaper without music).
    function stop() {
        delay.stop();
        for (const t of [trackA, trackB]) {
            t.queued = null;
            if (t.running) t.leave(t === root.leaving ? 300 : 600);
        }
        root.active = null;
        root.leaving = null;
    }

    function reload() {
        if (!root.engaged) return;
        root.pinned = false;
        root.wallpaperSwitched();
        if (!root.cfg.enabled) return;
        delay.interval = 0;
        delay.restart();
    }

    Connections {
        target: root.cfg
        function onEnabledChanged() { root.cfg.enabled ? root.reload() : root.stop(); }
    }

    Timer {
        id: delay
        onTriggered: {
            // a video still held on its first frame: its song waits for it
            if (AshuraWallpapers.holding) { delay.interval = 300; delay.restart(); return; }
            resolveProc.paper = root.wallpaper;
            resolveProc.command = root.wallsong(["resolve", "--json", root.wallpaper]);
            resolveProc.running = true;
        }
    }

    Process {
        id: resolveProc
        property string paper: ""
        stdout: StdioCollector {
            onStreamFinished: {
                if (resolveProc.paper !== root.wallpaper || !root.cfg.enabled) return;
                let res;
                try { res = JSON.parse(text); } catch (e) { return; }
                root.toolMissing = false;
                if (res.status === "missing")
                    root.toast(res.reason || Translation.tr("The music for this wallpaper is missing"));
                if (res.status !== "ok") { root.stop(); return; }
                res.paper = resolveProc.paper;
                const m = res.music;
                res.target = m.kind === "file" ? m.path.replace(/^~(?=\/)/, root.home) : m.url;
                if (root.wallpaperIsVideo) {
                    videoTime.ask(t => root.begin(res, t ?? (Date.now() - root.shownAt) / 1000));
                } else {
                    root.begin(res, (Date.now() - root.shownAt) / 1000);
                }
            }
        }
        onExited: code => { if (code === 127) { root.toolMissing = true; root.stop(); } }
    }

    // ---------------------------------------------------------------- starting a song
    function begin(res, offset) {
        if (res.paper !== root.wallpaper) return;
        const a = root.active;
        if (a && a.running && a.res?.target === res.target) {   // the same song: keep it going
            a.res = res;
            return;
        }
        let slot;
        if (a && !a.audible) {
            // still starting when an even newer song came: drop it, the one before
            // (still `leaving`, still audible) carries on until this one is ready
            slot = a;
        } else {
            if (root.leaving) root.leaving.leave(250);          // a fade-out in progress: hurry it
            root.leaving = a;                                    // faded out once the new one is up
            slot = (a === trackA) ? trackB : trackA;
            if (slot === root.leaving) slot = trackB;            // (a is null: either slot)
        }
        root.active = slot;
        root.userPaused = false;
        slot.play(res, offset);
    }

    // The active track answered: crossfade to it (from the video's current time).
    function crossfade(t) {
        if (t !== root.active) return;
        root.resume(t, () => {
            if (root.leaving && root.leaving !== t) root.leaving.leave(root.crossfadeMs);
            root.leaving = null;
        });
    }

    // Unpause and fade in. Over a video, first seek to where the video is right
    // now: mpv takes a few hundred ms to start, and the lock screen may have
    // paused the music while the video kept going.
    function resume(t, then) {
        if (!t || !t.running || root.userPaused || GlobalStates.screenLocked) return;
        const go = () => {
            t.expectedPause = false;
            t.send(["set_property", "pause", false]);
            t.audible = true;
            t.fadeTo(1, root.crossfadeMs);
            if (then) then();
        };
        if (!root.wallpaperIsVideo || t.res?.paper !== root.wallpaper) { go(); return; }
        videoTime.ask(vt => {
            if (vt === null || vt === undefined) { go(); return; }
            t.send(["get_property", "duration"], dur => {
                let pos = vt + (t.res?.start ?? 0) + 0.05;   // + the unpause itself
                if (dur) pos %= dur;
                t.send(["seek", pos, "absolute"], () => go());
            });
        });
    }

    function trackExited(t, code, stopped) {
        if (!stopped && code !== 0 && t.res?.music?.kind === "url")
            root.toast(Translation.tr("Could not play %1").arg(t.res.title));
        if (t === root.active) {
            root.active = null;
            if (root.leaving) { root.leaving.leave(600); root.leaving = null; }   // nothing to hand over to
        }
        if (t === root.leaving) root.leaving = null;
    }

    function trackPaused(t, paused) {   // paused or resumed from the music bar
        if (t !== root.active) return;
        root.userPaused = paused;
        if (!paused) root.resume(t);
    }

    // ---------------------------------------------------------------- one mpv
    component Track: QtObject {
        id: track
        required property string sock          // its own IPC socket (per HOME: the sandbox has its own)
        property var res: null                  // the resolve answer it plays
        property real gain: 0                   // 0..1, the loudness factor fades move (see fadeTo)
        readonly property real fade: Math.cbrt(Math.max(0, track.gain))    // what mpv's cubic volume gets
        property bool audible: false            // unpaused and fading in or playing
        property bool expectedPause: true       // what we last set; a different change came from the bar
        property bool stopping: false           // we asked it to quit
        property var queued: null               // a start waiting for this slot's old mpv to exit
        readonly property bool running: track.proc.running
        readonly property real level: root.cfg.volume * (track.res?.volume ?? 1) * track.fade * root.duck
        onLevelChanged: if (track.ctl.connected) track.send(["set_property", "volume", Math.round(1000 * track.level) / 10])

        function play(res, offset) {
            if (track.proc.running) {                 // the slot's old mpv must go first (the socket)
                track.queued = { res: res, offset: offset, at: Date.now() };
                track.stopping = true;
                track.proc.running = false;
                return;
            }
            track.quitTimer.stop();
            track.stopping = false;
            track.audible = false;
            track.expectedPause = true;
            track.anim.stop();
            track.gain = 0;
            track.res = res;
            const start = Math.max(0, (res.start ?? 0) + offset);
            // Starts paused and silent; it is unpaused and faded in once its socket answers.
            // setpriv: mpv ends with the shell (a restart or crash leaves no music behind)
            track.proc.command = ["setpriv", "--pdeathsig", "TERM", "--", "mpv", "--no-video", "--no-terminal", "--really-quiet", "--idle=no",
                "--loop-file=inf", "--pause", "--volume=0", `--audio-client-name=${root.clientName}`,
                `--input-ipc-server=${track.sock}`, `--force-media-title=${res.title}`,
                `--start=${start.toFixed(2)}`]
                // wallsong's measured levelling: every song at the same loudness
                .concat(typeof res.gain === "number" ? [`--af=lavfi=[volume=${res.gain}dB]`] : [])
                .concat(["--", res.target]);
            Quickshell.execDetached(["mkdir", "-p", `${root.home}/.cache/ashura`]);
            track.proc.running = true;
            track.connectTimer.restart();
        }

        // Fade out over MS, then quit (and kill it if it does not listen).
        function leave(ms) {
            if (!track.proc.running) { track.queued = null; return; }
            track.queued = null;
            track.stopping = true;
            if (!track.ctl.connected || !track.audible) { track.proc.running = false; return; }   // silent anyway
            track.fadeTo(0, ms);
            track.quitTimer.interval = ms + 100;
            track.quitTimer.restart();
        }

        // mpv's volume is cubic (50 % is -18 dB), so the animation moves the
        // loudness factor (amplitude) and mpv gets its cube root. Fading in follows
        // sin, fading out cos: two songs crossfading keep the same total power
        // (sin² + cos² = 1) instead of dipping 3 dB midway.
        function fadeTo(to, ms) {
            track.anim.stop();
            track.anim.easing.type = to > track.gain ? Easing.OutSine : Easing.InSine;
            track.anim.to = to;
            track.anim.duration = ms;
            track.anim.start();
        }
        readonly property NumberAnimation anim: NumberAnimation {
            target: track
            property: "gain"
        }

        function pause(on) {
            track.expectedPause = on;
            track.send(["set_property", "pause", on]);
        }

        // A player left by a shell that did not end cleanly still owns the socket:
        // tell it to quit before ours takes the path over.
        function clearLeftover() { track.leftover.connected = true; }
        readonly property Socket leftover: Socket {
            path: track.sock
            onConnectedChanged: if (connected) {
                write('{"command": ["quit"]}\n');
                flush();
                connected = false;
            }
        }

        // ---- talking to mpv
        property int nextRequest: 10
        property var waiting: ({})              // request_id -> callback
        function send(cmd, callback) {
            if (!track.ctl.connected) { if (callback) callback(null); return; }
            const id = track.nextRequest++;
            if (callback) track.waiting[id] = callback;
            track.ctl.write(JSON.stringify({ command: cmd, request_id: id }) + "\n");
            track.ctl.flush();
        }
        readonly property Socket ctl: Socket {
            path: track.sock
            parser: SplitParser {
                onRead: line => {
                    let msg;
                    try { msg = JSON.parse(line); } catch (e) { return; }
                    if (msg.request_id !== undefined && track.waiting[msg.request_id]) {
                        const cb = track.waiting[msg.request_id];
                        delete track.waiting[msg.request_id];
                        cb(msg.error === "success" ? msg.data : null);
                    } else if (msg.event === "property-change" && msg.name === "pause") {
                        if (msg.data === track.expectedPause) return;
                        track.expectedPause = msg.data;
                        root.trackPaused(track, msg.data === true);
                    }
                }
            }
        }

        readonly property Process proc: Process {
            onExited: (code, status) => {
                track.ctl.connected = false;
                track.waiting = ({});
                const stopped = track.stopping;
                track.stopping = false;
                track.audible = false;
                track.anim.stop();
                track.gain = 0;
                if (!track.queued) root.trackExited(track, code, stopped);   // not a slot being reused
                if (track.queued) {
                    const q = track.queued;
                    track.queued = null;
                    track.play(q.res, q.offset + (Date.now() - q.at) / 1000);
                }
            }
        }
        readonly property Timer quitTimer: Timer {    // after the fade out
            onTriggered: {
                track.send(["quit"]);
                track.killTimer.restart();
            }
        }
        readonly property Timer killTimer: Timer { interval: 800; onTriggered: if (track.stopping) track.proc.running = false }

        // mpv's IPC socket: connect once it exists, then crossfade to it.
        readonly property Timer connectTimer: Timer {
            interval: 150
            repeat: true
            property int tries: 0
            onRunningChanged: if (running) tries = 0
            onTriggered: {
                if (!track.proc.running || track.stopping) { stop(); return; }
                if (track.ctl.connected) {
                    stop();
                    track.send(["observe_property", 1, "pause"]);
                    root.crossfade(track);
                    return;
                }
                if (++tries > 40) { stop(); track.proc.running = false; return; }   // 6 s: give up
                track.ctl.connected = false;
                track.ctl.connected = true;
            }
        }
    }

    Track { id: trackA; sock: `${root.home}/.cache/ashura/wallsong-a.sock` }
    Track { id: trackB; sock: `${root.home}/.cache/ashura/wallsong-b.sock` }

    NumberAnimation {
        id: duckAnim
        target: root
        property: "duck"
        easing.type: Easing.InOutQuad
    }

    // ---------------------------------------------------------------- the video's time
    // Each monitor's mpvpaper listens on ashura-mpvpaper-<monitor>.sock (switchwall.sh).
    QtObject {
        id: videoTime
        property var pending: []
        function ask(callback) {
            const runtime = Quickshell.env("XDG_RUNTIME_DIR") || "/tmp";
            const monitor = Hyprland.focusedMonitor?.name ?? Quickshell.screens[0]?.name ?? "";
            paperSock.path = `${runtime}/ashura-mpvpaper-${monitor}.sock`;
            videoTime.pending.push(callback);
            paperSock.connected = true;
            videoTimeout.restart();
        }
        function answer(value) {
            videoTimeout.stop();
            const cbs = videoTime.pending;
            videoTime.pending = [];
            paperSock.connected = false;
            for (const cb of cbs) cb(value);
        }
    }
    Timer { id: videoTimeout; interval: 700; onTriggered: videoTime.answer(null) }
    Socket {
        id: paperSock
        onConnectedChanged: if (connected) {
            write('{"command": ["get_property", "time-pos"], "request_id": 1}\n');
            flush();
        }
        parser: SplitParser {
            onRead: line => {
                let msg;
                try { msg = JSON.parse(line); } catch (e) { return; }
                if (msg.request_id === 1) videoTime.answer(msg.error === "success" ? msg.data : null);
            }
        }
    }

    // A video's own sound has the video's length: keep the two in step.
    Timer {
        interval: 15000
        repeat: true
        running: root.playing && root.wallpaperIsVideo && root.current?.paper === root.wallpaper
                 && !root.userPaused && !GlobalStates.screenLocked
        onTriggered: {
            const t = root.active;
            t?.send(["get_property", "duration"], dur => {
                if (!dur) return;
                videoTime.ask(vt => {
                    if (vt === null || vt === undefined) return;
                    t.send(["get_property", "time-pos"], at => {
                        if (at === null || at === undefined) return;
                        // only when the music is as long as the video (its own sound)
                        paperDuration.check(ok => {
                            if (!ok || t !== root.active) return;
                            const want = (vt + (t.res?.start ?? 0)) % dur;
                            let off = at - want;
                            if (off > dur / 2) off -= dur;
                            if (off < -dur / 2) off += dur;
                            if (Math.abs(off) > 0.25) t.send(["seek", want, "absolute"]);
                        }, dur);
                    });
                });
            });
        }
    }
    // mpvpaper's duration, asked over the same socket as the time.
    QtObject {
        id: paperDuration
        property var known: ({})        // wallpaper path -> duration
        function check(callback, musicDuration) {
            const d = paperDuration.known[root.wallpaper];
            if (d !== undefined) { callback(Math.abs(d - musicDuration) < 0.5); return; }
            durProc.callback = callback;
            durProc.music = musicDuration;
            durProc.paper = root.wallpaper;
            durProc.command = ["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", root.wallpaper];
            durProc.running = true;
        }
    }
    Process {
        id: durProc
        property var callback: null
        property real music: 0
        property string paper: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const d = parseFloat(text);
                if (isNaN(d)) return;
                paperDuration.known[durProc.paper] = d;
                if (durProc.callback && durProc.paper === root.wallpaper) durProc.callback(Math.abs(d - durProc.music) < 0.5);
            }
        }
    }

    // ---------------------------------------------------------------- the lock screen
    Connections {
        target: GlobalStates
        function onScreenLockedChanged() {
            if (root.leaving) { root.leaving.leave(300); root.leaving = null; }
            const t = root.active;
            if (!t || !t.running) return;
            if (GlobalStates.screenLocked) {
                t.fadeTo(0, 400);
                lockPause.restart();
            } else {
                lockPause.stop();
                if (!root.userPaused) root.resume(t);
            }
        }
    }
    Timer {
        id: lockPause
        interval: 450
        onTriggered: if (GlobalStates.screenLocked && !root.userPaused) root.active?.pause(true)
    }

    // ---------------------------------------------------------------- ducking
    // Every readable audio stream but ours gets a peak meter while our music plays. Sound
    // must last 300 ms to count (a notification blip does not), and the music
    // comes back after 2.5 s of quiet.
    readonly property bool duckOn: root.playing && root.cfg.duck !== "off" && !root.userPaused
    readonly property var others: Pipewire.nodes.values.filter(n =>
        n.type === PwNodeType.AudioOutStream && n.name !== root.clientName
        && (n.properties?.["application.name"] ?? "") !== root.clientName)
    // Quickshell's peak meter only reads streams that name their channels front
    // left and right. Others (Spotify says "unknown", a mono stream) read 0 and
    // log an error every frame, so they get no meter: their player's MPRIS
    // state covers them instead.
    readonly property var meterable: root.others.filter(n => {
        const ch = n.audio?.channels ?? [];
        return ch.includes(PwAudioChannel.FrontLeft) && ch.includes(PwAudioChannel.FrontRight);
    })
    readonly property bool otherPlayerPlaying: Mpris.players.values.some(p => p.isPlaying && !root.isOurs(p))

    PwObjectTracker { objects: root.duckOn ? root.others : [] }

    Instantiator {
        id: meters
        model: root.duckOn ? root.meterable : []
        delegate: PwNodePeakMonitor {
            required property PwNode modelData
            node: modelData
            enabled: root.duckOn
        }
    }

    property int loudFor: 0                 // ms of sound from others so far
    property int quietFor: 0
    property bool ducked: false
    Timer {
        interval: 100
        repeat: true
        running: root.duckOn || root.ducked
        onTriggered: {
            // (a song AutoPause is about to bring back counts too, so this does
            // not fade in for the moment before it does)
            let loud = root.otherPlayerPlaying || AutoPause.resumePending;
            for (let i = 0; i < meters.count; i++) {
                if (loud) break;
                if ((meters.objectAt(i)?.peak ?? 0) > 0.02) loud = true;
            }
            if (!root.duckOn) loud = false;
            if (loud) { root.loudFor += 100; root.quietFor = 0; }
            else { root.quietFor += 100; if (root.quietFor > 1000) root.loudFor = 0; }
            if (!root.ducked && root.loudFor >= 300) {
                root.ducked = true;
                duckAnim.stop();
                duckAnim.to = root.cfg.duck === "quieter" ? root.cfg.quieter : 0;
                duckAnim.duration = 600;
                duckAnim.start();
            } else if (root.ducked && root.quietFor >= 2500) {
                root.ducked = false;
                duckAnim.stop();
                duckAnim.to = 1;
                duckAnim.duration = 1500;
                duckAnim.start();
            }
        }
    }

    // ---------------------------------------------------------------- what has music
    // For the picker's note badges: absolute wallpaper path -> song title.
    // Asked when the picker opens and after Settings changes a link.
    property var links: ({})
    function refreshLinks() { if (!linksProc.running) linksProc.running = true; }
    Process {
        id: linksProc
        command: root.wallsong(["list", "--json"])
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                const folder = AshuraWallpapers.normalFolder || `${root.home}/Pictures/Wallpapers`;
                const l = {};
                for (const p of d.papers) {
                    const m = p.music ?? {};
                    l[p.path.startsWith("/") ? p.path : `${folder}/${p.path}`] =
                        m.kind === "file" ? m.path.split("/").pop().replace(/\.[^.]+$/, "") : (m.title || m.url);
                }
                root.links = l;
            }
        }
    }

    // ---------------------------------------------------------------- control
    // The music bar's chip: fade mode in turn, and off.
    function cycleDuck() {
        const order = ["silence", "quieter", "off"];
        root.cfg.duck = order[(order.indexOf(root.cfg.duck) + 1) % order.length];
    }
    function turnOff() { root.cfg.enabled = false; }

    function togglePin() { root.pinned = !root.pinned; if (!root.pinned) root.wallpaperSwitched(); }
    function togglePause() {
        if (!root.engaged) return;
        const t = root.active;
        if (!t || !t.running) { root.reload(); return; }
        root.userPaused = !root.userPaused;
        t.pause(root.userPaused);
        if (!root.userPaused) root.resume(t);
    }

    IpcHandler {
        target: "wallMusic"
        function status(): string {
            return JSON.stringify({ playing: root.playing, title: root.current?.title ?? "", paper: root.current?.paper ?? "",
                pinned: root.pinned, userPaused: root.userPaused, ducked: root.ducked, level: root.level,
                toolMissing: root.toolMissing, others: root.others.length,
                leaving: root.leaving?.res?.title ?? "", players: (trackA.running ? 1 : 0) + (trackB.running ? 1 : 0) });
        }
        function reload(): void { root.refreshLinks(); root.reload(); }
        function stop(): void { root.stop(); }
        function pin(): void { root.togglePin(); }
        function pause(): void { root.togglePause(); }
    }
}
