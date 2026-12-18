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

    // ---- For visualizers whose waves travel out from the middle
    // levels: now, scaled to the music's peak: [bass, mid, high, drop], 0..~1.2
    // history: 16 of them, newest first; history[0] is live, the others are
    //          snapshots taken every 0.1 s (historyStamp: when the last was taken)
    // spectrum: the 50 bars scaled to the peak, bass first
    property var levels: [0, 0, 0, 0]
    property var history: root.emptyHistory()
    property real historyStamp: 0
    property var spectrum: []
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
    // beat: the bass jumps well above its recent average (at most ~4 a second)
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
        if (bassNow > 0.15 && bassNow > root.bassAvg * 1.4 && now - root.lastBeat > 240) {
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
        running: root.running
        onRunningChanged: if (!running) { root.points = []; root.bass = 0; root.peak = 30; root.beatPulse = 0; root.dropPulse = 0; root.loudHistory = []; root.levels = [0, 0, 0, 0]; root.history = root.emptyHistory(); root.spectrum = []; }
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
                // eased a little, so a single loud frame does not make a spike that then travels
                const lv = root.levels;
                const next = [root.bandLevel(pts, 0, 6), root.bandLevel(pts, 6, 20), Math.min(1.25, root.bandLevel(pts, 20, 50) * 1.6), root.dropPulse];
                root.levels = next.map((v, i) => i === 3 ? v : lv[i] * 0.45 + v * 0.55);
                const h = root.history.slice();
                h[0] = root.levels;
                root.history = h;
                root.spectrum = pts.map(p => Math.min(1.25, p / root.peak));
            }
        }
    }
}
