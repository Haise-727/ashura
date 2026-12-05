import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The lock screen (Super+L) and the battery.
ContentPage {
    forceWidth: true

    ContentSection {
        icon: "lock"
        title: Translation.tr("Lock screen")

        ConfigSwitch {
            buttonIcon: "login"
            text: Translation.tr("Lock right after logging in")
            subtext: Translation.tr("For autologin without a login screen")
            checked: Config.options.lock.launchOnStartup
            onCheckedChanged: Config.options.lock.launchOnStartup = checked
        }
        ConfigSwitch {
            buttonIcon: "key_vertical"
            text: Translation.tr("Unlock the keyring too")
            subtext: Translation.tr("Saved passwords (the browser's, for one) open with your login")
            checked: Config.options.lock.security.unlockKeyring
            onCheckedChanged: Config.options.lock.security.unlockKeyring = checked
        }
        ConfigSwitch {
            buttonIcon: "settings_power"
            text: Translation.tr("Ask for the password to shut down or restart from the lock screen")
            subtext: Translation.tr("Holding the power button still works; this only stops accidents")
            checked: Config.options.lock.security.requirePasswordToPower
            onCheckedChanged: Config.options.lock.security.requirePasswordToPower = checked
        }
        ConfigSwitch {
            buttonIcon: "shapes"
            text: Translation.tr("Draw typed characters as shapes")
            subtext: Translation.tr("Off: plain dots")
            checked: Config.options.lock.materialShapeChars
            onCheckedChanged: Config.options.lock.materialShapeChars = checked
        }
        ConfigSwitch {
            buttonIcon: "blur_on"
            text: Translation.tr("Blur the wallpaper")
            checked: Config.options.lock.blur.enable
            onCheckedChanged: Config.options.lock.blur.enable = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.lock.blur.enable
            ConfigSpinBox {
                icon: "blur_medium"
                text: Translation.tr("Blur amount")
                value: Config.options.lock.blur.radius
                from: 10
                to: 200
                stepSize: 10
                onValueChanged: Config.options.lock.blur.radius = value
            }
            ConfigSpinBox {
                icon: "loupe"
                text: Translation.tr("Zoom in (%)")
                value: Math.round(Config.options.lock.blur.extraZoom * 100)
                from: 100
                to: 150
                stepSize: 2
                onValueChanged: Config.options.lock.blur.extraZoom = value / 100
            }
        }
        ConfigSwitch {
            buttonIcon: "fingerprint"
            text: Translation.tr("Use Hyprlock instead")
            subtext: Translation.tr("A separate locker, mainly for fingerprint unlock. It does not have this lock screen's look.")
            checked: Config.options.lock.useHyprlock
            onCheckedChanged: Config.options.lock.useHyprlock = checked
        }
    }

    ContentSection {
        icon: "battery_android_full"
        title: Translation.tr("Battery")

        ConfigRow {
            uniform: true
            ConfigSpinBox {
                icon: "battery_alert"
                text: Translation.tr("Low warning at (%)")
                value: Config.options.battery.low
                from: 0
                to: 100
                stepSize: 5
                onValueChanged: Config.options.battery.low = value
            }
            ConfigSpinBox {
                icon: "dangerous"
                text: Translation.tr("Critical at (%)")
                value: Config.options.battery.critical
                from: 0
                to: 100
                stepSize: 1
                onValueChanged: Config.options.battery.critical = value
            }
        }
        ConfigSwitch {
            buttonIcon: "bedtime"
            text: Translation.tr("Suspend when the battery runs out")
            checked: Config.options.battery.automaticSuspend
            onCheckedChanged: Config.options.battery.automaticSuspend = checked
        }
        ConfigSpinBox {
            enabled: Config.options.battery.automaticSuspend
            icon: "battery_0_bar"
            text: Translation.tr("Suspend at (%)")
            value: Config.options.battery.suspend
            from: 0
            to: 100
            stepSize: 1
            onValueChanged: Config.options.battery.suspend = value
        }
        ConfigSpinBox {
            icon: "battery_charging_full"
            text: Translation.tr("\"Unplug now\" note at (%)")
            subtext: Translation.tr("101 turns it off")
            value: Config.options.battery.full
            from: 50
            to: 101
            stepSize: 1
            onValueChanged: Config.options.battery.full = value
        }
        ConfigSwitch {
            buttonIcon: "notification_sound"
            text: Translation.tr("Play a sound with battery warnings")
            checked: Config.options.sounds.battery
            onCheckedChanged: Config.options.sounds.battery = checked
        }
    }
}
