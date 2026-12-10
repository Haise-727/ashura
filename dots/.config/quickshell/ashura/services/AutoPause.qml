pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Services.Mpris

/*
 * Ashura: one player at a time (so a YouTube video pauses Spotify).
 * When any MPRIS player starts playing, every other playing player is paused.
 * The lofi radio (mpv) is a player too, so starting a video pauses it.
 *
 * A player that appears already playing (a freshly started app) never reports a
 * state change, so it is handled when it appears as well as on every change.
 */
Singleton {
    id: root

    function load() {   // called from shell.qml so the service starts at login
        console.log("[AutoPause] watching players");
    }

    // Wallpaper music (PaperMusic) is left out both ways: it fades under other
    // sound instead of being paused, and starting it pauses nothing.
    function onlyThis(player) {
        if (!player.isPlaying || PaperMusic.isOurs(player)) return;
        for (const other of Mpris.players.values) {
            if (other !== player && other.isPlaying && other.canPause && !PaperMusic.isOurs(other)) other.pause();
        }
    }

    // A player must keep playing for a moment before it pauses the others, so a
    // blip during a seek or a muted autoplay preview does not stop your music.
    Instantiator {
        model: Mpris.players
        delegate: Item {
            id: watcher
            required property MprisPlayer modelData
            Timer {
                id: settle
                interval: 1200
                onTriggered: if (watcher.modelData.isPlaying && watcher.modelData.volume !== 0) root.onlyThis(watcher.modelData)
            }
            Connections {
                target: watcher.modelData
                function onPlaybackStateChanged() { if (watcher.modelData.isPlaying) settle.restart(); else settle.stop(); }
            }
            Component.onCompleted: if (modelData.isPlaying) settle.restart()
        }
    }
}
