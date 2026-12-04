pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.models.quickToggles
import QtQuick
import QtQuick.Layouts

// Ashura: the classic quick toggles, redone. A grid of round buttons with a
// label under each.
//   left click    switch it on or off
//   right click   open its menu (Wi-Fi list, Bluetooth devices, sound,
//                 night light), when it has one
// Which toggles show, and their order, is Config sidebar.quickToggles.classic
// (toggles, perRow). The sidebar's edit button shows every toggle: click one
// to add or remove it.
AbstractQuickPanel {
    id: root
    property bool editMode: false
    Layout.fillWidth: true
    implicitHeight: grid.implicitHeight + 20 + (editMode ? hint.implicitHeight + 8 : 0)
    Behavior on implicitHeight {
        animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
    }

    readonly property list<string> allTypes: ["network", "bluetooth", "audio", "mic", "notifications", "nightLight", "gameMode", "idleInhibitor", "darkMode", "onScreenKeyboard", "screenSnip"]
    readonly property var chosen: Config.ready ? Config.options.sidebar.quickToggles.classic.toggles : []
    readonly property int perRow: Math.max(3, Config.options.sidebar.quickToggles.classic.perRow)

    function setChosen(type, on) {
        const list = Array.from(root.chosen).filter(t => t !== type);
        if (on) list.push(type);
        Config.options.sidebar.quickToggles.classic.toggles = list;
    }

    function openMenu(type) {
        switch (type) {
        case "network": root.openWifiDialog(); return true;
        case "bluetooth": root.openBluetoothDialog(); return true;
        case "audio": root.openAudioOutputDialog(); return true;
        case "mic": root.openAudioInputDialog(); return true;
        case "nightLight": root.openNightLightDialog(); return true;
        }
        return false;
    }

    // Short labels for the grid. "notifications" reads as Do not disturb, so
    // it is shown inverted (on = notifications silenced).
    readonly property var labels: ({ network: Translation.tr("Wi-Fi"), bluetooth: Translation.tr("Bluetooth"),
        audio: Translation.tr("Sound"), mic: Translation.tr("Mic"), notifications: Translation.tr("Do not disturb"),
        nightLight: Translation.tr("Night light"), gameMode: Translation.tr("Game mode"), idleInhibitor: Translation.tr("Keep awake"),
        darkMode: Translation.tr("Dark mode"), onScreenKeyboard: Translation.tr("Keyboard"), screenSnip: Translation.tr("Snip") })

    // One model object per toggle type
    Component { id: cNetwork; NetworkToggle {} }
    Component { id: cBluetooth; BluetoothToggle {} }
    Component { id: cAudio; AudioToggle {} }
    Component { id: cMic; MicToggle {} }
    Component { id: cNotifications; NotificationToggle {} }
    Component { id: cNightLight; NightLightToggle {} }
    Component { id: cGameMode; GameModeToggle {} }
    Component { id: cIdle; IdleInhibitorToggle {} }
    Component { id: cDark; DarkModeToggle {} }
    Component { id: cOsk; OnScreenKeyboardToggle {} }
    Component { id: cSnip; ScreenSnipToggle {} }
    function componentFor(type) {
        return ({ network: cNetwork, bluetooth: cBluetooth, audio: cAudio, mic: cMic,
                  notifications: cNotifications, nightLight: cNightLight, gameMode: cGameMode,
                  idleInhibitor: cIdle, darkMode: cDark, onScreenKeyboard: cOsk, screenSnip: cSnip })[type] ?? null;
    }

    GridLayout {
        id: grid
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 10
        }
        columns: root.perRow
        rowSpacing: 10
        columnSpacing: 0

        Repeater {
            model: root.editMode ? root.chosen.concat(root.allTypes.filter(t => !root.chosen.includes(t))) : root.chosen
            delegate: ToggleCell {
                required property string modelData
                type: modelData
            }
        }
    }

    StyledText {
        id: hint
        visible: root.editMode
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            margins: 10
        }
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.WordWrap
        text: Translation.tr("Click a toggle to add or remove it. Faded ones are hidden.")
        font.pixelSize: Appearance.font.pixelSize.smaller
        color: Appearance.colors.colSubtext
    }

    component ToggleCell: Item {
        id: cell
        required property string type
        property QtObject model: null
        readonly property bool shownInBar: root.chosen.includes(type)
        readonly property bool inverted: type === "notifications"
        readonly property bool on: inverted ? !(model?.toggled ?? true) : (model?.toggled ?? false)
        readonly property bool usable: model?.available ?? true
        Layout.fillWidth: true
        Layout.preferredWidth: 1
        implicitHeight: column.implicitHeight
        opacity: root.editMode && !shownInBar ? 0.4 : (usable ? 1 : 0.5)
        Behavior on opacity { NumberAnimation { duration: 150 } }

        Component.onCompleted: {
            const c = root.componentFor(type);
            if (c) model = c.createObject(cell);
        }

        ColumnLayout {
            id: column
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width
            spacing: 4

            Rectangle {
                id: circle
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 50
                implicitHeight: 50
                radius: width / 2
                color: cell.on ? (mouse.containsMouse ? Appearance.colors.colPrimaryHover : Appearance.colors.colPrimary)
                    : (mouse.containsMouse ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2)
                scale: mouse.pressed ? 0.92 : 1
                Behavior on color { ColorAnimation { duration: 140 } }
                Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

                MaterialSymbol {
                    anchors.centerIn: parent
                    text: cell.inverted ? (cell.on ? "do_not_disturb_on" : "do_not_disturb_off") : (cell.model?.icon ?? "close")
                    iconSize: 24
                    fill: cell.on ? 1 : 0
                    color: cell.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                }
                // A small dot says "right click has a menu"
                Rectangle {
                    visible: (cell.model?.hasMenu ?? false) && !root.editMode
                    anchors { right: parent.right; bottom: parent.bottom; margins: 3 }
                    width: 7; height: 7; radius: 4
                    color: cell.on ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
                    opacity: 0.7
                }
                // Edit mode badge
                Rectangle {
                    visible: root.editMode
                    anchors { right: parent.right; top: parent.top; margins: -2 }
                    width: 18; height: 18; radius: 9
                    color: cell.shownInBar ? Appearance.colors.colError : Appearance.colors.colTertiary
                    MaterialSymbol {
                        anchors.centerIn: parent
                        text: cell.shownInBar ? "remove" : "add"
                        iconSize: 14
                        color: cell.shownInBar ? Appearance.colors.colOnError : Appearance.colors.colOnTertiary
                    }
                }
            }
            StyledText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: root.labels[cell.type] ?? cell.model?.name ?? cell.type
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                Layout.topMargin: -3
                visible: text !== ""
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: cell.inverted ? (cell.on ? Translation.tr("On") : Translation.tr("Off"))
                    : (cell.model?.hasStatusText ?? false) ? (cell.model?.statusText || (cell.on ? Translation.tr("On") : Translation.tr("Off"))) : ""
                font.pixelSize: Appearance.font.pixelSize.smallest
                color: Appearance.colors.colSubtext
            }
        }

        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            onClicked: event => {
                if (root.editMode) {
                    root.setChosen(cell.type, !cell.shownInBar);
                    return;
                }
                if (!cell.model || !cell.usable) return;
                if (event.button === Qt.RightButton) {
                    if (!(cell.model.hasMenu && root.openMenu(cell.type)) && cell.model.altAction)
                        cell.model.altAction();
                } else {
                    cell.model.mainAction();
                }
            }
        }
        StyledToolTip {
            extraVisibleCondition: mouse.containsMouse && !root.editMode
            text: (cell.model?.tooltipText || cell.model?.name || "") + ((cell.model?.hasMenu ?? false) ? Translation.tr("\nRight click for more") : "")
        }
    }
}
