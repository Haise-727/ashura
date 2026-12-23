pragma ComponentBehavior: Bound

import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// The covers. The list is kept by id, so that filtering, sorting and searching
// move the covers around instead of redrawing them.
GridView {
    id: root
    required property var library
    property var shown: []   // games, in the order to show
    property string selected: ""
    signal picked(string id)
    signal activated(var game)

    // a column is added once there is room for one of the chosen size
    readonly property int coverWidth: ({ small: 124, large: 204, huge: 262 })[Config.options.games.coverSize] ?? 160
    readonly property bool names: Config.options.games.names
    readonly property int nameHeight: names ? Appearance.font.pixelSize.small + 12 : 0
    readonly property int columns: Math.max(1, Math.floor(width / coverWidth))
    cellWidth: Math.floor(width / columns)
    cellHeight: (cellWidth - 14) * 1.5 + 14 + nameHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    model: GameModel { id: ids }

    function reveal(id) {
        const at = root.shown.findIndex(game => game.id === id);
        if (at >= 0) root.positionViewAtIndex(at, GridView.Contain);
    }
    onShownChanged: ids.sync(shown)
    Component.onCompleted: ids.sync(shown)

    populate: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 250 }
    }
    add: Transition {
        NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
        NumberAnimation { property: "scale"; from: 0.92; to: 1; duration: 250; easing.type: Easing.OutCubic }
    }
    remove: Transition {
        NumberAnimation { property: "opacity"; to: 0; duration: 150 }
        NumberAnimation { property: "scale"; to: 0.92; duration: 150 }
    }
    displaced: Transition {
        NumberAnimation { properties: "x,y"; duration: 280; easing.type: Easing.OutCubic }
        // a cover caught half way in must not stay faded
        NumberAnimation { properties: "opacity,scale"; to: 1; duration: 150 }
    }
    move: displaced

    delegate: Item {
        id: cell
        required property string gameId
        readonly property var game: root.library.byId[gameId] ?? null
        readonly property bool chosen: root.selected === gameId
        width: root.cellWidth
        height: root.cellHeight

        Item {
            anchors.fill: parent
            scale: mouse.containsMouse ? 1.03 : 1
            Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }

            Rectangle { // the outline of the chosen one
                anchors.fill: parent
                anchors.margins: 2
                anchors.bottomMargin: 2 + root.nameHeight
                radius: Appearance.rounding.normal
                color: "transparent"
                border.width: 3
                border.color: Appearance.colors.colPrimary
                opacity: cell.chosen ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 140 } }
            }
            GameCover {
                anchors.fill: parent
                anchors.margins: 7
                anchors.bottomMargin: 7 + root.nameHeight
                game: cell.game
                named: !root.names
                Rectangle {
                    visible: root.library.status(cell.game) !== ""
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: 26
                    color: cell.game?.missing ? Appearance.colors.colError : Appearance.colors.colPrimary
                    StyledText {
                        anchors.centerIn: parent
                        width: parent.width - 8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: root.library.status(cell.game)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: cell.game?.missing ? Appearance.colors.colOnError : Appearance.colors.colOnPrimary
                    }
                }
            }
            StyledText {
                visible: root.names
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: 7; rightMargin: 7 }
                height: root.nameHeight
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: cell.game?.name ?? ""
                color: cell.chosen ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtext
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton
            onClicked: root.picked(cell.gameId)
            onDoubleClicked: root.activated(cell.game)
        }
    }
}
