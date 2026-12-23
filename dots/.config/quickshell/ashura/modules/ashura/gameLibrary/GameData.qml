import qs.services
import QtQuick
import Quickshell
import Quickshell.Io

// The library as gamepit sees it, for the sidebar. It is read with the
// `gamepit` command and changed only through it. While `active` it is read
// again every couple of seconds, which is how running games show up.
Item {
    id: root
    property bool active: true
    property var games: []
    property bool hasSteam: false
    property string seen: ""

    function refresh() { reader.running = true; }

    // A game and Steam live on by themselves.
    function run(args) {
        Quickshell.execDetached(["gamepit"].concat(args));
        soon.restart();
    }
    function play(game) {
        if (game && !game.running && !game.missing) root.run(["run", game.id]);
    }
    function status(game) {
        if (!game) return "";
        return game.missing ? Translation.tr("File not found")
            : game.phase === "setup" ? Translation.tr("Setting up for first launch")
            : game.phase === "starting" ? Translation.tr("Starting in Steam")
            : game.running ? Translation.tr("Running") : "";
    }
    function playTime(seconds) {
        if (seconds <= 0) return Translation.tr("Not played yet");
        if (seconds < 60) return Translation.tr("Under a minute played");
        const minutes = Math.floor(seconds / 60);
        return minutes < 60 ? Translation.tr("%1 min played").arg(minutes)
            : Translation.tr("%1 h played").arg((minutes / 60).toFixed(1));
    }

    onActiveChanged: if (active) refresh()
    Component.onCompleted: { refresh(); fetcher.running = true; }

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
                    root.hasSteam = data.has_steam;
                } catch (e) {
                    console.warn("[GameData] could not read the library:", e);
                }
            }
        }
    }
    Process { // missing art, descriptions and sizes
        id: fetcher
        command: ["gamepit", "refresh"]
        onExited: root.refresh()
    }
    Timer { id: soon; interval: 700; onTriggered: root.refresh() }
    Timer { interval: 2000; repeat: true; running: root.active; onTriggered: root.refresh() }
}
