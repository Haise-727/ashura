import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ashura.wallpaperSelector

// Ashura: wallpaper music. The links are kept by the wallsong tool (its own
// repo, a submodule here); this page only runs `wallsong` and shows its answers.
// The shell plays the music (services/PaperMusic.qml); this window never does,
// it asks the shell to reload over IPC after a change.
//
// Left: the wallpapers, as the grid picker draws them (WallpaperDirectoryItem),
// with a note on the ones that have music. Click to select, several at once.
// Right: ~/Music, drawn like the folder picker's rows, with a preview button.
ContentPage {
    id: page
    forceWidth: true

    readonly property var cfg: Config.options.background.music
    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    readonly property string root: AshuraWallpapers.normalFolder || `${page.home}/Pictures/Wallpapers`
    readonly property string musicRoot: `${page.home}/Music`

    // ---------------------------------------------------------------- wallsong
    property bool toolMissing: false
    property var links: ({})            // absolute wallpaper path -> music label
    property var folderRules: ({})      // absolute folder path -> music label
    property string busy: ""            // what is running, for the status line
    property string lastMessage: ""
    property string url: ""             // what is typed in the link field

    function wallsong(args) {
        return ["bash", "-c", 'if command -v wallsong >/dev/null; then exec wallsong "$@"; elif [ -x "$HOME/.local/bin/wallsong" ]; then exec "$HOME/.local/bin/wallsong" "$@"; else exit 127; fi',
            "wallsong", "--wallpapers", page.root].concat(args);
    }
    function label(music) {
        if (!music) return "";
        if (music.kind === "file") return music.path.split("/").pop().replace(/\.[^.]+$/, "");
        return music.title || music.url;
    }
    function abs(rel) { return rel.startsWith("/") ? rel : rel === "." ? page.root : `${page.root}/${rel}`; }   // "." is the collection itself

    function refresh() { listProc.running = true; }
    Component.onCompleted: page.refresh()

    Process {
        id: listProc
        command: page.wallsong(["list", "--json"])
        stdout: StdioCollector {
            onStreamFinished: {
                let d;
                try { d = JSON.parse(text); } catch (e) { return; }
                page.toolMissing = false;
                const l = {};
                for (const p of d.papers) l[page.abs(p.path)] = page.label(p.music) + (p.problem ? "  (!)" : "");
                const f = {};
                for (const k in d.folders) f[page.abs(k)] = page.label(d.folders[k].music);
                page.links = l;
                page.folderRules = f;
            }
        }
        onExited: code => { if (code === 127) page.toolMissing = true; }
    }

    // One change at a time; afterwards the list is read again and the shell
    // reloads if the change touched what is on screen now.
    Process {
        id: changeProc
        property bool touchesCurrent: false
        property bool complained: false     // an error or warning wins over progress lines
        stdout: StdioCollector { onStreamFinished: if (!changeProc.complained) page.lastMessage = text.trim().split("\n").pop() ?? "" }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") {
                changeProc.complained = true;
                page.lastMessage = text.trim().split("\n").pop().replace(/^wallsong: /, "").replace(/ \(--no-check links it anyway\)$/, "");
            }
        }
        onExited: code => {
            page.busy = "";
            if (code === 127) page.toolMissing = true;
            page.refresh();
            if (changeProc.touchesCurrent) Quickshell.execDetached(["qs", "-c", "ashura", "ipc", "call", "wallMusic", "reload"]);
        }
    }
    function run(what, args, targets) {
        if (changeProc.running) return;
        const current = Config.options.background.wallpaperPath;
        changeProc.touchesCurrent = targets.some(t => current === t || current.startsWith(t + "/"));
        page.busy = what;
        page.lastMessage = "";
        changeProc.complained = false;
        changeProc.command = page.wallsong(args);
        changeProc.running = true;
    }

    // ---------------------------------------------------------------- selection
    property bool live: false
    property string folder: page.root
    onLiveChanged: { page.folder = page.live ? (AshuraWallpapers.liveFolder || `${page.root}/Live`) : page.root; page.selected = []; }
    property var selected: []           // absolute paths
    function toggle(path) {
        const s = Array.from(page.selected);
        const i = s.indexOf(path);
        if (i >= 0) s.splice(i, 1); else s.push(path);
        page.selected = s;
    }
    property string music: ""           // chosen music file (absolute)
    property real start: 0

    // ---------------------------------------------------------------- preview
    // A short listen in this window (stops when the page goes away).
    property string previewing: ""
    function preview(path) {
        previewProc.running = false;
        if (page.previewing === path) { page.previewing = ""; return; }
        page.previewing = path;
        previewProc.command = ["mpv", "--no-video", "--no-terminal", "--really-quiet", "--length=30",
            `--audio-client-name=ashura-wallsong-preview`, "--", path];
        previewProc.running = true;
    }
    Process { id: previewProc; onExited: page.previewing = "" }
    Component.onDestruction: previewProc.running = false

    // ---------------------------------------------------------------- thumbnails
    // The grid picker's thumbnails; made here for folders it has not shown yet.
    readonly property string thumbSize: Images.thumbnailSizeNameForDimensions(120, 90)
    function makeThumbs() {
        const scripts = FileUtils.trimFileProtocol(Directories.scriptPath);
        // Videos and pictures both: a folder can hold either, whichever of
        // Wallpapers or Live was picked to get there.
        thumbProc.command = ["bash", "-c", `"$5" "$2" "$3" >/dev/null 2>&1; "$1" --size "$3" -d "$2" >/dev/null 2>&1 || "$4" --size "$3" -d "$2"`, "thumbs",
               `${scripts}/thumbnails/thumbgen-venv.sh`, page.folder, page.thumbSize, `${scripts}/thumbnails/generate-thumbnails-magick.sh`,
               `${scripts}/thumbnails/ashura-video-thumbs.sh`];
        thumbProc.running = false;
        thumbProc.running = true;
    }
    onFolderChanged: page.makeThumbs()
    // The tiles reload a missing thumbnail when Wallpapers says a folder's are ready.
    Process { id: thumbProc; onExited: Wallpapers.thumbnailGenerated(`file://${page.folder}`) }

    // ================================================================ the page
    ContentSection {
        icon: "music_note"
        title: Translation.tr("Wallpaper music")
        description: Translation.tr("A wallpaper can have its own song. It starts once the wallpaper has stayed a moment and fades in; a live wallpaper's song starts where the video is. Wallpapers without a song are silent.")

        StyledText {
            visible: page.toolMissing
            Layout.fillWidth: true
            Layout.leftMargin: 8
            wrapMode: Text.Wrap
            color: Appearance.colors.colError
            text: Translation.tr("wallsong is not installed. Run 'git submodule update --init' in the Ashura folder and the installer again, or install it from github.com/Haise-727/wallsong.")
        }
        ConfigSwitch {
            buttonIcon: "music_note"
            text: Translation.tr("Play wallpaper music")
            checked: page.cfg.enabled
            onCheckedChanged: page.cfg.enabled = checked
        }
        ConfigSpinBox {
            icon: "volume_up"
            text: Translation.tr("Volume (%)")
            value: Math.round(page.cfg.volume * 100)
            from: 5
            to: 100
            stepSize: 5
            onValueChanged: page.cfg.volume = value / 100
        }
        ConfigSpinBox {
            icon: "timer"
            text: Translation.tr("Wait before it starts (s)")
            subtext: Translation.tr("So flicking through wallpapers stays quiet")
            value: Math.round(page.cfg.delay / 1000)
            from: 0
            to: 15
            stepSize: 1
            onValueChanged: page.cfg.delay = value * 1000
        }
        ContentSubsection {
            title: Translation.tr("When another app makes sound")
            ConfigSelectionArray {
                currentValue: page.cfg.duck
                onSelected: v => page.cfg.duck = v
                options: [
                    { displayName: Translation.tr("Fade to silence"), icon: "volume_off", value: "silence" },
                    { displayName: Translation.tr("Play quieter"), icon: "volume_down", value: "quieter" },
                    { displayName: Translation.tr("Keep playing"), icon: "volume_up", value: "off" }
                ]
            }
            ConfigSpinBox {
                visible: page.cfg.duck === "quieter"
                icon: "volume_down"
                text: Translation.tr("Quieter means (% of the volume)")
                value: Math.round(page.cfg.quieter * 100)
                from: 5
                to: 90
                stepSize: 5
                onValueChanged: page.cfg.quieter = value / 100
            }
        }
    }

    ContentSection {
        icon: "library_music"
        title: Translation.tr("Give wallpapers their song")
        description: Translation.tr("Select wallpapers on the left (several at once), pick a song on the right, then give it to them. A note marks wallpapers that have one.")

        // Normal | Live, and where we are
        RowLayout {
            Layout.fillWidth: true
            spacing: 8
            ConfigSelectionArray {
                currentValue: page.live
                onSelected: v => page.live = v
                options: [
                    { displayName: Translation.tr("Wallpapers"), icon: "image", value: false },
                    { displayName: Translation.tr("Live"), icon: "movie", value: true }
                ]
            }
            Item { Layout.fillWidth: true }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: 8

            // ---- the wallpapers (the grid picker's tiles)
            Rectangle {
                Layout.fillWidth: true
                Layout.preferredWidth: 3
                implicitHeight: 380
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer2
                clip: true

                FolderListModel {
                    id: papers
                    folder: `file://${page.folder}`
                    // pictures and videos both, so a Live folder shows its videos
                    // whichever of Wallpapers or Live was picked to get there
                    nameFilters: Wallpapers.imageExtensions.concat(Wallpapers.videoExtensions.filter(e => e !== "ashura")).map(e => `*.${e}`)
                    caseSensitive: false
                    showDirsFirst: true
                    showDotAndDotDot: false
                    showHidden: false
                }
                // Where we are, and up one folder (like the music side's first row)
                RippleButton {
                    id: papersUp
                    anchors {
                        top: parent.top
                        left: parent.left
                        right: parent.right
                        margins: 6
                    }
                    implicitHeight: 34
                    buttonRadius: Appearance.rounding.small
                    colBackground: "transparent"
                    enabled: page.folder !== page.root && page.folder.startsWith(page.root)
                    onClicked: {
                        page.folder = page.folder.slice(0, page.folder.lastIndexOf("/"));
                        page.selected = [];
                    }
                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 10
                        spacing: 10
                        MaterialSymbol { text: papersUp.enabled ? "arrow_upward" : "wallpaper"; iconSize: 18; color: Appearance.colors.colPrimary }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideLeft
                            text: page.folder.replace(page.home, "~") + (page.folderRules[page.folder] ? "   ·   " + Translation.tr("whole folder: %1").arg(page.folderRules[page.folder]) : "")
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                GridView {
                    id: grid
                    anchors.fill: parent
                    anchors.margins: 4
                    anchors.topMargin: 44
                    cellWidth: width / 3
                    cellHeight: cellWidth * 0.8
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    ScrollBar.vertical: StyledScrollBar {}
                    model: papers
                    delegate: WallpaperDirectoryItem {
                        id: tile
                        required property var model
                        readonly property bool picked: page.selected.includes(model.filePath)
                        readonly property string song: page.links[model.filePath] ?? ""
                        fileModelData: ({ fileName: model.fileName, filePath: model.filePath, fileIsDir: model.fileIsDir })
                        width: grid.cellWidth
                        height: grid.cellHeight
                        colBackground: picked ? Appearance.colors.colPrimary : containsMouse ? Appearance.colors.colSecondaryContainer : "transparent"
                        colText: picked ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                        onActivated: {
                            // clear first: changing the folder destroys this tile mid-handler
                            if (model.fileIsDir) { page.selected = []; page.folder = model.filePath; }
                            else page.toggle(model.filePath);
                        }
                        // the note: this wallpaper has a song
                        Rectangle {
                            visible: tile.song !== ""
                            anchors { top: parent.top; right: parent.right; margins: 10 }
                            implicitWidth: 24
                            implicitHeight: 24
                            radius: 12
                            color: Appearance.colors.colPrimary
                            MaterialSymbol { anchors.centerIn: parent; text: "music_note"; iconSize: 16; color: Appearance.colors.colOnPrimary }
                        }
                        StyledToolTip { extraVisibleCondition: tile.containsMouse && tile.song !== ""; text: tile.song }
                    }
                }
                StyledText {
                    anchors.centerIn: parent
                    visible: papers.count === 0
                    text: Translation.tr("No wallpapers here")
                    color: Appearance.colors.colSubtext
                }
            }

            // ---- ~/Music (the folder picker's rows)
            Rectangle {
                id: musicPane
                Layout.fillWidth: true
                Layout.preferredWidth: 2
                implicitHeight: 380
                radius: Appearance.rounding.normal
                color: Appearance.colors.colLayer2
                clip: true

                property string at: page.musicRoot
                FolderListModel {
                    id: songs
                    folder: `file://${musicPane.at}`
                    nameFilters: ["*.mp3", "*.m4a", "*.opus", "*.ogg", "*.flac", "*.wav", "*.aac", "*.mka", "*.webm"]
                    caseSensitive: false
                    showDirsFirst: true
                    showDotAndDotDot: false
                    showHidden: false
                }
                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 2
                    RippleButton {
                        id: musicUp
                        Layout.fillWidth: true
                        implicitHeight: 34
                        buttonRadius: Appearance.rounding.small
                        colBackground: "transparent"
                        enabled: musicPane.at !== page.musicRoot
                        onClicked: musicPane.at = musicPane.at.slice(0, musicPane.at.lastIndexOf("/"))
                        contentItem: RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 10
                            spacing: 10
                            MaterialSymbol { text: musicUp.enabled ? "arrow_upward" : "library_music"; iconSize: 18; color: Appearance.colors.colPrimary }
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideLeft
                                text: musicPane.at.replace(page.home, "~")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                        }
                    }
                    StyledListView {
                        id: songList
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        clip: true
                        model: songs
                        spacing: 2
                        delegate: RippleButton {
                            id: row
                            required property string fileName
                            required property string filePath
                            required property bool fileIsDir
                            readonly property bool chosen: page.music === row.filePath
                            width: songList.width
                            implicitHeight: 38
                            buttonRadius: Appearance.rounding.small
                            toggled: row.chosen   // primary, and its own hover colour (a plain colBackground lost to hover)
                            onClicked: row.fileIsDir ? musicPane.at = row.filePath : page.music = row.filePath
                            contentItem: RowLayout {
                                anchors.fill: parent
                                anchors.leftMargin: 10
                                anchors.rightMargin: 4
                                spacing: 10
                                MaterialSymbol { text: row.fileIsDir ? "folder" : "music_note"; fill: 1; iconSize: 20; color: row.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colPrimary }
                                StyledText {
                                    Layout.fillWidth: true
                                    elide: Text.ElideRight
                                    text: row.fileIsDir ? row.fileName : row.fileName.replace(/\.[^.]+$/, "")
                                    color: row.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                                }
                                RippleButton {
                                    visible: !row.fileIsDir
                                    implicitWidth: 30; implicitHeight: 30; buttonRadius: 15
                                    colBackground: "transparent"
                                    onClicked: page.preview(row.filePath)
                                    contentItem: MaterialSymbol { anchors.centerIn: parent; text: page.previewing === row.filePath ? "stop" : "play_arrow"; iconSize: 18; color: row.chosen ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2 }
                                    StyledToolTip { text: Translation.tr("Listen (30 s)") }
                                }
                                MaterialSymbol { visible: row.fileIsDir; text: "chevron_right"; iconSize: 18; color: Appearance.colors.colSubtext }
                            }
                        }
                    }
                    StyledText {
                        visible: songs.count === 0
                        Layout.alignment: Qt.AlignHCenter
                        Layout.bottomMargin: 150
                        text: Translation.tr("No music here")
                        color: Appearance.colors.colSubtext
                    }
                }
            }
        }

        // ---- what to do with the selection
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            wrapMode: Text.Wrap
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
            text: page.selected.length === 0
                ? Translation.tr("Nothing selected. Click wallpapers to select them, or give the whole folder a song.")
                : page.selected.length === 1
                    ? Translation.tr("%1: %2").arg(page.selected[0].split("/").pop()).arg(page.links[page.selected[0]] || Translation.tr("no song yet"))
                    : Translation.tr("%1 wallpapers selected (%2 with a song)").arg(page.selected.length).arg(page.selected.filter(p => page.links[p]).length)
        }
        ConfigSpinBox {
            icon: "start"
            text: Translation.tr("Start the song at (s)")
            value: page.start
            from: 0
            to: 600
            stepSize: 1
            onValueChanged: page.start = value
        }
        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 8
            RippleButtonWithIcon {
                materialIcon: "playlist_add"
                mainText: page.music === "" ? Translation.tr("Pick a song on the right") : Translation.tr("Give them \"%1\"").arg(page.music.split("/").pop().replace(/\.[^.]+$/, ""))
                enabled: page.selected.length > 0 && page.music !== "" && page.busy === ""
                onClicked: page.run(Translation.tr("Linking…"), ["link"].concat(page.selected, [page.music, "--start", String(page.start)]), page.selected)
            }
            RippleButtonWithIcon {
                materialIcon: "folder_special"
                mainText: Translation.tr("Give the whole folder this song")
                enabled: page.music !== "" && page.busy === "" && page.folder.startsWith(page.root)
                onClicked: page.run(Translation.tr("Linking…"), ["link", page.folder, page.music, "--start", String(page.start)], [page.folder])
            }
            RippleButtonWithIcon {
                materialIcon: "music_off"
                mainText: Translation.tr("Remove their song")
                enabled: page.selected.some(p => page.links[p]) && page.busy === ""
                onClicked: page.run(Translation.tr("Removing…"), ["unlink"].concat(page.selected.filter(p => page.links[p])), page.selected)
            }
            RippleButtonWithIcon {
                visible: page.folderRules[page.folder] !== undefined
                materialIcon: "folder_off"
                mainText: Translation.tr("Remove the folder's song")
                enabled: page.busy === ""
                onClicked: page.run(Translation.tr("Removing…"), ["unlink", page.folder], [page.folder])
            }
        }

        // ---- a link instead of a file
        ContentSubsection {
            title: Translation.tr("Or a link")
            ConfigTextField {
                icon: "link"
                text: Translation.tr("YouTube, SoundCloud, a Spotify song, or any page yt-dlp can read")
                stacked: true
                placeholder: "https://…"
                monospace: true
                onTyped: t => page.url = t.trim()   // `value` is only what it starts with
            }
            ConfigSwitch {
                id: saveSwitch
                buttonIcon: "download"
                text: Translation.tr("Save it as a file in ~/Music/Wallpaper music")
                subtext: Translation.tr("Plays without the internet and starts faster")
                checked: true
            }
            RippleButtonWithIcon {
                Layout.leftMargin: 8
                materialIcon: "add_link"
                mainText: Translation.tr("Give the selected wallpapers this link")
                enabled: page.selected.length > 0 && /^https?:\/\//.test(page.url) && page.busy === ""
                onClicked: page.run(saveSwitch.checked ? Translation.tr("Downloading…") : Translation.tr("Linking…"),
                    ["--music", page.musicRoot, "link"].concat(page.selected, [page.url, "--start", String(page.start)], saveSwitch.checked ? ["--download"] : []),
                    page.selected)
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            visible: page.busy !== "" || page.lastMessage !== ""
            spacing: 8
            MaterialSymbol { text: page.busy !== "" ? "hourglass_top" : "info"; iconSize: 18; color: Appearance.colors.colPrimary }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: page.busy !== "" ? page.busy : page.lastMessage.replace(page.home, "~")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }
    }

    // ---------------------------------------------------------------- extract
    ContentSection {
        id: extractSection
        icon: "graphic_eq"
        title: Translation.tr("Sound inside live wallpapers")
        description: Translation.tr("Some videos carry their own music. It can be moved into ~/Music/Wallpaper music and given back to the video as its song, so the video stays silent and the song can fade under other sound. Silent sound tracks are removed. Originals are kept in ~/.local/share/wallsong/originals until you delete them.")

        property string report: ""
        property bool checked: false
        property bool anyToDo: false
        Process {
            id: extractProc
            property bool dry: true
            stdout: StdioCollector {
                onStreamFinished: {
                    const lines = text.trim().split("\n").filter(l => l && !l.includes("left alone"));
                    extractSection.report = lines.length ? lines.join("\n").replace(new RegExp(page.home, "g"), "~") : Translation.tr("No live wallpaper has a sound track.");
                    extractSection.anyToDo = extractProc.dry && lines.length > 0;
                    extractSection.checked = true;
                }
            }
            onExited: code => {
                page.busy = "";
                if (!extractProc.dry) {
                    page.refresh();
                    Quickshell.execDetached(["qs", "-c", "ashura", "ipc", "call", "wallMusic", "reload"]);
                }
            }
        }
        function go(dry) {
            const liveDir = AshuraWallpapers.liveFolder || `${page.root}/Live`;
            extractProc.dry = dry;
            // every video in the live folder, not the upscaler's "low res" originals
            extractProc.command = ["bash", "-c",
                'w="$1"; m="$2"; d="$3"; shift 3; find "$d" -type f \\( -iname "*.mp4" -o -iname "*.webm" -o -iname "*.mkv" -o -iname "*.mov" \\) -not -path "*/low res/*" -print0 | ' +
                'xargs -0 -r sh -c \'if command -v wallsong >/dev/null; then exec wallsong "$@"; else exec "$HOME/.local/bin/wallsong" "$@"; fi\' wallsong --wallpapers "$w" --music "$m" extract "$@"',
                "extract", page.root, page.musicRoot, liveDir].concat(dry ? ["--dry-run"] : []);
            page.busy = dry ? Translation.tr("Listening to the live wallpapers…") : Translation.tr("Moving the sound out…");
            extractProc.running = true;
        }

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: 4
            spacing: 8
            RippleButtonWithIcon {
                materialIcon: "search"
                mainText: Translation.tr("Look for videos with sound")
                enabled: !extractProc.running
                onClicked: extractSection.go(true)
            }
            RippleButtonWithIcon {
                visible: extractSection.anyToDo
                materialIcon: "call_split"
                mainText: Translation.tr("Move the sound out")
                enabled: !extractProc.running
                onClicked: extractSection.go(false)
            }
        }
        StyledText {
            visible: extractSection.checked
            Layout.fillWidth: true
            Layout.leftMargin: 8
            wrapMode: Text.Wrap
            text: extractSection.report
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
}
