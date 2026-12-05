import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The launcher (tap Super): your apps, search, the workspace overview above
// them, and the cheat sheet.
ContentPage {
    id: page
    forceWidth: true

    property string addQuery: ""
    readonly property var entries: AppSearch.list.slice().sort((a, b) => a.name.localeCompare(b.name))
    readonly property var pinned: Config.options.launcher.pinnedApps
    readonly property var addable: page.addQuery.trim() === "" ? [] : page.entries
        .filter(e => !page.pinned.includes(e.id))
        .filter(e => `${e.name} ${e.id}`.toLowerCase().includes(page.addQuery.trim().toLowerCase()))
        .slice(0, 12)

    function entryFor(id) {
        return page.entries.find(e => e.id === id);
    }
    function move(from, to) {
        const list = Array.from(page.pinned);
        if (to < 0 || to >= list.length) return;
        const [item] = list.splice(from, 1);
        list.splice(to, 0, item);
        Config.options.launcher.pinnedApps = list;
    }

    ContentSection {
        icon: "apps"
        title: Translation.tr("Your apps")
        description: Translation.tr("The grid under the overview when you tap Super. In the grid itself you can also drag a tile to move it, right click to remove, and + to add.")

        Repeater {
            model: page.pinned
            delegate: RowLayout {
                id: appRow
                required property string modelData
                required property int index
                readonly property var entry: page.entryFor(modelData)
                Layout.fillWidth: true
                Layout.preferredWidth: parent?.width ?? 0
                Layout.leftMargin: 8
                Layout.rightMargin: 4
                Layout.minimumHeight: 42
                spacing: 12
                IconImage {
                    implicitSize: 28
                    source: Quickshell.iconPath(AppSearch.guessIcon(appRow.entry?.icon || appRow.modelData), "application-x-executable")
                }
                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    StyledText {
                        Layout.fillWidth: true
                        text: appRow.entry?.name ?? appRow.modelData
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer1
                    }
                    StyledText {
                        visible: !appRow.entry
                        text: Translation.tr("Not installed right now, so it is not shown")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                }
                IconButton {
                    symbol: "arrow_upward"
                    enabled: appRow.index > 0
                    tip: Translation.tr("Move up")
                    onClicked: page.move(appRow.index, appRow.index - 1)
                }
                IconButton {
                    symbol: "arrow_downward"
                    enabled: appRow.index < page.pinned.length - 1
                    tip: Translation.tr("Move down")
                    onClicked: page.move(appRow.index, appRow.index + 1)
                }
                IconButton {
                    symbol: "close"
                    tip: Translation.tr("Remove")
                    onClicked: Config.options.launcher.pinnedApps = page.pinned.filter(x => x !== appRow.modelData)
                }
            }
        }
        StyledText {
            visible: page.pinned.length === 0
            Layout.margins: 8
            text: Translation.tr("No apps yet. Add some below.")
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        ConfigTextField {
            icon: "add"
            text: Translation.tr("Add an app")
            placeholder: Translation.tr("Type a name, then click it below")
            fieldWidth: 260
            value: ""
            onTyped: v => page.addQuery = v
        }
        Flow {
            visible: page.addable.length > 0
            Layout.fillWidth: true
            Layout.leftMargin: 8
            Layout.bottomMargin: 6
            spacing: 6
            Repeater {
                model: page.addable
                delegate: RippleButton {
                    id: addChip
                    required property var modelData
                    implicitHeight: 34
                    implicitWidth: chipRow.implicitWidth + 24
                    buttonRadius: 17
                    colBackground: Appearance.colors.colLayer2
                    onClicked: Config.options.launcher.pinnedApps = page.pinned.concat([addChip.modelData.id])
                    contentItem: RowLayout {
                        id: chipRow
                        spacing: 6
                        IconImage {
                            implicitSize: 20
                            source: Quickshell.iconPath(AppSearch.guessIcon(addChip.modelData.icon || addChip.modelData.id), "application-x-executable")
                        }
                        StyledText {
                            text: addChip.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer2
                        }
                    }
                }
            }
        }
    }

    ContentSection {
        icon: "search"
        title: Translation.tr("Search")
        description: Translation.tr("Start typing in the launcher. A symbol in front picks what to search.")

        ConfigSwitch {
            buttonIcon: "spellcheck"
            text: Translation.tr("Forgive typos")
            subtext: Translation.tr("Scores by how many letters differ. Better with typos, worse with short names like GIMP.")
            checked: Config.options.search.sloppy
            onCheckedChanged: Config.options.search.sloppy = checked
        }
        ConfigSwitch {
            buttonIcon: "bolt"
            text: Translation.tr("Offer actions without their symbol")
            subtext: Translation.tr("Math answers and commands show among the apps too")
            checked: Config.options.search.prefix.showDefaultActionsWithoutPrefix
            onCheckedChanged: Config.options.search.prefix.showDefaultActionsWithoutPrefix = checked
        }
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
        ConfigTextField {
            icon: "image_search"
            text: Translation.tr("Image search address")
            subtext: Translation.tr("Used by the screen region search (Google Lens)")
            stacked: true
            monospace: true
            value: Config.options.search.imageSearch.imageSearchEngineBaseUrl
            onCommitted: v => Config.options.search.imageSearch.imageSearchEngineBaseUrl = v.trim()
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

    component IconButton: RippleButton {
        id: iconButton
        property string symbol
        property string tip
        implicitWidth: 32
        implicitHeight: 32
        buttonRadius: 16
        contentItem: MaterialSymbol {
            anchors.centerIn: parent
            horizontalAlignment: Text.AlignHCenter
            text: iconButton.symbol
            iconSize: 18
            color: Appearance.colors.colOnLayer1
        }
        StyledToolTip { text: iconButton.tip }
    }
}
