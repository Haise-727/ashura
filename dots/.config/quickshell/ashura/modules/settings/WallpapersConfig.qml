import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.wallpaperFx

// Ashura: where wallpapers come from and how they change. Saved in
// ~/.config/ashura/wallpapers.json (services/AshuraWallpapers).
ContentPage {
    forceWidth: true
    Component.onCompleted: {
        WallIndex.scan();                         // the counts in the Picker section
        AshuraWallpapers.checkModels();           // the Transition models section
    }

    // Ashura's folder picker (FolderChooser, drawn in this window).
    function choose(which, start) {
        FolderChooser.open(start, which === "normal" ? Translation.tr("Your wallpaper folder") : Translation.tr("Your live wallpaper folder"), dir => {
            if (which === "normal") AshuraWallpapers.normalFolder = dir;
            else AshuraWallpapers.liveFolder = dir;
        });
    }

    component FolderRow: ColumnLayout {
        id: folderRow
        required property string which
        required property string label
        required property string folder
        required property string count
        Layout.fillWidth: true
        spacing: 2
        ConfigTextField {
            icon: folderRow.which === "normal" ? "image" : "movie"
            text: folderRow.label
            subtext: folderRow.count
            stacked: true
            value: folderRow.folder
            onCommitted: v => {
                if (folderRow.which === "normal") AshuraWallpapers.normalFolder = v.trim();
                else AshuraWallpapers.liveFolder = v.trim();
            }
        }
        RippleButtonWithIcon {
            Layout.leftMargin: 8
            Layout.bottomMargin: 6
            materialIcon: "folder_open"
            mainText: Translation.tr("Browse")
            onClicked: choose(folderRow.which, folderRow.folder)
        }
    }

    ContentSection {
        icon: "image"
        title: Translation.tr("Wallpaper folders")
        description: Translation.tr("Folders inside these folders count too. Super+Shift+W picks a random one, Super+W opens the picker.")
        FolderRow {
            which: "normal"
            label: Translation.tr("Wallpapers (images)")
            folder: AshuraWallpapers.normalFolder
            count: Translation.tr("%1 images").arg(AshuraWallpapers.images.length)
        }
        FolderRow {
            which: "live"
            label: Translation.tr("Live wallpapers (videos, shaders)")
            folder: AshuraWallpapers.liveFolder
            count: Translation.tr("%1 live wallpapers").arg(AshuraWallpapers.lives.length)
        }
    }

    ContentSection {
        icon: "view_carousel"
        title: Translation.tr("Picker")

        ContentSubsection {
            title: Translation.tr("Looks")
            // Tick the looks you want: the picker's bar and the keys 1 to 5 cover only these.
            Flow {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: AshuraWallpapers.lookList
                    delegate: SelectionGroupButton {
                        required property var modelData
                        leftmost: true; rightmost: true
                        buttonIcon: modelData.icon
                        buttonText: Translation.tr(modelData.name)
                        toggled: AshuraWallpapers.lookOn(modelData.key)
                        onClicked: AshuraWallpapers.toggleLook(modelData.key)
                    }
                }
            }
        }
        ContentSubsection {
            visible: AshuraWallpapers.lookOn("fan")
            title: Translation.tr("Fan: where the hub sits")
            Flow {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: AshuraWallpapers.hubList
                    delegate: SelectionGroupButton {
                        required property string modelData
                        leftmost: true; rightmost: true
                        buttonText: Translation.tr(modelData.replace("-", " "))
                        toggled: AshuraWallpapers.fanHub === modelData
                        onClicked: AshuraWallpapers.fanHub = modelData
                    }
                }
            }
        }
        ContentSubsection {
            title: Translation.tr("Order")
            ConfigSelectionArray {
                currentValue: AshuraWallpapers.pickerSort
                onSelected: newValue => AshuraWallpapers.pickerSort = newValue
                options: [
                    { displayName: Translation.tr("Colour"), icon: "palette", value: "colour" },
                    { displayName: Translation.tr("Newest"), icon: "schedule", value: "recent" },
                    { displayName: Translation.tr("Name"), icon: "sort_by_alpha", value: "name" },
                    { displayName: Translation.tr("Most used"), icon: "trending_up", value: "used" }
                ]
            }
        }
        ConfigSlider {
            text: Translation.tr("Backdrop")
            buttonIcon: "contrast"
            from: 0; to: 100; stopIndicatorValues: []
            value: Math.round(AshuraWallpapers.pickerVeil * 100)
            onValueChanged: AshuraWallpapers.pickerVeil = value / 100
        }
        ConfigSwitch {
            buttonIcon: "visibility_off"
            text: Translation.tr("An incognito button in the picker (shows the hidden pictures until the picker closes)")
            checked: AshuraWallpapers.incognitoButton
            onCheckedChanged: AshuraWallpapers.incognitoButton = checked
        }
        ConfigSwitch {
            buttonIcon: "play_circle"
            text: Translation.tr("The chosen slice plays its video (heavier; off by default)")
            checked: AshuraWallpapers.videoPreview
            onCheckedChanged: AshuraWallpapers.videoPreview = checked
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 6
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("Super+W opens it. Tags, favourites and use counts are in ~/.config/ashura/wallindex.json and follow a wallpaper when you move or rename it. Thumbnails and colours are made once, when a wallpaper first shows up, and kept in ~/.cache/ashura/wallindex.")
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.bottomMargin: 4
            spacing: 10
            RippleButtonWithIcon {
                materialIcon: WallIndex.scanning ? "hourglass_top" : "refresh"
                mainText: WallIndex.scanning ? Translation.tr("Scanning…") : Translation.tr("Scan the folders now")
                enabled: !WallIndex.scanning
                onClicked: WallIndex.scan()
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                color: Appearance.colors.colSubtext
                text: Translation.tr("%1 wallpapers, %2 favourites, %3 tags").arg(WallIndex.items.length)
                    .arg(WallIndex.items.filter(i => i.fav).length).arg(WallIndex.allTags.length)
            }
        }
    }

    PlaylistSettings {}

    ContentSection {
        icon: "auto_awesome"
        title: Translation.tr("Transitions")

        ConfigSwitch {
            buttonIcon: "animation"
            text: Translation.tr("Draw a change when the wallpaper changes (otherwise it just switches)")
            checked: AshuraWallpapers.transitions
            onCheckedChanged: AshuraWallpapers.transitions = checked
        }
        ContentSubsection {
            title: Translation.tr("Changes to use")
            // Tick the ones you want. One ticked: always that one. Several: one of them each time,
            // never the same twice in a row. Nothing else is ever drawn.
            Flow {
                Layout.fillWidth: true
                spacing: 2
                Repeater {
                    model: AshuraWallpapers.fxList
                    delegate: SelectionGroupButton {
                        required property var modelData
                        leftmost: true; rightmost: true
                        buttonText: Translation.tr(modelData.name)
                        toggled: AshuraWallpapers.inPool(modelData.key)
                        onClicked: AshuraWallpapers.togglePool(modelData.key)
                    }
                }
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 8; Layout.topMargin: 4
                wrapMode: Text.Wrap
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
                text: AshuraWallpapers.poolKeys.length === 1
                    ? Translation.tr("Every change is: %1").arg(AshuraWallpapers.fxList.find(f => f.key === AshuraWallpapers.poolKeys[0])?.name ?? "")
                    : Translation.tr("In turn, never the same twice: %1").arg(AshuraWallpapers.poolKeys.map(k => AshuraWallpapers.fxList.find(f => f.key === k)?.name ?? k).join(", "))
            }
            Flow {
                Layout.fillWidth: true
                Layout.topMargin: 2
                spacing: 6
                Repeater {
                    model: [
                        { name: Translation.tr("Only the quick ones"), speed: "quick", icon: "bolt" },
                        { name: Translation.tr("Only the standard ones"), speed: "standard", icon: "timer" },
                        { name: Translation.tr("Only the long ones"), speed: "long", icon: "hourglass_top" },
                        { name: Translation.tr("All of them"), speed: "all", icon: "select_all" }
                    ]
                    delegate: RippleButtonWithIcon {
                        required property var modelData
                        materialIcon: modelData.icon
                        mainText: modelData.name
                        onClicked: AshuraWallpapers.setPoolTo(modelData.speed)
                    }
                }
            }
        }
        ContentSubsection {
            title: Translation.tr("Preview (this only plays it here; it does not pick it)")
            Flow {
                Layout.fillWidth: true
                spacing: 6
                Repeater {
                    model: AshuraWallpapers.fxList
                    delegate: RippleButtonWithIcon {
                        required property var modelData
                        materialIcon: preview.fx === modelData.key && preview.busy ? "hourglass_top" : "play_arrow"
                        mainText: Translation.tr(modelData.name)
                        enabled: !preview.busy
                        onClicked: preview.play(modelData.key)
                    }
                }
            }
            TransitionPreview {
                id: preview
                Layout.alignment: Qt.AlignLeft
                Layout.leftMargin: 8
                Layout.topMargin: 6
                implicitWidth: 480; implicitHeight: 270
            }
        }
        ContentSubsection {
            title: Translation.tr("How long a change takes (ms)")
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 8
                wrapMode: Text.Wrap
                color: Appearance.colors.colSubtext
                font.pixelSize: Appearance.font.pixelSize.small
                text: Translation.tr("Quick: crosswarp, glitch, ripple, squares, shatter. Standard: the outline, sketch, photo cutout. Long: layered outline, dust, sand swirl, title and sand (many small steps, they need the time).")
            }
            ConfigSlider {
                text: Translation.tr("Quick")
                buttonIcon: "bolt"
                from: 500; to: 3000; stopIndicatorValues: []
                usePercentTooltip: false
                value: AshuraWallpapers.msQuick
                onValueChanged: AshuraWallpapers.msQuick = Math.round(value / 50) * 50
            }
            ConfigSlider {
                text: Translation.tr("Standard")
                buttonIcon: "timer"
                from: 800; to: 5000; stopIndicatorValues: []
                usePercentTooltip: false
                value: AshuraWallpapers.msStandard
                onValueChanged: AshuraWallpapers.msStandard = Math.round(value / 50) * 50
            }
            ConfigSlider {
                text: Translation.tr("Long")
                buttonIcon: "hourglass_top"
                from: 1500; to: 8000; stopIndicatorValues: []
                usePercentTooltip: false
                value: AshuraWallpapers.msLong
                onValueChanged: AshuraWallpapers.msLong = Math.round(value / 50) * 50
            }
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            RippleButtonWithIcon {
                materialIcon: "shuffle"
                mainText: Translation.tr("Try it: a random wallpaper")
                onClicked: Quickshell.execDetached(["qs", "-c", "ashura", "ipc", "call", "ashuraWallpapers", "random"])
            }
        }
        ConfigSwitch {
            buttonIcon: "grid_on"
            text: Translation.tr("Character change: pixel colonies instead of ink, for wallpapers without a character")
            checked: AshuraWallpapers.spreadStyle === "pixels"
            onCheckedChanged: AshuraWallpapers.spreadStyle = checked ? "pixels" : "ink"
        }
    }

    ContentSection {
        icon: "person_search"
        title: Translation.tr("Character cut-out and drawings")
        description: Translation.tr("Small AI models find the character in each wallpaper. They run on your own computer and nothing is sent anywhere.")

        Repeater {
            model: [
                { name: Translation.tr("Outline, photo cutout, dust, desktop parallax"), text: Translation.tr("cut the character out of the picture (ToonOut, BiRefNet, LaMa, Depth Anything)") },
                { name: Translation.tr("Sketch and layered outline"), text: Translation.tr("draw the line art (Informative Drawings)") },
                { name: Translation.tr("Layered outline"), text: Translation.tr("put a crosshair on each head, or a painted X over the eyes in a close-up (deepghs head and eye finders)") }
            ]
            delegate: StyledText {
                required property var modelData
                Layout.fillWidth: true
                Layout.leftMargin: 8
                Layout.rightMargin: 8
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: `<b>${modelData.name}</b>: ${modelData.text}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer1
            }
        }

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 12
            MaterialSymbol {
                text: AshuraWallpapers.modelsReady ? "check_circle" : "download"
                iconSize: Appearance.font.pixelSize.larger
                color: AshuraWallpapers.modelsReady ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
                text: AshuraWallpapers.modelsReady ? Translation.tr("Installed.")
                    : AshuraWallpapers.modelsPartial ? Translation.tr("Some parts are missing (an older install, or one that stopped half way). Install adds what is missing and keeps the rest.")
                    : Translation.tr("Not installed. Without them the changes above that need a character or line art look plain. Install opens a terminal and downloads about 5 GB. An Nvidia card makes it quick; on other graphics it runs on the processor and is slow.")
            }
            RippleButtonWithIcon {
                visible: !AshuraWallpapers.modelsReady
                materialIcon: AshuraWallpapers.modelsInstalling ? "hourglass_top" : "download"
                mainText: AshuraWallpapers.modelsInstalling ? Translation.tr("Installing…") : Translation.tr("Install")
                onClicked: AshuraWallpapers.installModels()
            }
        }

        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 6
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("Each wallpaper is prepared once and remembered (for a live wallpaper, from its first frame), which takes some seconds per new wallpaper. It stays remembered when files are moved or renamed. Prepare them all now after adding wallpapers, so no change has to wait.")
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.bottomMargin: 4
            spacing: 10
            RippleButtonWithIcon {
                materialIcon: AshuraWallpapers.preparing ? "hourglass_top" : "cached"
                mainText: AshuraWallpapers.preparing ? Translation.tr("Preparing…") : Translation.tr("Prepare transitions now")
                enabled: !AshuraWallpapers.preparing && AshuraWallpapers.modelsReady
                onClicked: AshuraWallpapers.prepareAll()
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideRight
                text: AshuraWallpapers.prepareLog
                color: Appearance.colors.colSubtext
            }
        }
    }

    ContentSection {
        id: upscaleSection
        icon: "high_quality"
        title: Translation.tr("Upscaling")
        description: Translation.tr("Pictures can be upscaled on the GPU so they stay sharp. The upscaled picture takes the original's place under the same name, and the original moves into a \"low res\" folder next to it (the pickers skip those; \"Use the original\" puts it back).")
        Component.onCompleted: Upscaler.watch = false   // the shell's own copy asks, not this window
        readonly property string current: Config.options.background.wallpaperPath
        readonly property var done: Upscaler.upscaled(current)
        property string folder: AshuraWallpapers.normalFolder
        function shell(fn) { Quickshell.execDetached(["qs", "-c", "ashura", "ipc", "call", "upscaler", fn]); }

        // ---- which engine. Both described in full: the user decides, nothing
        // looks at their graphics card.
        ContentSubsection {
            title: Translation.tr("Engine")
            ConfigSelectionArray {
                currentValue: Config.options.background.upscale.engine
                onSelected: newValue => Config.options.background.upscale.engine = newValue
                options: [
                    { displayName: Translation.tr("Ashura's models"), icon: "auto_awesome", value: "ashura" },
                    { displayName: "Upscayl", icon: "bolt", value: "upscayl" }
                ]
            }
            Repeater {
                model: [
                    { on: !Upscaler.upscayl, name: Translation.tr("Ashura's models"),
                      text: Translation.tr("The sharpest results, above all on anime (UltraSharp V2, UniDAT, APISR, and more), and it guesses the kind of picture to pick the model. Big: about 8 GB (PyTorch with CUDA). Quick on an Nvidia card; on AMD or Intel graphics it runs on the processor, which can take minutes for one picture.") },
                    { on: Upscaler.upscayl, name: "Upscayl",
                      text: Translation.tr("Upscayl's upscaler and models (Upscayl is a free upscaling app). Small: about 50 MB, or nothing more if the Upscayl app is installed (it is then used as it is). Quick on any graphics card, Nvidia, AMD or Intel, through Vulkan. Older models that are a bit softer on anime, and no guessing: one model for every picture, chosen below.") }
                ]
                delegate: RowLayout {
                    required property var modelData
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    spacing: 8
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignTop
                        text: modelData.on ? "radio_button_checked" : "radio_button_unchecked"
                        iconSize: 16
                        color: modelData.on ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        text: `<b>${modelData.name}</b>: ${modelData.text}`
                        textFormat: Text.StyledText
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: modelData.on ? Appearance.colors.colOnLayer1 : Appearance.colors.colSubtext
                    }
                }
            }
        }

        // ---- installed?
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 12
            MaterialSymbol {
                text: Upscaler.ready ? "check_circle" : "download"
                iconSize: Appearance.font.pixelSize.larger
                color: Upscaler.ready ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Upscaler.upscayl
                    ? (!Upscaler.ready
                        ? Translation.tr("Upscayl is not here yet. Install opens a terminal that downloads its upscaler (4 MB) and its Digital Art and Standard models (40 MB). If you install the Upscayl app instead (AUR: upscayl-bin), it is used as it is.")
                        : Translation.tr("Using %1. %2 of Upscayl's %3 models are here; the others download by themselves (2 to 32 MB) the first time you choose them.")
                            .arg(Upscaler.upscaylApp ? Translation.tr("the installed Upscayl app") : Translation.tr("Upscayl's upscaler, downloaded by Ashura"))
                            .arg(Upscaler.upscaylModels.filter(k => Upscaler.modelInstalled(k)).length).arg(Upscaler.upscaylModels.length))
                    : Upscaler.partial
                    ? Translation.tr("The install stopped half way (the download was cut off or a step failed). Install again finishes it; what is already there is kept.")
                    : !Upscaler.ready
                    ? Translation.tr("Not installed. Install opens a terminal that sets it up, about 8 GB: PyTorch with CUDA, CLIP (guesses the kind of picture) and the two default models. Every other model downloads by itself the first time you choose it.")
                    : Object.values(Upscaler.models).filter(m => m.engine !== "upscayl").every(m => m.installed)
                        ? Translation.tr("Installed, with all %1 models downloaded.").arg(Object.values(Upscaler.models).filter(m => m.engine !== "upscayl").length)
                        : Translation.tr("Installed, with %1 of the %2 models downloaded. The others (marked with a download icon) download by themselves the first time you choose them.").arg(Object.values(Upscaler.models).filter(m => m.engine !== "upscayl" && m.installed).length).arg(Object.values(Upscaler.models).filter(m => m.engine !== "upscayl").length)
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
            RippleButtonWithIcon {
                visible: !Upscaler.ready
                materialIcon: Upscaler.installing ? "hourglass_top" : "download"
                mainText: Upscaler.installing ? Translation.tr("Installing…") : Translation.tr("Install")
                onClicked: Upscaler.install()
            }
        }

        // ---- how big
        ContentSubsection {
            title: Translation.tr("Upscale to")
            ConfigSelectionArray {
                currentValue: Config.options.background.upscale.target
                onSelected: newValue => Config.options.background.upscale.target = newValue
                options: [
                    { displayName: Translation.tr("The screen (%1 × %2)").arg(Upscaler.screenSize.w).arg(Upscaler.screenSize.h), icon: "desktop_windows", value: "screen" },
                    { displayName: "1440p (2560 × 1440)", icon: "hd", value: "1440p" },
                    { displayName: "4K (3840 × 2160)", icon: "4k", value: "4k" }
                ]
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 4
                wrapMode: Text.Wrap
                text: Translation.tr("Pictures below this size count as small. Never less than the screen. A full HD picture to 4K takes about a minute or two on the GPU.")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        // ---- a whole folder at once. Each picture's kind is guessed and gets
        // that kind's model (below). Runs on its own; Settings can be closed.
        ContentSubsection {
            title: Translation.tr("Upscale a whole folder")
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                MaterialSymbol { text: "folder"; fill: 1; iconSize: 20; color: Appearance.colors.colPrimary }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideMiddle
                    text: upscaleSection.folder.replace(Upscaler.home, "~")
                    font.family: Appearance.font.family.monospace
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                }
                RippleButtonWithIcon {
                    materialIcon: "folder_open"
                    mainText: Translation.tr("Another folder…")
                    enabled: !Upscaler.jobRunning
                    onClicked: FolderChooser.open(upscaleSection.folder, Translation.tr("The folder to upscale"), f => upscaleSection.folder = f)
                }
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                RippleButton {
                    visible: !Upscaler.jobRunning
                    enabled: Upscaler.ready
                    opacity: enabled ? 1 : 0.5
                    implicitHeight: 40
                    implicitWidth: goRow.implicitWidth + 32
                    buttonRadius: 20
                    colBackground: Appearance.colors.colPrimary
                    colBackgroundHover: Appearance.colors.colPrimaryHover
                    onClicked: Upscaler.upscaleFolder(upscaleSection.folder, "auto")
                    contentItem: RowLayout {
                        id: goRow
                        anchors.centerIn: parent
                        spacing: 8
                        MaterialSymbol { text: "auto_fix_high"; iconSize: 20; color: Appearance.colors.colOnPrimary }
                        StyledText { text: Translation.tr("Upscale everything below %1 × %2").arg(Upscaler.targetSize.w).arg(Upscaler.targetSize.h); color: Appearance.colors.colOnPrimary }
                    }
                }
                RippleButtonWithIcon {
                    visible: Upscaler.jobRunning
                    materialIcon: "stop"
                    mainText: Upscaler.job.state === "cancelling" ? Translation.tr("Stopping…") : Translation.tr("Stop")
                    onClicked: Upscaler.cancelFolder()
                }
            }
            StyledProgressBar {
                visible: Upscaler.jobRunning
                Layout.fillWidth: true
                value: Upscaler.job.total > 0 ? Upscaler.job.done / Upscaler.job.total : 0
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: Upscaler.jobRunning
                    ? (Upscaler.job.total > 0
                        ? Translation.tr("%1 of %2 done. Now: %3 (%4)").arg(Upscaler.job.done).arg(Upscaler.job.total).arg((Upscaler.job.current ?? "").split("/").pop()).arg(Upscaler.modelName(Upscaler.job.model ?? ""))
                        : Upscaler.upscayl ? Translation.tr("Looking for pictures to upscale…") : Translation.tr("Looking for pictures to upscale and guessing their kinds…"))
                    : Upscaler.job.state === "done" ? Translation.tr("Last run: %1 upscaled in %2%3").arg(Upscaler.job.done - (Upscaler.job.failed ?? 0)).arg((Upscaler.job.dir ?? "").replace(Upscaler.home, "~")).arg(Upscaler.job.failed ? Translation.tr(", %1 failed (%2)").arg(Upscaler.job.failed).arg(Upscaler.job.lastError ?? "") : "")
                    : Upscaler.job.state === "cancelled" ? Translation.tr("Stopped after %1 of %2").arg(Upscaler.job.done).arg(Upscaler.job.total)
                    : Upscaler.upscayl ? Translation.tr("Every picture in it and its folders below the size above, with the Upscayl model chosen below.")
                    : Translation.tr("Every picture in it and its folders below the size above. Each one's kind is guessed and gets the model chosen for it below.")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        // ---- one picture at a time
        ContentSubsection {
            title: Translation.tr("When you pick a wallpaper")
            ConfigSwitch {
                buttonIcon: "help"
                text: Translation.tr("Offer it for pictures smaller than the screen")
                subtext: Upscaler.upscayl ? Translation.tr("A card asks, with the model to use") : Translation.tr("A card asks, with the kind of picture guessed")
                checked: Config.options.background.upscale.ask
                onCheckedChanged: Config.options.background.upscale.ask = checked
            }
            RowLayout {
                Layout.fillWidth: true
                spacing: 12
                MaterialSymbol { text: "wallpaper"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnSecondaryContainer }
                StyledText {
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: upscaleSection.done
                        ? Translation.tr("The current wallpaper was upscaled with %1 from %2 × %3").arg(Upscaler.modelName(upscaleSection.done.model)).arg(upscaleSection.done.from?.[0] ?? "?").arg(upscaleSection.done.from?.[1] ?? "?")
                        : Translation.tr("The current wallpaper is as it was")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer1
                }
                RippleButtonWithIcon {
                    visible: upscaleSection.done !== null
                    materialIcon: "undo"
                    mainText: Translation.tr("Use the original")
                    onClicked: Upscaler.restore(upscaleSection.current)
                }
                RippleButtonWithIcon {
                    visible: upscaleSection.done === null && Upscaler.ready
                    materialIcon: "high_quality"
                    mainText: Translation.tr("Upscale it")
                    onClicked: upscaleSection.shell("offer")
                    StyledToolTip { text: Translation.tr("Opens the card on the desktop") }
                }
            }
        }

        // ---- the model for each kind
        Repeater {
            model: Upscaler.kinds
            delegate: ContentSubsection {
                id: kindRow
                required property var modelData
                readonly property string chosen: Upscaler.modelFor(modelData.key)
                title: modelData.key === "any" ? Translation.tr("Upscayl model")
                    : modelData.key === "anime" ? Translation.tr("Model for anime pictures")
                    : modelData.key === "flat" ? Translation.tr("Model for flat art (vector, minimal, few colours)")
                    : Translation.tr("Model for photos")
                ConfigSelectionArray {
                    currentValue: kindRow.chosen
                    onSelected: newValue => Config.options.background.upscale[kindRow.modelData.key === "any" ? "upscayl" : kindRow.modelData.key] = newValue
                    options: kindRow.modelData.models.map(k => ({ displayName: Upscaler.modelName(k), icon: Upscaler.modelInstalled(k) ? "" : "download", value: k }))
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.leftMargin: 4
                    wrapMode: Text.Wrap
                    text: Upscaler.modelPurpose(kindRow.chosen)
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 4
            visible: !Upscaler.upscayl
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.smaller
            text: Translation.tr("The kind is guessed by CLIP, a model that compares the picture with descriptions of each kind; it was right on all 32 test pictures. It cannot tell flat-colour anime from detailed anime, so pick Real-ESRGAN Anime 6B on the card for flat-colour anime.")
        }
        ConfigStringList {
            visible: Config.options.background.upscale.skip.length > 0
            icon: "block"
            text: Translation.tr("Never asked for these")
            placeholder: Translation.tr("A picture's path")
            values: Config.options.background.upscale.skip
            onEdited: list => Config.options.background.upscale.skip = list
        }
    }

    ContentSection {
        icon: "grid_view"
        title: Translation.tr("The older grid picker")
        description: Translation.tr("Ctrl+Super+T opens a plain grid that can browse any folder.")

        ConfigSwitch {
            buttonIcon: "folder_open"
            text: Translation.tr("Open the system file dialog instead of the grid")
            checked: Config.options.wallpaperSelector.useSystemFileDialog
            onCheckedChanged: Config.options.wallpaperSelector.useSystemFileDialog = checked
        }
    }
}
