import qs.services
import QtQuick
import Quickshell
import Quickshell.Io

// The library as gamepit sees it. Views read it from here and change it only
// through the `gamepit` command. It is read again every few seconds while
// `active`, which is how running games and finished file windows show up.
Item {
    id: root
    property bool active: true
    property var games: []
    property var found: []
    property var folders: []
    property var protons: []
    property bool hasSteam: false
    property bool installed: true
    property string seen: ""

    function refresh() { reader.running = true; }
    function run(args) {
        Quickshell.execDetached(["gamepit"].concat(args));
        soon.restart();
    }
    function play(game) {
        if (game && !game.running && !game.missing) root.run(["run", game.id]);
    }
    function status(game) {
        return game.missing ? Translation.tr("File not found")
            : game.phase === "setup" ? Translation.tr("Setting up for first launch")
            : game.running ? Translation.tr("Running") : "";
    }
    function playTime(seconds) {
        if (seconds <= 0) return Translation.tr("Not played here yet");
        if (seconds < 60) return Translation.tr("Under a minute played");
        const minutes = Math.floor(seconds / 60);
        return minutes < 60 ? Translation.tr("%1 min played").arg(minutes)
            : Translation.tr("%1 hours played").arg((minutes / 60).toFixed(1));
    }

    onActiveChanged: if (active) { refresh(); art.running = true; }
    Component.onCompleted: if (active) { refresh(); art.running = true; }

    Process {
        id: reader
        command: ["gamepit", "library"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root.seen) return; // unchanged: leave the covers alone
                try {
                    const data = JSON.parse(text);
                    root.seen = text;
                    root.games = data.games;
                    root.found = data.candidates;
                    root.folders = data.folders;
                    root.protons = data.protons;
                    root.hasSteam = data.has_steam;
                } catch (e) {
                    console.warn("[GameData] could not read the library:", e);
                }
            }
        }
        onExited: code => root.installed = code === 0
    }
    Process { // missing cover art and icons
        id: art
        command: ["gamepit", "covers"]
        onExited: root.refresh()
    }
    Timer { id: soon; interval: 600; onTriggered: root.refresh() }
    Timer { interval: 2500; repeat: true; running: root.active; onTriggered: root.refresh() }
}
