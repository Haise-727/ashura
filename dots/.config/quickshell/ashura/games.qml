//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.gameLibrary

// Ashura Games: the window of gamepit, the game library. A sidebar of
// filters, the covers, and the chosen game with its options.
ApplicationWindow {
    id: root
    title: "Games"
    visible: true
    onClosing: Qt.quit()
    minimumWidth: 940
    minimumHeight: 560
    width: 1200
    height: 780
    color: Appearance.m3colors.m3background

    property string filter: "all"
    property bool adding: false
    property string search: ""
    property string selected: ""
    property string order: "recent"

    readonly property var filters: [
        { key: "all", icon: "apps", name: Translation.tr("All games") },
        { key: "favourite", icon: "favorite", name: Translation.tr("Favourites") },
        { key: "played", icon: "history", name: Translation.tr("Played") },
        { key: "exe", icon: "deployed_code", name: "EXE" },
        { key: "steam", icon: "cloud", name: "Steam" }
    ]
    function matches(game, key) {
        return key === "favourite" ? game.favourite : key === "played" ? game.last > 0
            : key === "exe" ? !game.steam : key === "steam" ? !!game.steam : true;
    }
    readonly property var shown: {
        const list = library.games.filter(g => matches(g, filter) && g.name.toLowerCase().includes(search.toLowerCase()));
        if (order === "name") list.sort((a, b) => a.name.localeCompare(b.name));
        else if (order === "time") list.sort((a, b) => b.seconds - a.seconds);
        return list; // gamepit sends them most recently played first
    }
    readonly property var current: shown.find(g => g.id === selected) ?? shown[0] ?? null

    Component.onCompleted: MaterialThemeLoader.reapplyTheme()

    GameData { id: library }

    Shortcut { sequence: "Ctrl+W"; onActivated: root.close() }
    Shortcut { sequence: "Ctrl+F"; onActivated: searchField.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+N"; onActivated: root.adding = true }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (root.adding) root.adding = false;
            else searchField.text = "";
            searchField.forceActiveFocus();
        }
    }

    component NavButton: RippleButton {
        id: nav
        property string glyph
        property string label
        property string count
        Layout.fillWidth: true
        implicitHeight: 40
        buttonRadius: Appearance.rounding.small
        colBackground: "transparent"
        colBackgroundHover: Appearance.colors.colLayer1Hover
        colBackgroundToggled: Appearance.colors.colSecondaryContainer
        colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
        contentItem: RowLayout {
            spacing: 12
            MaterialSymbol {
                Layout.leftMargin: 6
                text: nav.glyph
                iconSize: 20
                fill: nav.toggled ? 1 : 0
                color: nav.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                text: nav.label
                color: nav.toggled ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.rightMargin: 6
                text: nav.count
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }
    component ActionButton: RippleButtonWithIcon {
        Layout.fillWidth: true
        implicitHeight: 36
        materialIconFill: false
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 8

        // ---------------- filters
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: 200
            radius: Appearance.rounding.normal
            color: Appearance.m3colors.m3surfaceContainerLow
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 4
                StyledText {
                    Layout.margins: 8
                    text: Translation.tr("Games")
                    font { family: Appearance.font.family.title; pixelSize: Appearance.font.pixelSize.title }
                    color: Appearance.colors.colOnLayer0
                }
                Repeater {
                    model: root.filters
                    delegate: NavButton {
                        required property var modelData
                        glyph: modelData.icon
                        label: modelData.name
                        count: library.games.filter(g => root.matches(g, modelData.key)).length
                        toggled: !root.adding && root.filter === modelData.key
                        onClicked: { root.filter = modelData.key; root.adding = false; }
                    }
                }
                Item { Layout.fillHeight: true }
                NavButton {
                    visible: library.hasSteam
                    glyph: "open_in_new"
                    label: Translation.tr("Open Steam")
                    onClicked: library.run(["steam"])
                }
                NavButton {
                    glyph: "add"
                    label: Translation.tr("Add games")
                    toggled: root.adding
                    onClicked: root.adding = true
                }
            }
        }

        // ---------------- covers, or what can be added
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 8

            RowLayout {
                Layout.fillWidth: true
                Layout.preferredHeight: 40
                spacing: 8
                ToolbarTextField {
                    id: searchField
                    Layout.fillWidth: true
                    Layout.fillHeight: false
                    implicitHeight: 40
                    focus: true
                    placeholderText: Translation.tr("Search")
                    onTextChanged: root.search = text
                    Component.onCompleted: forceActiveFocus()
                    Keys.onPressed: event => {
                        const step = event.key === Qt.Key_Down ? grid.columns : event.key === Qt.Key_Up ? -grid.columns
                            : event.key === Qt.Key_Right ? 1 : event.key === Qt.Key_Left ? -1 : 0;
                        if (root.adding) return;
                        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) library.play(root.current);
                        else if (step) {
                            const at = root.shown.findIndex(g => g.id === root.current?.id) + step;
                            if (at >= 0 && at < root.shown.length) {
                                root.selected = root.shown[at].id;
                                grid.positionViewAtIndex(at, GridView.Contain);
                            }
                        } else return;
                        event.accepted = true;
                    }
                }
                StyledComboBox {
                    Layout.fillWidth: false
                    implicitWidth: 180
                    visible: !root.adding
                    textRole: "name"
                    model: [{ name: Translation.tr("Recent first"), key: "recent" },
                            { name: Translation.tr("By name"), key: "name" },
                            { name: Translation.tr("Most played"), key: "time" }]
                    onActivated: index => root.order = model[index].key
                }
            }

            Item {
                visible: !root.adding
                Layout.fillWidth: true
                Layout.fillHeight: true
                GridView {
                    id: grid
                    anchors.fill: parent
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    readonly property int columns: Math.max(1, Math.floor(width / 180))
                    cellWidth: Math.floor(width / columns)
                    cellHeight: (cellWidth - 14) * 1.5 + 14
                    model: root.shown
                    delegate: Item {
                        id: cell
                        required property var modelData
                        width: grid.cellWidth
                        height: grid.cellHeight
                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 2
                            radius: Appearance.rounding.normal
                            color: "transparent"
                            border.width: root.current?.id === cell.modelData.id ? 3 : 0
                            border.color: Appearance.colors.colPrimary
                        }
                        GameCover {
                            anchors.fill: parent
                            anchors.margins: 7
                            game: cell.modelData
                            Rectangle {
                                visible: library.status(cell.modelData) !== ""
                                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                height: 28
                                color: cell.modelData.missing ? Appearance.colors.colError : Appearance.colors.colPrimary
                                StyledText {
                                    anchors.centerIn: parent
                                    width: parent.width - 8
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: library.status(cell.modelData)
                                    color: cell.modelData.missing ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: { root.selected = cell.modelData.id; searchField.forceActiveFocus(); }
                            onDoubleClicked: library.play(cell.modelData)
                        }
                    }
                }
                StyledText {
                    anchors.centerIn: parent
                    visible: root.shown.length === 0
                    color: Appearance.colors.colSubtext
                    text: !library.installed ? Translation.tr("gamepit is not installed")
                        : library.games.length === 0 ? Translation.tr("No games yet. Press Add games.")
                        : Translation.tr("Nothing here")
                }
            }

            ColumnLayout {
                visible: root.adding
                Layout.fillWidth: true
                Layout.fillHeight: true
                spacing: 8
                RowLayout {
                    spacing: 8
                    RippleButtonWithIcon {
                        implicitHeight: 38
                        materialIcon: "folder_open"
                        mainText: Translation.tr("Browse for a .exe")
                        onClicked: library.run(["browse"])
                    }
                    RippleButtonWithIcon {
                        implicitHeight: 38
                        materialIcon: "create_new_folder"
                        mainText: Translation.tr("Add a folder of games")
                        onClicked: library.run(["folder", "pick"])
                    }
                }
                Repeater {
                    model: library.folders
                    delegate: RowLayout {
                        id: folderRow
                        required property string modelData
                        Layout.fillWidth: true
                        MaterialSymbol { text: "folder"; iconSize: 18; color: Appearance.colors.colSubtext }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            text: folderRow.modelData
                            color: Appearance.colors.colSubtext
                        }
                        RippleButtonWithIcon {
                            materialIcon: "close"
                            mainText: Translation.tr("Stop looking here")
                            onClicked: library.run(["folder", "remove", folderRow.modelData])
                        }
                    }
                }
                StyledText {
                    Layout.topMargin: 8
                    text: Translation.tr("Found on this computer")
                    color: Appearance.colors.colOnLayer0
                }
                StyledListView {
                    id: foundList
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 4
                    model: library.found.filter(c => c.name.toLowerCase().includes(root.search.toLowerCase()))
                    delegate: Rectangle {
                        id: entry
                        required property var modelData
                        width: foundList.width
                        height: 50
                        radius: Appearance.rounding.small
                        color: Appearance.colors.colLayer1
                        RowLayout {
                            anchors.fill: parent
                            anchors.leftMargin: 14
                            anchors.rightMargin: 8
                            spacing: 12
                            StyledText {
                                Layout.fillWidth: true
                                elide: Text.ElideRight
                                text: entry.modelData.name
                                color: Appearance.colors.colOnLayer1
                            }
                            StyledText {
                                text: entry.modelData.steam ? "Steam" : "EXE"
                                color: Appearance.colors.colSubtext
                            }
                            RippleButtonWithIcon {
                                materialIcon: "add"
                                mainText: Translation.tr("Add")
                                onClicked: library.run(["add", entry.modelData.id])
                            }
                        }
                    }
                }
            }
        }

        // ---------------- the chosen game
        Rectangle {
            id: detail
            visible: !root.adding && root.current !== null
            Layout.fillHeight: true
            Layout.preferredWidth: 300
            radius: Appearance.rounding.normal
            color: Appearance.m3colors.m3surfaceContainerLow

            readonly property var game: root.current
            readonly property bool windows: !!game && !game.steam
            readonly property string gameId: game?.id ?? ""
            property bool renaming: false
            property bool sure: false
            onGameIdChanged: {
                renaming = false;
                sure = false;
                argsField.text = game?.args ?? "";
            }
            function toggle(key) { library.run(["set", gameId, key, String(!game[key])]); }

            StyledFlickable {
                anchors.fill: parent
                anchors.margins: 12
                clip: true
                contentHeight: column.implicitHeight

                ColumnLayout {
                    id: column
                    width: parent.width
                    spacing: 6

                    GameCover {
                        Layout.alignment: Qt.AlignHCenter
                        Layout.preferredWidth: 150
                        Layout.preferredHeight: 225
                        game: detail.game
                    }
                    RowLayout {
                        Layout.fillWidth: true
                        visible: !detail.renaming
                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            text: detail.game?.name ?? ""
                            font.pixelSize: Appearance.font.pixelSize.larger
                            color: Appearance.colors.colOnLayer0
                        }
                        RippleButton {
                            implicitWidth: 36
                            implicitHeight: 36
                            buttonRadius: Appearance.rounding.full
                            onClicked: detail.toggle("favourite")
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: "favorite"
                                fill: detail.game?.favourite ? 1 : 0
                                iconSize: 20
                                color: detail.game?.favourite ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                            }
                        }
                    }
                    MaterialTextField {
                        id: nameField
                        visible: detail.renaming
                        Layout.fillWidth: true
                        onAccepted: {
                            if (text.trim()) library.run(["rename", detail.gameId, text.trim()]);
                            detail.renaming = false;
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        wrapMode: Text.Wrap
                        color: Appearance.colors.colSubtext
                        text: !detail.windows ? Translation.tr("Steam game")
                            : library.playTime(detail.game?.seconds ?? 0)
                                + (detail.game?.last > 0 ? "\n" + Translation.tr("Last started %1").arg(new Date(detail.game.last * 1000).toLocaleDateString()) : "")
                    }
                    RippleButton {
                        Layout.fillWidth: true
                        implicitHeight: 46
                        enabled: !!detail.game && !detail.game.missing
                        colBackground: detail.game?.running ? Appearance.colors.colSecondaryContainer : Appearance.colors.colPrimary
                        colBackgroundHover: detail.game?.running ? Appearance.colors.colSecondaryContainerHover : Appearance.colors.colPrimaryHover
                        buttonRadius: Appearance.rounding.full
                        onClicked: detail.game.running ? library.run(["stop", detail.gameId]) : library.play(detail.game)
                        contentItem: StyledText {
                            horizontalAlignment: Text.AlignHCenter
                            font.pixelSize: Appearance.font.pixelSize.larger
                            color: detail.game?.running ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnPrimary
                            text: detail.game?.running ? Translation.tr("Stop") : Translation.tr("Play")
                        }
                    }
                    StyledText {
                        visible: !!detail.game && library.status(detail.game) !== ""
                        Layout.alignment: Qt.AlignHCenter
                        color: Appearance.colors.colSubtext
                        text: detail.game ? library.status(detail.game) : ""
                    }

                    // options for games gamepit starts itself
                    ColumnLayout {
                        visible: detail.windows
                        Layout.fillWidth: true
                        Layout.topMargin: 6
                        spacing: 4
                        ConfigSwitch {
                            buttonIcon: "speed"
                            font.family: Appearance.font.family.main
                            text: Translation.tr("Performance overlay")
                            checked: detail.game?.hud ?? false
                            onClicked: detail.toggle("hud")
                        }
                        ConfigSwitch {
                            buttonIcon: "shield"
                            font.family: Appearance.font.family.main
                            text: Translation.tr("Sandbox")
                            checked: detail.game?.sandbox ?? true
                            onClicked: detail.toggle("sandbox")
                        }
                        StyledComboBox {
                            model: [Translation.tr("Newest GE-Proton")].concat(library.protons)
                            currentIndex: library.protons.indexOf(detail.game?.proton ?? "") + 1
                            onActivated: index => library.run(["set", detail.gameId, "proton", index ? library.protons[index - 1] : ""])
                        }
                        MaterialTextField {
                            id: argsField
                            Layout.fillWidth: true
                            placeholderText: Translation.tr("Launch options, Enter to save")
                            onAccepted: library.run(["set", detail.gameId, "args", text])
                        }
                    }

                    ActionButton {
                        Layout.topMargin: 6
                        materialIcon: "image"
                        mainText: Translation.tr("Change cover")
                        onClicked: library.run(["cover", detail.gameId])
                    }
                    ActionButton {
                        materialIcon: "edit"
                        mainText: Translation.tr("Rename")
                        onClicked: {
                            nameField.text = detail.game.name;
                            detail.renaming = true;
                            nameField.forceActiveFocus();
                        }
                    }
                    ActionButton {
                        visible: detail.windows
                        materialIcon: "terminal"
                        mainText: Translation.tr("Change its .exe")
                        onClicked: library.run(["set", detail.gameId, "exe"])
                    }
                    ActionButton {
                        visible: detail.windows
                        materialIcon: "folder_open"
                        mainText: Translation.tr("Open its folder")
                        onClicked: Quickshell.execDetached(["xdg-open", detail.game.folder])
                    }
                    ActionButton {
                        visible: detail.windows
                        materialIcon: "download"
                        mainText: Translation.tr("Bring saves from Windows")
                        onClicked: library.run(["import", detail.gameId])
                    }
                    ActionButton {
                        visible: !!detail.game?.log
                        materialIcon: "description"
                        mainText: Translation.tr("Open the last log")
                        onClicked: Quickshell.execDetached(["xdg-open", detail.game.log])
                    }
                    ActionButton {
                        materialIcon: "delete"
                        mainText: detail.sure ? Translation.tr("Press again to remove") : Translation.tr("Remove from library")
                        onClicked: {
                            if (!detail.sure) { detail.sure = true; return; }
                            library.run(["remove", detail.gameId]);
                            detail.sure = false;
                        }
                    }
                }
            }
        }
    }
}
