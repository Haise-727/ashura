import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// The config file, colour generation for other apps, and workarounds.
ContentPage {
    id: page
    forceWidth: true
    readonly property string configPath: FileUtils.trimFileProtocol(`${Directories.config}/ashura/config.json`)
    property bool copied: false

    ContentSection {
        icon: "data_object"
        title: Translation.tr("Config file")
        description: Translation.tr("Everything on these pages is saved in this file. A few rarely used keys are only there.")

        StyledText {
            Layout.fillWidth: true
            Layout.margins: 8
            elide: Text.ElideMiddle
            text: page.configPath
            font.family: Appearance.font.family.monospace
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colOnLayer1
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.bottomMargin: 4
            spacing: 6
            RippleButtonWithIcon {
                materialIcon: "edit"
                mainText: Translation.tr("Open")
                onClicked: Qt.openUrlExternally(`file://${page.configPath}`)
            }
            RippleButtonWithIcon {
                materialIcon: page.copied ? "check" : "content_copy"
                mainText: page.copied ? Translation.tr("Copied") : Translation.tr("Copy the path")
                onClicked: {
                    Quickshell.clipboardText = page.configPath;
                    page.copied = true;
                    copiedTimer.restart();
                }
                Timer {
                    id: copiedTimer
                    interval: 1500
                    onTriggered: page.copied = false
                }
            }
        }
    }

    ContentSection {
        icon: "colors"
        title: Translation.tr("Colour generation")
        description: Translation.tr("How the wallpaper's colours reach the shell, GTK apps and the terminal.")

        ConfigSwitch {
            buttonIcon: "hardware"
            text: Translation.tr("Make new colours when the wallpaper changes")
            subtext: Translation.tr("Off keeps today's colours for the shell and every app")
            checked: Config.options.appearance.wallpaperTheming.enableAppsAndShell
            onCheckedChanged: Config.options.appearance.wallpaperTheming.enableAppsAndShell = checked
        }
        ConfigSwitch {
            enabled: Config.options.appearance.wallpaperTheming.enableAppsAndShell
            buttonIcon: "terminal"
            text: Translation.tr("Terminal")
            checked: Config.options.appearance.wallpaperTheming.enableTerminal
            onCheckedChanged: Config.options.appearance.wallpaperTheming.enableTerminal = checked
        }
        ConfigSwitch {
            enabled: Config.options.appearance.wallpaperTheming.enableTerminal
            buttonIcon: "dark_mode"
            text: Translation.tr("Keep the terminal dark in light mode")
            checked: Config.options.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode
            onCheckedChanged: Config.options.appearance.wallpaperTheming.terminalGenerationProps.forceDarkMode = checked
        }
        ConfigSpinBox {
            enabled: Config.options.appearance.wallpaperTheming.enableTerminal
            icon: "invert_colors"
            text: Translation.tr("Pull terminal colours toward the accent (%)")
            value: Math.round(Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmony * 100)
            from: 0
            to: 100
            stepSize: 10
            onValueChanged: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmony = value / 100
        }
        ConfigSpinBox {
            enabled: Config.options.appearance.wallpaperTheming.enableTerminal
            icon: "gradient"
            text: Translation.tr("Most a colour may shift (degrees)")
            value: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold
            from: 0
            to: 180
            stepSize: 10
            onValueChanged: Config.options.appearance.wallpaperTheming.terminalGenerationProps.harmonizeThreshold = value
        }
        ConfigSpinBox {
            enabled: Config.options.appearance.wallpaperTheming.enableTerminal
            icon: "format_color_text"
            text: Translation.tr("Brighter terminal text (%)")
            value: Math.round(Config.options.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost * 100)
            from: 0
            to: 100
            stepSize: 5
            onValueChanged: Config.options.appearance.wallpaperTheming.terminalGenerationProps.termFgBoost = value / 100
        }
    }

    ContentSection {
        icon: "cell_tower"
        title: Translation.tr("Networking")

        ConfigTextField {
            icon: "badge"
            text: Translation.tr("Browser name sent to web services")
            subtext: Translation.tr("Some sites, like the Booru ones, answer only to a browser")
            stacked: true
            monospace: true
            value: Config.options.networking.userAgent
            onCommitted: v => Config.options.networking.userAgent = v.trim()
        }
    }

    ContentSection {
        icon: "gpp_maybe"
        title: Translation.tr("When other programs clash")
        description: Translation.tr("Another notification daemon or tray (from a different desktop) stops Ashura's from working. Ashura asks what to do when it finds one.")

        ConfigSwitch {
            buttonIcon: "notifications_off"
            text: Translation.tr("Close other notification daemons without asking")
            checked: Config.options.conflictKiller.autoKillNotificationDaemons
            onCheckedChanged: Config.options.conflictKiller.autoKillNotificationDaemons = checked
        }
        ConfigSwitch {
            buttonIcon: "shelf_auto_hide"
            text: Translation.tr("Close other trays without asking")
            checked: Config.options.conflictKiller.autoKillTrays
            onCheckedChanged: Config.options.conflictKiller.autoKillTrays = checked
        }
    }

    ContentSection {
        icon: "build"
        title: Translation.tr("Workarounds")

        ConfigSwitch {
            buttonIcon: "border_right"
            text: Translation.tr("Leave the last pixel on the right free")
            subtext: Translation.tr("For a Hyprland bug where that pixel stops taking clicks")
            checked: Config.options.interactions.deadPixelWorkaround.enable
            onCheckedChanged: Config.options.interactions.deadPixelWorkaround.enable = checked
        }
        ConfigSpinBox {
            icon: "hourglass_top"
            text: Translation.tr("Extra wait for slow start-ups (ms)")
            subtext: Translation.tr("Raise it if colours or the clipboard come up wrong after login")
            value: Config.options.hacks.arbitraryRaceConditionDelay
            from: 0
            to: 500
            stepSize: 10
            onValueChanged: Config.options.hacks.arbitraryRaceConditionDelay = value
        }
    }
}
