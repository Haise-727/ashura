import qs.modules.common
import qs.services
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
pragma Singleton
pragma ComponentBehavior: Bound

Singleton {
    id: root
    property bool barOpen: true
    property bool crosshairOpen: false
    property bool sidebarLeftOpen: false
    property string sidebarLeftTab: ""   // Ashura: "translator" or "booru"; the edge rail picks the tab to open on
    property bool sidebarRightOpen: false
    property bool oskOpen: false
    property bool overlayOpen: false
    property bool overviewOpen: false
    signal dashboardRequested(int tab)   // Ashura: search opens a dashboard tab
    property bool regionSelectorOpen: false
    property bool searchOpen: false
    property bool screenLocked: false
    property bool screenLockContainsCharacters: false
    property bool screenUnlockFailed: false
    property bool sessionOpen: false
    property bool musicPlayerOpen: false // Ashura: the full music player
    property bool musicBarShown: false   // Ashura: the music bar is up (the lyrics caption stands aside)
    property var islands: ({})           // Ashura: screen name -> the island's width now (the lyrics capsule sits beside it)
    property var islandsTucked: ({})     // Ashura: screen name -> the bar has slid away (the capsule takes its place)
    property int barPanelsOpen: 0        // Ashura: bar hover panels (dashboard, mixer, battery) that are open
    property bool dashboardOpen: false   // Ashura: the dashboard is out (the bar turns solid under frosted glass)
    property bool superDown: false
    property bool superReleaseMightTrigger: true
    property bool wallpaperSelectorOpen: false
    property bool workspaceShowNumbers: false

    onSidebarRightOpenChanged: {
        if (GlobalStates.sidebarRightOpen) {
            Notifications.timeoutAll();
            Notifications.markAllRead();
        }
    }

    GlobalShortcut {
        name: "workspaceNumber"
        description: "Hold to show workspace numbers, release to show icons"

        onPressed: {
            root.superDown = true
        }
        onReleased: {
            root.superDown = false
        }
    }
}