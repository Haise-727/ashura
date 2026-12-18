import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ashura.edgeVisualizer
import qs.modules.ashura.lyrics
import QtQuick
import QtQuick.Layouts
import Quickshell

// Ashura: the music player's Settings tab (the gear at the bottom of the rail).
// A preview of the bottom of the screen (the wallpaper, the bars and the
// lyrics, as they will look), then three groups: the bars, the lyrics, and
// the players (the same settings as Settings, Music). Changes apply at once.
Item {
    id: page

    // Sample lines for the preview while no song with lyrics plays
    readonly property var sample: ["Little lights along the river", "Count the beats until the morning", "Paint the sky in borrowed colours"]
    readonly property bool realLyrics: Lyrics.playing && Lyrics.status === "found" && Lyrics.current.length > 0
    property int sampleIndex: 1
    property real sampleProgress: 0

    StyledFlickable {
        anchors.fill: parent
        contentHeight: content.implicitHeight
        clip: true

        ColumnLayout {
            id: content
            width: parent.width
            spacing: 14

            RowLayout {
                Layout.fillWidth: true
                StyledText {
                    text: Translation.tr("Settings")
                    font.pixelSize: Appearance.font.pixelSize.larger
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    text: Translation.tr("The bars, the lyrics and the players. Changes show at once, here and on the desktop.")
                    elide: Text.ElideRight
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
            }

            // ---------------- The preview: the bottom of the screen
            Rectangle {
                id: preview
                Layout.fillWidth: true
                Layout.preferredHeight: 190
                radius: Appearance.rounding.normal
                color: "black"
                clip: true
                readonly property string paper: Config.options.background.wallpaperPath
                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectCrop
                    verticalAlignment: Image.AlignBottom
                    asynchronous: true
                    sourceSize.width: 1600
                    source: preview.paper.endsWith(".ashura") ? "file://" + Quickshell.shellPath(`assets/ashura/shaders/${preview.paper.split("/").pop().slice(0, -7)}.png`)
                        : /\.(mp4|webm|mkv|avi|mov)$/i.test(preview.paper) ? Config.options.background.thumbnailPath
                        : preview.paper
                }
                VisualizerSurface {
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    height: Math.min(parent.height, AshuraSettings.barsHeight)
                    visible: AshuraSettings.edgeVisualizer
                }
                LyricsView {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.min(parent.height, AshuraSettings.barsHeight) + 14 - pad
                    x: sticker ? 30 : Math.round((parent.width - width) / 2)
                    width: implicitWidth
                    height: implicitHeight
                    visible: Lyrics.desktopStyle !== "off"
                    scaleFactor: 0.8
                    style: Lyrics.desktopStyle
                    previous: page.realLyrics ? Lyrics.previous : page.sample[page.sampleIndex - 1]
                    current: page.realLyrics ? Lyrics.current : page.sample[page.sampleIndex]
                    next: page.realLyrics ? Lyrics.next : page.sample[(page.sampleIndex + 1) % 3]
                    showNext: AshuraSettings.lyricsShowNext
                    progress: page.realLyrics ? realProgress : page.sampleProgress
                    property real realProgress: 0
                    FrameAnimation {
                        running: GlobalStates.musicPlayerOpen && page.visible
                        onTriggered: {
                            if (page.realLyrics) { parent.realProgress = Lyrics.lineProgress(); return; }
                            page.sampleProgress += frameTime / 3;
                            if (page.sampleProgress > 1.15) { page.sampleProgress = 0; page.sampleIndex = page.sampleIndex === 1 ? 2 : 1; }
                        }
                    }
                }
                StyledText {
                    visible: !CavaFeed.running
                    anchors { right: parent.right; top: parent.top; margins: 10 }
                    text: Translation.tr("Play a song to see it move")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: "white"
                    style: Text.Outline
                    styleColor: Qt.rgba(0, 0, 0, 0.4)
                }
            }

            // ---------------- Three groups side by side
            RowLayout {
                Layout.fillWidth: true
                spacing: 16

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 12
                    ContentSection {
                        icon: "graphic_eq"
                        title: Translation.tr("Bars")
                        ConfigSwitch {
                            buttonIcon: "equalizer"
                            text: Translation.tr("Along the bottom edge")
                            checked: AshuraSettings.edgeVisualizer
                            onCheckedChanged: AshuraSettings.edgeVisualizer = checked
                        }
                        ConfigSlider {
                            buttonIcon: "height"
                            text: Translation.tr("Height")
                            usePercentTooltip: false
                            value: (AshuraSettings.barsHeight - 20) / 160
                            onValueChanged: AshuraSettings.barsHeight = Math.round(20 + value * 160)
                        }
                        ConfigSlider {
                            buttonIcon: "format_line_spacing"
                            text: Translation.tr("Thickness")
                            usePercentTooltip: false
                            value: (AshuraSettings.barsThickness - 4) / 28
                            onValueChanged: AshuraSettings.barsThickness = Math.round(4 + value * 28)
                        }
                        ConfigSwitch {
                            buttonIcon: "bolt"
                            text: Translation.tr("Stand taller on a drop")
                            checked: AshuraSettings.barsDropBoost
                            onCheckedChanged: AshuraSettings.barsDropBoost = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "layers_clear"
                            text: Translation.tr("Hide with two or more windows open")
                            subtext: Translation.tr("The wave round the window shows then")
                            checked: AshuraSettings.edgeVisualizerHideWithWindows
                            onCheckedChanged: AshuraSettings.edgeVisualizerHideWithWindows = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "flip_to_front"
                            text: Translation.tr("Over windows")
                            subtext: Translation.tr("Off: windows cover the bars")
                            checked: AshuraSettings.barsOverWindows
                            onCheckedChanged: AshuraSettings.barsOverWindows = checked
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 12
                    ContentSection {
                        icon: "lyrics"
                        title: Translation.tr("Lyrics")
                        ConfigSelectionArray {
                            currentValue: Lyrics.desktopStyle
                            onSelected: v => AshuraSettings.lyricsStyle = v
                            options: [
                                { displayName: Translation.tr("Ride the wave"), icon: "waves", value: "ride" },
                                { displayName: Translation.tr("Sticker pop"), icon: "sell", value: "sticker" },
                                { displayName: Translation.tr("Off"), icon: "visibility_off", value: "off" }
                            ]
                        }
                        RowLayout {
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            spacing: 10
                            MaterialSymbol { text: "timer"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colOnSecondaryContainer }
                            StyledText {
                                Layout.fillWidth: true
                                text: Translation.tr("Timing")
                                color: Appearance.colors.colOnSecondaryContainer
                            }
                            RippleButton {
                                implicitWidth: 32; implicitHeight: 32; buttonRadius: 16
                                colBackground: Appearance.colors.colLayer2
                                onClicked: AshuraSettings.lyricsOffset = Math.round((AshuraSettings.lyricsOffset - 0.1) * 10) / 10
                                contentItem: MaterialSymbol { anchors.centerIn: parent; text: "remove"; iconSize: 18; color: Appearance.colors.colOnLayer2 }
                                StyledToolTip { text: Translation.tr("Lines come earlier") }
                            }
                            StyledText {
                                Layout.preferredWidth: 56
                                horizontalAlignment: Text.AlignHCenter
                                text: (AshuraSettings.lyricsOffset > 0 ? "+" : "") + AshuraSettings.lyricsOffset.toFixed(1) + " s"
                                color: Appearance.colors.colOnLayer1
                            }
                            RippleButton {
                                implicitWidth: 32; implicitHeight: 32; buttonRadius: 16
                                colBackground: Appearance.colors.colLayer2
                                onClicked: AshuraSettings.lyricsOffset = Math.round((AshuraSettings.lyricsOffset + 0.1) * 10) / 10
                                contentItem: MaterialSymbol { anchors.centerIn: parent; text: "add"; iconSize: 18; color: Appearance.colors.colOnLayer2 }
                                StyledToolTip { text: Translation.tr("Lines come later") }
                            }
                        }
                        ConfigSwitch {
                            buttonIcon: "skip_next"
                            text: Translation.tr("Show the next line")
                            checked: AshuraSettings.lyricsShowNext
                            onCheckedChanged: AshuraSettings.lyricsShowNext = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "flip_to_front"
                            text: Translation.tr("Always on top")
                            subtext: Translation.tr("Off: windows cover the lyrics")
                            checked: AshuraSettings.lyricsOnTop
                            onCheckedChanged: AshuraSettings.lyricsOnTop = checked
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.alignment: Qt.AlignTop
                    spacing: 12
                    ContentSection {
                        icon: "queue_music"
                        title: Translation.tr("Players")
                        ConfigSwitch {
                            buttonIcon: "pause_circle"
                            text: Translation.tr("Only one player plays at a time")
                            checked: Config.options.media.onlyOnePlays
                            onCheckedChanged: Config.options.media.onlyOnePlays = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "low_priority"
                            text: Translation.tr("Videos and games come first")
                            subtext: Translation.tr("They pause the music; it comes back once they go quiet")
                            checked: Config.options.media.priorityPause
                            onCheckedChanged: Config.options.media.priorityPause = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "filter_none"
                            text: Translation.tr("Hide duplicate players")
                            checked: Config.options.media.filterDuplicatePlayers
                            onCheckedChanged: Config.options.media.filterDuplicatePlayers = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "border_outer"
                            text: Translation.tr("Wave round the focused window")
                            subtext: Translation.tr("When two or more windows are open")
                            checked: AshuraSettings.waveBorder
                            onCheckedChanged: AshuraSettings.waveBorder = checked
                        }
                    }
                }
            }
            Item { implicitHeight: 8 }
        }
    }
}
