import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// Sound, night light, time, screenshots, the apps the shell opens, privacy,
// scrolling and the system monitor.
ContentPage {
    forceWidth: true

    ContentSection {
        icon: "volume_up"
        title: Translation.tr("Sound")

        ConfigSwitch {
            buttonIcon: "hearing"
            text: Translation.tr("Ear protection")
            subtext: Translation.tr("Stops sudden jumps in volume and caps how loud it goes")
            checked: Config.options.audio.protection.enable
            onCheckedChanged: Config.options.audio.protection.enable = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.audio.protection.enable
            ConfigSpinBox {
                icon: "trending_up"
                text: Translation.tr("Biggest step (%)")
                value: Config.options.audio.protection.maxAllowedIncrease
                from: 0
                to: 100
                stepSize: 2
                onValueChanged: Config.options.audio.protection.maxAllowedIncrease = value
            }
            ConfigSpinBox {
                icon: "vertical_align_top"
                text: Translation.tr("Loudest (%)")
                value: Config.options.audio.protection.maxAllowed
                from: 0
                to: 200
                stepSize: 2
                onValueChanged: Config.options.audio.protection.maxAllowed = value
            }
        }
        ConfigTextField {
            icon: "library_music"
            text: Translation.tr("Sound theme")
            subtext: Translation.tr("A folder name in /usr/share/sounds")
            placeholder: "freedesktop"
            fieldWidth: 180
            value: Config.options.sounds.theme
            onCommitted: v => Config.options.sounds.theme = v.trim() || "freedesktop"
        }
    }

    ContentSection {
        icon: "bedtime"
        title: Translation.tr("Night light")

        ConfigSwitch {
            buttonIcon: "night_sight_auto"
            text: Translation.tr("Turn on by itself in the evening")
            checked: Config.options.light.night.automatic
            onCheckedChanged: Config.options.light.night.automatic = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.light.night.automatic
            ConfigTextField {
                icon: "wb_twilight"
                text: Translation.tr("From")
                placeholder: "19:00"
                fieldWidth: 80
                monospace: true
                value: Config.options.light.night.from
                onCommitted: v => { if (/^\d{1,2}:\d{2}$/.test(v.trim())) Config.options.light.night.from = v.trim(); }
            }
            ConfigTextField {
                icon: "wb_sunny"
                text: Translation.tr("Until")
                placeholder: "06:30"
                fieldWidth: 80
                monospace: true
                value: Config.options.light.night.to
                onCommitted: v => { if (/^\d{1,2}:\d{2}$/.test(v.trim())) Config.options.light.night.to = v.trim(); }
            }
        }
        ConfigSpinBox {
            icon: "thermostat"
            text: Translation.tr("Warmth (K)")
            subtext: Translation.tr("Lower is warmer and more orange")
            value: Config.options.light.night.colorTemperature
            from: 1500
            to: 6500
            stepSize: 250
            onValueChanged: Config.options.light.night.colorTemperature = value
        }
        ConfigSwitch {
            buttonIcon: "flash_off"
            text: Translation.tr("Dim bright screens in dark mode")
            subtext: Translation.tr("Lowers brightness when a mostly white window fills the screen")
            checked: Config.options.light.antiFlashbang.enable
            onCheckedChanged: Config.options.light.antiFlashbang.enable = checked
        }
    }

    ContentSection {
        icon: "schedule"
        title: Translation.tr("Time and date")

        ContentSubsection {
            title: Translation.tr("Clock")
            ConfigSelectionArray {
                currentValue: Config.options.time.format
                onSelected: newValue => {
                    // keep Hyprlock's clock the same
                    const conf = `${FileUtils.trimFileProtocol(Directories.config)}/hypr/hyprlock.conf`;
                    if (newValue === "hh:mm")
                        Quickshell.execDetached(["bash", "-c", `sed -i 's/\\TIME12\\b/TIME/' '${conf}'`]);
                    else
                        Quickshell.execDetached(["bash", "-c", `sed -i 's/\\TIME\\b/TIME12/' '${conf}'`]);
                    Config.options.time.format = newValue;
                }
                options: [
                    { displayName: "13:45", value: "hh:mm" },
                    { displayName: "1:45 pm", value: "h:mm ap" },
                    { displayName: "1:45 PM", value: "h:mm AP" }
                ]
            }
        }
        ConfigSwitch {
            buttonIcon: "timer"
            text: Translation.tr("Tick every second")
            subtext: Translation.tr("For clocks that show seconds; uses a little more power")
            checked: Config.options.time.secondPrecision
            onCheckedChanged: Config.options.time.secondPrecision = checked
        }
        ConfigTextField {
            icon: "calendar_today"
            text: Translation.tr("Date")
            subtext: Translation.tr("ddd = Mon, dd = 05, MM = 12, MMM = Dec, yyyy = 2026")
            monospace: true
            fieldWidth: 150
            value: Config.options.time.dateFormat
            onCommitted: v => Config.options.time.dateFormat = v
        }
        ConfigTextField {
            icon: "event"
            text: Translation.tr("Short date")
            monospace: true
            fieldWidth: 150
            value: Config.options.time.shortDateFormat
            onCommitted: v => Config.options.time.shortDateFormat = v
        }
        ConfigTextField {
            icon: "calendar_month"
            text: Translation.tr("Date with year")
            monospace: true
            fieldWidth: 150
            value: Config.options.time.dateWithYearFormat
            onCommitted: v => Config.options.time.dateWithYearFormat = v
        }
    }

    ContentSection {
        icon: "screenshot_region"
        title: Translation.tr("Screenshots and recording")

        ConfigTextField {
            icon: "folder"
            text: Translation.tr("Save screenshots in")
            subtext: Translation.tr("Empty: only copy them")
            stacked: true
            value: Config.options.screenSnip.savePath
            onCommitted: v => Config.options.screenSnip.savePath = v.trim()
        }
        ConfigTextField {
            icon: "videocam"
            text: Translation.tr("Save recordings in")
            stacked: true
            value: Config.options.screenRecord.savePath
            onCommitted: v => Config.options.screenRecord.savePath = v.trim()
        }
        ContentSubsection {
            title: Translation.tr("A selection snaps to")
            ConfigRow {
                uniform: true
                ConfigSwitch {
                    buttonIcon: "select_window"
                    text: Translation.tr("Windows")
                    checked: Config.options.regionSelector.targetRegions.windows
                    onCheckedChanged: Config.options.regionSelector.targetRegions.windows = checked
                }
                ConfigSwitch {
                    buttonIcon: "right_panel_open"
                    text: Translation.tr("Panels")
                    checked: Config.options.regionSelector.targetRegions.layers
                    onCheckedChanged: Config.options.regionSelector.targetRegions.layers = checked
                }
                ConfigSwitch {
                    buttonIcon: "nearby"
                    text: Translation.tr("Pictures")
                    checked: Config.options.regionSelector.targetRegions.content
                    onCheckedChanged: Config.options.regionSelector.targetRegions.content = checked
                }
            }
        }
        ConfigSpinBox {
            icon: "padding"
            text: Translation.tr("Space around a snapped selection (px)")
            value: Config.options.regionSelector.targetRegions.selectionPadding
            from: 0
            to: 40
            stepSize: 1
            onValueChanged: Config.options.regionSelector.targetRegions.selectionPadding = value
        }
        ContentSubsection {
            title: Translation.tr("Searching the screen (Google Lens)")
            ConfigSelectionArray {
                currentValue: Config.options.search.imageSearch.useCircleSelection ? "circle" : "rectangles"
                onSelected: newValue => Config.options.search.imageSearch.useCircleSelection = (newValue === "circle")
                options: [
                    { icon: "activity_zone", value: "rectangles", displayName: Translation.tr("Drag a box") },
                    { icon: "gesture", value: "circle", displayName: Translation.tr("Circle it") }
                ]
            }
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.search.imageSearch.useCircleSelection
            ConfigSpinBox {
                icon: "line_weight"
                text: Translation.tr("Circle line width")
                value: Config.options.regionSelector.circle.strokeWidth
                from: 1
                to: 20
                stepSize: 1
                onValueChanged: Config.options.regionSelector.circle.strokeWidth = value
            }
            ConfigSpinBox {
                icon: "padding"
                text: Translation.tr("Space around it")
                value: Config.options.regionSelector.circle.padding
                from: 0
                to: 100
                stepSize: 5
                onValueChanged: Config.options.regionSelector.circle.padding = value
            }
        }
        ConfigSwitch {
            buttonIcon: "draw"
            text: Translation.tr("Draw on screenshots with Satty")
            subtext: Translation.tr("The edit button opens Satty instead of Swappy (install satty first)")
            checked: Config.options.regionSelector.annotation.useSatty
            onCheckedChanged: Config.options.regionSelector.annotation.useSatty = checked
        }
    }

    ContentSection {
        icon: "apps"
        title: Translation.tr("Apps the shell opens")
        description: Translation.tr("Commands run when you click through from a panel, such as the Wi-Fi settings link.")

        ConfigTextField { text: Translation.tr("Terminal"); monospace: true; value: Config.options.apps.terminal; onCommitted: v => Config.options.apps.terminal = v.trim() }
        ConfigTextField { text: Translation.tr("Network settings"); monospace: true; value: Config.options.apps.network; onCommitted: v => Config.options.apps.network = v.trim() }
        ConfigTextField { text: Translation.tr("Wired network settings"); monospace: true; value: Config.options.apps.networkEthernet; onCommitted: v => Config.options.apps.networkEthernet = v.trim() }
        ConfigTextField { text: Translation.tr("Bluetooth settings"); monospace: true; value: Config.options.apps.bluetooth; onCommitted: v => Config.options.apps.bluetooth = v.trim() }
        ConfigTextField { text: Translation.tr("Volume mixer"); monospace: true; value: Config.options.apps.volumeMixer; onCommitted: v => Config.options.apps.volumeMixer = v.trim() }
        ConfigTextField { text: Translation.tr("Task manager"); monospace: true; value: Config.options.apps.taskManager; onCommitted: v => Config.options.apps.taskManager = v.trim() }
        ConfigTextField { text: Translation.tr("Change password"); monospace: true; value: Config.options.apps.changePassword; onCommitted: v => Config.options.apps.changePassword = v.trim() }
    }

    ContentSection {
        icon: "shield_person"
        title: Translation.tr("Privacy in public")
        description: Translation.tr("Mark pictures as anime or 18+ by name or by folder. On a public network (a college or cafe Wi-Fi), Ashura hides the marked ones: the wallpaper turns to a plain colour, and the wallpaper pickers and the Images tab leave them out.")

        ConfigSwitch {
            buttonIcon: "animated_images"
            text: Translation.tr("Hide anime pictures")
            subtext: Translation.tr("Named like Makima.anime.png, or kept in one of these folders")
            checked: Config.options.workSafety.anime.hide
            onCheckedChanged: Config.options.workSafety.anime.hide = checked
        }
        ConfigStringList {
            folders: true
            icon: "folder"
            text: Translation.tr("Anime folders")
            placeholder: Translation.tr("~/Pictures/…")
            values: Config.options.workSafety.anime.folders
            onEdited: list => Config.options.workSafety.anime.folders = list
        }
        ConfigSwitch {
            buttonIcon: "no_adult_content"
            text: Translation.tr("Hide 18+ pictures")
            subtext: Translation.tr("Named like Name.sus.jpg, or kept in one of these folders")
            checked: Config.options.workSafety.adult.hide
            onCheckedChanged: Config.options.workSafety.adult.hide = checked
        }
        ConfigStringList {
            folders: true
            icon: "folder"
            text: Translation.tr("18+ folders")
            placeholder: Translation.tr("~/Pictures/…")
            values: Config.options.workSafety.adult.folders
            onEdited: list => Config.options.workSafety.adult.folders = list
        }
        ConfigSwitch {
            buttonIcon: "content_paste"
            text: Translation.tr("Hide clipboard images from 18+ sites")
            subtext: Translation.tr("Ones copied from a link with a word from the list below")
            checked: Config.options.workSafety.enable.clipboard
            onCheckedChanged: Config.options.workSafety.enable.clipboard = checked
        }
        ConfigStringList {
            icon: "link"
            text: Translation.tr("18+ site words")
            enabled: Config.options.workSafety.enable.clipboard
            values: Config.options.workSafety.triggerCondition.linkKeywords
            onEdited: list => Config.options.workSafety.triggerCondition.linkKeywords = list
        }
        ConfigStringList {
            icon: "wifi"
            text: Translation.tr("Public network words")
            subtext: Translation.tr("A Wi-Fi whose name has one of these counts as public")
            values: Config.options.workSafety.triggerCondition.networkNameKeywords
            onEdited: list => Config.options.workSafety.triggerCondition.networkNameKeywords = list
        }
        ConfigSwitch {
            buttonIcon: "public"
            text: Translation.tr("Treat every network as public")
            subtext: WorkSafety.inPublic ? Translation.tr("Marked pictures are hidden right now") : Translation.tr("For showing your screen at home: hides the marked pictures now")
            checked: Config.options.workSafety.everywhere
            onCheckedChanged: Config.options.workSafety.everywhere = checked
        }
    }

    ContentSection {
        icon: "swipe_vertical"
        title: Translation.tr("Scrolling in the shell")

        ConfigSwitch {
            buttonIcon: "touchpad_mouse"
            text: Translation.tr("Faster touchpad scrolling")
            checked: Config.options.interactions.scrolling.fasterTouchpadScroll
            onCheckedChanged: Config.options.interactions.scrolling.fasterTouchpadScroll = checked
        }
        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "mouse"
                text: Translation.tr("Mouse wheel speed")
                value: Config.options.interactions.scrolling.mouseScrollFactor
                from: 10
                to: 500
                stepSize: 10
                onValueChanged: Config.options.interactions.scrolling.mouseScrollFactor = value
            }
            ConfigSpinBox {
                icon: "touchpad_mouse"
                text: Translation.tr("Touchpad speed")
                value: Config.options.interactions.scrolling.touchpadScrollFactor
                from: 10
                to: 1000
                stepSize: 10
                onValueChanged: Config.options.interactions.scrolling.touchpadScrollFactor = value
            }
        }
        ConfigSpinBox {
            icon: "tune"
            text: Translation.tr("A scroll step this big counts as a mouse wheel")
            subtext: Translation.tr("Smaller steps count as a touchpad")
            value: Config.options.interactions.scrolling.mouseScrollDeltaThreshold
            from: 10
            to: 360
            stepSize: 10
            onValueChanged: Config.options.interactions.scrolling.mouseScrollDeltaThreshold = value
        }
    }

    ContentSection {
        icon: "memory"
        title: Translation.tr("System monitor")

        ConfigSpinBox {
            icon: "av_timer"
            text: Translation.tr("Read CPU and memory every (ms)")
            value: Config.options.resources.updateInterval
            from: 500
            to: 10000
            stepSize: 500
            onValueChanged: Config.options.resources.updateInterval = value
        }
        ConfigSpinBox {
            icon: "show_chart"
            text: Translation.tr("Points kept for the graphs")
            value: Config.options.resources.historyLength
            from: 10
            to: 300
            stepSize: 10
            onValueChanged: Config.options.resources.historyLength = value
        }
    }
}
