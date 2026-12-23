import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// The expanded island's right-hand icons: the on-screen keyboard, network,
// volume, the battery. Each opens the right sidebar on a click (BarIcon),
// except the keyboard, which toggles itself; the battery shows its panel on
// hover.
Row {
    spacing: 2
    // Only while an agent is waiting on you: a click goes to the first one.
    BarIcon {
        anchors.verticalCenter: parent.verticalCenter
        visible: AgentSessions.waiting > 0
        action: () => { AgentSessions.focus(AgentSessions.sessions[0]); }
        MaterialSymbol {
            text: "front_hand"
            fill: 1
            iconSize: Appearance.font.pixelSize.larger
            color: Appearance.colors.colBarAccent
        }
    }
    BarIcon {
        anchors.verticalCenter: parent.verticalCenter
        action: () => { GlobalStates.oskOpen = !GlobalStates.oskOpen; }
        MaterialSymbol {
            text: "keyboard"
            fill: GlobalStates.oskOpen ? 1 : 0
            iconSize: Appearance.font.pixelSize.larger
            color: GlobalStates.oskOpen ? Appearance.colors.colBarAccent : Appearance.colors.colBarInk
        }
    }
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
