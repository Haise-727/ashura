pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Small wallpapers made sharp (scripts/ashura/ashura-upscale does the work).
 *
 * When the wallpaper changes to a picture smaller than the screen (from any
 * picker, the random button or Settings), a card offers to upscale it
 * (modules/ashura/upscalePrompt). Nothing is ever upscaled without a yes.
 * The kind of picture (anime, flat art, photo) is guessed by CLIP and can be
 * changed on the card; each kind has its model (Settings, Wallpapers).
 *
 * The sharp copy lives in ~/.local/share/ashura/upscaled; the wallpaper
 * setting keeps naming the original and the background shows the copy in its
 * place (shown()).
 */
Singleton {
    id: root

    readonly property string tool: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-upscale`
    readonly property string indexPath: `${FileUtils.trimFileProtocol(Directories.home)}/.local/share/ashura/upscaled/index.json`
    readonly property var options: Config.options.background.upscale

    // What each kind can use, best first. Purposes come from the tool.
    readonly property var kinds: [
        { key: "anime", name: Translation.tr("Anime"), icon: "brush", models: ["ultrasharp2", "unidat", "anime6b", "apisr"] },
        { key: "flat", name: Translation.tr("Flat art"), icon: "category", models: ["ultrasharp2", "animesharp4", "anime6b"] },
        { key: "photo", name: Translation.tr("Photo"), icon: "photo_camera", models: ["unidat", "ultrasharp2"] }
    ]
    function kindInfo(key) { return root.kinds.find(k => k.key === key) ?? root.kinds[0]; }
    function modelFor(kind) { return root.options[kind] ?? "ultrasharp2"; }
    property var models: ({})          // key -> {name, for, licence, installed}
    function modelName(key) { return root.models[key]?.name ?? key; }
    function modelPurpose(key) { return root.models[key]?.for ?? ""; }

    // ---------------------------------------------------------------- state
    property bool ready: false         // venv and at least one model
    property int copies: 0
    property real bytes: 0
    property var index: ({})           // original path -> {out, model, ...}
    // The card: {path, w, h} while it asks; kind and guessing fill in.
    property var pending: null
    property string pendingKind: ""
    property bool guessing: false
    property bool working: false
    property string error: ""
    property string lastDone: ""       // a picture just upscaled (the card says so)

    // The picture the background should draw for this wallpaper.
    function shown(path) {
        const e = root.index[FileUtils.trimFileProtocol(String(path ?? ""))];
        return e?.out ? e.out : path;
    }
    function copyOf(path) { return root.index[FileUtils.trimFileProtocol(String(path ?? ""))] ?? null; }

    // The biggest screen, in pixels.
    readonly property var screenSize: {
        let w = 0, h = 0;
        for (const s of Quickshell.screens) {
            const r = s.devicePixelRatio ?? 1;
            w = Math.max(w, Math.round(s.width * r));
            h = Math.max(h, Math.round(s.height * r));
        }
        return { w: w || 1920, h: h || 1080 };
    }
    function isStill(p) { return /\.(jpe?g|png|webp|bmp|avif)$/i.test(p ?? ""); }

    // ---------------------------------------------------------------- flow
    // A new wallpaper: ask when it is small (and not done or declined).
    function check(path, force) {
        path = FileUtils.trimFileProtocol(String(path ?? ""));
        if (!root.isStill(path) || root.working) return;
        if (!force && (!root.options.ask || root.options.skip.includes(path) || root.copyOf(path))) return;
        root.error = "";
        root.lastDone = "";
        statusProc.running = false;      // installed since the last look?
        statusProc.running = true;
        infoProc.path = path;
        infoProc.force = force ?? false;
        infoProc.running = false;
        infoProc.running = true;
    }
    function accept(kind, model) {
        if (!root.pending || root.working) return;
        root.working = true;
        root.error = "";
        runProc.path = root.pending.path;
        runProc.command = [root.tool, "run", root.pending.path, "--model", model,
            "--width", String(root.screenSize.w), "--height", String(root.screenSize.h)];
        runProc.running = true;
    }
    function dismiss() { if (!root.working) { root.pending = null; root.lastDone = ""; root.error = ""; } }
    function never() {
        if (root.pending) Config.options.background.upscale.skip = root.options.skip.concat([root.pending.path]);
        root.dismiss();
    }
    // Back to the original picture (the copy is deleted).
    function forget(path) {
        forgetProc.command = [root.tool, "forget", FileUtils.trimFileProtocol(String(path))];
        forgetProc.running = true;
    }
    function clearAll() {
        clearProc.running = true;
    }
    function refresh() {
        statusProc.running = false; statusProc.running = true;
        modelsProc.running = false; modelsProc.running = true;
        indexFile.reload();
    }

    function startGuess() {
        if (!root.ready || !root.pending || root.pendingKind !== "" || root.guessing) return;
        root.guessing = true;
        guessProc.path = root.pending.path;
        guessProc.running = false;
        guessProc.running = true;
    }

    // Wallpaper changes from anywhere. Not the first value at start-up, and
    // not in the Settings window (its own process, no card): watch = false.
    property bool watch: true
    property bool armed: false
    Timer { interval: 4000; running: true; onTriggered: root.armed = true }
    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() { if (root.armed && root.watch) root.check(Config.options.background.wallpaperPath, false); }
    }

    Component.onCompleted: refresh()

    // ---------------------------------------------------------------- processes
    FileView {
        id: indexFile
        path: root.indexPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: { try { root.index = JSON.parse(text()); } catch (e) { root.index = {}; } }
        onLoadFailed: root.index = {}
    }
    Process {
        id: statusProc
        command: [root.tool, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    root.ready = s.ready; root.copies = s.copies; root.bytes = s.bytes;
                } catch (e) { root.ready = false; }
                root.startGuess();
            }
        }
    }
    Process {
        id: modelsProc
        command: [root.tool, "models"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const m = {};
                    for (const x of JSON.parse(text)) m[x.key] = x;
                    root.models = m;
                } catch (e) {}
            }
        }
    }
    Process {
        id: infoProc
        property string path
        property bool force: false
        command: [root.tool, "info", path]
        stdout: StdioCollector {
            onStreamFinished: {
                let s;
                try { s = JSON.parse(text); } catch (e) { return; }
                if (!s.w) return;
                // Smaller than the screen in either direction (covering it
                // needs more than 5 % zoom).
                const zoom = Math.max(root.screenSize.w / s.w, root.screenSize.h / s.h);
                if (zoom <= 1.05) return;
                root.pending = { path: infoProc.path, w: s.w, h: s.h, zoom: zoom };
                root.pendingKind = "";
                root.startGuess();                  // not installed: the card offers the install

            }
        }
    }
    Process {
        id: guessProc
        property string path
        command: [root.tool, "guess", path]
        stdout: StdioCollector {
            onStreamFinished: {
                root.guessing = false;
                if (root.pending?.path !== guessProc.path) return;
                try { root.pendingKind = JSON.parse(text).type ?? "anime"; } catch (e) { root.pendingKind = "anime"; }
            }
        }
        onExited: code => { if (code !== 0) { root.guessing = false; if (root.pendingKind === "") root.pendingKind = "anime"; } }
    }
    Process {
        id: runProc
        property string path
        stdout: StdioCollector {
            onStreamFinished: {
                root.working = false;
                let s = {};
                try { s = JSON.parse(text.trim().split("\n").pop()); } catch (e) {}
                if (s.out) {
                    root.lastDone = runProc.path;
                    indexFile.reload();
                    statusProc.running = true;
                } else {
                    root.error = s.error ?? Translation.tr("The upscale failed");
                }
            }
        }
    }
    Process {
        id: forgetProc
        onExited: root.refresh()
    }
    Process {
        id: clearProc
        command: [root.tool, "clear"]
        onExited: root.refresh()
    }

    IpcHandler {
        target: "upscaler"
        // Offer it for the current wallpaper even if it was declined before.
        function offer(): void { root.check(Config.options.background.wallpaperPath, true); }
        function original(): void { root.forget(Config.options.background.wallpaperPath); }
    }
}
