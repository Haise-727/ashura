import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura: the session menu (Super+Escape). The time and a greeting on top,
// then six large cards in a 3 by 2 grid: Lock, Sleep, Task manager / Log out,
// Restart, Shut down. Each has a letter key. Log out, Restart and Shut down
// ask once more ("press again") so a stray key or click cannot end the
// session. Hibernate and firmware settings sit in a small row underneath.
Scope {
    id: root
    property var focusedScreen: Quickshell.screens.find(s => s.name === Hyprland.focusedMonitor?.name)

    Loader {
        id: sessionLoader
        active: GlobalStates.sessionOpen
        onActiveChanged: {
            if (sessionLoader.active)
                SessionWarnings.refresh();
        }

        Connections {
            target: GlobalStates
            function onScreenLockedChanged() {
                if (GlobalStates.screenLocked) {
                    GlobalStates.sessionOpen = false;
                }
            }
        }

        sourceComponent: PanelWindow { // Session menu
            id: sessionRoot
            visible: sessionLoader.active
            // The card waiting for a second press, or "" for none
            property string armed: ""

            function hide() {
                GlobalStates.sessionOpen = false;
            }

            // Run an action; risky ones need a second press within 4 s
            function run(card) {
                if (card.risky && sessionRoot.armed !== card.key) {
                    sessionRoot.armed = card.key;
                    disarm.restart();
                    return;
                }
                sessionRoot.armed = "";
                card.action();
                sessionRoot.hide();
            }
            Timer {
                id: disarm
                interval: 4000
                onTriggered: sessionRoot.armed = ""
            }

            exclusionMode: ExclusionMode.Ignore
            WlrLayershell.namespace: "quickshell:session"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
            color: ColorUtils.transparentize(Appearance.m3colors.m3background, Appearance.m3colors.darkmode ? 0.08 : 0.14)

            anchors {
                top: true
                left: true
                right: true
            }

            implicitWidth: root.focusedScreen?.width ?? 0
            implicitHeight: root.focusedScreen?.height ?? 0

            MouseArea {
                anchors.fill: parent
                onClicked: sessionRoot.hide()
            }

            readonly property list<var> cards: [
                { key: "L", icon: "lock", label: Translation.tr("Lock"), risky: false, action: () => Session.lock() },
                { key: "S", icon: "bedtime", label: Translation.tr("Sleep"), risky: false, action: () => Session.suspend() },
                { key: "T", icon: "browse_activity", label: Translation.tr("Task manager"), risky: false, action: () => Session.launchTaskManager() },
                { key: "O", icon: "logout", label: Translation.tr("Log out"), risky: true, action: () => Session.logout() },
                { key: "R", icon: "restart_alt", label: Translation.tr("Restart"), risky: true, action: () => Session.reboot() },
                { key: "P", icon: "power_settings_new", label: Translation.tr("Shut down"), risky: true, action: () => Session.poweroff() },
            ]
            property int current: 0

            Item {
                id: keys
                focus: true
                anchors.fill: parent
                Keys.onPressed: event => {
                    const cards = sessionRoot.cards;
                    if (event.key === Qt.Key_Escape) { sessionRoot.hide(); return; }
                    if (event.key === Qt.Key_Left) sessionRoot.current = (sessionRoot.current + 5) % 6;
                    else if (event.key === Qt.Key_Right) sessionRoot.current = (sessionRoot.current + 1) % 6;
                    else if (event.key === Qt.Key_Up || event.key === Qt.Key_Down) sessionRoot.current = (sessionRoot.current + 3) % 6;
                    else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) sessionRoot.run(cards[sessionRoot.current]);
                    else {
                        const i = cards.findIndex(c => c.key === event.text.toUpperCase());
                        if (i < 0) return;
                        sessionRoot.current = i;
                        sessionRoot.run(cards[i]);
                    }
                    event.accepted = true;
                }
            }

            ColumnLayout {
                id: contentColumn
                anchors.centerIn: parent
                spacing: 26

                // Time and greeting
                ColumnLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 2
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        text: DateTime.time
                        font.family: Appearance.font.family.expressive
                        font.pixelSize: 64
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.alignment: Qt.AlignHCenter
                        readonly property int hour: DateTime.clock.date.getHours()
                        text: (hour < 5 ? Translation.tr("Up late") : hour < 12 ? Translation.tr("Good morning") : hour < 18 ? Translation.tr("Good afternoon") : Translation.tr("Good evening"))
                            + "  ·  " + Translation.tr("up %1").arg(DateTime.uptime)
                            + (Battery.available ? "  ·  " + Translation.tr("battery %1%").arg(Math.round(Battery.percentage * 100)) : "")
                        font.pixelSize: Appearance.font.pixelSize.normal
                        color: Appearance.colors.colSubtext
                    }
                }

                GridLayout {
                    Layout.alignment: Qt.AlignHCenter
                    columns: 3
                    columnSpacing: 14
                    rowSpacing: 14
                    Repeater {
                        model: sessionRoot.cards
                        delegate: Card {
                            required property var modelData
                            required property int index
                            card: modelData
                            selected: sessionRoot.current === index
                            armed: sessionRoot.armed === modelData.key
                            onHoveredNow: sessionRoot.current = index
                            onActivated: sessionRoot.run(modelData)
                        }
                    }
                }

                // Rarely used
                RowLayout {
                    Layout.alignment: Qt.AlignHCenter
                    spacing: 8
                    SmallAction {
                        symbol: "downloading"
                        label: Translation.tr("Hibernate")
                        onActivated: { Session.hibernate(); sessionRoot.hide(); }
                    }
                    SmallAction {
                        symbol: "settings_applications"
                        label: Translation.tr("Restart to firmware settings")
                        onActivated: { Session.rebootToFirmware(); sessionRoot.hide(); }
                    }
                }

                StyledText {
                    Layout.alignment: Qt.AlignHCenter
                    text: Translation.tr("Arrows or the letter keys · Esc or a click outside to cancel")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }

                // Warnings
                Loader {
                    Layout.alignment: Qt.AlignHCenter
                    active: SessionWarnings.downloadRunning
                    visible: active
                    sourceComponent: Warning { text: Translation.tr("There might be a download in progress. Check your Downloads folder.") }
                }
                Loader {
                    Layout.alignment: Qt.AlignHCenter
                    active: SessionWarnings.packageManagerRunning
                    visible: active
                    sourceComponent: Warning { text: Translation.tr("Your package manager is running") }
                }
            }
        }
    }

    component Card: Rectangle {
        id: cardItem
        required property var card
        property bool selected: false
        property bool armed: false
        signal hoveredNow()
        signal activated()
        readonly property bool hot: selected || cardMouse.containsMouse
        implicitWidth: 190
        implicitHeight: 150
        radius: Appearance.rounding.large
        color: armed ? Appearance.colors.colError
            : hot ? (card.risky ? Appearance.colors.colErrorContainer : Appearance.colors.colPrimary)
            : Appearance.colors.colLayer1
        border.width: selected ? 2 : 0
        border.color: armed || card.risky ? Appearance.colors.colError : Appearance.colors.colPrimary
        scale: cardMouse.pressed ? 0.96 : 1
        Behavior on color { ColorAnimation { duration: 140 } }
        Behavior on scale { NumberAnimation { duration: 110 } }
        readonly property color ink: armed ? Appearance.colors.colOnError
            : hot ? (card.risky ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnPrimary)
            : Appearance.colors.colOnLayer1

        // The letter key
        Rectangle {
            anchors { top: parent.top; right: parent.right; margins: 10 }
            width: 24; height: 24; radius: 6
            color: "transparent"
            border.width: 1
            border.color: cardItem.ink
            opacity: 0.6
            StyledText {
                anchors.centerIn: parent
                text: cardItem.card.key
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.weight: Font.DemiBold
                color: cardItem.ink
            }
        }
        ColumnLayout {
            anchors.centerIn: parent
            spacing: 8
            MaterialSymbol {
                Layout.alignment: Qt.AlignHCenter
                text: cardItem.card.icon
                iconSize: 46
                fill: cardItem.hot ? 1 : 0
                color: cardItem.ink
            }
            StyledText {
                Layout.alignment: Qt.AlignHCenter
                text: cardItem.armed ? Translation.tr("Press again") : cardItem.card.label
                font.pixelSize: Appearance.font.pixelSize.normal
                font.weight: Font.DemiBold
                color: cardItem.ink
            }
        }
        MouseArea {
            id: cardMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: if (containsMouse) cardItem.hoveredNow()
            onClicked: cardItem.activated()
        }
    }

    component SmallAction: RippleButton {
        id: small
        property string symbol
        property string label
        signal activated()
        implicitHeight: 34
        implicitWidth: smallRow.implicitWidth + 26
        buttonRadius: 17
        colBackground: Appearance.colors.colLayer1
        onClicked: small.activated()
        contentItem: RowLayout {
            id: smallRow
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol { text: small.symbol; iconSize: 18; color: Appearance.colors.colOnLayer1 }
            StyledText { text: small.label; font.pixelSize: Appearance.font.pixelSize.small; color: Appearance.colors.colOnLayer1 }
        }
    }

    component Warning: Rectangle {
        property string text
        color: Appearance.colors.colErrorContainer
        radius: Appearance.rounding.normal
        implicitHeight: warnText.implicitHeight + 16
        implicitWidth: warnText.implicitWidth + 28
        StyledText {
            id: warnText
            anchors.centerIn: parent
            text: parent.text
            color: Appearance.colors.colOnErrorContainer
        }
    }

    IpcHandler {
        target: "session"

        function toggle(): void {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }

        function close(): void {
            GlobalStates.sessionOpen = false;
        }

        function open(): void {
            GlobalStates.sessionOpen = true;
        }
    }

    GlobalShortcut {
        name: "sessionToggle"
        description: "Toggles session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = !GlobalStates.sessionOpen;
        }
    }

    GlobalShortcut {
        name: "sessionOpen"
        description: "Opens session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = true;
        }
    }

    GlobalShortcut {
        name: "sessionClose"
        description: "Closes session screen on press"

        onPressed: {
            GlobalStates.sessionOpen = false;
        }
    }
}
