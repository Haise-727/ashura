pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura: the picture behind the right sidebar's header (SystemButtonRow in
 * SidebarRightContent.qml): a band of the current wallpaper with its
 * character, cut out, standing over it.
 *
 * It is made by `wallfx banner` 3 s after the wallpaper settles, so flipping
 * through wallpapers costs nothing; until then the previous banner stays. The
 * cut-out is the one the wallpaper transition made, so no model runs here.
 *
 *   band       a small copy of the wallpaper ("": none, the header is plain)
 *   character  its character, cut out ("": none, the Ashura mark is shown)
 *   focusY     where the character sits in the picture, 0 top .. 1 bottom
 */
Singleton {
    id: root

    property string band: ""
    property string character: ""
    property real focusY: 0.35

    readonly property string wallpaper: Config.options.background.wallpaperPath
    readonly property string wallfx: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/wallfx`

    function load() {}

    onWallpaperChanged: settle.restart()
    Component.onCompleted: settle.restart()

    // A wallpaper whose outline was still being prepared got no character; it
    // may have one by the time the sidebar opens (it costs ~0.2 s to ask).
    Connections {
        target: GlobalStates
        function onSidebarRightOpenChanged() {
            if (GlobalStates.sidebarRightOpen && root.band !== "" && root.character === "" && !settle.running)
                root.make();
        }
    }

    Timer {
        id: settle
        interval: 3000
        onTriggered: root.make()
    }

    function clear() {
        root.band = "";
        root.character = "";
    }

    function make() {
        const w = root.wallpaper;
        if (!w) {
            root.clear();
            return;
        }
        if (/\.ashura$/i.test(w)) {             // a shader wallpaper: its shipped preview
            const name = w.split("/").pop().replace(/\.ashura$/i, "");
            root.band = Quickshell.shellPath(`assets/ashura/shaders/${name}.png`);
            root.character = "";
            return;
        }
        proc.running = false;
        proc.command = [root.wallfx, "banner", w];
        proc.running = true;
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text.trim().split("\n").pop());
                    root.focusY = r.focusY ?? 0.35;
                    root.band = r.band ?? "";
                    root.character = r.char ?? "";
                } catch (e) {
                    root.clear();
                }
            }
        }
        onExited: code => {
            if (code !== 0) root.clear();
        }
    }
}
