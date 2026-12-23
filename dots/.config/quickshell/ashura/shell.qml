//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Remove two slashes below and adjust the value to change the UI scale
////@ pragma Env QT_SCALE_FACTOR=1

import "modules/common"
import "services"
import "panelFamilies"

import QtQuick
import QtQuick.Window
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

ShellRoot {
    id: root

    // Stuff for every panel family
    ReloadPopup {}

    Component.onCompleted: {
        MaterialThemeLoader.reapplyTheme()
        Hyprsunset.load()
        ConflictKiller.load()
        Cliphist.refresh()
        Wallpapers.load()
        AutoPause.load() // Ashura: one player at a time
        PaperMusic.load() // Ashura: wallpaper music (the wallsong tool)
        AgentSessions.load() // Ashura: coding agents that need you or finished
        BorderPulse.load() // Ashura: window border follows the music
    }


    LazyLoader {
        active: Config.ready
        component: AshuraFamily {}
    }
}

