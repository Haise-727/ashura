import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The top (or bottom) bar.
ContentPage {
    forceWidth: true

    ContentSection {
        icon: "spoke"
        title: Translation.tr("Place and style")
        description: Translation.tr("At the bottom, the dashboard, volume and battery panels rise out of the bar, and the music bar and full player move to the top edge.")

        ContentSubsection {
            title: Translation.tr("Look")
            ConfigSelectionArray {
                currentValue: Config.options.bar.style
                onSelected: newValue => Config.options.bar.style = newValue
                options: [
                    { displayName: Translation.tr("Line"), icon: "horizontal_rule", value: "line" },
                    { displayName: Translation.tr("Pills"), icon: "check_box_outline_blank", value: "outline" },
                    { displayName: Translation.tr("Island"), icon: "radio_button_unchecked", value: "island" },
                    { displayName: Translation.tr("Classic"), icon: "location_chip", value: "classic" }
                ]
            }
        }
        ConfigSwitch {
            buttonIcon: "blur_on"
            text: Translation.tr("Frosted glass")
            subtext: Translation.tr("The bar, pills and island let the blurred wallpaper through, as much as the text allows. Solid while the dashboard is out.")
            checked: Config.options.bar.glass
            onCheckedChanged: Config.options.bar.glass = checked
        }
        ConfigSwitch {
            buttonIcon: "contrast"
            text: Translation.tr("Quiet icons")
            subtext: Translation.tr("The status icons (keyboard, network, volume) rest dimmer and come up when the pointer is on the bar or something needs you")
            checked: Config.options.bar.quietIcons
            onCheckedChanged: Config.options.bar.quietIcons = checked
        }
        ConfigRow {
            ContentSubsection {
                title: Translation.tr("Position")
                ConfigSelectionArray {
                    // Ashura has no vertical bar: top or bottom only.
                    currentValue: Config.options.bar.bottom ? 1 : 0
                    onSelected: newValue => {
                        Config.options.bar.bottom = newValue === 1;
                        Config.options.bar.vertical = false;
                    }
                    options: [
                        { displayName: Translation.tr("Top"), icon: "arrow_upward", value: 0 },
                        { displayName: Translation.tr("Bottom"), icon: "arrow_downward", value: 1 }
                    ]
                }
            }
            ContentSubsection {
                title: Translation.tr("Shape")
                ConfigSelectionArray {
                    currentValue: Config.options.bar.cornerStyle
                    onSelected: newValue => Config.options.bar.cornerStyle = newValue
                    options: [
                        { displayName: Translation.tr("Hug"), icon: "line_curve", value: 0 },
                        { displayName: Translation.tr("Float"), icon: "page_header", value: 1 },
                        { displayName: Translation.tr("Rect"), icon: "toolbar", value: 2 }
                    ]
                }
            }
        }
        ConfigRow {
            ContentSubsection {
                title: Translation.tr("Groups")
                enabled: Config.options.bar.style === "classic"
                ConfigSelectionArray {
                    currentValue: Config.options.bar.borderless
                    onSelected: newValue => Config.options.bar.borderless = newValue
                    options: [
                        { displayName: Translation.tr("Pills"), icon: "location_chip", value: false },
                        { displayName: Translation.tr("Lines between"), icon: "split_scene", value: true }
                    ]
                }
            }
            ContentSubsection {
                title: Translation.tr("Top-left icon")
                ConfigSelectionArray {
                    currentValue: Config.options.bar.topLeftIcon === "distro" ? "distro" : "ashura"
                    onSelected: newValue => Config.options.bar.topLeftIcon = newValue
                    options: [
                        { displayName: "阿 Ashura", value: "ashura" },
                        { displayName: Translation.tr("Distro logo"), icon: "deployed_code", value: "distro" }
                    ]
                }
            }
        }
        ConfigSwitch {
            enabled: Config.options.bar.cornerStyle === 1
            buttonIcon: "shadow"
            text: Translation.tr("Shadow under the floating bar")
            checked: Config.options.bar.floatStyleShadow
            onCheckedChanged: Config.options.bar.floatStyleShadow = checked
        }
        ConfigSwitch {
            buttonIcon: "notes"
            text: Translation.tr("Show more text")
            subtext: Translation.tr("The date beside the clock and the song title; off keeps the bar narrow")
            checked: Config.options.bar.verbose
            onCheckedChanged: Config.options.bar.verbose = checked
        }
        ConfigStringList {
            icon: "monitor"
            text: Translation.tr("Screens with a bar")
            subtext: Translation.tr("Monitor names such as eDP-1 (hyprctl monitors lists them). Empty: every screen.")
            placeholder: Translation.tr("Add a monitor")
            values: Config.options.bar.screenList
            onEdited: list => Config.options.bar.screenList = list
        }
    }

    ContentSection {
        icon: "visibility_off"
        title: Translation.tr("Hiding")

        ConfigSwitch {
            buttonIcon: "bedtime"
            text: Translation.tr("Hide the bar when idle")
            subtext: Translation.tr("After %1 s with no key or pointer input it slides away and windows take its space; any input brings it back").arg(Config.options.bar.idleHide.seconds)
            checked: Config.options.bar.idleHide.enable
            onCheckedChanged: Config.options.bar.idleHide.enable = checked
        }
        ConfigSwitch {
            buttonIcon: "vertical_align_top"
            text: Translation.tr("Hide the bar until the pointer reaches the edge")
            checked: Config.options.bar.autoHide.enable
            onCheckedChanged: Config.options.bar.autoHide.enable = checked
        }
        ConfigSwitch {
            enabled: Config.options.bar.autoHide.enable
            buttonIcon: "expand"
            text: Translation.tr("Move windows aside when it shows")
            subtext: Translation.tr("Off lets it cover the top of windows instead")
            checked: Config.options.bar.autoHide.pushWindows
            onCheckedChanged: Config.options.bar.autoHide.pushWindows = checked
        }
        ConfigSpinBox {
            enabled: Config.options.bar.autoHide.enable
            icon: "height"
            text: Translation.tr("Edge that reveals it (px)")
            value: Config.options.bar.autoHide.hoverRegionWidth
            from: 1
            to: 20
            stepSize: 1
            onValueChanged: Config.options.bar.autoHide.hoverRegionWidth = value
        }
        ConfigSwitch {
            buttonIcon: "keyboard_command_key"
            text: Translation.tr("Holding Super shows the bar and workspace numbers")
            checked: Config.options.bar.autoHide.showWhenPressingSuper.enable
            onCheckedChanged: Config.options.bar.autoHide.showWhenPressingSuper.enable = checked
        }
        ConfigSpinBox {
            enabled: Config.options.bar.autoHide.showWhenPressingSuper.enable
            icon: "timer"
            text: Translation.tr("After holding Super for (ms)")
            value: Config.options.bar.autoHide.showWhenPressingSuper.delay
            from: 0
            to: 1000
            stepSize: 20
            onValueChanged: Config.options.bar.autoHide.showWhenPressingSuper.delay = value
        }
    }

    ContentSection {
        icon: "workspaces"
        title: Translation.tr("Workspaces")

        ConfigSpinBox {
            icon: "view_column"
            text: Translation.tr("Workspaces shown")
            value: Config.options.bar.workspaces.shown
            from: 1
            to: 30
            stepSize: 1
            onValueChanged: Config.options.bar.workspaces.shown = value
        }
        ConfigSwitch {
            buttonIcon: "counter_1"
            text: Translation.tr("Always show numbers")
            checked: Config.options.bar.workspaces.alwaysShowNumbers
            onCheckedChanged: Config.options.bar.workspaces.alwaysShowNumbers = checked
        }
        ConfigSwitch {
            buttonIcon: "apps"
            text: Translation.tr("Show the icon of the app in each workspace")
            checked: Config.options.bar.workspaces.showAppIcons
            onCheckedChanged: Config.options.bar.workspaces.showAppIcons = checked
        }
        ConfigSwitch {
            enabled: Config.options.bar.workspaces.showAppIcons
            buttonIcon: "colors"
            text: Translation.tr("Tint those icons to the theme")
            checked: Config.options.bar.workspaces.monochromeIcons
            onCheckedChanged: Config.options.bar.workspaces.monochromeIcons = checked
        }
        ContentSubsection {
            title: Translation.tr("Numbers as")
            ConfigSelectionArray {
                currentValue: JSON.stringify(Config.options.bar.workspaces.numberMap)
                onSelected: newValue => Config.options.bar.workspaces.numberMap = JSON.parse(newValue)
                options: [
                    { displayName: "1 2 3", icon: "timer_10", value: '[]' },
                    { displayName: "一 二 三", value: '["一","二","三","四","五","六","七","八","九","十","十一","十二","十三","十四","十五","十六","十七","十八","十九","二十"]' },
                    { displayName: "I II III", value: '["I","II","III","IV","V","VI","VII","VIII","IX","X","XI","XII","XIII","XIV","XV","XVI","XVII","XVIII","XIX","XX"]' }
                ]
            }
        }
        ConfigSwitch {
            buttonIcon: "font_download"
            text: Translation.tr("Draw the numbers in the Nerd Font")
            subtext: Translation.tr("For custom number symbols that only a Nerd Font has")
            checked: Config.options.bar.workspaces.useNerdFont
            onCheckedChanged: Config.options.bar.workspaces.useNerdFont = checked
        }
    }

    ContentSection {
        icon: "shelf_auto_hide"
        title: Translation.tr("Tray")

        ConfigSwitch {
            buttonIcon: "keep"
            text: Translation.tr("Show tray icons in the bar by default")
            subtext: Translation.tr("On: the list below names icons to tuck into the menu. Off: the list names icons to show.")
            checked: Config.options.tray.invertPinnedItems
            onCheckedChanged: Config.options.tray.invertPinnedItems = checked
        }
        ConfigStringList {
            icon: "list"
            text: Config.options.tray.invertPinnedItems ? Translation.tr("Tucked into the menu") : Translation.tr("Shown in the bar")
            subtext: Translation.tr("Tray item ids; turn on \"Show ids\" below and hover an icon to see one")
            placeholder: Translation.tr("Add an id")
            values: Config.options.tray.pinnedItems
            onEdited: list => Config.options.tray.pinnedItems = list
        }
        ConfigSwitch {
            buttonIcon: "colors"
            text: Translation.tr("Tint icons to the theme")
            checked: Config.options.tray.monochromeIcons
            onCheckedChanged: Config.options.tray.monochromeIcons = checked
        }
        ConfigSwitch {
            buttonIcon: "filter_alt"
            text: Translation.tr("Hide idle icons")
            subtext: Translation.tr("Apps can mark their icon as passive when nothing is going on")
            checked: Config.options.tray.filterPassive
            onCheckedChanged: Config.options.tray.filterPassive = checked
        }
        ConfigSwitch {
            buttonIcon: "tag"
            text: Translation.tr("Show ids")
            subtext: Translation.tr("Adds each icon's id to its tooltip")
            checked: Config.options.tray.showItemId
            onCheckedChanged: Config.options.tray.showItemId = checked
        }
    }

    ContentSection {
        icon: "more_horiz"
        title: Translation.tr("Other")

        ConfigSwitch {
            buttonIcon: "counter_2"
            text: Translation.tr("Number of unread notifications on the bell")
            checked: Config.options.bar.indicators.notifications.showUnreadCount
            onCheckedChanged: Config.options.bar.indicators.notifications.showUnreadCount = checked
        }
        ConfigSwitch {
            buttonIcon: "ads_click"
            text: Translation.tr("Tooltips need a click")
            subtext: Translation.tr("Off: they show on hover")
            checked: Config.options.bar.tooltips.clickToShow
            onCheckedChanged: Config.options.bar.tooltips.clickToShow = checked
        }
    }
}
