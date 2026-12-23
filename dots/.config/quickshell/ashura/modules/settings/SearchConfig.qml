import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Search and menu (tap Super), the workspace overview above the results, and
// the cheat sheet.
ContentPage {
    id: page
    forceWidth: true

    ContentSection {
        icon: "search"
        title: Translation.tr("Search and menu")
        description: Translation.tr("Tap Super and type what you want: an app, a setting, a switch, a file, a sum. Super+G opens the same list as a menu. A symbol in front narrows it.")

        ContentSubsection {
            title: Translation.tr("Symbols")
            GridLayout {
                Layout.fillWidth: true
                columns: 2
                columnSpacing: 8
                rowSpacing: 0
                PrefixField { text: Translation.tr("Apps only"); key: "app" }
                PrefixField { text: Translation.tr("Actions"); key: "action" }
                PrefixField { text: Translation.tr("Clipboard"); key: "clipboard" }
                PrefixField { text: Translation.tr("Emoji"); key: "emojis" }
                PrefixField { text: Translation.tr("Math"); key: "math" }
                PrefixField { text: Translation.tr("Run a command"); key: "shellCommand" }
                PrefixField { text: Translation.tr("Web search"); key: "webSearch" }
            }
        }
        ConfigTextField {
            icon: "travel_explore"
            text: Translation.tr("Web search address")
            subtext: Translation.tr("What you type goes at the end")
            stacked: true
            monospace: true
            value: Config.options.search.engineBaseUrl
            onCommitted: v => Config.options.search.engineBaseUrl = v.trim()
        }
        ConfigStringList {
            icon: "block"
            text: Translation.tr("Leave out of web results")
            placeholder: Translation.tr("Add a site")
            values: Config.options.search.excludedSites
            onEdited: list => Config.options.search.excludedSites = list
        }
        ConfigSpinBox {
            icon: "timer"
            text: Translation.tr("Wait before searching beyond apps (ms)")
            subtext: Translation.tr("Keeps typing smooth")
            value: Config.options.search.nonAppResultDelay
            from: 0
            to: 500
            stepSize: 10
            onValueChanged: Config.options.search.nonAppResultDelay = value
        }
    }

    ContentSection {
        icon: "visibility_off"
        title: Translation.tr("Hidden from search")
        description: Translation.tr("The eye on a result hides it. Press a name to bring it back.")

        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: SearchIndex.hiddenList
                delegate: RippleButtonWithIcon {
                    required property var modelData
                    materialIcon: "visibility"
                    mainText: modelData.label
                    onClicked: SearchIndex.unhide(modelData.id)
                }
            }
        }
        RippleButtonWithIcon {
            materialIcon: "edit_note"
            mainText: Translation.tr("Add my own entries and words")
            onClicked: SearchIndex.fn("editEntries")
        }
    }

    ContentSection {
        icon: "overview_key"
        title: Translation.tr("Workspace overview")
        description: Translation.tr("The workspaces shown above your apps.")

        ConfigSwitch {
            buttonIcon: "check"
            text: Translation.tr("Show the overview")
            checked: Config.options.overview.enable
            onCheckedChanged: Config.options.overview.enable = checked
        }
        ConfigSpinBox {
            enabled: Config.options.overview.enable
            icon: "loupe"
            text: Translation.tr("Size of each workspace (% of the screen)")
            value: Math.round(Config.options.overview.scale * 100)
            from: 5
            to: 50
            stepSize: 1
            onValueChanged: Config.options.overview.scale = value / 100
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.overview.enable
            ConfigSpinBox {
                icon: "table_rows"
                text: Translation.tr("Rows")
                value: Config.options.overview.rows
                from: 1
                to: 10
                stepSize: 1
                onValueChanged: Config.options.overview.rows = value
            }
            ConfigSpinBox {
                icon: "view_column"
                text: Translation.tr("Columns")
                value: Config.options.overview.columns
                from: 1
                to: 10
                stepSize: 1
                onValueChanged: Config.options.overview.columns = value
            }
        }
        ConfigRow {
            enabled: Config.options.overview.enable
            ContentSubsection {
                title: Translation.tr("Numbers run")
                ConfigSelectionArray {
                    currentValue: Config.options.overview.orderRightLeft
                    onSelected: newValue => Config.options.overview.orderRightLeft = newValue
                    options: [
                        { displayName: Translation.tr("Left to right"), icon: "arrow_forward", value: false },
                        { displayName: Translation.tr("Right to left"), icon: "arrow_back", value: true }
                    ]
                }
            }
            ContentSubsection {
                title: Translation.tr("Rows run")
                ConfigSelectionArray {
                    currentValue: Config.options.overview.orderBottomUp
                    onSelected: newValue => Config.options.overview.orderBottomUp = newValue
                    options: [
                        { displayName: Translation.tr("Top down"), icon: "arrow_downward", value: false },
                        { displayName: Translation.tr("Bottom up"), icon: "arrow_upward", value: true }
                    ]
                }
            }
        }
        ConfigSwitch {
            enabled: Config.options.overview.enable
            buttonIcon: "center_focus_strong"
            text: Translation.tr("Centre app icons in their windows")
            checked: Config.options.overview.centerIcons
            onCheckedChanged: Config.options.overview.centerIcons = checked
        }
    }

    ContentSection {
        icon: "keyboard"
        title: Translation.tr("Cheat sheet")
        description: Translation.tr("Super+/ shows every key binding.")

        ContentSubsection {
            title: Translation.tr("Super key shown as")
            ConfigSelectionArray {
                currentValue: Config.options.cheatsheet.superKey
                onSelected: newValue => Config.options.cheatsheet.superKey = newValue
                // Nerd Font symbols
                options: (["󰖳", "", "󰨡", "", "󰌽", "󰣇", "", "", "",
                    "", "", "󱄛", "", "", "", "⌘", "󰀲", "󰟍", ""]).map(icon => ({ displayName: icon, value: icon }))
            }
        }
        ConfigSwitch {
            buttonIcon: "keyboard_command_key"
            text: Translation.tr("Symbols for Ctrl, Alt and Shift")
            subtext: "󰘴 Ctrl   󰘵 Alt   󰘶 Shift"
            checked: Config.options.cheatsheet.useMacSymbol
            onCheckedChanged: Config.options.cheatsheet.useMacSymbol = checked
        }
        ConfigSwitch {
            buttonIcon: "function"
            text: Translation.tr("Symbols for F keys")
            subtext: "󱊫 F1   󱊶 F12"
            checked: Config.options.cheatsheet.useFnSymbol
            onCheckedChanged: Config.options.cheatsheet.useFnSymbol = checked
        }
        ConfigSwitch {
            buttonIcon: "mouse"
            text: Translation.tr("Symbols for mouse buttons and scrolling")
            checked: Config.options.cheatsheet.useMouseSymbol
            onCheckedChanged: Config.options.cheatsheet.useMouseSymbol = checked
        }
        ConfigSwitch {
            buttonIcon: "highlight_keyboard_focus"
            text: Translation.tr("A keycap for each key")
            subtext: Translation.tr("Ctrl + A as two caps instead of one")
            checked: Config.options.cheatsheet.splitButtons
            onCheckedChanged: Config.options.cheatsheet.splitButtons = checked
        }
        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "format_size"
                text: Translation.tr("Key text size")
                value: Config.options.cheatsheet.fontSize.key
                from: 8
                to: 30
                stepSize: 1
                onValueChanged: Config.options.cheatsheet.fontSize.key = value
            }
            ConfigSpinBox {
                icon: "notes"
                text: Translation.tr("Description size")
                value: Config.options.cheatsheet.fontSize.comment
                from: 8
                to: 30
                stepSize: 1
                onValueChanged: Config.options.cheatsheet.fontSize.comment = value
            }
        }
    }

    component PrefixField: ConfigTextField {
        required property string key
        fieldWidth: 56
        monospace: true
        value: Config.options.search.prefix[key]
        onCommitted: v => Config.options.search.prefix[key] = v.trim()
    }
}
