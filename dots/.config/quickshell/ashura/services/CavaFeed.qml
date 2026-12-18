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
 * The tap is scripts/ashura/ashura-listen (python3 + numpy + parec: its own FFT, so
 * hits are sharp and it tells kicks, snares, hats and the tempo) when it can run,
 * and cava otherwise.
 *
 * points: the bars, 0..1000 each (50 bars, bass first)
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

    // ---- From the analyzer only (stay 0 with cava)
    // kickPulse / snarePulse / hatPulse jump to 1 on a hit and fade
    // bpm: the tempo (0 until known); visuals can move faster with faster songs
    readonly property bool analyzer: root.canAnalyze && !root.analyzerFailed
    property bool canAnalyze: false
    property bool checked: false          // the check below has answered; no tap before
    property bool analyzerFailed: false
    property real kickPulse: 0
    property real snarePulse: 0
    property real hatPulse: 0
    property real bpm: 0
    Process {
        running: true
        command: ["sh", "-c", "command -v parec >/dev/null && python3 -c 'import numpy'"]
        onExited: code => { root.canAnalyze = code === 0; root.checked = true; console.info(`[CavaFeed] tap: ${code === 0 ? "ashura-listen" : "cava (no parec or numpy)"}`); }
    }

    // ---- For visualizers whose waves travel out from the middle
    // levels: now, scaled to the music's peak: [bass, mid, high, drop], 0..~1.2
    // history: 16 of them, newest first; history[0] is live, the others are
    //          snapshots taken every 0.1 s (historyStamp: when the last was taken)
    // spectrum: the 50 bars scaled to the peak, bass first
    property var levels: [0, 0, 0, 0]
    property var history: root.emptyHistory()
    property real historyStamp: 0
    property var spectrum: []
    property var bandAvg: [0, 0, 0]
    function emptyHistory() { return Array.from({ length: 16 }, () => [0, 0, 0, 0]); }
    function bandLevel(pts, from, to) {
        let sum = 0;
        for (let i = from; i < to && i < pts.length; i++) sum += pts[i];
        return Math.min(1.25, sum / Math.max(1, to - from) / root.peak);
    }
    Timer {
        interval: 100
        repeat: true
        running: root.running
        onTriggered: {
            const h = root.history.slice(0, 15);
            h.unshift(root.levels.slice());
            root.history = h;
            root.historyStamp = Date.now();
        }
    }

    // ---- Beats and drops, live from cava (any source, nothing ahead of time)
    // beat: each kick (analyzer), or the bass jumping well above its recent average (cava)
    // drop: loudness surges far above the last seconds right after a quieter
    //       stretch, with heavy bass (at most one per 15 s)
    // beatPulse / dropPulse jump to 1 and fade, for visuals to follow.
    signal beat(real strength)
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
        root.dropPulse *= 0.975;
        root.bassAvg = root.bassAvg * 0.95 + bassNow * 0.05;
        if (!root.analyzer && bassNow > 0.15 && bassNow > root.bassAvg * 1.4 && now - root.lastBeat > 240) {
            root.lastBeat = now;
            root.beatPulse = 1;
            root.beat(Math.min(1, (bassNow - root.bassAvg) * 3));
        }
        root.loudFast = root.loudFast * 0.9 + loud * 0.1;
        root.loudSlow = root.loudSlow * 0.995 + loud * 0.005;
        const h = root.loudHistory;
        h.push(root.loudFast);
        if (h.length > 300) h.shift();
        if (h.length >= 240 && now - root.lastDrop > 15000 && root.loudFast > 0.1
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
        running: root.running && root.checked
        onRunningChanged: if (!running) { root.kickPulse = 0; root.snarePulse = 0; root.hatPulse = 0; root.bpm = 0; root.points = []; root.bass = 0; root.peak = 30; root.beatPulse = 0; root.dropPulse = 0; root.loudHistory = []; root.levels = [0, 0, 0, 0]; root.history = root.emptyHistory(); root.spectrum = []; }
        command: root.analyzer ? [`${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-listen`]
            : ["cava", "-p", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/cava/raw_output_config.txt`]
        // the analyzer quit at once (no monitor source, a broken numpy): cava from now on
        property real startedAt: 0
        property bool wasAnalyzer: false
        onStarted: { startedAt = Date.now(); wasAnalyzer = command[0].endsWith("ashura-listen"); }
        onExited: code => {
            if (wasAnalyzer && code !== 0 && Date.now() - startedAt < 3000) { root.analyzerFailed = true; console.warn("[CavaFeed] ashura-listen stopped at once; using cava"); }
            // an exit clears `running`: bind it again, so the next song starts a tap
            Qt.callLater(() => cava.running = Qt.binding(() => root.running && root.checked));
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim().length > 0) console.warn(`[CavaFeed] tap said: ${text.trim().slice(-300)}`) }
        stdout: SplitParser {
            onRead: data => {
                let pts;
                if (data.startsWith("{")) {
                    let o;
                    try { o = JSON.parse(data); } catch (e) { return; }
                    pts = o.p ?? [];
                    if (o.k) { root.kickPulse = 1; root.lastBeat = Date.now(); root.beatPulse = 1; root.beat(1); }
                    if (o.s) root.snarePulse = 1;
                    if (o.h) root.hatPulse = 1;
                    root.bpm = o.bpm ?? 0;
                } else {
                    pts = data.split(";").map(p => parseFloat(p.trim())).filter(p => !isNaN(p));
                }
                root.points = pts;
                root.peak = Math.max(pts.length ? Math.max(...pts) : 0, root.peak * 0.985, 30);
                const low = pts.slice(0, 8);
                const level = low.length ? low.reduce((a, b) => a + b, 0) / low.length / 1000 : 0;
                root.bass = root.bass * 0.6 + Math.min(1, level * 1.6) * 0.4;   // breathe, don't flicker
                root.detect(Math.min(1, level * 1.6), pts.length ? pts.reduce((a, b) => a + b, 0) / pts.length / 1000 : 0);
                // Each band against its own last two seconds, so a hit stands out from a
                // loud song instead of everything sitting high. Then eased with a slow
                // fall and a quicker rise: raw frames made the waves twitch and a single
                // loud frame became a spike that then travelled out.
                const lv = root.levels;
                const raw = [root.bandLevel(pts, 0, 6), root.bandLevel(pts, 6, 20), Math.min(1.25, root.bandLevel(pts, 20, 50) * 1.6)];
                root.bandAvg = root.bandAvg.map((a, i) => a * 0.985 + raw[i] * 0.015);
                const lifted = raw.map((v, i) => Math.min(1.2, v * 0.55 + Math.max(0, v - root.bandAvg[i]) * 1.1));
                root.kickPulse *= 0.93; root.snarePulse *= 0.9; root.hatPulse *= 0.85;
                const next = lifted.concat([Math.max(root.kickPulse * 0.8, root.dropPulse)]);
                root.levels = next.map((v, i) => lv[i] + (v - lv[i]) * (v > lv[i] ? 0.22 : 0.07));
                const h = root.history.slice();
                h[0] = root.levels;
                root.history = h;
                const prev = root.spectrum;
                root.spectrum = pts.map((p, i) => {
                    const t = Math.min(1.25, p / root.peak), o = prev[i] ?? 0;
                    return o + (t - o) * (t > o ? 0.3 : 0.1);
                });
            }
        }
    }
}
