//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Qt5Compat.GraphicalEffects
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.gameLibrary

// Ashura Games: the window of gamepit, the game library. Filters on the left,
// the chosen game's banner across the top and the covers under it.
ApplicationWindow {
    id: root
    title: "Games"
    visible: true
    onClosing: Qt.quit()
    minimumWidth: 940
    minimumHeight: 600
    width: 1200
    height: 800
    color: Appearance.m3colors.m3background

    property string page: "library" // library, add or space
    property bool options: false
    property bool trophies: false // the achievements drawer
    property bool couch: false
    property string filter: "all"
    property string search: ""
    property string selected: ""
    property string order: "recent"

    readonly property var filters: [
        { key: "all", icon: "apps", name: Translation.tr("All games") },
        { key: "favourite", icon: "favorite", name: Translation.tr("Favourites") },
        { key: "played", icon: "history", name: Translation.tr("Played") },
        { key: "exe", icon: "deployed_code", name: "EXE" },
        { key: "steam", icon: "cloud", name: "Steam" },
        { key: "hidden", icon: "visibility_off", name: Translation.tr("Hidden") }
    ].filter(f => f.key !== "hidden" || root.filter === "hidden" || shelf.games.some(g => g.hidden))
    function matches(game, key) {
        if (key === "hidden") return game.hidden;
        if (game.hidden) return false;
        return key === "favourite" ? game.favourite : key === "played" ? game.last > 0
            : key === "exe" ? !game.steam : key === "steam" ? !!game.steam : true;
    }
    readonly property var shown: {
        const list = shelf.games.filter(g => matches(g, filter) && g.name.toLowerCase().includes(search.toLowerCase()));
        if (order === "name") list.sort((a, b) => a.name.localeCompare(b.name));
        else if (order === "time") list.sort((a, b) => b.seconds - a.seconds);
        return list; // gamepit sends them most recently played first
    }
    readonly property var current: shown.find(g => g.id === selected) ?? shown[0] ?? null
    onCurrentChanged: {
        if (!current) options = false;
        if (!current?.achievements) trophies = false;
    }

    onCouchChanged: {
        visibility = couch ? Window.FullScreen : Window.Windowed;
        if (couch) { options = trophies = false; couchView.forceActiveFocus(); }
        else searchField.forceActiveFocus();
    }

    function open(which) {
        options = trophies = false;
        page = which;
    }
    // The two drawers share one side, so opening one puts the other away.
    function showOptions() {
        trophies = false;
        options = !options;
    }
    function showTrophies() {
        if (page !== "library" || couch || !current?.achievements) return;
        options = false;
        trophies = !trophies;
    }
    function choose(key) {
        filter = key;
        open("library");
    }
    function cycle(by) {
        const at = filters.findIndex(f => f.key === filter);
        choose(filters[(at + by + filters.length) % filters.length].key);
    }
    function step(by) {
        const at = shown.findIndex(g => g.id === current?.id) + by;
        if (at < 0 || at >= shown.length) return;
        selected = shown[at].id;
        grid.reveal(selected);
    }
    // One word from the controller, or from a key in couch mode.
    function act(word) {
        if (shareBox.shown) {
            if (word === "back") shareBox.close();
            return;
        }
        if (word === "back") back();
        else if (word === "menu") { if (couch || current) { open("library"); couch = !couch; } }
        else if (word === "previous") cycle(-1);
        else if (word === "next") cycle(1);
        else if (page !== "library") return;
        else if (trophies && (word === "up" || word === "down")) trophyList.scroll(word === "up" ? -160 : 160);
        else if (word === "left") step(-1);
        else if (word === "right") step(1);
        else if (word === "up" && !couch) step(-grid.columns);
        else if (word === "down" && !couch) step(grid.columns);
        else if (word === "accept") shelf.play(current);
        else if (word === "favourite" && current)
            shelf.change(["set", current.id, "favourite", String(!current.favourite)]);
        else if (word === "options" && !couch && current) showOptions();
    }
    function back() {
        if (shareBox.shown) shareBox.close();
        else if (couch) couch = false;
        else if (options) options = false;
        else if (trophies) trophies = false;
        else if (page !== "library") page = "library";
        else searchField.text = "";
        if (!couch) searchField.forceActiveFocus();
    }

    Component.onCompleted: MaterialThemeLoader.reapplyTheme()

    GameData { id: shelf }
    Process { // a controller, only while this window has the focus
        running: root.active
        command: ["gamepit", "pad"]
        stdout: SplitParser { onRead: word => root.act(word) }
    }

    Shortcut { sequence: "Ctrl+W"; onActivated: root.close() }
    Shortcut { sequence: "Ctrl+F"; onActivated: { root.open("library"); searchField.forceActiveFocus(); } }
    Shortcut { sequence: "Ctrl+N"; onActivated: root.open("add") }
    Shortcut { sequence: "Ctrl+O"; onActivated: root.act("options") }
    Shortcut { sequence: "Ctrl+T"; onActivated: root.showTrophies() }
    Shortcut { sequence: "F11"; onActivated: root.act("menu") }
    Shortcut { sequence: "Escape"; onActivated: root.back() }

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
                elide: Text.ElideRight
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
    // A page fades and rises into place.
    component Page: Item {
        id: sheet
        property bool shown
        anchors.fill: parent
        opacity: shown ? 1 : 0
        visible: opacity > 0
        enabled: shown
        Behavior on opacity { NumberAnimation { duration: 180 } }
        transform: Translate { y: (1 - sheet.opacity) * 14 }
    }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 8
        visible: !root.couch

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
                        count: shelf.games.filter(g => root.matches(g, modelData.key)).length
                        toggled: root.page === "library" && root.filter === modelData.key
                        onClicked: root.choose(modelData.key)
                    }
                }
                Item { Layout.fillHeight: true }
                NavButton {
                    glyph: "add"
                    label: Translation.tr("Add games")
                    count: shelf.installs.length || ""
                    toggled: root.page === "add"
                    onClicked: root.open("add")
                }
                NavButton {
                    glyph: "hard_drive"
                    label: Translation.tr("Space")
                    toggled: root.page === "space"
                    onClicked: root.open("space")
                }
                NavButton {
                    glyph: "tv"
                    label: Translation.tr("Couch mode")
                    enabled: shelf.games.length > 0
                    onClicked: { root.open("library"); root.couch = true; }
                }
                NavButton {
                    visible: shelf.hasSteam
                    glyph: "open_in_new"
                    label: Translation.tr("Open Steam")
                    onClicked: shelf.run(["steam"])
                }
            }
        }

        // ---------------- the page
        Item {
            id: content
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true

            Page {
                shown: root.page === "library"

                ColumnLayout {
                    anchors.fill: parent
                    spacing: 8

                    Item {
                        id: banner
                        visible: shelf.games.length > 0
                        Layout.fillWidth: true
                        Layout.preferredHeight: Math.max(280, Math.min(content.height * 0.45, 440))

                        Item {
                            anchors.fill: parent
                            layer.enabled: true
                            layer.effect: OpacityMask {
                                maskSource: Rectangle {
                                    width: banner.width
                                    height: banner.height
                                    radius: Appearance.rounding.normal
                                }
                            }
                            GameBackdrop {
                                anchors.fill: parent
                                game: root.current
                                shade: Appearance.m3colors.m3background
                            }
                        }
                        GameHero {
                            anchors.fill: parent
                            library: shelf
                            game: root.current
                            onOptionsRequested: root.showOptions()
                            onAchievementsRequested: root.showTrophies()
                        }
                    }
                    GameGrid {
                        id: grid
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        library: shelf
                        shown: root.shown
                        selected: root.current?.id ?? ""
                        onPicked: id => { root.selected = id; searchField.forceActiveFocus(); }
                        onActivated: game => shelf.play(game)

                        StyledText {
                            anchors.centerIn: parent
                            visible: shelf.games.length > 0 && root.shown.length === 0
                            color: Appearance.colors.colSubtext
                            text: Translation.tr("Nothing here")
                        }
                    }
                }
                // search and order, over the banner
                RowLayout {
                    anchors { right: parent.right; top: parent.top; margins: 12 }
                    visible: shelf.games.length > 0
                    spacing: 8
                    ToolbarTextField {
                        id: searchField
                        Layout.fillHeight: false
                        implicitWidth: 220
                        implicitHeight: 40
                        focus: true
                        placeholderText: Translation.tr("Search")
                        colBackground: Appearance.m3colors.m3surfaceContainer
                        onTextChanged: root.search = text
                        Component.onCompleted: forceActiveFocus()
                        Keys.onPressed: event => {
                            const word = { [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Left]: "left",
                                           [Qt.Key_Right]: "right", [Qt.Key_Return]: "accept",
                                           [Qt.Key_Enter]: "accept" }[event.key];
                            // left and right move the caret once something is typed
                            if (!word || (text !== "" && (word === "left" || word === "right"))) return;
                            root.act(word);
                            event.accepted = true;
                        }
                    }
                    StyledComboBox {
                        Layout.fillWidth: false
                        implicitWidth: 170
                        textRole: "name"
                        model: [{ name: Translation.tr("Recent first"), key: "recent" },
                                { name: Translation.tr("By name"), key: "name" },
                                { name: Translation.tr("Most played"), key: "time" }]
                        onActivated: index => root.order = model[index].key
                    }
                }
                ColumnLayout { // nothing in the library yet
                    anchors.centerIn: parent
                    visible: shelf.games.length === 0 && (shelf.loaded || !shelf.installed)
                    spacing: 10
                    MaterialSymbol {
                        Layout.alignment: Qt.AlignHCenter
                        text: "sports_esports"
                        iconSize: 56
                        color: Appearance.colors.colSubtext
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        color: Appearance.colors.colSubtext
                        text: shelf.installed ? Translation.tr("No games yet") : Translation.tr("gamepit is not installed")
                    }
                    RippleButtonWithIcon {
                        Layout.alignment: Qt.AlignHCenter
                        visible: shelf.installed
                        implicitHeight: 40
                        materialIcon: "add"
                        mainText: Translation.tr("Add games")
                        onClicked: root.open("add")
                    }
                }
            }

            Page {
                shown: root.page === "add"
                GameAdd { anchors.fill: parent; library: shelf; active: root.page === "add" }
            }
            Page {
                shown: root.page === "space"
                GameSpace { anchors.fill: parent; library: shelf; active: root.page === "space" }
            }

            // ---------------- the drawers: options and achievements
            Rectangle {
                anchors.fill: parent
                radius: Appearance.rounding.normal
                color: Qt.rgba(0, 0, 0, 0.4)
                opacity: root.options || root.trophies ? 1 : 0
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: 200 } }
                MouseArea { anchors.fill: parent; onClicked: root.back() }
            }
            GameOptions {
                width: 340
                height: parent.height
                x: root.options ? parent.width - width : parent.width + 8
                visible: x < parent.width
                Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                library: shelf
                game: root.current
                onClosed: { root.options = false; searchField.forceActiveFocus(); }
                onShareRequested: shareBox.open(root.current)
            }
            GameAchievements {
                id: trophyList
                width: 340
                height: parent.height
                x: root.trophies ? parent.width - width : parent.width + 8
                visible: x < parent.width
                Behavior on x { NumberAnimation { duration: 260; easing.type: Easing.OutCubic } }
                library: shelf
                game: root.current
                shown: root.trophies
                onClosed: { root.trophies = false; searchField.forceActiveFocus(); }
            }
        }
    }

    GameCouch {
        id: couchView
        anchors.fill: parent
        opacity: root.couch ? 1 : 0
        visible: opacity > 0
        enabled: root.couch
        Behavior on opacity { NumberAnimation { duration: 220 } }
        library: shelf
        games: root.shown
        game: root.current
        filterName: root.filters.find(f => f.key === root.filter)?.name ?? ""
        onPicked: id => root.selected = id
        Keys.onPressed: event => {
            const word = { [Qt.Key_Up]: "up", [Qt.Key_Down]: "down", [Qt.Key_Left]: "left",
                           [Qt.Key_Right]: "right", [Qt.Key_Return]: "accept", [Qt.Key_Enter]: "accept",
                           [Qt.Key_F]: "favourite", [Qt.Key_PageUp]: "previous", [Qt.Key_PageDown]: "next" }[event.key];
            if (!word) return;
            root.act(word);
            event.accepted = true;
        }
    }

    GameShare {
        id: shareBox
        anchors.fill: parent
        library: shelf
    }
}
