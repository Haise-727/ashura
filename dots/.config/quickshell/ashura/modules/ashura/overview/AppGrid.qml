pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// Ashura: your apps, under the workspace overview while nothing is typed.
// A fixed list you choose (Config launcher.pinnedApps), not one that shifts
// with use. Click to open, drag a tile to move it, right click removes an
// app, and the + tile opens a picker to add one. Typing in search swaps this and the
// overview for the results, as before.
Rectangle {
    id: root
    property real gridWidth: 1200
    property bool picking: false
    property string pickQuery: ""
    readonly property real cellWidth: 124
    readonly property real cellHeight: 116
    property int dragFrom: -1 // the tile being dragged, while dragging
    property int dropAt: -1   // where it lands when let go
    readonly property int columns: Math.max(4, Math.floor((gridWidth - 24) / cellWidth))

    readonly property var entries: AppSearch.list.slice().sort((a, b) => a.name.localeCompare(b.name))
    readonly property var pinned: Config.options.launcher.pinnedApps
        .map(id => root.entries.find(e => e.id === id)).filter(e => e !== undefined)
    readonly property var addable: root.entries
        .filter(e => !Config.options.launcher.pinnedApps.includes(e.id))
        .filter(e => root.pickQuery === "" || `${e.name} ${e.id}`.toLowerCase().includes(root.pickQuery.toLowerCase()))

    implicitWidth: gridWidth
    implicitHeight: picking ? 380 : column.implicitHeight + 24
    radius: Appearance.rounding.large
    color: Appearance.colors.colLayer0
    border.width: 1
    border.color: Appearance.colors.colLayer0Border

    function launch(entry) {
        AppLaunches.record(entry.id);
        if (!entry.runInTerminal) entry.execute();
        else Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e '${entry.command.join(" ").replace(/'/g, "'\\''")}'`]);
        GlobalStates.overviewOpen = false;
    }
    function remove(id) {
        Config.options.launcher.pinnedApps = Config.options.launcher.pinnedApps.filter(x => x !== id);
    }
    // Move an app to another place in the list (while dragging)
    function moveTo(from, to) {
        const list = Array.from(Config.options.launcher.pinnedApps).filter(id => root.entries.some(e => e.id === id));
        if (from < 0 || to < 0 || from >= list.length || to >= list.length || from === to) return;
        const [item] = list.splice(from, 1);
        list.splice(to, 0, item);
        // keep ids that are not installed right now at the end, unchanged
        const missing = Config.options.launcher.pinnedApps.filter(id => !root.entries.some(e => e.id === id));
        Config.options.launcher.pinnedApps = list.concat(missing);
    }
    function add(id) {
        if (!Config.options.launcher.pinnedApps.includes(id))
            Config.options.launcher.pinnedApps = Config.options.launcher.pinnedApps.concat([id]);
    }

    // ---- your apps
    ColumnLayout {
        id: column
        visible: !root.picking
        anchors { left: parent.left; right: parent.right; top: parent.top; margins: 12 }
        spacing: 6

        RowLayout {
            Layout.fillWidth: true
            Layout.leftMargin: 8
            spacing: 10
            StyledText {
                text: Translation.tr("Your apps")
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                Layout.fillWidth: true
                text: Translation.tr("drag to move · right click to remove · + to add · type to search everything")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
        Grid {
            id: yourGrid
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            columns: Math.min(root.columns, root.pinned.length + 1)
            Repeater {
                model: root.pinned
                delegate: AppCell {
                    required property int index
                    movable: true
                    tileIndex: index
                    onActivated: root.launch(modelData)
                    onSecondary: root.remove(modelData.id)
                }
            }
            // add
            Rectangle {
                width: root.cellWidth
                height: root.cellHeight
                radius: Appearance.rounding.normal
                color: addMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                ColumnLayout {
                    anchors.centerIn: parent
                    spacing: 6
                    Rectangle {
                        Layout.alignment: Qt.AlignHCenter
                        implicitWidth: 44; implicitHeight: 44; radius: 22
                        color: "transparent"
                        border.width: 2
                        border.color: Appearance.colors.colOutline
                        MaterialSymbol { anchors.centerIn: parent; text: "add"; iconSize: 26; color: Appearance.colors.colOnLayer0 }
                    }
                    StyledText { Layout.alignment: Qt.AlignHCenter; text: Translation.tr("Add"); font.pixelSize: Appearance.font.pixelSize.smaller; color: Appearance.colors.colSubtext }
                }
                MouseArea {
                    id: addMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: { root.pickQuery = ""; root.picking = true; pickField.forceActiveFocus(); }
                }
            }
        }
    }

    // ---- the picker
    ColumnLayout {
        visible: root.picking
        anchors.fill: parent
        anchors.margins: 12
        spacing: 8
        RowLayout {
            Layout.fillWidth: true
            spacing: 10
            StyledText {
                Layout.leftMargin: 8
                text: Translation.tr("Add an app")
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 36
                radius: 18
                color: Appearance.colors.colLayer1
                border.width: pickField.activeFocus ? 2 : 0
                border.color: Appearance.colors.colPrimary
                TextInput {
                    id: pickField
                    anchors.fill: parent
                    anchors.leftMargin: 16
                    anchors.rightMargin: 16
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    font.family: Appearance.font.family.main
                    font.pixelSize: Appearance.font.pixelSize.normal
                    color: Appearance.colors.colOnLayer1
                    onTextChanged: root.pickQuery = text
                    Keys.onPressed: event => {
                        if (event.key === Qt.Key_Escape) { root.picking = false; event.accepted = true; }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: pickField.text === ""
                        text: Translation.tr("Filter apps")
                        color: Appearance.colors.colSubtext
                    }
                }
            }
            RippleButton {
                implicitHeight: 36
                implicitWidth: doneText.implicitWidth + 28
                buttonRadius: 18
                colBackground: Appearance.colors.colPrimary
                colBackgroundHover: Appearance.colors.colPrimaryHover
                onClicked: root.picking = false
                contentItem: StyledText { id: doneText; anchors.centerIn: parent; text: Translation.tr("Done"); color: Appearance.colors.colOnPrimary }
            }
        }
        StyledFlickable {
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentHeight: pickGrid.implicitHeight
            Grid {
                id: pickGrid
                columns: root.columns
                Repeater {
                    model: root.addable
                    delegate: AppCell {
                        adding: true
                        onActivated: root.add(modelData.id)
                        onSecondary: root.add(modelData.id)
                    }
                }
            }
        }
    }

    component AppCell: Rectangle {
        id: cell
        required property var modelData
        property bool adding: false
        property bool movable: false
        property int tileIndex: -1
        readonly property bool dragging: root.dragFrom === tileIndex && movable
        readonly property bool dropHere: root.dragFrom >= 0 && root.dropAt === tileIndex && !dragging && movable
        signal activated()
        signal secondary()
        width: root.cellWidth
        height: root.cellHeight
        radius: Appearance.rounding.normal
        color: dragging ? Appearance.colors.colSecondaryContainer : cellMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
        opacity: dragging ? 0.45 : 1
        border.width: dropHere ? 2 : 0
        border.color: Appearance.colors.colPrimary
        scale: dropHere ? 1.06 : 1
        Behavior on scale { NumberAnimation { duration: 120 } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6
            IconImage {
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 52
                source: Quickshell.iconPath(AppSearch.guessIcon(cell.modelData.icon || cell.modelData.id), "application-x-executable")
                scale: cellMouse.pressed ? 0.9 : 1
                Behavior on scale { NumberAnimation { duration: 100 } }
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                maximumLineCount: 2
                elide: Text.ElideRight
                text: cell.modelData.name
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer0
            }
        }
        MaterialSymbol {
            visible: cell.adding && cellMouse.containsMouse
            anchors { top: parent.top; right: parent.right; margins: 6 }
            text: "add_circle"
            iconSize: 18
            fill: 1
            color: Appearance.colors.colPrimary
        }
        MouseArea {
            id: cellMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: cell.dragging ? Qt.ClosedHandCursor : Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            property point pressAt
            property bool moved: false
            onPressed: event => { pressAt = Qt.point(event.x, event.y); moved = false; }
            onPositionChanged: event => {
                if (!cell.movable || !pressed || (event.buttons & Qt.LeftButton) === 0) return;
                if (!moved && Math.hypot(event.x - pressAt.x, event.y - pressAt.y) < 10) return;
                moved = true;
                if (root.dragFrom < 0) root.dragFrom = cell.tileIndex;
                // which tile is under the pointer now (it lands there on release)
                const p = mapToItem(cell.parent, event.x, event.y);
                const cols = cell.parent.columns;
                const col = Math.max(0, Math.min(cols - 1, Math.floor(p.x / root.cellWidth)));
                const row = Math.max(0, Math.floor(p.y / root.cellHeight));
                root.dropAt = Math.min(root.pinned.length - 1, row * cols + col);
            }
            onReleased: {
                if (moved && root.dragFrom >= 0 && root.dropAt >= 0) root.moveTo(root.dragFrom, root.dropAt);
                root.dragFrom = -1;
                root.dropAt = -1;
            }
            onClicked: event => {
                if (moved) return; // that was a drag
                event.button === Qt.RightButton ? cell.secondary() : cell.activated();
            }
        }
        StyledToolTip {
            extraVisibleCondition: cellMouse.containsMouse
            text: cell.adding ? Translation.tr("Add %1").arg(cell.modelData.name)
                : (cell.modelData.comment || cell.modelData.name) + "\n" + Translation.tr("Right click to remove")
        }
    }
}
