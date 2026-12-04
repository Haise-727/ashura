import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura: new notifications as toasts at the top right, newest on top, each
// with a line that runs out as it times out (NotificationToast).
Scope {
    id: notificationPopup

    PanelWindow {
        id: root
        visible: (Notifications.popupList.length > 0) && !GlobalStates.screenLocked
        screen: Quickshell.screens.find(s => Config.options.notifications.forceMonitor.enable ? s.name === Config.options.notifications.forceMonitor.name : s.name === Hyprland.focusedMonitor?.name) ?? null

        WlrLayershell.namespace: "quickshell:notificationPopup"
        WlrLayershell.layer: WlrLayer.Overlay
        exclusiveZone: 0

        anchors {
            top: true
            right: true
            bottom: true
        }

        mask: Region {
            item: list.contentItem
        }

        color: "transparent"
        implicitWidth: 380 + 24

        ListView {
            id: list
            anchors {
                fill: parent
                topMargin: 8
                rightMargin: 10
                leftMargin: 14
            }
            spacing: 8
            interactive: false
            model: ScriptModel {
                values: Notifications.popupList.slice().reverse()
                objectProp: "notificationId"
            }
            delegate: NotificationToast {
                required property var modelData
                width: ListView.view.width
                notif: modelData
            }
            add: Transition {
                NumberAnimation { property: "x"; from: 420; duration: 320; easing.type: Easing.OutCubic }
                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 220 }
            }
            remove: Transition {
                NumberAnimation { property: "x"; to: 420; duration: 240; easing.type: Easing.InCubic }
                NumberAnimation { property: "opacity"; to: 0; duration: 200 }
            }
            displaced: Transition {
                NumberAnimation { property: "y"; duration: 240; easing.type: Easing.OutCubic }
            }
        }
    }
}
