import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Ashura: where wallpapers come from and how they change. Saved in
// ~/.config/ashura/wallpapers.json (services/AshuraWallpapers).
ContentPage {
    forceWidth: true

    // A folder chooser; kdialog is installed with Ashura.
    Process {
        id: chooser
        property string which: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const dir = text.trim();
                if (!dir) return;
                if (chooser.which === "normal") AshuraWallpapers.normalFolder = dir;
                else AshuraWallpapers.liveFolder = dir;
            }
        }
    }
    function choose(which, start) {
        chooser.which = which;
        chooser.command = ["kdialog", "--getexistingdirectory", start];
        chooser.running = true;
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
        description: Translation.tr("Folders inside these folders count too. Super+W picks a random one, Super+Shift+W opens the picker.")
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
        icon: "auto_awesome"
        title: Translation.tr("Transitions")

        ConfigSwitch {
            buttonIcon: "animation"
            text: Translation.tr("Draw the change (outline of the character, or pixel colonies)")
            checked: AshuraWallpapers.transitions
            onCheckedChanged: AshuraWallpapers.transitions = checked
        }
        ConfigSwitch {
            buttonIcon: "grid_on"
            text: Translation.tr("Pixel colonies instead of ink for wallpapers without a character")
            checked: AshuraWallpapers.spreadStyle === "pixels"
            onCheckedChanged: AshuraWallpapers.spreadStyle = checked ? "pixels" : "ink"
        }
        StyledText {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.topMargin: 6
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            font.pixelSize: Appearance.font.pixelSize.small
            text: Translation.tr("A wallpaper's character is cut out once and remembered, which takes about 10 s per new image. Prepare them all now after adding wallpapers, so no change has to wait.")
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            Layout.bottomMargin: 4
            spacing: 10
            RippleButtonWithIcon {
                materialIcon: AshuraWallpapers.preparing ? "hourglass_top" : "cached"
                mainText: AshuraWallpapers.preparing ? Translation.tr("Preparing…") : Translation.tr("Prepare transitions now")
                enabled: !AshuraWallpapers.preparing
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
        title: Translation.tr("Small wallpapers")
        description: Translation.tr("A picture smaller than the screen can be upscaled on the GPU so it stays sharp. Ashura asks first, every time; the sharp copy is kept apart and your picture is not changed.")
        Component.onCompleted: Upscaler.watch = false   // the shell's own copy asks, not this window
        readonly property string current: Config.options.background.wallpaperPath
        readonly property var copy: Upscaler.copyOf(current)
        function shell(fn) { Quickshell.execDetached(["qs", "-c", "ashura", "ipc", "call", "upscaler", fn]); }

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
                text: Upscaler.ready
                    ? (Upscaler.copies === 1 ? Translation.tr("Installed: %1 models, 1 upscaled copy (%3 MB)") : Translation.tr("Installed: %1 models, %2 upscaled copies (%3 MB)")).arg(Object.values(Upscaler.models).filter(m => m.installed).length).arg(Upscaler.copies).arg(Math.round(Upscaler.bytes / 1048576))
                    : Translation.tr("Not installed. It needs about 5 GB (PyTorch with CUDA, the models and CLIP).")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
            RippleButtonWithIcon {
                visible: !Upscaler.ready
                materialIcon: "download"
                mainText: Translation.tr("Install")
                onClicked: Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${Upscaler.tool}' install`])
            }
            RippleButtonWithIcon {
                visible: Upscaler.ready && Upscaler.copies > 0
                materialIcon: "delete_sweep"
                mainText: Translation.tr("Remove all copies")
                onClicked: Upscaler.clearAll()
            }
        }
        ConfigSwitch {
            buttonIcon: "help"
            text: Translation.tr("Offer it for wallpapers smaller than the screen")
            subtext: Translation.tr("A card asks when you pick one, with the kind of picture guessed")
            checked: Config.options.background.upscale.ask
            onCheckedChanged: Config.options.background.upscale.ask = checked
        }
        // The current wallpaper: back to the original, or upscale it now.
        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.rightMargin: 8
            spacing: 12
            MaterialSymbol { text: "wallpaper"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnSecondaryContainer }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                text: upscaleSection.copy
                    ? Translation.tr("The current wallpaper is upscaled with %1 (from %2 × %3)").arg(Upscaler.modelName(upscaleSection.copy.model)).arg(upscaleSection.copy.from?.[0] ?? "?").arg(upscaleSection.copy.from?.[1] ?? "?")
                    : Translation.tr("The current wallpaper is shown as it is")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
            }
            RippleButtonWithIcon {
                visible: upscaleSection.copy !== null
                materialIcon: "undo"
                mainText: Translation.tr("Use the original")
                onClicked: Upscaler.forget(upscaleSection.current)
            }
            RippleButtonWithIcon {
                visible: upscaleSection.copy === null && Upscaler.ready
                materialIcon: "high_quality"
                mainText: Translation.tr("Upscale it")
                onClicked: upscaleSection.shell("offer")
                StyledToolTip { text: Translation.tr("Opens the card (only if it is smaller than the screen)") }
            }
        }

        Repeater {
            model: Upscaler.kinds
            delegate: ContentSubsection {
                id: kindRow
                required property var modelData
                readonly property string chosen: Config.options.background.upscale[modelData.key]
                title: modelData.key === "anime" ? Translation.tr("Anime pictures")
                    : modelData.key === "flat" ? Translation.tr("Flat art (vector, minimal, few colours)")
                    : Translation.tr("Photos")
                ConfigSelectionArray {
                    currentValue: kindRow.chosen
                    onSelected: newValue => Config.options.background.upscale[kindRow.modelData.key] = newValue
                    options: kindRow.modelData.models.map(k => ({ displayName: Upscaler.modelName(k), value: k }))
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
