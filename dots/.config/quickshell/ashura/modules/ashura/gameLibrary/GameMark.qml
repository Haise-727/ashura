import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// The mark beside the window's title: the distribution's logo or Ashura's.
Item {
    id: root
    readonly property string kind: Config.options.games.icon
    property color color: Appearance.colors.colOnLayer0
    visible: kind !== "none"
    implicitWidth: 24
    implicitHeight: 24

    CustomIcon {
        anchors.fill: parent
        visible: root.kind === "distro"
        source: SystemInfo.distroIcon
        colorize: true
        color: root.color
    }
    Text {
        anchors.centerIn: parent
        visible: root.kind === "ashura"
        text: "阿"
        color: root.color
        font { family: "Noto Serif CJK JP"; pixelSize: 22; weight: Font.Bold }
    }
}
