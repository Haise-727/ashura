import QtQuick
import QtMultimedia

// A video's picture moving over its thumbnail in the picker, by the desktop's rule
// (services/AshuraWallpapers): a still and a video only swap on the same frame. It
// shows up standing on the thumbnail's frame and runs from there; told to stop, it
// stops on the frame it is at and leaves over `fadeMs`.
//
// One player serves a whole view. Loading, switching or dropping a player stalls the
// shell for about 0.1 s, which goes unseen only while nothing moves: so a view names a
// `path` once it is at rest, and moving on only pauses it (which costs nothing).
Item {
    id: root
    property string path: ""                // the video to play; "" stops it
    property int fadeMs: 200                // how long the stopped picture takes to go
    property string source: ""              // the video the picture is of
    property bool up: false                 // there is a picture of it (still so once stopped)
    readonly property alias picture: out    // for a copy of the frame it stopped on

    property bool loading: false
    property bool cued: false               // asked for the thumbnail's frame, not there yet
    readonly property var player: lazy.item?.player ?? null
    readonly property bool ready: root.player !== null && (root.player.mediaStatus === MediaPlayer.LoadedMedia
        || root.player.mediaStatus === MediaPlayer.BufferedMedia)

    opacity: 0
    visible: opacity > 0

    onPathChanged: {
        if (root.path === "") {
            root.cued = false;
            cueLimit.stop();
            root.player?.pause();
            leave.restart();
            return;
        }
        leave.stop();
        root.opacity = 0;
        root.up = false;
        lazy.active = true;
        if (root.source !== root.path) {
            root.source = root.path;
            root.loading = true;
            root.player.source = "file://" + root.path;
        } else if (!root.loading) {
            root.cue();
        }
    }
    function loaded() {
        if (!root.loading || !root.ready) return;      // (the old video's last words, or still on the way)
        root.loading = false;
        if (root.path === root.source) root.cue();
    }
    // stand still on the frame the thumbnail was cut from (wallindex: 1 s in, or the start;
    // 1 ms past it, as at exactly 1 s the frame that is just ending gets shown)
    function cue() {
        root.player.position = root.player.duration > 1001 ? 1001 : 0;
        root.player.pause();
        root.cued = true;
        cueLimit.restart();
    }
    function reveal() {
        if (!root.cued) return;
        root.cued = false;
        cueLimit.stop();
        root.up = true;
        root.opacity = 1;
        root.player.play();
    }
    // (no new frame comes when it already stood on that one)
    Timer { id: cueLimit; interval: 1500; onTriggered: root.reveal() }
    NumberAnimation { id: leave; target: root; property: "opacity"; to: 0; duration: root.fadeMs }

    // made on the first use and kept (no audio output: the sound is never decoded)
    Loader {
        id: lazy
        active: false
        sourceComponent: Item {
            property alias player: media
            MediaPlayer {
                id: media
                videoOutput: out
                loops: MediaPlayer.Infinite
                onMediaStatusChanged: if (root.loading) Qt.callLater(root.loaded)
            }
        }
    }
    VideoOutput { id: out; anchors.fill: parent; fillMode: VideoOutput.PreserveAspectCrop }
    Connections {
        target: out.videoSink
        function onVideoFrameChanged() { if (root.cued && root.ready) root.reveal(); }
    }
}
