pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

// The library in the left sidebar: what is being played, then recent games, one
// press to play.
Item {
    id: root

    GameData {
        id: library
        active: root.visible && GlobalStates.sidebarLeftOpen
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        StyledListView {
            id: list
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            spacing: 6
            // a running game comes first, the rest stay as gamepit sends them
            model: library.games.filter(g => g.running)
                .concat(library.games.filter(g => !g.running && !g.hidden))
            delegate: Rectangle {
                id: row
                required property var modelData
                width: list.width
                height: 76
                radius: Appearance.rounding.small
                color: Appearance.colors.colLayer2
                RowLayout {
                    anchors.fill: parent
                    anchors.margins: 6
                    spacing: 10
                    GameCover {
                        game: row.modelData
                        named: false
                        color: Appearance.colors.colLayer3
                        Layout.preferredWidth: 43
                        Layout.preferredHeight: 64
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: row.modelData.name
                            color: Appearance.colors.colOnLayer2
                        }
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideRight
                            text: library.status(row.modelData)
                                || (row.modelData.steam ? "Steam" : library.playTime(row.modelData.seconds))
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: row.modelData.running ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
                        }
                    }
                    RippleButton {
                        implicitWidth: 40
                        implicitHeight: 40
                        buttonRadius: Appearance.rounding.full
                        enabled: !row.modelData.missing
                        colBackground: Appearance.colors.colSecondaryContainer
                        colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                        onClicked: row.modelData.running ? library.run(["stop", row.modelData.id]) : library.play(row.modelData)
                        contentItem: MaterialSymbol {
                            horizontalAlignment: Text.AlignHCenter
                            text: row.modelData.running ? "stop" : "play_arrow"
                            fill: 1
                            iconSize: 22
                            color: Appearance.colors.colOnSecondaryContainer
                        }
                    }
                }
            }
        }
        RippleButton {
            Layout.fillWidth: true
            implicitHeight: 38
            visible: library.hasSteam
            horizontalPadding: 10
            buttonRadius: Appearance.rounding.small
            colBackground: Appearance.colors.colLayer2
            onClicked: {
                library.run(["steam"]);
                GlobalStates.sidebarLeftOpen = false;
            }
            contentItem: RowLayout {
                CustomIcon {
                    Layout.preferredWidth: Appearance.font.pixelSize.larger
                    Layout.preferredHeight: Appearance.font.pixelSize.larger
                    source: "steam-symbolic"
                    colorize: true
                    color: Appearance.colors.colOnSecondaryContainer
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("Open Steam")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
        }
        RippleButtonWithIcon {
            Layout.fillWidth: true
            implicitHeight: 38
            materialIcon: "grid_view"
            mainText: Translation.tr("Open the game library")
            onClicked: {
                Quickshell.execDetached(["gamepit", "app"]);
                GlobalStates.sidebarLeftOpen = false;
            }
        }
    }
}
