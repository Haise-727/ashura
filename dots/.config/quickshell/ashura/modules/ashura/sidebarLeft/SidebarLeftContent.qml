import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.gameLibrary
import Quickshell
import Quickshell.Io
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects

// Ashura: the left sidebar (layout B + C). A thin rail of icons down its left
// side picks the tool; the gallery tools (Booru and your own Images) widen
// the sidebar so pictures get room, the Translator keeps it narrow. Room on
// the rail for more tools later. Ctrl+PageUp/PageDown also switch tools.
Item {
    id: root
    required property var scopeRoot
    property int sidebarPadding: 10
    anchors.fill: parent
    // With pills the sidebar runs behind the bar, top or bottom (not when
    // pinned or detached): the contents keep clear of it, that band stays
    // blank. The island covers nothing at the sides, so there the contents go
    // right up to the edge.
    readonly property real barBand: Config.options.bar.style === "outline" && !root.scopeRoot.pin && !root.scopeRoot.detach
        ? Appearance.sizes.barHeight : 0
    anchors.topMargin: Config.options.bar.bottom ? 0 : barBand
    anchors.bottomMargin: Config.options.bar.bottom ? barBand : 0
    property bool translatorEnabled: Config.options.sidebar.translator.enable
    property bool animeEnabled: Config.options.policies.weeb !== 0
    property bool animeCloset: Config.options.policies.weeb === 2
    property bool hasGames: false // gamepit has a library
    FileView {
        path: Quickshell.env("HOME") + "/.config/gamepit/games.json"
        printErrors: false
        onLoaded: root.hasGames = true
    }
    // name is what the left edge rail asks for (GlobalStates.sidebarLeftTab)
    property var tabButtonList: [
        ...(root.translatorEnabled ? [{ icon: "translate", name: Translation.tr("Translator"), key: "translator", wide: false }] : []),
        ...((root.animeEnabled && !root.animeCloset) ? [{ icon: "bookmark_heart", name: Translation.tr("Booru"), key: "booru", wide: true }] : []),
        { icon: "photo_library", name: Translation.tr("Images"), key: "images", wide: true },
        ...(root.hasGames ? [{ icon: "sports_esports", name: Translation.tr("Games"), key: "games", wide: false }] : []),
    ]
    property int current: 0
    readonly property int tabCount: tabButtonList.length
    onCurrentChanged: root.scopeRoot.wide = root.tabButtonList[root.current]?.wide ?? false
    Component.onCompleted: root.scopeRoot.wide = root.tabButtonList[root.current]?.wide ?? false

    function showTab(name) {
        const i = root.tabButtonList.findIndex(t => t.key === name || t.name.toLowerCase() === name);
        if (i >= 0) root.current = i;
    }
    Connections {
        target: GlobalStates
        function onSidebarLeftTabChanged() { if (GlobalStates.sidebarLeftTab) root.showTab(GlobalStates.sidebarLeftTab); }
        function onSidebarLeftOpenChanged() { if (GlobalStates.sidebarLeftOpen && GlobalStates.sidebarLeftTab) root.showTab(GlobalStates.sidebarLeftTab); }
    }

    function focusActiveItem() {
        pages.children[pages.currentIndex]?.forceActiveFocus();
    }

    Keys.onPressed: (event) => {
        if (event.modifiers === Qt.ControlModifier) {
            if (event.key === Qt.Key_PageDown) {
                root.current = (root.current + 1) % root.tabCount;
                event.accepted = true;
            } else if (event.key === Qt.Key_PageUp) {
                root.current = (root.current + root.tabCount - 1) % root.tabCount;
                event.accepted = true;
            }
        }
    }

    RowLayout {
        anchors {
            fill: parent
            margins: sidebarPadding
        }
        spacing: sidebarPadding

        // The rail
        ColumnLayout {
            Layout.fillHeight: true
            Layout.preferredWidth: 48
            spacing: 6
            Repeater {
                model: root.tabButtonList
                delegate: Item {
                    id: railItem
                    required property var modelData
                    required property int index
                    readonly property bool here: root.current === index
                    Layout.alignment: Qt.AlignHCenter
                    implicitWidth: 48
                    implicitHeight: 58
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        width: 44; height: 34
                        radius: 17
                        color: railItem.here ? Appearance.colors.colSecondaryContainer
                            : railMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            text: railItem.modelData.icon
                            iconSize: 22
                            fill: railItem.here ? 1 : 0
                            color: railItem.here ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer0
                        }
                    }
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        text: railItem.modelData.name
                        font.pixelSize: Appearance.font.pixelSize.smallest
                        font.weight: railItem.here ? Font.DemiBold : Font.Normal
                        color: railItem.here ? Appearance.colors.colOnLayer0 : Appearance.colors.colSubtext
                    }
                    MouseArea {
                        id: railMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.current = railItem.index
                    }
                }
            }
            Item { Layout.fillHeight: true }
            // Keep it open beside windows
            RippleButton {
                Layout.alignment: Qt.AlignHCenter
                implicitWidth: 36; implicitHeight: 36; buttonRadius: 18
                toggled: root.scopeRoot.pin
                onClicked: root.scopeRoot.togglePin()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "push_pin"
                    iconSize: 18
                    fill: root.scopeRoot.pin ? 1 : 0
                    color: root.scopeRoot.pin ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
                }
                StyledToolTip { text: Translation.tr("Pin beside windows (Ctrl+P)") }
            }
        }

        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            radius: Appearance.rounding.normal
            color: Appearance.colors.colLayer1
            clip: true

            StackLayout {
                id: pages
                anchors.fill: parent
                currentIndex: root.current
                layer.enabled: true
                layer.effect: OpacityMask {
                    maskSource: Rectangle {
                        width: pages.width
                        height: pages.height
                        radius: Appearance.rounding.normal
                    }
                }

                Repeater {
                    model: root.tabButtonList
                    delegate: Loader {
                        required property var modelData
                        required property int index
                        // Built the first time it is shown, then kept
                        active: root.current === index || item !== null
                        sourceComponent: modelData.key === "translator" ? translator
                            : modelData.key === "booru" ? anime
                            : modelData.key === "games" ? games : images
                    }
                }
            }
        }
    }

    Component {
        id: translator
        Translator {}
    }
    Component {
        id: anime
        Anime {}
    }
    Component {
        id: games
        SidebarGames {}
    }
    Component {
        id: images
        LocalImages {}
    }
}
