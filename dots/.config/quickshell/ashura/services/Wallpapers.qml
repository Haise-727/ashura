import qs.modules.common
import qs.modules.common.models
import qs.modules.common.functions
import QtQuick
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

/**
 * Provides a list of wallpapers and an "apply" action that calls the existing
 * switchwall.sh script. Pretty much a limited file browsing service.
 */
Singleton {
    id: root

    property string thumbgenScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/thumbgen-venv.sh`
    property string generateThumbnailsMagickScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/generate-thumbnails-magick.sh`
    property alias directory: folderModel.folder
    readonly property string effectiveDirectory: FileUtils.trimFileProtocol(folderModel.folder.toString())
    property url defaultFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers`)
    property alias folderModel: folderModel // Expose for direct binding when needed
    property string searchQuery: ""
    readonly property list<string> imageExtensions: [
        "jpg", "jpeg", "png", "webp", "avif", "bmp", "svg"
    ]
    // Ashura: Live mode lists videos (played with mpvpaper by switchwall.sh) from
    // ~/Pictures/Wallpapers/Live; Normal mode lists images. The picker's toggle
    // calls setLiveMode(); each mode remembers its own folder.
    readonly property list<string> videoExtensions: ["mp4", "webm", "mkv", "mov", "avi", "ashura"] // .ashura = shader wallpaper
    property bool liveMode: false
    readonly property list<string> extensions: liveMode ? videoExtensions : imageExtensions
    property url liveFolder: Qt.resolvedUrl(`${Directories.pictures}/Wallpapers/Live`)
    property url lastStaticFolder: root.defaultFolder
    property url lastLiveFolder: root.liveFolder
    property string videoThumbScriptPath: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/thumbnails/ashura-video-thumbs.sh`
    function setLiveMode(on) {
        if (on === root.liveMode) return;
        if (root.liveMode) root.lastLiveFolder = folderModel.folder; else root.lastStaticFolder = folderModel.folder;
        root.liveMode = on;
        Persistent.states.wallpaper.liveMode = on;   // remembered across restarts
        root.setDirectory(FileUtils.trimFileProtocol((on ? root.lastLiveFolder : root.lastStaticFolder).toString()));
    }
    // Back in Live mode after a restart if that is where the picker was left.
    // (Checked at start too: this singleton is lazy and may load after Persistent.)
    function restoreLiveMode() {
        if (Persistent.ready && Persistent.states.wallpaper.liveMode) root.setLiveMode(true);
    }
    Connections {
        target: Persistent
        function onReadyChanged() { root.restoreLiveMode(); }
    }
    Component.onCompleted: Qt.callLater(root.restoreLiveMode)
    property list<string> wallpapers: [] // List of absolute file paths (without file://)
    readonly property bool thumbnailGenerationRunning: thumbgenProc.running
    property real thumbnailGenerationProgress: 0

    signal changed()
    signal thumbnailGenerated(directory: string)
    signal thumbnailGeneratedFile(filePath: string)

    function load () {} // For forcing initialization
    
    function openFallbackPicker(darkMode = Appearance.m3colors.darkmode) {
        Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light"]);
    }

    // Ashura: `held` starts a video paused on its first frame, for a still to hand
    // over to (AshuraWallpapers lets it go).
    function apply(path, darkMode = Appearance.m3colors.darkmode, held = false) {
        if (!path || path.length === 0) return;
        // Ashura: "<name>.ashura" is a shader live wallpaper; the palette stays as is.
        if (/\.ashura$/i.test(path)) {
            const name = FileUtils.trimFileProtocol(path).split("/").pop().replace(/\.ashura$/i, "");
            shaderWait.running = false;
            dropVideo.restart();                   // a video goes once the shader is up to cover it
            // ...and must not come back at the next login: switchwall's restore
            // script would start the last video again under the shader.
            Quickshell.execDetached(["bash", "-c", `printf '#!/usr/bin/env bash\n# Ashura: a shader wallpaper is active, no video to restore\n' > "$HOME/.config/hypr/custom/scripts/__restore_video_wallpaper.sh"`]);
            Config.options.background.wallpaperPath = FileUtils.trimFileProtocol(path);
            ShaderWallpaper.set(name);
            root.changed();
            return;
        }
        dropVideo.stop();
        const command = [Directories.wallpaperSwitchScriptPath, "--mode", darkMode ? "dark" : "light", "--image", path];
        Quickshell.execDetached(held ? command.concat("--held") : command);
        // Ashura: a shader stays up until the video that replaces it is on screen
        if (ShaderWallpaper.active && /\.(mp4|webm|mkv|mov|avi)$/i.test(path)) {
            shaderWait.running = false;
            shaderWait.command = ["python3", `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/livepaper`,
                "wait", FileUtils.trimFileProtocol(path)].concat(Quickshell.screens.map(s => s.name));
            shaderWait.running = true;
        } else {
            ShaderWallpaper.clear();
        }
        root.changed()
    }
    Timer {
        id: dropVideo
        interval: 500
        onTriggered: if (ShaderWallpaper.active) Quickshell.execDetached(["pkill", "-f", "mpvpaper"])
    }
    Process {
        id: shaderWait
        onExited: (code, status) => { if (status === 0) ShaderWallpaper.clear(); }
    }

    Process {
        id: selectProc
        property string filePath: ""
        property bool darkMode: Appearance.m3colors.darkmode
        function select(filePath, darkMode = Appearance.m3colors.darkmode) {
            selectProc.filePath = filePath
            selectProc.darkMode = darkMode
            selectProc.exec(["test", "-d", FileUtils.trimFileProtocol(filePath)])
        }
        onExited: (exitCode, exitStatus) => {
            if (exitCode === 0) {
                setDirectory(selectProc.filePath);
                return;
            }
            root.apply(selectProc.filePath, selectProc.darkMode);
        }
    }

    function select(filePath, darkMode = Appearance.m3colors.darkmode) {
        selectProc.select(filePath, darkMode);
    }

    function randomFromCurrentFolder(darkMode = Appearance.m3colors.darkmode) {
        if (folderModel.count === 0) return;
        const randomIndex = Math.floor(Math.random() * folderModel.count);
        const filePath = folderModel.get(randomIndex, "filePath");
        print("Randomly selected wallpaper:", filePath);
        root.select(filePath, darkMode);
    }

    Process {
        id: validateDirProc
        property string nicePath: ""
        function setDirectoryIfValid(path) {
            validateDirProc.nicePath = FileUtils.trimFileProtocol(path).replace(/\/+$/, "")
            if (/^\/*$/.test(validateDirProc.nicePath)) validateDirProc.nicePath = "/";
            validateDirProc.exec([
                "bash", "-c",
                `if [ -d "${validateDirProc.nicePath}" ]; then echo dir; elif [ -f "${validateDirProc.nicePath}" ]; then echo file; else echo invalid; fi`
            ])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                    root.directory = Qt.resolvedUrl(validateDirProc.nicePath)
                const result = text.trim()
                if (result === "dir") {
                } else if (result === "file") {
                    root.directory = Qt.resolvedUrl(FileUtils.parentDirectory(validateDirProc.nicePath))
                } else {
                    // Ignore
                }
            }
        }
    }
    function setDirectory(path) {
        validateDirProc.setDirectoryIfValid(path)
    }
    function navigateUp() {
        folderModel.navigateUp()
    }
    function navigateBack() {
        folderModel.navigateBack()
    }
    function navigateForward() {
        folderModel.navigateForward()
    }

    // Folder model
    FolderListModelWithHistory {
        id: folderModel
        folder: Qt.resolvedUrl(root.defaultFolder)
        caseSensitive: false
        nameFilters: root.extensions.map(ext => `*${searchQuery.split(" ").filter(s => s.length > 0).map(s => `*${s}*`)}*.${ext}`)
        showDirs: true
        showDotAndDotDot: false
        showOnlyReadable: true
        sortField: FolderListModel.Time
        sortReversed: false
        onCountChanged: {
            root.wallpapers = []
            for (let i = 0; i < folderModel.count; i++) {
                const path = folderModel.get(i, "filePath") || FileUtils.trimFileProtocol(folderModel.get(i, "fileURL"))
                if (path && path.length) root.wallpapers.push(path)
            }
        }
    }

    // Thumbnail generation
    function generateThumbnail(size: string) {
        if (!["normal", "large", "x-large", "xx-large"].includes(size)) throw new Error("Invalid thumbnail size");
        thumbgenProc.directory = root.directory
        thumbgenProc.running = false
        thumbgenProc.command = root.liveMode
            ? [root.videoThumbScriptPath, FileUtils.trimFileProtocol(root.directory), size] // Ashura: video frames
            : [
            "bash", "-c",
            `${thumbgenScriptPath} --size ${size} --machine_progress -d ${FileUtils.trimFileProtocol(root.directory)} || ${generateThumbnailsMagickScriptPath} --size ${size} -d ${FileUtils.trimFileProtocol(root.directory)}`,
        ]
        // console.log("[Wallpapers] Updating thumbnails with command ", thumbgenProc.command.join(" "))
        root.thumbnailGenerationProgress = 0
        thumbgenProc.running = true
    }
    Process {
        id: thumbgenProc
        property string directory
        stdout: SplitParser {
            onRead: data => {
                // print("thumb gen proc:", data)
                let match = data.match(/PROGRESS (\d+)\/(\d+)/)
                if (match) {
                    const completed = parseInt(match[1])
                    const total = parseInt(match[2])
                    root.thumbnailGenerationProgress = completed / total
                }
                match = data.match(/FILE (.+)/)
                if (match) {
                    const filePath = match[1]
                    root.thumbnailGeneratedFile(filePath)
                }
            }
        }
        onExited: (exitCode, exitStatus) => {
            // print("[Wallpapers] Thumbnail generation completed with exit code", exitCode)
            root.thumbnailGenerated(thumbgenProc.directory)
        }
    }

    IpcHandler {
        target: "wallpapers"

        function apply(path: string): void {
            root.apply(path);
        }
    }
}
