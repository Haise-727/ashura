pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura: one shared cava for every music-reactive part (edge visualizer, shader
 * wallpaper, border pulse, startup dashboard, music card). Each part sets its want* flag
 * while it is shown; cava runs only while something wants it AND music plays.
 *
 * points: cava's raw bars, 0..1000 each (50 bars, bass first)
 * bass:   smoothed 0..1 level of the lowest bars
 */
Singleton {
    id: root
    property bool wantEdge: false
    property bool wantShader: false
    property bool wantBorder: false
    property bool wantDashboard: false
    property bool wantMusic: false        // the bottom-edge music card
    property bool wantRing: false         // the ring around the dashboard's cover
    property bool wantWave: false         // the wave border round the focused window
    property bool wantListen: false       // music recognition: runs even with no player (the song may come from anywhere)
    readonly property bool playing: MprisController.activePlayer?.isPlaying ?? false
    readonly property bool running: ((wantEdge || wantShader || wantBorder || wantDashboard || wantMusic || wantRing || wantWave) && playing)
        || wantListen

    property list<real> points: []
    property real bass: 0
    // A slowly decaying peak of all bars, so visualizers can scale to the music
    // instead of to cava's fixed 0..1000 (levels sit low on this laptop).
    property real peak: 30

    // ---- Tempo, kicks and drops from the analyzer (scripts/ashura/ashura-listen)
    // It listens to what the speakers play, finds each kick and drop within a tenth of
    // a second (cava's smoothing makes the levels lag by about a second), and the tempo.
    // It runs only while something wants it (the desktop lyrics: a drop ends a line), and
    // while it does, its beats and drops replace the ones guessed from cava's levels below.
    // Without python3, numpy or parec it never starts and the guesses stay.
    property bool wantTempo: false
    property real bpm: 0
    property real kickPulse: 0
    readonly property bool analyzing: listen.running
    property bool canAnalyze: false
    property bool analyzerFailed: false
    Process {
        running: true
        command: ["sh", "-c", "command -v parec >/dev/null && python3 -c 'import numpy'"]
        onExited: code => root.canAnalyze = code === 0
    }
    Process {
        id: listen
        running: root.wantTempo && root.playing && root.canAnalyze && !root.analyzerFailed
        command: [`${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-listen`]
        property real startedAt: 0
        onStarted: startedAt = Date.now()
        onExited: code => {
            if (code !== 0 && Date.now() - startedAt < 3000) root.analyzerFailed = true;
            root.bpm = 0;
            Qt.callLater(() => listen.running = Qt.binding(() => root.wantTempo && root.playing && root.canAnalyze && !root.analyzerFailed));
        }
        stdout: SplitParser {
            onRead: data => {
                let o;
                try { o = JSON.parse(data); } catch (e) { return; }
                root.bpm = o.bpm ?? 0;
                if (o.k) { root.kickPulse = 1; root.lastBeat = Date.now(); root.beatPulse = 1; root.beat(1); }
                if (o.d) { root.lastDrop = Date.now(); root.dropPulse = 1; root.drop(); }
                if (o.b) root.breakdown();
            }
        }
    }

    // ---- Beats and drops, live from cava (any source, nothing ahead of time)
    // beat: the bass jumps well above its recent average (at most ~4 a second)
    // drop: loudness surges far above the last seconds right after a quieter
    //       stretch, with heavy bass (at most one per 15 s)
    // beatPulse / dropPulse jump to 1 and fade, for visuals to follow.
    signal beat(real strength)
    signal breakdown()      // the bass fell away: a build-up, usually a second or more before a drop (analyzer only)
    signal drop()
    property real beatPulse: 0
    property real dropPulse: 0
    property real bassAvg: 0
    property real loudFast: 0
    property real loudSlow: 0
    property var loudHistory: []   // the last ~5 s of loudFast
    property real lastBeat: 0
    property real lastDrop: 0
    function detect(bassNow, loud) {
        const now = Date.now();
        root.beatPulse *= 0.86;
        root.kickPulse *= 0.86;
        root.dropPulse *= 0.975;
        root.bassAvg = root.bassAvg * 0.95 + bassNow * 0.05;
        if (!root.analyzing && bassNow > 0.15 && bassNow > root.bassAvg * 1.4 && now - root.lastBeat > 240) {
            root.lastBeat = now;
            root.beatPulse = 1;
            root.beat(Math.min(1, (bassNow - root.bassAvg) * 3));
        }
        root.loudFast = root.loudFast * 0.9 + loud * 0.1;
        root.loudSlow = root.loudSlow * 0.995 + loud * 0.005;
        const h = root.loudHistory;
        h.push(root.loudFast);
        if (h.length > 300) h.shift();
        if (!root.analyzing && h.length >= 240 && now - root.lastDrop > 15000 && root.loudFast > 0.1
                && root.loudFast > root.loudSlow * 1.5 && bassNow > 0.3) {
            const quiet = Math.min(...h.slice(0, 180));   // the build-up, 5 to 2 s ago
            if (quiet < root.loudFast * 0.45) {
                root.lastDrop = now;
                root.dropPulse = 1;
                root.drop();
            }
        }
    }

    Process {
        id: cava
        running: root.running
        onRunningChanged: if (!running) { root.points = []; root.bass = 0; root.peak = 30; root.beatPulse = 0; root.dropPulse = 0; root.loudHistory = []; }
        command: ["cava", "-p", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cava/raw_output_config.txt`]
        stdout: SplitParser {
            onRead: data => {
                const pts = data.split(";").map(p => parseFloat(p.trim())).filter(p => !isNaN(p));
                root.points = pts;
                root.peak = Math.max(pts.length ? Math.max(...pts) : 0, root.peak * 0.985, 30);
                const low = pts.slice(0, 8);
                const level = low.length ? low.reduce((a, b) => a + b, 0) / low.length / 1000 : 0;
                root.bass = root.bass * 0.6 + Math.min(1, level * 1.6) * 0.4;   // breathe, don't flicker
                root.detect(Math.min(1, level * 1.6), pts.length ? pts.reduce((a, b) => a + b, 0) / pts.length / 1000 : 0);
            }
        }
    }
}
