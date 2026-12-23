//@ pragma UseQApplication
//@ pragma Env QS_NO_RELOAD_POPUP=1
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
//@ pragma Env QT_QUICK_FLICKABLE_WHEEL_DECELERATION=10000

// Adjust this to make the app smaller or larger
//@ pragma Env QT_SCALE_FACTOR=1

import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Window
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions as CF
import qs.modules.ashura.wallpaperFx
import qs.modules.settings
// Pages load by path, which the module scanner does not follow: a module a
// page needs must be imported here (WallpaperMusicConfig: the grid tiles).
import qs.modules.ashura.wallpaperSelector

// Ashura Settings. Laid out like GNOME Settings: a sidebar with a search
// field and the pages in groups, and on the right the page's title over
// cards of options. The search looks through every label on every page.
ApplicationWindow {
    id: root
    property int currentPage: 0
    property string query: ""
    property var labels: ({}) // page component -> every label on that page (for search)

    property var pages: [
        { group: Translation.tr("Look"), name: Translation.tr("Appearance"), icon: "palette",
          about: Translation.tr("Colours, light or dark, transparency, fonts"),
          component: "modules/settings/LookConfig.qml" },
        { group: Translation.tr("Look"), name: Translation.tr("Bar"), icon: "toast", iconRotation: 180,
          about: Translation.tr("Where the bar sits, its style, workspaces and tray"),
          component: "modules/settings/BarConfig.qml" },
        { group: Translation.tr("Look"), name: Translation.tr("Sidebars & popups"), icon: "side_navigation",
          about: Translation.tr("Quick toggles, the left rail, notifications, on-screen keyboard"),
          component: "modules/settings/PanelsConfig.qml" },
        { group: Translation.tr("Look"), name: Translation.tr("Desktop & edges"), icon: "desktop_windows",
          about: Translation.tr("Desktop clock, dashboard, screen edges, background motion"),
          component: "modules/settings/DesktopConfig.qml" },
        { group: Translation.tr("Look"), name: Translation.tr("Wallpapers"), icon: "wallpaper",
          about: Translation.tr("Wallpaper folders and how a change is drawn"),
          component: "modules/settings/WallpapersConfig.qml" },
        { group: Translation.tr("Features"), name: Translation.tr("Search"), icon: "search",
          about: Translation.tr("Search and menu, the workspace overview, the cheat sheet"),
          component: "modules/settings/SearchConfig.qml" },
        { group: Translation.tr("Features"), name: Translation.tr("Music"), icon: "graphic_eq",
          about: Translation.tr("Players, sources, Spotify, visualizers, song recognition"),
          component: "modules/settings/MusicConfig.qml" },
        { group: Translation.tr("Features"), name: Translation.tr("Wallpaper music"), icon: "music_note",
          about: Translation.tr("A song for each wallpaper, how it fades, sound inside live wallpapers"),
          component: "modules/settings/WallpaperMusicConfig.qml" },
        { group: Translation.tr("Features"), name: Translation.tr("Cockpits"), icon: "rocket_launch",
          about: Translation.tr("Repos with a workspace space of their own"),
          component: "modules/settings/CockpitConfig.qml" },
        { group: Translation.tr("System"), name: Translation.tr("Lock & battery"), icon: "lock",
          about: Translation.tr("Lock screen, battery warnings and suspend"),
          component: "modules/settings/LockConfig.qml" },
        { group: Translation.tr("System"), name: Translation.tr("System"), icon: "tune",
          about: Translation.tr("Sound, night light, time, screenshots, apps, hidden pictures"),
          component: "modules/settings/SystemConfig.qml" },
        { group: Translation.tr("System"), name: Translation.tr("Advanced"), icon: "construction",
          about: Translation.tr("The config file, colour generation, workarounds"),
          component: "modules/settings/AdvancedConfig.qml" },
        { group: Translation.tr("System"), name: Translation.tr("About"), icon: "info",
          about: Translation.tr("Ashura and this system"),
          component: "modules/settings/About.qml" }
    ]

    // What the sidebar lists: every page, or with a search only the pages
    // that have a match, each with the labels that matched.
    readonly property var shown: {
        const words = root.query.toLowerCase().split(/\s+/).filter(w => w.length > 0);
        return root.pages.map((page, index) => {
            if (words.length === 0) return { index, page, hits: [] };
            const all = (root.labels[page.component] ?? []);
            const has = s => words.every(w => s.toLowerCase().includes(w));
            const hits = all.filter(has);
            const nameHit = has(`${page.name} ${page.about}`);
            return (nameHit || hits.length > 0) ? { index, page, hits: hits.slice(0, 3) } : null;
        }).filter(x => x !== null);
    }

    // Read each page's labels once, for the search
    Instantiator {
        model: root.pages
        delegate: FileView {
            required property var modelData
            path: Quickshell.shellPath(modelData.component)
            onLoaded: {
                const found = [];
                const re = /tr\("((?:[^"\\]|\\.)*)"\)/g;
                let m;
                while ((m = re.exec(text())) !== null) {
                    const s = m[1].replace(/\\n/g, " ").replace(/\\"/g, '"');
                    if (s.length > 2 && !s.includes("%") && !found.includes(s)) found.push(s);
                }
                const next = Object.assign({}, root.labels);
                next[modelData.component] = found;
                root.labels = next;
            }
        }
    }

    visible: true
    onClosing: Qt.quit()
    title: "Ashura Settings"

    // Search opens a page, and a section on it: ASHURA_SETTINGS_PAGE / _SECTION.
    readonly property string wantedSection: Quickshell.env("ASHURA_SETTINGS_SECTION") ?? ""
    function showSection(page) {
        if (!root.wantedSection || !page) return;
        const find = item => {
            if (item.title === Translation.tr(root.wantedSection) && item.contentData !== undefined) return item;
            for (const child of item.children) {
                const hit = find(child);
                if (hit) return hit;
            }
            return null;
        };
        const section = find(page.contentItem);
        if (section)
            page.contentY = Math.max(0, Math.min(section.mapToItem(page.contentItem, 0, 0).y - 8,
                page.contentHeight - page.height));
    }
    Timer { id: sectionTimer; interval: 350; onTriggered: root.showSection(pageLoader.item) }

    Component.onCompleted: {
        root.currentPage = Math.max(0, Math.min(root.pages.length - 1, Number(Quickshell.env("ASHURA_SETTINGS_PAGE") || 0)))
        sectionTimer.start()
        MaterialThemeLoader.reapplyTheme()
        Config.readWriteDelay = 0 // Settings app always only sets one var at a time so delay isn't needed
    }

    minimumWidth: 760
    minimumHeight: 500
    width: 1100
    height: 760
    color: Appearance.m3colors.m3background

    function go(index) {
        if (index >= 0 && index < root.pages.length) root.currentPage = index;
    }

    Shortcut { sequence: "Ctrl+F"; onActivated: searchField.forceActiveFocus() }
    Shortcut { sequence: "Ctrl+PgDown"; onActivated: root.go(Math.min(root.currentPage + 1, root.pages.length - 1)) }
    Shortcut { sequence: "Ctrl+PgUp"; onActivated: root.go(Math.max(root.currentPage - 1, 0)) }
    Shortcut { sequence: "Ctrl+Tab"; onActivated: root.go((root.currentPage + 1) % root.pages.length) }
    Shortcut { sequence: "Ctrl+Shift+Tab"; onActivated: root.go((root.currentPage - 1 + root.pages.length) % root.pages.length) }
    Shortcut { sequence: "Ctrl+W"; onActivated: root.close() }

    RowLayout {
        anchors.fill: parent
        anchors.margins: 8
        spacing: 8

        // ---------------- sidebar
        Rectangle {
            Layout.fillHeight: true
            Layout.preferredWidth: root.width > 920 ? 250 : 210
            radius: Appearance.rounding.windowRounding - 8
            color: Appearance.m3colors.m3surfaceContainerLow

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 10
                spacing: 10

                // Mark and name
                RowLayout {
                    Layout.leftMargin: 4
                    Layout.topMargin: 4
                    spacing: 10
                    Rectangle {
                        implicitWidth: 34
                        implicitHeight: 34
                        radius: Appearance.rounding.small
                        color: Appearance.colors.colPrimary
                        StyledText {
                            anchors.centerIn: parent
                            text: "阿"
                            font.pixelSize: 19
                            color: Appearance.colors.colOnPrimary
                        }
                    }
                    StyledText {
                        text: Translation.tr("Settings")
                        font {
                            family: Appearance.font.family.title
                            pixelSize: Appearance.font.pixelSize.larger
                            weight: Font.DemiBold
                        }
                        color: Appearance.colors.colOnLayer0
                    }
                }

                // Search
                Rectangle {
                    Layout.fillWidth: true
                    implicitHeight: 38
                    radius: 19
                    color: Appearance.colors.colLayer1
                    border.width: searchField.activeFocus ? 2 : 0
                    border.color: Appearance.colors.colPrimary
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 12
                        anchors.rightMargin: 8
                        spacing: 6
                        MaterialSymbol {
                            text: "search"
                            iconSize: 20
                            color: Appearance.colors.colSubtext
                        }
                        TextInput {
                            id: searchField
                            Layout.fillWidth: true
                            clip: true
                            focus: true
                            font.family: Appearance.font.family.main
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer1
                            onTextChanged: root.query = text
                            Keys.onEscapePressed: text = ""
                            Keys.onReturnPressed: if (root.shown.length > 0) root.go(root.shown[0].index)
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: searchField.text === ""
                                text: Translation.tr("Search settings")
                                font.pixelSize: Appearance.font.pixelSize.small
                                color: Appearance.colors.colSubtext
                            }
                        }
                        MaterialSymbol {
                            visible: searchField.text !== ""
                            text: "close"
                            iconSize: 18
                            color: Appearance.colors.colSubtext
                            MouseArea {
                                anchors.fill: parent
                                anchors.margins: -4
                                cursorShape: Qt.PointingHandCursor
                                onClicked: searchField.text = ""
                            }
                        }
                    }
                }

                // Pages
                StyledFlickable {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentHeight: navColumn.implicitHeight
                    ColumnLayout {
                        id: navColumn
                        width: parent.width
                        spacing: 2
                        Repeater {
                            model: root.shown
                            delegate: ColumnLayout {
                                id: navEntry
                                required property var modelData
                                required property int index
                                readonly property bool firstOfGroup: index === 0 || root.shown[index - 1].page.group !== modelData.page.group
                                readonly property bool current: root.currentPage === modelData.index
                                Layout.fillWidth: true
                                spacing: 2

                                StyledText {
                                    visible: navEntry.firstOfGroup && root.query === ""
                                    Layout.leftMargin: 12
                                    Layout.topMargin: navEntry.index === 0 ? 2 : 12
                                    Layout.bottomMargin: 2
                                    text: navEntry.modelData.page.group
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    font.weight: Font.DemiBold
                                    color: Appearance.colors.colSubtext
                                }
                                RippleButton {
                                    Layout.fillWidth: true
                                    implicitHeight: navContent.implicitHeight + 16
                                    buttonRadius: Appearance.rounding.small
                                    toggled: navEntry.current
                                    colBackground: "transparent"
                                    colBackgroundHover: Appearance.colors.colLayer1Hover
                                    colBackgroundToggled: Appearance.colors.colSecondaryContainer
                                    colBackgroundToggledHover: Appearance.colors.colSecondaryContainerHover
                                    colRippleToggled: Appearance.colors.colSecondaryContainerActive
                                    onClicked: root.go(navEntry.modelData.index)
                                    contentItem: ColumnLayout {
                                        id: navContent
                                        spacing: 2
                                        RowLayout {
                                            Layout.leftMargin: 6
                                            spacing: 12
                                            MaterialSymbol {
                                                text: navEntry.modelData.page.icon
                                                rotation: navEntry.modelData.page.iconRotation ?? 0
                                                iconSize: 20
                                                fill: navEntry.current ? 1 : 0
                                                color: navEntry.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            }
                                            StyledText {
                                                Layout.fillWidth: true
                                                text: navEntry.modelData.page.name
                                                font.pixelSize: Appearance.font.pixelSize.small
                                                font.weight: navEntry.current ? Font.DemiBold : Font.Normal
                                                color: navEntry.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer1
                                            }
                                        }
                                        // Labels on this page that matched the search
                                        Repeater {
                                            model: navEntry.modelData.hits
                                            delegate: StyledText {
                                                required property string modelData
                                                Layout.fillWidth: true
                                                Layout.leftMargin: 38
                                                elide: Text.ElideRight
                                                text: modelData
                                                font.pixelSize: Appearance.font.pixelSize.smaller
                                                color: Appearance.colors.colSubtext
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        StyledText {
                            visible: root.shown.length === 0
                            Layout.fillWidth: true
                            Layout.margins: 12
                            wrapMode: Text.Wrap
                            text: Translation.tr("Nothing matches \"%1\"").arg(root.query)
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
            }
        }

        // ---------------- page
        ColumnLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            spacing: 0

            // Page title
            Item {
                Layout.fillWidth: true
                implicitHeight: 74
                ColumnLayout {
                    anchors.left: parent.left
                    anchors.right: closeButton.left
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.leftMargin: 24
                    spacing: 0
                    StyledText {
                        text: root.pages[root.currentPage].name
                        font {
                            family: Appearance.font.family.title
                            pixelSize: Appearance.font.pixelSize.title
                            weight: Font.DemiBold
                        }
                        color: Appearance.colors.colOnLayer0
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.pages[root.currentPage].about
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                    }
                }
                RippleButton {
                    id: closeButton
                    visible: Config.options?.windows.showTitlebar ?? true
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.rightMargin: 8
                    buttonRadius: Appearance.rounding.full
                    implicitWidth: 36
                    implicitHeight: 36
                    onClicked: root.close()
                    contentItem: MaterialSymbol {
                        anchors.centerIn: parent
                        horizontalAlignment: Text.AlignHCenter
                        text: "close"
                        iconSize: 20
                    }
                    StyledToolTip { text: Translation.tr("Close (Ctrl+W)") }
                }
            }

            Loader {
                id: pageLoader
                Layout.fillWidth: true
                Layout.fillHeight: true
                active: Config.ready
                Component.onCompleted: source = root.pages[root.currentPage].component

                Connections {
                    target: root
                    function onCurrentPageChanged() {
                        switchAnim.complete();
                        switchAnim.start();
                    }
                }

                SequentialAnimation {
                    id: switchAnim
                    NumberAnimation {
                        target: pageLoader
                        properties: "opacity"
                        from: 1
                        to: 0
                        duration: 90
                        easing.type: Easing.InQuad
                    }
                    PropertyAction {
                        target: pageLoader
                        property: "source"
                        value: root.pages[root.currentPage].component
                    }
                    NumberAnimation {
                        target: pageLoader
                        properties: "opacity"
                        from: 0
                        to: 1
                        duration: 180
                        easing.type: Easing.OutQuad
                    }
                }
            }
        }
    }

    // Folder and file picking for every page (FolderChooser). Made only
    // while it is open (a WindowDialog shows until it has animated shut once).
    Loader {
        id: folderPickerLoader
        anchors.fill: parent
        z: 1000
        active: FolderChooser.shown
        onLoaded: { item.show = true; item.forceActiveFocus(); }
        sourceComponent: FolderPicker {}
    }
}
