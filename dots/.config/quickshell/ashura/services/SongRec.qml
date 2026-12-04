pragma Singleton
pragma ComponentBehavior: Bound

import qs.modules.common
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    enum MonitorSource { Monitor, Input }

    property var monitorSource: SongRec.MonitorSource.Monitor
    property int timeoutInterval: Config.options.musicRecognition.interval
    property int timeoutDuration: Config.options.musicRecognition.timeout
    readonly property bool running: recognizeMusicProc.running

    function toggleRunning(running) {
        if (recognizeMusicProc.running && !running === true) root.manuallyStopped = true;
        if (running != undefined) {
            recognizeMusicProc.running = running
        } else {
            recognizeMusicProc.running = !root.running
        }
    }

    function toggleMonitorSource(source) {
        if (source !== undefined) {
            root.monitorSource = source
            return
        }
        root.monitorSource = (root.monitorSource === SongRec.MonitorSource.Monitor) ? SongRec.MonitorSource.Input : SongRec.MonitorSource.Monitor
    }
    function monitorSourceToString(source) {
        if (source === SongRec.MonitorSource.Monitor) {
            return "monitor"
        } else {
            return "input"
        }
    }
    readonly property string monitorSourceString: monitorSourceToString(monitorSource)
    property var recognizedTrack: ({ title:"", subtitle:"", url:"", cover:""})
    property bool manuallyStopped: false

    // Ashura: what the listening card (modules/ashura/songRec) shows.
    //   "idle"  nothing   "listening"  bars + countdown
    //   "found" the song  "none"       no match
    property string status: "idle"
    property real startedAt: 0
    onRunningChanged: {
        if (running) { root.status = "listening"; root.startedAt = Date.now(); }
        else if (root.status === "listening") root.status = "idle";   // stopped by hand
    }
    function dismiss() { root.status = "idle"; }

    function handleRecognition(jsonText) {
        try {
            var obj = JSON.parse(jsonText)
            root.recognizedTrack = {
                title: obj.track.title,
                subtitle: obj.track.subtitle,
                url: obj.track.url,
                cover: obj.track.images?.coverarthq ?? obj.track.images?.coverart ?? ""
            }
            root.status = "found"
        } catch(e) {
            root.status = "none"
        }
    }
    function openShazam() { Qt.openUrlExternally(root.recognizedTrack.url); }
    function openYouTube() {
        Qt.openUrlExternally("https://www.youtube.com/results?search_query="
            + encodeURIComponent(root.recognizedTrack.title + " " + root.recognizedTrack.subtitle));
    }

    Process {
        id: recognizeMusicProc
        running: false
        command: [`${Directories.scriptPath}/musicRecognition/recognize-music.sh`, "-i", root.timeoutInterval, "-t", root.timeoutDuration, "-s", root.monitorSourceString]
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.manuallyStopped) {
                    root.manuallyStopped = false
                    root.status = "idle"
                    return
                }
                handleRecognition(this.text)
            }
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 1) {
                Quickshell.execDetached(["notify-send", Translation.tr("Couldn't recognize music"), Translation.tr("Make sure you have songrec installed"), "-a", "Shell"])
            }
        }
    }
}
