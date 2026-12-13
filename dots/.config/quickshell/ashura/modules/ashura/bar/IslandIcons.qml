import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// The island's right-hand icons: network, volume, the battery. Each opens the
// right sidebar on a click (BarIcon); the battery shows its panel on hover.
Row {
    spacing: 2
    BarIcon {
        anchors.verticalCenter: parent.verticalCenter
        NetworkIndicator { color: Appearance.colors.colBarInk }
    }
    BarIcon {
        anchors.verticalCenter: parent.verticalCenter
        MaterialSymbol {
            readonly property real vol: Audio.sink?.audio.volume ?? 0
            text: (Audio.sink?.audio.muted ?? false) ? "volume_off" : vol > 0.66 ? "volume_up" : vol > 0 ? "volume_down" : "volume_mute"
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colBarInk
        }
    }
    BatteryIndicator {
        anchors.verticalCenter: parent.verticalCenter
        visible: Battery.available
        height: 32
    }
}
