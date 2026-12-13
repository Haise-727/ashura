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
 *   character  its character, cut out ("": none, the wallpaper shows alone)
 *   charWidth, charHeight   the cut-out's size, so it is drawn from a copy
 *              decoded at the size it is shown (sharper than mipmaps)
 *   headX      where the top of the character is across the cut-out, 0 .. 1
 *   focusX, focusY          where the character sits in the picture, 0 .. 1
 *   focusFor   the wallpaper those belong to; hasCharacter: it has one. The
 *              background centres a picture much wider than the screen on its
 *              character, so these are found even with the banner off.
 *
 * Off in Settings (sidebar.banner.enable): the header is plain (no band and
 * no character), but the focus is still worked out for the background.
 */
Singleton {
    id: root

    property string band: ""
    property string character: ""
    property int charWidth: 0          // the cut-out's size in pixels
    property int charHeight: 0
    property real headX: 0.5           // the top of the character across the cut-out, 0 .. 1
    property real focusX: 0.5
    property real focusY: 0.35
    property string focusFor: ""
    property bool hasCharacter: false

    readonly property bool enabled: Config.options.sidebar.banner.enable
    readonly property string wallpaper: Config.options.background.wallpaperPath
    onEnabledChanged: settle.restart()
    readonly property string wallfx: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/wallfx`

    function load() {}

    onWallpaperChanged: { retried = false; settle.restart(); }
    // A wallpaper whose outline was still being made gets no character; ask
    // once more a little later (the outline takes a few seconds).
    property bool retried: false
    Timer {
        id: retry
        interval: 20000
        onTriggered: { root.retried = true; root.make(); }
    }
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
        root.charWidth = 0;
        root.charHeight = 0;
    }

    function make() {
        const w = root.wallpaper;
        if (!w) {
            root.clear();
            return;
        }
        if (/\.ashura$/i.test(w)) {             // a shader wallpaper: its shipped preview
            const name = w.split("/").pop().replace(/\.ashura$/i, "");
            root.clear();
            root.hasCharacter = false;
            root.focusFor = w;
            if (root.enabled) root.band = Quickshell.shellPath(`assets/ashura/shaders/${name}.png`);
            return;
        }
        proc.running = false;
        proc.forWallpaper = w;
        proc.command = [root.wallfx, "banner", w];
        proc.running = true;
    }

    Process {
        id: proc
        property string forWallpaper: ""
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text.trim().split("\n").pop());
                    root.headX = r.headX ?? 0.5;
                    root.focusX = r.focusX ?? 0.5;
                    root.focusY = r.focusY ?? 0.35;
                    root.hasCharacter = !!r.char;
                    root.focusFor = proc.forWallpaper;
                    if (!r.char && !root.retried) retry.restart();
                    if (!root.enabled) { root.clear(); return; }   // focus only
                    root.charWidth = r.charW ?? 0;
                    root.charHeight = r.charH ?? 0;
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
