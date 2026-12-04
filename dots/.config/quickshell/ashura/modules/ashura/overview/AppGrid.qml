pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets

// Ashura: the launcher's app grid, under the workspace overview while nothing
// is typed. First your apps (pinned ones, then the ones you open most), then
// every app A to Z. Click to open, right click to pin or unpin. Typing in the
// search field swaps this and the overview for the results.
Rectangle {
    id: root
    property real gridWidth: 1200
    readonly property real cellWidth: 108
    readonly property real cellHeight: 100
    readonly property int columns: Math.max(4, Math.floor((gridWidth - 24) / cellWidth))

    readonly property var entries: AppSearch.list.slice().sort((a, b) => a.name.localeCompare(b.name))
    readonly property var pinned: Config.options.launcher.pinnedApps
        .map(id => root.entries.find(e => e.id === id)).filter(e => e !== undefined)
    readonly property var yours: {
        const top = root.pinned.slice();
        for (const e of AppLaunches.frequent(root.entries, root.columns * 2))
            if (top.length < root.columns && !top.includes(e)) top.push(e);
        return top;
    }

    implicitWidth: gridWidth
    implicitHeight: 400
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

    StyledFlickable {
        id: flick
        anchors.fill: parent
        anchors.margins: 12
        clip: true
        contentHeight: column.implicitHeight

        ColumnLayout {
            id: column
            width: flick.width
            spacing: 6

            Heading {
                visible: root.yours.length > 0
                text: Translation.tr("Your apps")
                hint: Translation.tr("pinned first, then the ones you open most · right click to pin")
            }
            Grid {
                visible: root.yours.length > 0
                columns: root.columns
                Repeater {
                    model: root.yours
                    delegate: AppCell { }
                }
            }
            Heading {
                Layout.topMargin: root.yours.length > 0 ? 6 : 0
                text: Translation.tr("All apps")
                hint: Translation.tr("%1 apps · type to search").arg(root.entries.length)
            }
            Grid {
                columns: root.columns
                Repeater {
                    model: root.entries
                    delegate: AppCell { }
                }
            }
        }
    }

    component Heading: RowLayout {
        property string text
        property string hint
        Layout.fillWidth: true
        Layout.leftMargin: 8
        spacing: 10
        StyledText {
            text: parent.text
            font.pixelSize: Appearance.font.pixelSize.normal
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            Layout.fillWidth: true
            text: parent.hint
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }

    component AppCell: Rectangle {
        id: cell
        required property var modelData
        readonly property bool isPinned: Config.options.launcher.pinnedApps.includes(modelData.id)
        width: root.cellWidth
        height: root.cellHeight
        radius: Appearance.rounding.normal
        color: cellMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 8
            spacing: 6
            IconImage {
                Layout.alignment: Qt.AlignHCenter
                implicitSize: 44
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
            visible: cell.isPinned
            anchors { top: parent.top; right: parent.right; margins: 6 }
            text: "keep"
            iconSize: 14
            fill: 1
            color: Appearance.colors.colPrimary
        }
        MouseArea {
            id: cellMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: event => {
                if (event.button === Qt.RightButton) LauncherApps.togglePin(cell.modelData.id);
                else root.launch(cell.modelData);
            }
        }
        StyledToolTip {
            extraVisibleCondition: cellMouse.containsMouse
            text: (cell.modelData.comment || cell.modelData.name) + "\n" + (cell.isPinned ? Translation.tr("Right click to unpin") : Translation.tr("Right click to pin"))
        }
    }
}
