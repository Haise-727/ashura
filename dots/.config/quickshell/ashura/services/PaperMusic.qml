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
 *   - Nothing loads until a wallpaper has stayed `delay` ms (3 s), so flicking
 *     through wallpapers costs nothing. Then the music fades in.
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
 * The player is one mpv (mpv-mpris makes it a player in the music bar). Other
 * services ask `isOurs(player)` so it never pauses other players (AutoPause,
 * MprisController) and does not pop the music bar on every wallpaper.
 */
Singleton {
    id: root

    readonly property var cfg: Config.options.background.music
    readonly property string wallpaper: Config.options.background.wallpaperPath
    readonly property bool wallpaperIsVideo: /\.(mp4|webm|mkv|avi|mov)$/i.test(root.wallpaper)

    // ---------------------------------------------------------------- state
    property bool pinned: false             // keep this song across wallpaper changes
    property var current: null              // the resolve answer that is playing (+ paper, target)
    readonly property bool playing: player.running && !root.stopping
    property bool userPaused: false         // paused from the music bar: stays paused
    property bool toolMissing: false        // wallsong is not installed
    property bool stopping: false
    property double shownAt: Date.now()     // when the current wallpaper appeared

    // Volume = setting x link's volume x fade (start/stop) x duck (other sound)
    property real fade: 0
    property real duck: 1
    readonly property real level: root.cfg.volume * (root.current?.volume ?? 1) * root.fade * root.duck

    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    readonly property string sockPath: `${root.home}/.cache/ashura/wallsong.sock`   // per HOME: the sandbox has its own
    readonly property string clientName: "ashura-wallsong"                          // PipeWire node name of our mpv

    // Only the shell starts the engine. Other Quickshell processes (the Settings
    // window is one) get their own copy of every singleton; theirs stays inert so
    // the music never plays twice. They talk to the shell's copy over IPC.
    property bool engaged: false
    function load() {   // called from shell.qml at login
        if (root.engaged) return;
        root.engaged = true;
        leftover.connected = true;                           // a player from an earlier shell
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

    // A player left by a shell that did not end cleanly still owns the socket:
    // tell it to quit before ours takes the path over.
    Socket {
        id: leftover
        path: root.sockPath
        onConnectedChanged: if (connected) {
            write('{"command": ["quit"]}\n');
            flush();
            connected = false;
        }
    }

    function wallpaperSwitched() {
        if (!root.engaged) return;
        root.shownAt = Date.now();
        delay.stop();
        if (root.pinned && player.running) return;
        root.stop();
        if (!root.cfg.enabled || root.wallpaper === "") return;
        delay.interval = Math.max(0, root.cfg.delay);
        delay.restart();
    }

    function stop() {
        delay.stop();
        root.queued = null;
        if (!player.running) return;
        root.stopping = true;
        fadeAnim.stop();
        fadeAnim.to = 0;
        fadeAnim.duration = 500;
        fadeAnim.start();
        quitTimer.restart();
    }

    function reload() {
        if (!root.engaged) return;
        root.pinned = false;
        root.wallpaperSwitched();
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
                if (res.status === "missing") {
                    root.toast(res.reason || Translation.tr("The music for this wallpaper is missing"));
                    return;
                }
                if (res.status !== "ok") return;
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
        onExited: code => { if (code === 127) root.toolMissing = true; }
    }

    // ---------------------------------------------------------------- the player
    property var queued: null               // a start waiting for the old player to exit

    function begin(res, offset) {
        if (res.paper !== root.wallpaper) return;
        if (player.running) {                // reload: let the old one go first
            root.queued = { res: res, offset: offset, at: Date.now() };
            root.stopping = true;
            player.running = false;
            return;
        }
        quitTimer.stop();
        root.stopping = false;
        root.expectedPause = true;
        root.userPaused = false;
        root.current = res;
        root.fade = 0;
        const start = Math.max(0, (res.start ?? 0) + offset);
        // Starts paused and silent; it is unpaused and faded in once its socket answers.
        // setpriv: mpv ends with the shell (a restart or crash leaves no music behind)
        player.command = ["setpriv", "--pdeathsig", "TERM", "--", "mpv", "--no-video", "--no-terminal", "--really-quiet", "--idle=no",
            "--loop-file=inf", "--pause", "--volume=0", `--audio-client-name=${root.clientName}`,
            `--input-ipc-server=${root.sockPath}`, `--force-media-title=${res.title}`,
            `--start=${start.toFixed(2)}`]
            // wallsong's measured levelling: every song at the same loudness
            .concat(typeof res.gain === "number" ? [`--af=lavfi=[volume=${res.gain}dB]`] : [])
            .concat(["--", res.target]);
        Quickshell.execDetached(["mkdir", "-p", `${root.home}/.cache/ashura`]);
        player.running = true;
        connectTimer.restart();
    }

    Process {
        id: player
        onExited: (code, status) => {
            ctl.connected = false;
            const wasStopping = root.stopping;
            root.stopping = false;
            if (!wasStopping && code !== 0 && root.current?.music?.kind === "url")
                root.toast(Translation.tr("Could not play %1").arg(root.current.title));
            if (wasStopping || code !== 0) root.current = null;
            if (root.queued) {
                const q = root.queued;
                root.queued = null;
                root.begin(q.res, q.offset + (Date.now() - q.at) / 1000);
            }
        }
    }

    Timer {   // after the fade out: quit mpv (and kill it if it does not listen)
        id: quitTimer
        interval: 600
        onTriggered: {
            root.send(["quit"]);
            killTimer.restart();
        }
    }
    Timer { id: killTimer; interval: 800; onTriggered: if (root.stopping) player.running = false }

    // mpv's IPC socket: connect once it exists, then start.
    Timer {
        id: connectTimer
        interval: 150
        repeat: true
        property int tries: 0
        onRunningChanged: if (running) tries = 0
        onTriggered: {
            if (!player.running || root.stopping) { stop(); return; }
            if (ctl.connected) {
                stop();
                root.send(["observe_property", 1, "pause"]);
                root.resume();
                return;
            }
            if (++tries > 40) { stop(); return; }   // 6 s: give up, mpv will exit on its own
            ctl.connected = false;
            ctl.connected = true;
        }
    }

    // Unpause and fade in. Over a video, first seek to where the video is right
    // now: mpv takes a few hundred ms to start, and the lock screen may have
    // paused the music while the video kept going.
    function resume() {
        if (!player.running || root.stopping || root.userPaused || GlobalStates.screenLocked) return;
        const go = () => {
            root.expectedPause = false;
            root.send(["set_property", "pause", false]);
            fadeAnim.stop();
            fadeAnim.to = 1;
            fadeAnim.duration = 1500;
            fadeAnim.start();
        };
        if (!root.wallpaperIsVideo || root.current?.paper !== root.wallpaper) { go(); return; }
        videoTime.ask(t => {
            if (t === null || t === undefined) { go(); return; }
            root.send(["get_property", "duration"], dur => {
                let pos = t + (root.current?.start ?? 0) + 0.05;   // + the unpause itself
                if (dur) pos %= dur;
                root.send(["seek", pos, "absolute"], () => go());
            });
        });
    }

    // ---------------------------------------------------------------- talking to mpv
    property int nextRequest: 10
    property var waiting: ({})              // request_id -> callback
    property bool expectedPause: true       // what we last set; a different change came from the bar

    function send(cmd, callback) {
        if (!ctl.connected) { if (callback) callback(null); return; }
        const id = root.nextRequest++;
        if (callback) root.waiting[id] = callback;
        ctl.write(JSON.stringify({ command: cmd, request_id: id }) + "\n");
        ctl.flush();
    }

    Socket {
        id: ctl
        path: root.sockPath
        parser: SplitParser {
            onRead: line => {
                let msg;
                try { msg = JSON.parse(line); } catch (e) { return; }
                if (msg.request_id !== undefined && root.waiting[msg.request_id]) {
                    const cb = root.waiting[msg.request_id];
                    delete root.waiting[msg.request_id];
                    cb(msg.error === "success" ? msg.data : null);
                } else if (msg.event === "property-change" && msg.name === "pause") {
                    if (msg.data === root.expectedPause) return;
                    // paused or resumed from the music bar
                    root.expectedPause = msg.data;
                    root.userPaused = msg.data === true;
                    if (!root.userPaused) root.resume();
                }
            }
        }
    }

    onLevelChanged: if (ctl.connected) root.send(["set_property", "volume", Math.round(1000 * root.level) / 10])

    NumberAnimation {
        id: fadeAnim
        target: root
        property: "fade"
        easing.type: Easing.InOutQuad
    }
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
        onTriggered: root.send(["get_property", "duration"], dur => {
            if (!dur) return;
            videoTime.ask(vt => {
                if (vt === null || vt === undefined) return;
                root.send(["get_property", "time-pos"], at => {
                    if (at === null || at === undefined) return;
                    // only when the music is as long as the video (its own sound)
                    paperDuration.check(ok => {
                        if (!ok) return;
                        const want = (vt + (root.current?.start ?? 0)) % dur;
                        let off = at - want;
                        if (off > dur / 2) off -= dur;
                        if (off < -dur / 2) off += dur;
                        if (Math.abs(off) > 0.25) root.send(["seek", want, "absolute"]);
                    }, dur);
                });
            });
        })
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
            if (!root.playing) return;
            if (GlobalStates.screenLocked) {
                fadeAnim.stop();
                fadeAnim.to = 0;
                fadeAnim.duration = 400;
                fadeAnim.start();
                lockPause.restart();
            } else {
                lockPause.stop();
                if (!root.userPaused) root.resume();
            }
        }
    }
    Timer {
        id: lockPause
        interval: 450
        onTriggered: if (GlobalStates.screenLocked && !root.userPaused) {
            root.expectedPause = true;
            root.send(["set_property", "pause", true]);
        }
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
            let loud = root.otherPlayerPlaying;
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
        if (!player.running) { root.reload(); return; }
        root.userPaused = !root.userPaused;
        root.expectedPause = root.userPaused;
        root.send(["set_property", "pause", root.userPaused]);
        if (!root.userPaused) root.resume();
    }

    IpcHandler {
        target: "wallMusic"
        function status(): string {
            return JSON.stringify({ playing: root.playing, title: root.current?.title ?? "", paper: root.current?.paper ?? "",
                pinned: root.pinned, userPaused: root.userPaused, ducked: root.ducked, level: root.level,
                toolMissing: root.toolMissing, others: root.others.length });
        }
        function reload(): void { root.refreshLinks(); root.reload(); }
        function stop(): void { root.stop(); }
        function pin(): void { root.togglePin(); }
        function pause(): void { root.togglePause(); }
    }
}
