import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// Colours, light or dark, transparency, screen corners, fonts.
ContentPage {
    id: page
    forceWidth: true

    // The library window is gamepit's own program. It keeps its settings in a
    // file of its own and takes a change to it while it is open.
    property var gamesWindow: ({})
    FileView {
        id: gamesSettings
        property bool found: false
        path: Quickshell.env("HOME") + "/.config/gamepit/window.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            found = true;
            try { page.gamesWindow = JSON.parse(text()); } catch (e) {}
        }
    }

    // The wallpaper buttons call the running shell (this window is its own
    // process), through its global shortcuts.
    function shellShortcut(name) {
        Quickshell.execDetached(["hyprctl", "dispatch", `hl.dsp.global("quickshell:${name}")`]);
    }
    // Make the colours again from the current wallpaper (after a palette change)
    function regenerate() {
        Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --noswitch`]);
    }

    component ModeButton: RippleButton {
        id: modeButton
        required property bool dark
        property color colText: toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
        Layout.fillWidth: true
        implicitHeight: 40
        buttonRadius: Appearance.rounding.small
        toggled: Appearance.m3colors.darkmode === dark
        colBackground: Appearance.colors.colLayer2
        onClicked: Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --mode ${dark ? "dark" : "light"} --noswitch`])
        contentItem: RowLayout {
            spacing: 6
            Item { Layout.fillWidth: true }
            MaterialSymbol {
                iconSize: 20
                text: modeButton.dark ? "dark_mode" : "light_mode"
                color: modeButton.colText
            }
            StyledText {
                text: modeButton.dark ? Translation.tr("Dark") : Translation.tr("Light")
                font.pixelSize: Appearance.font.pixelSize.small
                color: modeButton.colText
            }
            Item { Layout.fillWidth: true }
        }
    }

    ContentSection {
        icon: "format_paint"
        title: Translation.tr("Wallpaper and colours")
        description: Translation.tr("The colours of the whole desktop come from the wallpaper.")

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 4
            spacing: 12

            Item {
                id: preview
                implicitWidth: 300
                implicitHeight: 180
                readonly property string path: Config.options.background.wallpaperPath
                StyledImage {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    // a video shows its thumbnail
                    source: /\.(mp4|webm|mkv|mov|avi)$/i.test(preview.path) ? Config.options.background.thumbnailPath : preview.path
                    cache: false
                    layer.enabled: true
                    layer.effect: OpacityMask {
                        maskSource: Rectangle {
                            width: 300
                            height: 180
                            radius: Appearance.rounding.normal
                        }
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 6
                RippleButtonWithIcon {
                    Layout.fillWidth: true
                    buttonRadius: Appearance.rounding.small
                    materialIcon: "view_carousel"
                    mainText: Translation.tr("Pick a wallpaper")
                    onClicked: page.shellShortcut("ashuraWallpaperPicker")
                    StyledToolTip { text: Translation.tr("Ashura's wallpaper picker (Super+W)") }
                }
                RippleButtonWithIcon {
                    Layout.fillWidth: true
                    buttonRadius: Appearance.rounding.small
                    materialIcon: "shuffle"
                    mainText: Translation.tr("Random from my folder")
                    onClicked: page.shellShortcut("ashuraWallpaperRandom")
                    StyledToolTip { text: Translation.tr("A random wallpaper from your folder (Super+Shift+W)") }
                }
                RippleButtonWithIcon {
                    Layout.fillWidth: true
                    buttonRadius: Appearance.rounding.small
                    materialIcon: "folder_open"
                    mainText: Translation.tr("Choose a file")
                    // Ashura's picker; the shell applies it (with its transition)
                    onClicked: FolderChooser.openFile(AshuraWallpapers.normalFolder, Translation.tr("Any picture as the wallpaper"),
                        ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"],
                        f => Quickshell.execDetached(["qs", "-c", "ashura", "ipc", "call", "ashuraWallpapers", "apply", f]))
                    StyledToolTip { text: Translation.tr("Any image on your system") }
                }
                RowLayout {
                    Layout.fillWidth: true
                    uniformCellSizes: true
                    spacing: 6
                    ModeButton { dark: false }
                    ModeButton { dark: true }
                }
            }
        }

        ContentSubsection {
            title: Translation.tr("Palette")
            tooltip: Translation.tr("How the colours are picked from the wallpaper. Auto chooses for each wallpaper.")
            ConfigSelectionArray {
                currentValue: Config.options.appearance.palette.type
                onSelected: newValue => {
                    Config.options.appearance.palette.type = newValue;
                    page.regenerate();
                }
                options: [
                    { value: "auto", displayName: Translation.tr("Auto") },
                    { value: "scheme-tonal-spot", displayName: Translation.tr("Tonal spot") },
                    { value: "scheme-content", displayName: Translation.tr("Content") },
                    { value: "scheme-fidelity", displayName: Translation.tr("Fidelity") },
                    { value: "scheme-neutral", displayName: Translation.tr("Neutral") },
                    { value: "scheme-monochrome", displayName: Translation.tr("Monochrome") },
                    { value: "scheme-expressive", displayName: Translation.tr("Expressive") },
                    { value: "scheme-rainbow", displayName: Translation.tr("Rainbow") },
                    { value: "scheme-fruit-salad", displayName: Translation.tr("Fruit salad") }
                ]
            }
        }

        ConfigTextField {
            icon: "colorize"
            text: Translation.tr("Fixed accent colour")
            subtext: Translation.tr("A hex colour like #8ab4f8 to build the colours from instead of the wallpaper. Empty uses the wallpaper. Picking a new wallpaper clears it.")
            placeholder: "#rrggbb"
            fieldWidth: 140
            monospace: true
            value: Config.options.appearance.palette.accentColor
            onCommitted: v => {
                Config.options.appearance.palette.accentColor = v.trim();
                page.regenerate();
            }
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.bottomMargin: 4
            spacing: 6
            RippleButtonWithIcon {
                materialIcon: "colorize"
                mainText: Translation.tr("Pick from the screen")
                onClicked: Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --color --noswitch`])
                StyledToolTip { text: Translation.tr("Click any pixel on screen; its colour becomes the accent") }
            }
            RippleButtonWithIcon {
                enabled: Config.options.appearance.palette.accentColor !== ""
                materialIcon: "restart_alt"
                mainText: Translation.tr("Use the wallpaper again")
                onClicked: Quickshell.execDetached(["bash", "-c", `${Directories.wallpaperSwitchScriptPath} --color clear --noswitch`])
            }
        }
    }

    ContentSection {
        icon: "opacity"
        title: Translation.tr("Transparency")

        ConfigSwitch {
            buttonIcon: "ev_shadow"
            text: Translation.tr("See-through panels")
            checked: Config.options.appearance.transparency.enable
            onCheckedChanged: Config.options.appearance.transparency.enable = checked
        }
        ConfigSwitch {
            enabled: Config.options.appearance.transparency.enable
            buttonIcon: "auto_awesome"
            text: Translation.tr("Pick the amount from the wallpaper")
            subtext: Translation.tr("Busy wallpapers get less see-through panels so text stays readable")
            checked: Config.options.appearance.transparency.automatic
            onCheckedChanged: Config.options.appearance.transparency.automatic = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.appearance.transparency.enable && !Config.options.appearance.transparency.automatic
            ConfigSpinBox {
                icon: "layers"
                text: Translation.tr("Background (%)")
                value: Math.round(Config.options.appearance.transparency.backgroundTransparency * 100)
                from: 0
                to: 100
                stepSize: 5
                onValueChanged: Config.options.appearance.transparency.backgroundTransparency = value / 100
            }
            ConfigSpinBox {
                icon: "stacks"
                text: Translation.tr("Content (%)")
                value: Math.round(Config.options.appearance.transparency.contentTransparency * 100)
                from: 0
                to: 100
                stepSize: 5
                onValueChanged: Config.options.appearance.transparency.contentTransparency = value / 100
            }
        }
    }

    ContentSection {
        icon: "rounded_corner"
        title: Translation.tr("Screen")

        ContentSubsection {
            title: Translation.tr("Round the screen corners")
            ConfigSelectionArray {
                currentValue: Config.options.appearance.fakeScreenRounding
                onSelected: newValue => Config.options.appearance.fakeScreenRounding = newValue
                options: [
                    { displayName: Translation.tr("Never"), icon: "close", value: 0 },
                    { displayName: Translation.tr("Always"), icon: "check", value: 1 },
                    { displayName: Translation.tr("Not in fullscreen"), icon: "fullscreen_exit", value: 2 }
                ]
            }
        }
        // Full strength mixes 40 % of the wallpaper's deep accent into every
        // panel; more than that and chips melt into the cards behind them.
        ConfigSlider {
            buttonIcon: "format_color_fill"
            text: Translation.tr("Wallpaper colour in panels")
            textWidth: 200
            value: (Config.options.appearance.wallpaperTint ?? 0.2) / 0.4
            onValueChanged: Config.options.appearance.wallpaperTint = Math.round(value * 40) / 100
        }
    }

    ContentSection {
        icon: "text_format"
        title: Translation.tr("Fonts")
        description: Translation.tr("Font family names as installed (fc-list shows them). A font that is missing falls back to the default.")

        ConfigTextField {
            text: Translation.tr("Main")
            subtext: Translation.tr("Most text")
            value: Config.options.appearance.fonts.main
            placeholder: "Google Sans Flex"
            onCommitted: v => Config.options.appearance.fonts.main = v.trim()
        }
        ConfigTextField {
            text: Translation.tr("Titles")
            value: Config.options.appearance.fonts.title
            placeholder: "Google Sans Flex"
            onCommitted: v => Config.options.appearance.fonts.title = v.trim()
        }
        ConfigTextField {
            text: Translation.tr("Numbers")
            subtext: Translation.tr("Clocks and counters")
            value: Config.options.appearance.fonts.numbers
            placeholder: "Google Sans Flex"
            onCommitted: v => Config.options.appearance.fonts.numbers = v.trim()
        }
        ConfigTextField {
            text: Translation.tr("Monospace")
            subtext: Translation.tr("Code and commands")
            value: Config.options.appearance.fonts.monospace
            placeholder: "JetBrains Mono NF"
            onCommitted: v => Config.options.appearance.fonts.monospace = v.trim()
        }
        ConfigTextField {
            text: Translation.tr("Nerd Font icons")
            value: Config.options.appearance.fonts.iconNerd
            placeholder: "JetBrains Mono NF"
            onCommitted: v => Config.options.appearance.fonts.iconNerd = v.trim()
        }
        ConfigTextField {
            text: Translation.tr("Reading")
            subtext: Translation.tr("Long text, like answers and lyrics")
            value: Config.options.appearance.fonts.reading
            placeholder: "Readex Pro"
            onCommitted: v => Config.options.appearance.fonts.reading = v.trim()
        }
        ConfigTextField {
            text: Translation.tr("Expressive")
            subtext: Translation.tr("Big decorative text")
            value: Config.options.appearance.fonts.expressive
            placeholder: "Space Grotesk"
            onCommitted: v => Config.options.appearance.fonts.expressive = v.trim()
        }
    }

    ContentSection {
        icon: "web_asset"
        title: Translation.tr("Shell windows")
        description: Translation.tr("Windows like this one.")

        ConfigSwitch {
            buttonIcon: "close"
            text: Translation.tr("Show a close button")
            checked: Config.options.windows.showTitlebar
            onCheckedChanged: Config.options.windows.showTitlebar = checked
        }
        ConfigSwitch {
            enabled: Config.options.windows.showTitlebar
            buttonIcon: "format_align_center"
            text: Translation.tr("Centre the title")
            checked: Config.options.windows.centerTitle
            onCheckedChanged: Config.options.windows.centerTitle = checked
        }
        ContentSubsection {
            title: Translation.tr("Icon in the gamepit window")
            visible: gamesSettings.found
            ConfigSelectionArray {
                currentValue: page.gamesWindow.icon ?? "distro"
                onSelected: newValue => {
                    page.gamesWindow = Object.assign({}, page.gamesWindow, { icon: newValue });
                    gamesSettings.setText(JSON.stringify(page.gamesWindow, null, 2) + "\n");
                }
                options: [
                    { displayName: Translation.tr("Distro logo"), icon: "deployed_code", value: "distro" },
                    { displayName: "阿 Ashura", value: "ashura" },
                    { displayName: Translation.tr("None"), icon: "block", value: "none" }
                ]
            }
        }
    }
}
