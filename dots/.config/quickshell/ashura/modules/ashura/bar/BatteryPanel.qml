import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell.Services.UPower

// Ashura: hover the bar's battery for this panel (layout A). The charge as a
// big number with the state and time left beside it, a level bar in the
// colour of the power profile, the three profiles as buttons, and power draw
// and health at the bottom. It stays open while the pointer is on it, so the
// profile buttons can be clicked.
HoverPanel {
    id: root
    namespace: "quickshell:batteryPanel"
    contentWidth: 320
    contentHeight: 262

    function profileColour(profile) {
        return profile === PowerProfile.PowerSaver ? "#7fcf8a"
            : profile === PowerProfile.Performance ? "#ff8a5c" : Appearance.colors.colPrimary;
    }
    function profileInk(profile) {
        return profile === PowerProfile.PowerSaver ? "#0f2412"
            : profile === PowerProfile.Performance ? "#2b1206" : Appearance.colors.colOnPrimary;
    }
    function duration(seconds) {
        const h = Math.floor(seconds / 3600);
        const m = Math.round((seconds % 3600) / 60);
        return h > 0 ? Translation.tr("%1 h %2 min").arg(h).arg(m) : Translation.tr("%1 min").arg(m);
    }
    readonly property bool full: Battery.chargeState === UPowerDeviceState.FullyCharged || Battery.percentage > 0.995
    readonly property string stateText: Battery.isCharging ? Translation.tr("Charging")
        : full && !UPower.onBattery ? Translation.tr("Full, plugged in")
        : !UPower.onBattery ? Translation.tr("Plugged in")
        : Translation.tr("On battery")
    readonly property string timeText: {
        if (Battery.isCharging && Battery.timeToFull > 0) return Translation.tr("full in %1").arg(duration(Battery.timeToFull));
        if (UPower.onBattery && Battery.timeToEmpty > 0) return Translation.tr("%1 left").arg(duration(Battery.timeToEmpty));
        return "";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        RowLayout {
            Layout.fillWidth: true
            spacing: 14
            StyledText {
                text: `${Math.round(Battery.percentage * 100)}%`
                font.family: Appearance.font.family.expressive
                font.pixelSize: 46
                font.weight: Font.DemiBold
                color: Battery.isLowAndNotCharging ? Appearance.colors.colError : Appearance.colors.colOnLayer1
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 0
                RowLayout {
                    spacing: 4
                    MaterialSymbol {
                        visible: Battery.isCharging || !UPower.onBattery
                        text: Battery.isCharging ? "bolt" : "power"
                        iconSize: 18
                        fill: 1
                        color: Appearance.colors.colPrimary
                    }
                    StyledText {
                        text: root.stateText
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer1
                    }
                }
                StyledText {
                    visible: text !== ""
                    text: root.timeText
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }
        }

        // Level
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 10
            radius: 5
            color: Appearance.colors.colLayer2
            Rectangle {
                height: parent.height
                radius: 5
                width: parent.width * Battery.percentage
                color: Battery.isLowAndNotCharging ? Appearance.colors.colError : root.profileColour(PowerProfiles.profile)
                Behavior on width { NumberAnimation { duration: 400; easing.type: Easing.OutCubic } }
                Behavior on color { ColorAnimation { duration: 250 } }
            }
        }

        StyledText {
            Layout.topMargin: 2
            text: Translation.tr("Power profile")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: [
                    { profile: PowerProfile.PowerSaver, name: Translation.tr("Saver"), icon: "energy_savings_leaf" },
                    { profile: PowerProfile.Balanced, name: Translation.tr("Balanced"), icon: "airwave" },
                    { profile: PowerProfile.Performance, name: Translation.tr("Performance"), icon: "local_fire_department" }
                ]
                delegate: RippleButton {
                    id: profileButton
                    required property var modelData
                    readonly property bool active: PowerProfiles.profile === modelData.profile
                    visible: modelData.profile !== PowerProfile.Performance || PowerProfiles.hasPerformanceProfile
                    Layout.fillWidth: true
                    implicitHeight: 58
                    buttonRadius: Appearance.rounding.normal
                    colBackground: Appearance.colors.colLayer2
                    toggled: active
                    colBackgroundToggled: root.profileColour(modelData.profile)
                    colBackgroundToggledHover: root.profileColour(modelData.profile)
                    onClicked: PowerProfiles.profile = modelData.profile
                    contentItem: ColumnLayout {
                        anchors.centerIn: parent
                        spacing: 2
                        MaterialSymbol {
                            Layout.alignment: Qt.AlignHCenter
                            text: profileButton.modelData.icon
                            iconSize: 22
                            fill: profileButton.active ? 1 : 0
                            color: profileButton.active ? root.profileInk(profileButton.modelData.profile) : Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            Layout.alignment: Qt.AlignHCenter
                            text: profileButton.modelData.name
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: profileButton.active ? root.profileInk(profileButton.modelData.profile) : Appearance.colors.colOnLayer2
                        }
                    }
                }
            }
        }

        Item { Layout.fillHeight: true }

        StyledText {
            Layout.fillWidth: true
            text: [
                Battery.energyRate > 0.05 ? Translation.tr("Power draw %1 W").arg(Battery.energyRate.toFixed(1)) : "",
                Battery.health > 0.5 ? Translation.tr("Health %1%").arg(Battery.health.toFixed(0)) : ""
            ].filter(s => s !== "").join("  ·  ")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
        }
    }
}
