import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Ashura: the desktop clock (modules/ashura/desktopClock), the dashboard's
// pictures (modules/ashura/bar/DashboardPanel) and the screen edges
// (modules/ashura/edgeHovers) are saved in ~/.config/ashura/settings.json
// (services/AshuraSettings); the background motion is in the main config.
ContentPage {
    forceWidth: true

    ContentSection {
        icon: "schedule"
        title: Translation.tr("Desktop clock")

        ConfigSwitch {
            buttonIcon: "check"
            text: Translation.tr("Show the clock on the desktop")
            checked: AshuraSettings.clockEnabled
            onCheckedChanged: AshuraSettings.clockEnabled = checked
        }
        ConfigRow {
            enabled: AshuraSettings.clockEnabled
            uniform: true
            ConfigSwitch {
                buttonIcon: "nest_clock_farsight_digital"
                text: Translation.tr("24 hour time")
                checked: AshuraSettings.clock24h
                onCheckedChanged: AshuraSettings.clock24h = checked
            }
            ConfigSwitch {
                buttonIcon: "calendar_today"
                text: Translation.tr("Show the date")
                checked: AshuraSettings.clockShowDate
                onCheckedChanged: AshuraSettings.clockShowDate = checked
            }
        }
        ConfigSpinBox {
            enabled: AshuraSettings.clockEnabled
            icon: "format_size"
            text: Translation.tr("Size (px)")
            value: AshuraSettings.clockSize
            from: 48
            to: 200
            stepSize: 4
            onValueChanged: AshuraSettings.clockSize = value
        }
        ContentSubsection {
            enabled: AshuraSettings.clockEnabled
            title: Translation.tr("Where it sits")
            tooltip: Translation.tr("Automatic finds the quietest corner of each wallpaper and picks a readable colour for it. A fixed corner keeps that colour, so it can be harder to read on busy wallpapers.")
            ConfigSelectionArray {
                currentValue: AshuraSettings.clockPlacement
                onSelected: newValue => AshuraSettings.clockPlacement = newValue
                options: [
                    { displayName: Translation.tr("Automatic"), icon: "auto_awesome", value: "auto" },
                    { displayName: Translation.tr("Top left"), icon: "north_west", value: "top-left" },
                    { displayName: Translation.tr("Top right"), icon: "north_east", value: "top-right" },
                    { displayName: Translation.tr("Bottom left"), icon: "south_west", value: "bottom-left" },
                    { displayName: Translation.tr("Bottom right"), icon: "south_east", value: "bottom-right" }
                ]
            }
        }
    }

    ContentSection {
        icon: "dashboard"
        title: Translation.tr("Dashboard")
        description: Translation.tr("The panel that drops from the top edge. The picture sits beside your name on its first tab; any gif or image works.")

        ConfigTextField {
            icon: "gif_box"
            text: Translation.tr("Picture")
            stacked: true
            placeholder: Translation.tr("Empty: the bundled gif")
            value: AshuraSettings.dashboardGif
            onCommitted: v => AshuraSettings.dashboardGif = v.trim()
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.bottomMargin: 4
            spacing: 6
            RippleButtonWithIcon {
                materialIcon: "image_search"
                mainText: Translation.tr("Browse")
                onClicked: FolderChooser.openFile(AshuraSettings.dashboardGif || `${Directories.home.replace("file://", "")}/Pictures`,
                    Translation.tr("A gif or picture for the dashboard"),
                    ["*.gif", "*.png", "*.jpg", "*.jpeg", "*.webp", "*.GIF", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"],
                    f => AshuraSettings.dashboardGif = f)
            }
            RippleButtonWithIcon {
                materialIcon: "restart_alt"
                mainText: Translation.tr("Use the bundled gif")
                enabled: AshuraSettings.dashboardGif !== ""
                onClicked: AshuraSettings.dashboardGif = ""
            }
        }
        ConfigSwitch {
            buttonIcon: "pets"
            text: Translation.tr("Bongo cat on the Dashboard tab (drums while music plays)")
            checked: AshuraSettings.dashboardBongoCat
            onCheckedChanged: AshuraSettings.dashboardBongoCat = checked
        }
    }

    ContentSection {
        icon: "border_outer"
        title: Translation.tr("Screen edges")
        description: Translation.tr("Each edge opens a panel when the pointer rests on it.")

        ConfigSwitch {
            buttonIcon: "tune"
            text: Translation.tr("Right edge: volume and brightness")
            subtext: Translation.tr("Click it for the sidebar")
            checked: AshuraSettings.edgeRight
            onCheckedChanged: AshuraSettings.edgeRight = checked
        }
        ConfigSwitch {
            enabled: AshuraSettings.edgeRight
            buttonIcon: "notifications_active"
            text: Translation.tr("Show those sliders for a moment when volume or brightness changes")
            checked: AshuraSettings.edgeOsd
            onCheckedChanged: AshuraSettings.edgeOsd = checked
        }
        ConfigSwitch {
            buttonIcon: "left_panel_open"
            text: Translation.tr("Left edge: the rail for Translator, Booru and Images")
            checked: AshuraSettings.edgeLeft
            onCheckedChanged: AshuraSettings.edgeLeft = checked
        }
        ConfigSwitch {
            buttonIcon: "music_note"
            // The top edge when the bar is at the bottom (EdgeHovers)
            text: Config.options.bar.bottom ? Translation.tr("Top edge: the music bar") : Translation.tr("Bottom edge: the music bar")
            subtext: Config.options.bar.bottom ? Translation.tr("Click the very top for the full player") : Translation.tr("Click the very bottom for the full player")
            checked: AshuraSettings.edgeBottom
            onCheckedChanged: AshuraSettings.edgeBottom = checked
        }
    }

    ContentSection {
        icon: "sync_alt"
        title: Translation.tr("Background")

        ConfigSwitch {
            buttonIcon: "fullscreen"
            text: Translation.tr("Stop drawing the wallpaper behind fullscreen windows")
            subtext: Translation.tr("Saves a little power while gaming or watching")
            checked: Config.options.background.hideWhenFullscreen
            onCheckedChanged: Config.options.background.hideWhenFullscreen = checked
        }
        ConfigSwitch {
            buttonIcon: "swipe"
            text: Translation.tr("Slide the wallpaper when you change workspace")
            checked: Config.options.background.parallax.enableWorkspace
            onCheckedChanged: Config.options.background.parallax.enableWorkspace = checked
        }
        ConfigSwitch {
            buttonIcon: "side_navigation"
            text: Translation.tr("Slide it away from panels as they open")
            subtext: Translation.tr("Sidebars, the bar's panels and the music player")
            checked: Config.options.background.parallax.enableSidebar
            onCheckedChanged: Config.options.background.parallax.enableSidebar = checked
        }
        ConfigSwitch {
            enabled: Config.options.background.parallax.enableSidebar
            buttonIcon: "select_window_off"
            text: Translation.tr("Only on an empty workspace")
            subtext: Translation.tr("With a window open the wallpaper stays still")
            checked: Config.options.background.parallax.panelsOnlyWhenEmpty
            onCheckedChanged: Config.options.background.parallax.panelsOnlyWhenEmpty = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.background.parallax.enableWorkspace
            ConfigSwitch {
                buttonIcon: "swap_vert"
                text: Translation.tr("Slide up and down")
                checked: Config.options.background.parallax.vertical
                onCheckedChanged: Config.options.background.parallax.vertical = checked
            }
            ConfigSwitch {
                buttonIcon: "screen_rotation"
                text: Translation.tr("Up and down for tall pictures")
                checked: Config.options.background.parallax.autoVertical
                onCheckedChanged: Config.options.background.parallax.autoVertical = checked
            }
        }
        ConfigSpinBox {
            enabled: Config.options.background.parallax.enableWorkspace || Config.options.background.parallax.enableSidebar
            icon: "loupe"
            text: Translation.tr("Zoom, to leave room to slide (%)")
            value: Math.round(Config.options.background.parallax.workspaceZoom * 100)
            from: 100
            to: 200
            stepSize: 1
            onValueChanged: Config.options.background.parallax.workspaceZoom = value / 100
        }
        ConfigRow {
            uniform: true
            ConfigSpinBox {
                enabled: Config.options.background.parallax.enableWorkspace
                icon: "swipe"
                text: Translation.tr("Workspace slide (%)")
                value: Math.round((Config.options.background.parallax.workspaceRange ?? 0.3) * 100)
                from: 0; to: 50; stepSize: 5
                onValueChanged: Config.options.background.parallax.workspaceRange = value / 100
            }
            ConfigSpinBox {
                enabled: Config.options.background.parallax.enableSidebar
                icon: "side_navigation"
                text: Translation.tr("Panel push (%)")
                value: Math.round((Config.options.background.parallax.panelShift ?? 0.22) * 100)
                from: 0; to: 50; stepSize: 1
                onValueChanged: Config.options.background.parallax.panelShift = value / 100
            }
        }
    }
}
