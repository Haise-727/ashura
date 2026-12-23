pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// The window of gamepit, the game library. Everything it shows and does goes
// through the `gamepit` command; without it the window only says so.
Scope {
    id: root
    property bool open: false
    property bool adding: false
    property var games: []
    property var found: []
    property var folders: []
    property bool installed: true
    property string selected: ""
    property string search: ""
    property string seen: ""

    readonly property var shown: games.filter(g => g.name.toLowerCase().includes(search.toLowerCase()))
    readonly property var current: shown.find(g => g.id === selected) ?? shown[0] ?? null

    function refresh() { reader.running = true; }
    function show() { root.adding = false; root.search = ""; root.open = true; root.refresh(); }
    function run(args) {
        Quickshell.execDetached(["gamepit"].concat(args));
        later.restart();
    }
    // A file window would open under the library, so step aside until it closes.
    function ask(args) {
        if (dialog.running) return;
        root.open = false;
        dialog.command = ["gamepit"].concat(args);
        dialog.running = true;
    }
    function play(game) {
        if (!game || game.running || game.missing) return;
        root.run(["run", game.id]);
        root.open = false;
    }
    function playTime(seconds) {
        if (seconds < 60) return Translation.tr("Not played here yet");
        const minutes = Math.floor(seconds / 60);
        return minutes < 60 ? Translation.tr("%1 minutes played").arg(minutes)
            : Translation.tr("%1 hours played").arg((minutes / 60).toFixed(1));
    }

    Process {
        id: reader
        command: ["gamepit", "library"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (text === root.seen) return; // same as before: leave the covers alone
                try {
                    const data = JSON.parse(text);
                    root.seen = text;
                    root.games = data.games;
                    root.found = data.candidates;
                    root.folders = data.folders;
                } catch (e) {
                    console.warn("[GameLibrary] could not read the library:", e);
                }
            }
        }
        onExited: code => root.installed = code === 0
    }
    Process {
        id: dialog
        onExited: { root.open = true; root.refresh(); }
    }
    Timer { id: later; interval: 700; onTriggered: root.refresh() }
    Timer { interval: 4000; repeat: true; running: root.open; onTriggered: root.refresh() }

    component ActionButton: RippleButtonWithIcon {
        Layout.fillWidth: true
        implicitHeight: 38
        materialIconFill: false
    }

    Loader {
        active: root.open

        sourceComponent: PanelWindow {
            id: window
            anchors { top: true; bottom: true; left: true; right: true }
            exclusiveZone: 0
            color: "transparent"
            WlrLayershell.namespace: "quickshell:gameLibrary"
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.OnDemand
            mask: Region { item: card }

            Component.onCompleted: GlobalFocusGrab.addDismissable(window)
            Component.onDestruction: GlobalFocusGrab.removeDismissable(window)
            Connections {
                target: GlobalFocusGrab
                function onDismissed() { root.open = false; }
            }

            StyledRectangularShadow { target: card }
            Rectangle {
                id: card
                anchors.centerIn: parent
                width: Math.min(1120, window.width - 80)
                height: Math.min(720, window.height - 80)
                color: Appearance.colors.colLayer0
                border.width: 1
                border.color: Appearance.colors.colLayer0Border
                radius: Appearance.rounding.windowRounding

                ColumnLayout {
                    anchors.fill: parent
                    anchors.margins: 18
                    spacing: 14

                    RowLayout {
                        Layout.fillWidth: true
                        spacing: 10
                        StyledText {
                            text: root.adding ? Translation.tr("Add a game") : Translation.tr("Games")
                            font.pixelSize: Appearance.font.pixelSize.title
                            color: Appearance.colors.colOnLayer0
                        }
                        Item { Layout.fillWidth: true }
                        ToolbarTextField {
                            id: field
                            Layout.fillHeight: false
                            implicitWidth: 260
                            implicitHeight: 38
                            placeholderText: root.adding ? Translation.tr("Search") : Translation.tr("Search, Enter to play")
                            onTextChanged: root.search = text
                            Component.onCompleted: forceActiveFocus()
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_Escape) {
                                    if (root.adding) root.adding = false;
                                    else root.open = false;
                                } else if (root.adding) {
                                    return;
                                } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                                    root.play(root.current);
                                } else if (event.key === Qt.Key_Down || event.key === Qt.Key_Up
                                           || event.key === Qt.Key_Right || event.key === Qt.Key_Left) {
                                    const down = event.key === Qt.Key_Down, up = event.key === Qt.Key_Up;
                                    const step = down ? grid.columns : up ? -grid.columns : event.key === Qt.Key_Right ? 1 : -1;
                                    const at = root.shown.indexOf(root.current) + step;
                                    if (at >= 0 && at < root.shown.length) {
                                        root.selected = root.shown[at].id;
                                        grid.positionViewAtIndex(at, GridView.Contain);
                                    }
                                } else {
                                    return;
                                }
                                event.accepted = true;
                            }
                        }
                        RippleButtonWithIcon {
                            implicitHeight: 38
                            materialIcon: root.adding ? "arrow_back" : "add"
                            mainText: root.adding ? Translation.tr("Back") : Translation.tr("Add")
                            onClicked: { root.adding = !root.adding; field.forceActiveFocus(); }
                        }
                        RippleButton {
                            implicitWidth: 38
                            implicitHeight: 38
                            buttonRadius: Appearance.rounding.full
                            onClicked: root.open = false
                            contentItem: MaterialSymbol {
                                horizontalAlignment: Text.AlignHCenter
                                text: "close"
                                iconSize: Appearance.font.pixelSize.title
                            }
                        }
                    }

                    // ------------------------------------------------ the games
                    RowLayout {
                        visible: !root.adding
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 16

                        Item {
                            Layout.fillWidth: true
                            Layout.fillHeight: true

                            GridView {
                                id: grid
                                anchors.fill: parent
                                clip: true
                                boundsBehavior: Flickable.StopAtBounds
                                readonly property int columns: Math.max(1, Math.floor(width / 170))
                                cellWidth: Math.floor(width / columns)
                                cellHeight: (cellWidth - 12) * 1.5 + 12
                                model: root.shown

                                delegate: Item {
                                    id: cell
                                    required property var modelData
                                    readonly property bool picked: root.current?.id === modelData.id
                                    width: grid.cellWidth
                                    height: grid.cellHeight

                                    Rectangle {
                                        anchors.fill: parent
                                        anchors.margins: 3
                                        radius: Appearance.rounding.normal
                                        color: "transparent"
                                        border.width: cell.picked ? 3 : 0
                                        border.color: Appearance.colors.colPrimary
                                    }
                                    Rectangle {
                                        id: art
                                        anchors.fill: parent
                                        anchors.margins: 8
                                        radius: Appearance.rounding.small
                                        color: Appearance.colors.colLayer2
                                        layer.enabled: true
                                        layer.effect: OpacityMask {
                                            maskSource: Rectangle { width: art.width; height: art.height; radius: art.radius }
                                        }

                                        ColumnLayout { // shown when there is no picture
                                            anchors.centerIn: parent
                                            width: parent.width - 16
                                            visible: cover.status !== Image.Ready
                                            MaterialSymbol {
                                                Layout.alignment: Qt.AlignHCenter
                                                text: "sports_esports"
                                                iconSize: 40
                                                color: Appearance.colors.colSubtext
                                            }
                                            StyledText {
                                                Layout.fillWidth: true
                                                horizontalAlignment: Text.AlignHCenter
                                                wrapMode: Text.Wrap
                                                maximumLineCount: 4
                                                elide: Text.ElideRight
                                                text: cell.modelData.name
                                                color: Appearance.colors.colOnLayer2
                                            }
                                        }
                                        StyledImage {
                                            id: cover
                                            anchors.fill: parent
                                            cache: false
                                            fillMode: Image.PreserveAspectCrop
                                            source: cell.modelData.cover ? Qt.resolvedUrl(cell.modelData.cover) : ""
                                        }
                                        Rectangle {
                                            visible: cell.modelData.running || cell.modelData.missing
                                            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                                            height: 26
                                            color: cell.modelData.missing ? Appearance.colors.colError : Appearance.colors.colPrimary
                                            StyledText {
                                                anchors.centerIn: parent
                                                text: cell.modelData.missing ? Translation.tr("File not found") : Translation.tr("Running")
                                                color: cell.modelData.missing ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
                                            }
                                        }
                                    }
                                    MouseArea {
                                        anchors.fill: parent
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: { root.selected = cell.modelData.id; field.forceActiveFocus(); }
                                        onDoubleClicked: root.play(cell.modelData)
                                    }
                                }
                            }
                            StyledText {
                                anchors.centerIn: parent
                                visible: root.shown.length === 0
                                color: Appearance.colors.colSubtext
                                text: !root.installed ? Translation.tr("gamepit is not installed")
                                    : root.games.length === 0 ? Translation.tr("No games yet. Press Add.")
                                    : Translation.tr("No game by that name")
                            }
                        }

                        Rectangle { // about the selected game
                            id: detail
                            visible: root.current !== null
                            Layout.fillHeight: true
                            Layout.preferredWidth: 280
                            radius: Appearance.rounding.normal
                            color: Appearance.colors.colLayer1

                            readonly property var game: root.current
                            readonly property bool windows: !!game && !game.steam
                            property bool renaming: false
                            property bool sure: false
                            readonly property string gameId: game?.id ?? ""
                            onGameIdChanged: { renaming = false; sure = false; }

                            ColumnLayout {
                                anchors.fill: parent
                                anchors.margins: 14
                                spacing: 6

                                StyledText {
                                    visible: !detail.renaming
                                    Layout.fillWidth: true
                                    wrapMode: Text.Wrap
                                    text: detail.game?.name ?? ""
                                    font.pixelSize: Appearance.font.pixelSize.larger
                                    color: Appearance.colors.colOnLayer1
                                }
                                MaterialTextField {
                                    id: nameField
                                    visible: detail.renaming
                                    Layout.fillWidth: true
                                    onAccepted: {
                                        if (text.trim()) root.run(["rename", detail.gameId, text.trim()]);
                                        detail.renaming = false;
                                        field.forceActiveFocus();
                                    }
                                    Keys.onEscapePressed: { detail.renaming = false; field.forceActiveFocus(); }
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    color: Appearance.colors.colSubtext
                                    text: detail.windows ? Translation.tr("Windows game, run with Proton") : Translation.tr("Steam game")
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    visible: detail.windows
                                    color: Appearance.colors.colSubtext
                                    text: root.playTime(detail.game?.seconds ?? 0)
                                }
                                StyledText {
                                    Layout.fillWidth: true
                                    visible: (detail.game?.last ?? 0) > 0
                                    color: Appearance.colors.colSubtext
                                    text: Translation.tr("Last started %1").arg(new Date((detail.game?.last ?? 0) * 1000).toLocaleDateString())
                                }

                                RippleButton {
                                    Layout.fillWidth: true
                                    Layout.topMargin: 6
                                    implicitHeight: 46
                                    enabled: !!detail.game && !detail.game.running && !detail.game.missing
                                    colBackground: Appearance.colors.colPrimary
                                    colBackgroundHover: Appearance.colors.colPrimaryHover
                                    colRipple: Appearance.colors.colPrimaryActive
                                    buttonRadius: Appearance.rounding.full
                                    onClicked: root.play(detail.game)
                                    contentItem: StyledText {
                                        horizontalAlignment: Text.AlignHCenter
                                        font.pixelSize: Appearance.font.pixelSize.larger
                                        color: Appearance.colors.colOnPrimary
                                        text: detail.game?.running ? Translation.tr("Running") : Translation.tr("Play")
                                    }
                                }
                                Item { Layout.fillHeight: true }

                                ActionButton {
                                    materialIcon: "image"
                                    mainText: Translation.tr("Change cover")
                                    onClicked: root.ask(["cover", detail.gameId])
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
                                    materialIcon: "folder_open"
                                    mainText: Translation.tr("Open its folder")
                                    onClicked: { Quickshell.execDetached(["xdg-open", detail.game.folder]); root.open = false; }
                                }
                                ActionButton {
                                    visible: detail.windows
                                    materialIcon: "download"
                                    mainText: Translation.tr("Bring saves from Windows")
                                    onClicked: root.run(["import", detail.gameId])
                                }
                                ActionButton {
                                    visible: !!detail.game?.log
                                    materialIcon: "description"
                                    mainText: Translation.tr("Open the last log")
                                    onClicked: { Quickshell.execDetached(["xdg-open", detail.game.log]); root.open = false; }
                                }
                                ActionButton {
                                    materialIcon: "delete"
                                    mainText: detail.sure ? Translation.tr("Press again to remove") : Translation.tr("Remove from library")
                                    onClicked: {
                                        if (!detail.sure) { detail.sure = true; return; }
                                        root.run(["remove", detail.gameId]);
                                        detail.sure = false;
                                    }
                                }
                            }
                        }
                    }

                    // ------------------------------------------------ adding
                    ColumnLayout {
                        visible: root.adding
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        spacing: 10

                        RowLayout {
                            spacing: 10
                            RippleButtonWithIcon {
                                implicitHeight: 38
                                materialIcon: "folder_open"
                                mainText: Translation.tr("Browse for a .exe")
                                onClicked: root.ask(["browse"])
                            }
                            RippleButtonWithIcon {
                                implicitHeight: 38
                                materialIcon: "create_new_folder"
                                mainText: Translation.tr("Add a folder of games")
                                onClicked: root.ask(["folder", "pick"])
                            }
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            color: Appearance.colors.colSubtext
                            text: root.folders.length ? Translation.tr("Looking in Steam and %1").arg(root.folders.join(", "))
                                : Translation.tr("Looking in Steam only")
                        }
                        StyledListView {
                            id: list
                            Layout.fillWidth: true
                            Layout.fillHeight: true
                            clip: true
                            spacing: 4
                            model: root.found.filter(c => c.name.toLowerCase().includes(root.search.toLowerCase()))
                            delegate: Rectangle {
                                id: entry
                                required property var modelData
                                width: list.width
                                height: 52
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
                                        text: entry.modelData.steam ? "Steam" : Translation.tr("Windows game")
                                        color: Appearance.colors.colSubtext
                                    }
                                    RippleButtonWithIcon {
                                        materialIcon: "add"
                                        mainText: Translation.tr("Add")
                                        onClicked: root.run(["add", entry.modelData.id])
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    IpcHandler {
        target: "games"

        function toggle(): void {
            if (root.open) root.open = false;
            else root.show();
        }
        function open(): void { root.show(); }
        function close(): void { root.open = false; }
        function add(): void { root.show(); root.adding = true; }
    }

    GlobalShortcut {
        name: "gameLibraryToggle"
        description: "Opens or closes the game library"
        onPressed: {
            if (root.open) root.open = false;
            else root.show();
        }
    }
}
