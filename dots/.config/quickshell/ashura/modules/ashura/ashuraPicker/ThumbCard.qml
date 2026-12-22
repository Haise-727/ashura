import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Effects

// One wallpaper as a rounded card: its picture, a dimming for the ones that are not
// chosen, the name when asked, the little badges. Used by the depth, hand and wall looks.
Item {
    id: card
    property var item: null
    property real radius: 16
    property real dim: 0                // 0..1 how much it is darkened
    property bool chosen: false
    property bool showName: false
    property real badgeSize: 22
    property real decodeW: 0            // a fixed decode width, for a card whose size is animating

    Item {
        anchors.fill: parent
        layer.enabled: true
        layer.effect: MultiEffect { maskEnabled: true; maskSource: mask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
        Rectangle { anchors.fill: parent; color: Appearance.colors.colLayer0 }
        Image {
            anchors.fill: parent
            fillMode: Image.PreserveAspectCrop
            source: card.visible && card.item ? WallIndex.thumbOf(card.item) : ""
            asynchronous: true; cache: true; mipmap: true
            sourceSize: card.decodeW > 0 ? Qt.size(Math.ceil(card.decodeW), Math.ceil(card.decodeW))
                : Qt.size(Math.ceil(card.width * 1.4), Math.ceil(card.height * 1.4))
            retainWhileLoading: true    // the last picture stays until the next is in
            opacity: status === Image.Ready || (card.decodeW > 0 && status === Image.Loading) ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 180 } }
        }
        Rectangle { anchors.fill: parent; color: "black"; opacity: card.dim }
        Rectangle {
            visible: card.showName
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 64
            gradient: Gradient {
                GradientStop { position: 0; color: "transparent" }
                GradientStop { position: 1; color: "#cc000000" }
            }
            StyledText {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 12 }
                elide: Text.ElideRight
                text: card.item ? card.item.name.replace(/\.[^.]+$/, "") : ""
                color: "white"
                font.pixelSize: Appearance.font.pixelSize.normal
            }
        }
    }
    Item { id: mask; anchors.fill: parent; visible: false; layer.enabled: true
        Rectangle { anchors.fill: parent; radius: card.radius } }
    Rectangle {
        anchors.fill: parent; radius: card.radius; color: "transparent"
        border.width: card.chosen ? 3 : 0
        border.color: Appearance.colors.colPrimary
    }
    ItemBadges {
        item: card.item
        size: card.badgeSize
        anchors { top: parent.top; right: parent.right; margins: 8 }
    }
}
