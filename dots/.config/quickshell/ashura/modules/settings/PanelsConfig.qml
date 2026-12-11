import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// The right sidebar, the left rail, notifications and the on-screen keyboard.
ContentPage {
    forceWidth: true

    ContentSection {
        icon: "right_panel_open"
        title: Translation.tr("Right sidebar")
        description: Translation.tr("Which toggles show, and their order, is picked in the sidebar itself: the pencil button under the toggles.")

        ContentSubsection {
            title: Translation.tr("Quick toggles look")
            ConfigSelectionArray {
                currentValue: Config.options.sidebar.quickToggles.style
                onSelected: newValue => Config.options.sidebar.quickToggles.style = newValue
                options: [
                    { displayName: Translation.tr("Round buttons"), icon: "radio_button_checked", value: "classic" },
                    { displayName: Translation.tr("Tiles"), icon: "view_quilt", value: "android" }
                ]
            }
        }
        ConfigSpinBox {
            visible: Config.options.sidebar.quickToggles.style === "classic"
            icon: "view_week"
            text: Translation.tr("Buttons in a row")
            value: Config.options.sidebar.quickToggles.classic.perRow
            from: 3
            to: 8
            stepSize: 1
            onValueChanged: Config.options.sidebar.quickToggles.classic.perRow = value
        }
        ConfigSpinBox {
            visible: Config.options.sidebar.quickToggles.style === "android"
            icon: "splitscreen_left"
            text: Translation.tr("Tile columns")
            value: Config.options.sidebar.quickToggles.android.columns
            from: 1
            to: 8
            stepSize: 1
            onValueChanged: Config.options.sidebar.quickToggles.android.columns = value
        }
        ConfigSwitch {
            buttonIcon: "tune"
            text: Translation.tr("Sliders under the toggles")
            checked: Config.options.sidebar.quickSliders.enable
            onCheckedChanged: Config.options.sidebar.quickSliders.enable = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.sidebar.quickSliders.enable
            ConfigSwitch {
                buttonIcon: "brightness_6"
                text: Translation.tr("Brightness")
                checked: Config.options.sidebar.quickSliders.showBrightness
                onCheckedChanged: Config.options.sidebar.quickSliders.showBrightness = checked
            }
            ConfigSwitch {
                buttonIcon: "volume_up"
                text: Translation.tr("Volume")
                checked: Config.options.sidebar.quickSliders.showVolume
                onCheckedChanged: Config.options.sidebar.quickSliders.showVolume = checked
            }
            ConfigSwitch {
                buttonIcon: "mic"
                text: Translation.tr("Mic")
                checked: Config.options.sidebar.quickSliders.showMic
                onCheckedChanged: Config.options.sidebar.quickSliders.showMic = checked
            }
        }
        ConfigSwitch {
            buttonIcon: "bolt"
            text: Translation.tr("Keep it ready in memory")
            subtext: Translation.tr("Opens with no delay, for about 15 MB of memory")
            checked: Config.options.sidebar.keepRightSidebarLoaded
            onCheckedChanged: Config.options.sidebar.keepRightSidebarLoaded = checked
        }

        ContentSubsection {
            title: Translation.tr("Header banner")
        }
        ConfigSwitch {
            buttonIcon: "wallpaper"
            text: Translation.tr("Wallpaper behind the date")
            subtext: Translation.tr("Made 3 s after a wallpaper settles, so flipping through them costs nothing")
            checked: Config.options.sidebar.banner.enable
            onCheckedChanged: Config.options.sidebar.banner.enable = checked
        }
        ConfigSwitch {
            enabled: Config.options.sidebar.banner.enable
            buttonIcon: "person"
            text: Translation.tr("Character standing over it")
            subtext: Translation.tr("Cut out by the wallpaper outlines. A wallpaper without one shows alone")
            checked: Config.options.sidebar.banner.character
            onCheckedChanged: Config.options.sidebar.banner.character = checked
        }
        ConfigSpinBox {
            enabled: Config.options.sidebar.banner.enable
            icon: "height"
            text: Translation.tr("Header height")
            value: Config.options.sidebar.banner.height
            from: 240
            to: 480
            stepSize: 10
            onValueChanged: Config.options.sidebar.banner.height = value
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.sidebar.banner.enable
            ConfigSpinBox {
                icon: "blur_on"
                text: Translation.tr("Blur behind a character (%)")
                value: Config.options.sidebar.banner.blurWithCharacter
                from: 0
                to: 100
                stepSize: 5
                onValueChanged: Config.options.sidebar.banner.blurWithCharacter = value
            }
            ConfigSpinBox {
                icon: "blur_linear"
                text: Translation.tr("Blur without one (%)")
                value: Config.options.sidebar.banner.blurAlone
                from: 0
                to: 100
                stepSize: 5
                onValueChanged: Config.options.sidebar.banner.blurAlone = value
            }
        }

        ContentSubsection {
            title: Translation.tr("Docker")
        }
        ConfigSwitch {
            buttonIcon: "deployed_code"
            text: Translation.tr("Docker bar at the bottom")
            subtext: Translation.tr("Opens into containers, images and volumes. A badge counts what changed since you last looked")
            checked: Config.options.sidebar.docker.enable
            onCheckedChanged: Config.options.sidebar.docker.enable = checked
        }
    }

    ContentSection {
        icon: "left_panel_open"
        title: Translation.tr("Left sidebar")
        description: Translation.tr("The rail on the left edge: Translator, Booru and Images.")

        ConfigSwitch {
            buttonIcon: "translate"
            text: Translation.tr("Translator")
            checked: Config.options.sidebar.translator.enable
            onCheckedChanged: Config.options.sidebar.translator.enable = checked
        }
        ConfigRow {
            uniform: true
            enabled: Config.options.sidebar.translator.enable
            ConfigTextField {
                text: Translation.tr("From")
                fieldWidth: 110
                placeholder: "auto"
                value: Config.options.language.translator.sourceLanguage
                onCommitted: v => Config.options.language.translator.sourceLanguage = v.trim() || "auto"
            }
            ConfigTextField {
                text: Translation.tr("To")
                fieldWidth: 110
                placeholder: "auto"
                value: Config.options.language.translator.targetLanguage
                onCommitted: v => Config.options.language.translator.targetLanguage = v.trim() || "auto"
            }
        }
        ConfigSpinBox {
            enabled: Config.options.sidebar.translator.enable
            icon: "hourglass_empty"
            text: Translation.tr("Wait after typing before translating (ms)")
            value: Config.options.sidebar.translator.delay
            from: 0
            to: 2000
            stepSize: 50
            onValueChanged: Config.options.sidebar.translator.delay = value
        }
        ConfigSwitch {
            buttonIcon: "bookmark_heart"
            text: Translation.tr("Booru (anime art search)")
            checked: Config.options.policies.weeb === 1
            onCheckedChanged: Config.options.policies.weeb = checked ? 1 : 0
        }
        ConfigSpinBox {
            enabled: Config.options.policies.weeb === 1
            icon: "photo_library"
            text: Translation.tr("Pictures per search")
            value: Config.options.sidebar.booru.limit
            from: 5
            to: 100
            stepSize: 5
            onValueChanged: Config.options.sidebar.booru.limit = value
        }
        ConfigTextField {
            enabled: Config.options.policies.weeb === 1
            icon: "person"
            text: Translation.tr("Zerochan user name")
            subtext: Translation.tr("Zerochan asks for one before it answers")
            value: Config.options.sidebar.booru.zerochan.username === "[unset]" ? "" : Config.options.sidebar.booru.zerochan.username
            placeholder: Translation.tr("not set")
            fieldWidth: 180
            onCommitted: v => Config.options.sidebar.booru.zerochan.username = v.trim() || "[unset]"
        }
    }

    ContentSection {
        icon: "notifications"
        title: Translation.tr("Notifications")

        ConfigSpinBox {
            icon: "av_timer"
            text: Translation.tr("How long a popup stays (ms)")
            subtext: Translation.tr("When the app does not say")
            value: Config.options.notifications.timeout
            from: 1000
            to: 60000
            stepSize: 1000
            onValueChanged: Config.options.notifications.timeout = value
        }
        ConfigSwitch {
            buttonIcon: "monitor"
            text: Translation.tr("Popups on one screen only")
            checked: Config.options.notifications.forceMonitor.enable
            onCheckedChanged: Config.options.notifications.forceMonitor.enable = checked
        }
        ConfigTextField {
            enabled: Config.options.notifications.forceMonitor.enable
            text: Translation.tr("That screen")
            subtext: Translation.tr("Its name, such as eDP-1 (hyprctl monitors lists them)")
            placeholder: "eDP-1"
            fieldWidth: 160
            value: Config.options.notifications.forceMonitor.name
            onCommitted: v => Config.options.notifications.forceMonitor.name = v.trim()
        }
    }

    ContentSection {
        icon: "keyboard"
        title: Translation.tr("On-screen keyboard")

        ContentSubsection {
            title: Translation.tr("Layout")
            ConfigSelectionArray {
                currentValue: ["English (US)", "German", "Russian"].includes(Config.options.osk.layout) ? Config.options.osk.layout : "English (US)"
                onSelected: newValue => Config.options.osk.layout = newValue
                options: [
                    { displayName: Translation.tr("English (US)"), value: "English (US)" },
                    { displayName: Translation.tr("German"), value: "German" },
                    { displayName: Translation.tr("Russian"), value: "Russian" }
                ]
            }
        }
        ConfigSwitch {
            buttonIcon: "keep"
            text: Translation.tr("Pinned when it opens")
            subtext: Translation.tr("Windows make room for it instead of going under it")
            checked: Config.options.osk.pinnedOnStartup
            onCheckedChanged: Config.options.osk.pinnedOnStartup = checked
        }
    }
}
