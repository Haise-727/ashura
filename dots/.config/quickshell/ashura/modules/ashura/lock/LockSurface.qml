import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell.Services.UPower
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.common.panels.lock
import qs.modules.ashura.bar as Bar
import Quickshell
import Quickshell.Services.SystemTray

MouseArea {
    id: root
    required property LockContext context
    property bool active: false
    property bool showInputField: active || context.currentText.length > 0
    readonly property bool requirePasswordToPower: Config.options.lock.security.requirePasswordToPower
    // Ashura: on-screen keyboard (LockKeyboard); open at once if the desktop one was.
    property bool oskOpen: GlobalStates.oskOpen

    // Force focus on entry
    function forceFieldFocus() {
        passwordBox.forceActiveFocus();
    }
    Connections {
        target: context
        function onShouldReFocus() {
            forceFieldFocus();
        }
    }
    hoverEnabled: true
    acceptedButtons: Qt.LeftButton
    onPressed: mouse => {
        forceFieldFocus();
    }
    onPositionChanged: mouse => {
        forceFieldFocus();
    }

    // Toolbar appearing animation
    property real toolbarScale: 0.9
    property real toolbarOpacity: 0
    Behavior on toolbarScale {
        NumberAnimation {
            duration: Appearance.animation.elementMove.duration
            easing.type: Appearance.animation.elementMove.type
            easing.bezierCurve: Appearance.animationCurves.expressiveFastSpatial
        }
    }
    Behavior on toolbarOpacity {
        animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this)
    }

    // Init
    Component.onCompleted: {
        forceFieldFocus();
        toolbarScale = 1;
        toolbarOpacity = 1;
    }

    // Key presses
    property bool ctrlHeld: false
    Keys.onPressed: event => {
        root.context.resetClearTimer();
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = true;
        }
        if (event.key === Qt.Key_Escape) { // Esc to clear
            root.context.currentText = "";
        } 
        forceFieldFocus();
    }
    Keys.onReleased: event => {
        if (event.key === Qt.Key_Control) {
            root.ctrlHeld = false;
        }
        forceFieldFocus();
    }

    // RippleButton {
    //     anchors {
    //         top: parent.top
    //         left: parent.left
    //         leftMargin: 10
    //         topMargin: 10
    //     }
    //     implicitHeight: 40
    //     colBackground: Appearance.colors.colLayer2
    //     onClicked: {
    //         context.unlocked(LockContext.ActionEnum.Unlock);
    //         GlobalStates.screenLocked = false;
    //     }
    //     contentItem: StyledText {
    //         text: "[[ DEBUG BYPASS ]]"
    //     }
    // }

    // Ashura: one centred column (layout B): the time, the date, your
    // picture and name, the password, and a small row of controls under it.
    ColumnLayout {
        id: centre
        anchors.centerIn: parent
        anchors.verticalCenterOffset: -30
        spacing: 10
        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: DateTime.time
            font.family: Appearance.font.family.expressive
            font.pixelSize: 110
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
            style: Text.Raised
            styleColor: ColorUtils.transparentize(Appearance.colors.colShadow, 0.6)
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: -14
            text: Qt.locale().toString(DateTime.clock.date, "dddd, d MMMM")
            font.pixelSize: Appearance.font.pixelSize.huge
            color: Appearance.colors.colOnLayer0
        }

        // Picture and name
        Item {
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 26
            implicitWidth: 104
            implicitHeight: 104
            Rectangle {
                anchors.fill: parent
                radius: width / 2
                color: Appearance.colors.colLayer1
                MaterialSymbol {
                    anchors.centerIn: parent
                    visible: avatar.status !== Image.Ready
                    text: "person"
                    iconSize: 56
                    fill: 1
                    color: Appearance.colors.colOnLayer1
                }
            }
            Image {
                id: avatar
                anchors.fill: parent
                source: `file://${Directories.userAvatarPathRicersAndWeirdSystems}`
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                visible: false
            }
            OpacityMask {
                anchors.fill: parent
                visible: avatar.status === Image.Ready
                source: avatar
                maskSource: Rectangle { width: 104; height: 104; radius: 52 }
            }
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: SystemInfo.username
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }

        // The password
        Toolbar {
            id: mainIsland
            Layout.alignment: Qt.AlignHCenter
            Layout.topMargin: 6

            // Fingerprint
            Loader {
                Layout.leftMargin: 10
                Layout.rightMargin: 6
                Layout.alignment: Qt.AlignVCenter
                active: root.context.fingerprintsConfigured
                visible: active

                sourceComponent: MaterialSymbol {
                    id: fingerprintIcon
                    fill: 1
                    text: "fingerprint"
                    iconSize: Appearance.font.pixelSize.hugeass
                    color: Appearance.colors.colOnSurfaceVariant
                }
            }

            ToolbarTextField {
                id: passwordBox
                Layout.preferredWidth: 280
                Layout.rightMargin: -Layout.leftMargin
                placeholderText: GlobalStates.screenUnlockFailed ? Translation.tr("Incorrect password") : Translation.tr("Enter password")

                // Style
                clip: true
                font.pixelSize: Appearance.font.pixelSize.small
                selectedTextColor: materialShapeChars ? "transparent" : Appearance.colors.colOnSecondaryContainer
                selectionColor: materialShapeChars ? "transparent" : Appearance.colors.colSecondaryContainer

                // Password
                enabled: !root.context.unlockInProgress
                echoMode: TextInput.Password
                inputMethodHints: Qt.ImhSensitiveData

                // Synchronizing (across monitors) and unlocking
                onTextChanged: root.context.currentText = this.text
                onAccepted: {
                    root.context.tryUnlock(ctrlHeld);
                }
                Connections {
                    target: root.context
                    function onCurrentTextChanged() {
                        passwordBox.text = root.context.currentText;
                    }
                }

                Keys.onPressed: event => {
                    root.context.resetClearTimer();
                }
            
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: passwordBox.width - 8
                        height: passwordBox.height
                        radius: height / 2
                    }
                }

                // Shake when wrong password
                ErrorShakeAnimation {
                    id: wrongPasswordShakeAnim
                    target: passwordBox
                }
                Connections {
                    target: GlobalStates
                    function onScreenUnlockFailedChanged() {
                        if (GlobalStates.screenUnlockFailed) wrongPasswordShakeAnim.restart();
                    }
                }

                // We're drawing dots manually
                property bool materialShapeChars: Config.options.lock.materialShapeChars
                color: ColorUtils.transparentize(Appearance.colors.colOnLayer1, materialShapeChars ? 1 : 0)
                Loader {
                    active: passwordBox.materialShapeChars
                    anchors {
                        fill: parent
                        leftMargin: passwordBox.padding
                        rightMargin: passwordBox.padding
                    }
                    sourceComponent: PasswordChars {
                        length: root.context.currentText.length
                        selectionStart: passwordBox.selectionStart
                        selectionEnd: passwordBox.selectionEnd
                        cursorPosition: passwordBox.cursorPosition
                    }
                }
            }

            ToolbarButton {
                id: confirmButton
                implicitWidth: height
                toggled: true
                enabled: !root.context.unlockInProgress
                colBackgroundToggled: Appearance.colors.colPrimary

                onClicked: root.context.tryUnlock()

                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    horizontalAlignment: Text.AlignHCenter
                    verticalAlignment: Text.AlignVCenter
                    iconSize: 24
                    text: {
                        if (root.context.targetAction === LockContext.ActionEnum.Unlock) {
                            return root.ctrlHeld ? "coffee" : "arrow_right_alt";
                        } else if (root.context.targetAction === LockContext.ActionEnum.Poweroff) {
                            return "power_settings_new";
                        } else if (root.context.targetAction === LockContext.ActionEnum.Reboot) {
                            return "restart_alt";
                        }
                    }
                    color: confirmButton.enabled ? Appearance.colors.colOnPrimary : Appearance.colors.colSubtext
                }
            }
        }

        // Ashura: on-screen keyboard under the password box, for a faulty keyboard.
        LockKeyboard {
            id: lockKeyboard
            Layout.alignment: Qt.AlignHCenter
            visible: root.oskOpen
            onTyped: text => {
                root.context.resetClearTimer();
                root.context.currentText += text;
            }
            onBackspace: {
                root.context.resetClearTimer();
                root.context.currentText = root.context.currentText.slice(0, -1);
            }
            onSubmit: root.context.tryUnlock(false)
        }
    }

    // Controls: keyboard, layout, battery, sleep, power off, restart
    Toolbar {
        id: controls
        anchors {
            horizontalCenter: parent.horizontalCenter
            bottom: parent.bottom
            bottomMargin: 24
        }
        scale: root.toolbarScale
        opacity: root.toolbarOpacity

        IconToolbarButton {
            text: "keyboard"
            toggled: root.oskOpen
            onClicked: root.oskOpen = !root.oskOpen
        }
        StyledText {
            Layout.leftMargin: 4
            Layout.rightMargin: 8
            text: HyprlandXkb.currentLayoutCode
            color: Appearance.colors.colOnSurfaceVariant
        }
        // Keyboard layout (Fcitx)
        Bar.SysTray {
            Layout.rightMargin: 6
            Layout.alignment: Qt.AlignVCenter
            showSeparator: false
            showOverflowMenu: false
            pinnedItems: SystemTray.items.values.filter(i => i.id == "Fcitx")
            visible: pinnedItems.length > 0
        }
        IconAndTextPair {
            visible: Battery.available
            icon: Battery.isCharging ? "bolt" : "battery_android_full"
            text: Math.round(Battery.percentage * 100)
            color: (Battery.isLow && !Battery.isCharging) ? Appearance.colors.colError : Appearance.colors.colOnSurfaceVariant
        }
        IconToolbarButton {
            id: sleepButton
            onClicked: Session.suspend()
            text: "dark_mode"
        }
        PasswordGuardedIconToolbarButton {
            id: powerButton
            text: "power_settings_new"
            targetAction: LockContext.ActionEnum.Poweroff
        }
        PasswordGuardedIconToolbarButton {
            id: rebootButton
            text: "restart_alt"
            targetAction: LockContext.ActionEnum.Reboot
        }
    }

    component PasswordGuardedIconToolbarButton: IconToolbarButton {
        id: guardedBtn
        required property var targetAction

        toggled: root.context.targetAction === guardedBtn.targetAction

        onClicked: {
            if (!root.requirePasswordToPower) {
                root.context.unlocked(guardedBtn.targetAction);
                return;
            }
            if (root.context.targetAction === guardedBtn.targetAction) {
                root.context.resetTargetAction();
            } else {
                root.context.targetAction = guardedBtn.targetAction;
                root.context.shouldReFocus();
            }
        }
    }

    component IconAndTextPair: Row {
        id: pair
        required property string icon
        required property string text
        property color color: Appearance.colors.colOnSurfaceVariant

        spacing: 4
        Layout.fillHeight: true
        Layout.leftMargin: 10
        Layout.rightMargin: 10
        

        MaterialSymbol {
            anchors.verticalCenter: parent.verticalCenter
            fill: 1
            text: pair.icon
            iconSize: Appearance.font.pixelSize.huge
            animateChange: true
            color: pair.color
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            text: pair.text
            color: pair.color
        }
    }
}
