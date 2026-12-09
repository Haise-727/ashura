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
 * picker, the random wallpaper or Settings), a card offers to upscale it
 * (modules/ashura/upscalePrompt). Nothing is upscaled without a yes, except a
 * whole folder started by hand in Settings, Wallpapers.
 *
 * The upscaled picture takes the original's place (same name, same format);
 * the original moves into a "low res" folder next to it, and "Use the
 * original" puts it back. So the wallpaper setting and folder syncing never
 * see a new name.
 *
 * The kind of picture (anime, flat art, photo) is guessed by CLIP and can be
 * changed on the card; each kind has its model (Settings, Wallpapers). A
 * model that is not downloaded yet is fetched the first time it is used.
 *
 * Engine (Settings, Wallpapers): Ashura's own models on PyTorch, or Upscayl's
 * upscaler and models (Vulkan, any graphics card, small). With Upscayl there
 * is no guessing: one kind, "Any picture", and the model chosen for it.
 */
Singleton {
    id: root

    readonly property string tool: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-upscale`
    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    readonly property string indexPath: `${home}/.local/share/ashura/upscale/upscaled.json`
    readonly property string jobPath: `${home}/.cache/ashura/upscale-job.json`
    readonly property var options: Config.options.background.upscale

    readonly property bool upscayl: root.options.engine === "upscayl"
    readonly property var upscaylModels: Object.keys(root.models).filter(k => root.models[k].engine === "upscayl")
    // What each kind can use, best first. Upscayl: one kind for everything.
    readonly property var kinds: root.upscayl
        ? [{ key: "any", name: Translation.tr("Any picture"), icon: "image", models: root.upscaylModels }]
        : root.ownKinds
    readonly property var ownKinds: [
        { key: "anime", name: Translation.tr("Anime"), icon: "brush", models: ["ultrasharp2", "unidat", "anime6b", "apisr"] },
        { key: "flat", name: Translation.tr("Flat art"), icon: "category", models: ["ultrasharp2", "animesharp4", "anime6b"] },
        { key: "photo", name: Translation.tr("Photo"), icon: "photo_camera", models: ["unidat", "ultrasharp2"] }
    ]
    function kindInfo(key) { return root.kinds.find(k => k.key === key) ?? root.kinds[0]; }
    function modelFor(kind) {
        if (root.upscayl || kind === "any") return root.options.upscayl ?? "u-digitalart";
        return root.options[kind] ?? "ultrasharp2";
    }
    property var models: ({})          // key -> {name, for, licence, mb, installed}
    function modelName(key) { return root.models[key]?.name ?? key; }
    function modelInstalled(key) { return root.models[key]?.installed ?? false; }
    // What it is for, and when it still has to be downloaded, that it will be.
    function modelPurpose(key) {
        const m = root.models[key];
        if (!m) return "";
        return m.installed ? m.for : `${m.for} ${Translation.tr("Downloads the first time it is used (%1 MB).").arg(m.mb)}`;
    }

    // ---------------------------------------------------------------- state
    // Installed: Ashura's engine needs the venv and CLIP, Upscayl its upscaler.
    readonly property bool ready: root.upscayl ? root.upscaylBin !== "" : root.ownReady
    readonly property bool partial: !root.upscayl && root.ownPartial
    property bool ownReady: false
    property bool ownPartial: false    // an install that stopped half way
    property string upscaylBin: ""
    property bool upscaylApp: false    // it is the installed Upscayl app's
    // Install opens a terminal; until it is done, look again now and then.
    function install() {
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${root.tool}' ${root.upscayl ? "install-upscayl" : "install"} --pause`]);
        root.installing = true;
    }
    property bool installing: false
    Timer {
        interval: 4000; repeat: true; running: root.installing
        property int left: 300
        onTriggered: {
            if (root.ready || --left <= 0) { root.installing = false; left = 300; root.refresh(); return; }
            root.refresh();
        }
    }
    property var index: ({})           // picture -> {model, from, size}
    function upscaled(path) { return root.index[FileUtils.trimFileProtocol(String(path ?? ""))] ?? null; }
    // The card: {path, w, h} while it asks; the kind fills in when guessed.
    property var pending: null
    property string pendingKind: ""
    property bool guessing: false
    property bool working: false
    property string error: ""
    property string lastDone: ""       // the picture just upscaled (the card says so)
    // A folder job (Settings): {state, dir, done, total, failed, current, model}
    property var job: ({})
    readonly property bool jobRunning: root.job.state === "running" || root.job.state === "cancelling"

    // The background reads the file again after it was upscaled in place:
    // its path did not change, so it is blanked for a moment.
    property bool reloading: false
    Timer { id: reloadTimer; interval: 60; onTriggered: root.reloading = false }
    function reload() { root.reloading = true; reloadTimer.restart(); }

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
    // The size pictures are upscaled to: the screen, or bigger (an HD
    // picture can still become 4K). Never smaller than the screen.
    readonly property var targets: [
        { key: "screen", w: 0, h: 0 }, { key: "1440p", w: 2560, h: 1440 }, { key: "4k", w: 3840, h: 2160 }
    ]
    readonly property var targetSize: {
        const t = root.targets.find(t => t.key === root.options.target) ?? root.targets[0];
        return { w: Math.max(root.screenSize.w, t.w), h: Math.max(root.screenSize.h, t.h) };
    }
    function isStill(p) { return /\.(jpe?g|png|webp)$/i.test(p ?? ""); }
    function sizeArgs() { return ["--width", String(root.targetSize.w), "--height", String(root.targetSize.h)]; }

    // ---------------------------------------------------------------- one picture
    // A new wallpaper: ask when it is small (and not done or declined).
    // force (Settings, "Upscale it"): also when it already fills the screen
    // but is below the target size.
    function check(path, force) {
        path = FileUtils.trimFileProtocol(String(path ?? ""));
        if (!root.isStill(path) || root.working || path.includes("/low res/")) return;
        if (!force && (!root.options.ask || root.options.skip.includes(path) || root.upscaled(path))) return;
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
        runProc.command = [root.tool, "run", root.pending.path, "--model", model].concat(root.sizeArgs());
        runProc.running = true;
    }
    function dismiss() { if (!root.working) { root.pending = null; root.lastDone = ""; root.error = ""; } }
    function never() {
        if (root.pending) Config.options.background.upscale.skip = root.options.skip.concat([root.pending.path]);
        root.dismiss();
    }
    // Back to the original picture (out of "low res").
    function restore(path) {
        restoreProc.path = FileUtils.trimFileProtocol(String(path));
        restoreProc.command = [root.tool, "restore", restoreProc.path];
        restoreProc.running = true;
    }

    // ---------------------------------------------------------------- folders
    // model: a model key for every picture, or "auto" (guess each, then the
    // kind's model). Runs on its own, so closing Settings does not stop it.
    function upscaleFolder(dir, model) {
        if (root.jobRunning) return;
        if (root.upscayl) model = root.modelFor("any");   // no guessing there
        Quickshell.execDetached(["setsid", root.tool, "folder", dir, "--model", model,
            "--anime", root.modelFor("anime"), "--flat", root.modelFor("flat"), "--photo", root.modelFor("photo")].concat(root.sizeArgs()));
    }
    function cancelFolder() { Quickshell.execDetached([root.tool, "cancel"]); }

    function startGuess() {
        // Upscayl: nothing to guess, one kind.
        if (root.upscayl && root.pending && root.pendingKind === "") { root.pendingKind = "any"; return; }
        if (root.upscayl) return;
        if (!root.ready || !root.pending || root.pendingKind !== "" || root.guessing) return;
        root.guessing = true;
        guessProc.path = root.pending.path;
        guessProc.running = false;
        guessProc.running = true;
    }
    function refresh() {
        statusProc.running = false; statusProc.running = true;
        modelsProc.running = false; modelsProc.running = true;
        indexFile.reload();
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
    onUpscaylChanged: {
        if (root.pending && !root.working) { root.pendingKind = ""; root.startGuess(); }
        root.refresh();
    }

    // ---------------------------------------------------------------- files and processes
    FileView {
        id: indexFile
        path: root.indexPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        // The current wallpaper was upscaled or put back (by this process,
        // the Settings window or a folder job): read its file again.
        function apply(next) {
            const p = Config.options.background.wallpaperPath;
            const changed = JSON.stringify(root.index[p] ?? null) !== JSON.stringify(next[p] ?? null);
            root.index = next;
            if (changed) root.reload();
        }
        onLoaded: { try { apply(JSON.parse(text())); } catch (e) { apply({}); } }
        onLoadFailed: apply({})
    }
    FileView {
        id: jobFile
        path: root.jobPath
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            let j = {};
            try { j = JSON.parse(text()); } catch (e) { return; }
            const wasRunning = root.jobRunning;
            root.job = j;
            // A folder job finished: show the sharp wallpaper if it was in it,
            // and newly downloaded models.
            if (wasRunning && !root.jobRunning) { root.reload(); root.refresh(); }
        }
    }
    Process {
        id: statusProc
        command: [root.tool, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    root.ownReady = s.ready;
                    root.ownPartial = s.partial ?? false;
                    root.upscaylBin = s.upscayl ?? "";
                    root.upscaylApp = s.upscaylApp ?? false;
                } catch (e) { root.ownReady = false; }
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
                // Smaller than the screen (or, asked from Settings, than the
                // target size): covering it needs more than 5 % zoom.
                const ref = infoProc.force ? root.targetSize : root.screenSize;
                const zoom = Math.max(ref.w / s.w, ref.h / s.h);
                if (zoom <= 1.05) {
                    // Asked for by hand: say why nothing happens.
                    if (infoProc.force) {
                        root.pending = { path: infoProc.path, w: s.w, h: s.h, zoom: zoom, big: true };
                        root.error = Translation.tr("It is already %1 × %2 or bigger. A bigger target size is in Settings, Wallpapers.").arg(ref.w).arg(ref.h);
                    }
                    return;
                }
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
                    if (runProc.path === Config.options.background.wallpaperPath) root.reload();
                    root.refresh();
                } else {
                    root.error = s.error ?? Translation.tr("The upscale failed");
                }
            }
        }
    }
    Process {
        id: restoreProc
        property string path
        onExited: {
            if (restoreProc.path === Config.options.background.wallpaperPath) root.reload();
            root.refresh();
        }
    }

    IpcHandler {
        target: "upscaler"
        // Offer it for the current wallpaper even if it was declined before.
        function offer(): void { root.check(Config.options.background.wallpaperPath, true); }
        function original(): void { root.restore(Config.options.background.wallpaperPath); }
        // The background reads the wallpaper file again (after a restore from
        // the Settings window, which is another process).
        function reloadWallpaper(): void { root.reload(); }
    }
}
