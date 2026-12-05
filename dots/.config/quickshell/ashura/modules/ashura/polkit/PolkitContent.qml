import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Ashura: the screen dims and a small card (PolkitCard) asks for the
// password. Deny, Esc or a click on the dimmed area all cancel the request,
// so it can never trap you.
Item {
    id: root
    property bool failed: false

    Connections {
        target: PolkitService
        function onInteractionAvailableChanged() {
            if (!PolkitService.interactionAvailable) return;
            card.clear();
            card.focusField();
        }
    }
    Connections {
        target: PolkitService.flow
        function onAuthenticationFailed() { root.failed = false; root.failed = true; }
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        color: Appearance.colors.colScrim
        opacity: 0
        Component.onCompleted: opacity = 1
        Behavior on opacity {
            animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
        }
        MouseArea {
            anchors.fill: parent
            onClicked: PolkitService.cancel()
        }
    }

    PolkitCard {
        id: card
        anchors.centerIn: parent
        message: PolkitService.cleanMessage
        action: PolkitService.flow?.actionId ?? ""
        prompt: PolkitService.cleanPrompt
        hideInput: !(PolkitService.flow?.responseVisible ?? false)
        ready: PolkitService.interactionAvailable
        failed: root.failed
        onAllow: text => { root.failed = false; PolkitService.submit(text); }
        onDeny: PolkitService.cancel()
        scale: 0.94
        opacity: 0
        Component.onCompleted: { scale = 1; opacity = 1; card.focusField(); }
        Behavior on scale { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
        Behavior on opacity { NumberAnimation { duration: 180 } }
        MouseArea { anchors.fill: parent; z: -1 } // clicks on the card do not cancel
    }
}
