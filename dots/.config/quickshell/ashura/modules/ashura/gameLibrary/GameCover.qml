import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

// A game's picture: its cover, else the icon from its program, else a pad.
Rectangle {
    id: root
    property var game: null
    property bool named: true // write the name when there is no cover
    radius: Appearance.rounding.small
    color: Appearance.colors.colLayer2
    layer.enabled: true
    layer.effect: OpacityMask {
        maskSource: Rectangle { width: root.width; height: root.height; radius: root.radius }
    }

    ColumnLayout {
        anchors.centerIn: parent
        width: parent.width - 12
        visible: cover.status !== Image.Ready
        spacing: 8
        Image {
            id: icon
            Layout.alignment: Qt.AlignHCenter
            readonly property real side: Math.min(root.width * 0.5, 96)
            Layout.preferredWidth: side
            Layout.preferredHeight: side
            visible: status === Image.Ready
            asynchronous: true
            sourceSize: Qt.size(256, 256)
            source: root.game?.icon ? Qt.resolvedUrl(root.game.icon) : ""
        }
        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            visible: !icon.visible
            text: "sports_esports"
            iconSize: Math.min(root.width * 0.4, 40)
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.fillWidth: true
            visible: root.named
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            text: root.game?.name ?? ""
            color: Appearance.colors.colOnLayer2
        }
    }
    Image {
        id: cover
        anchors.fill: parent
        asynchronous: true
        cache: false
        fillMode: Image.PreserveAspectCrop
        sourceSize.width: Math.max(1, root.width * 2)
        source: root.game?.cover ? Qt.resolvedUrl(root.game.cover) : ""
    }
}
