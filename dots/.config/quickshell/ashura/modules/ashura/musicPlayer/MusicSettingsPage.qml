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
// A preview of the bottom of the screen (the wallpaper, the visualizer and the
// lyrics, as they will look), then three groups: the visualizer, the lyrics, and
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
                    text: Translation.tr("The visualizer, the lyrics and the players. Changes show at once, here and on the desktop.")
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
                    height: Math.min(parent.height, AshuraSettings.visualizerHeight)
                    running: GlobalStates.musicPlayerOpen && page.visible
                    visible: AshuraSettings.edgeVisualizer
                }
                LyricsView {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Math.round(Math.min(parent.height, AshuraSettings.visualizerHeight) * 0.45) + 8
                    x: sticker ? 30 : Math.round((parent.width - width) / 2)
                    width: implicitWidth
                    height: implicitHeight
                    visible: AshuraSettings.lyricsStyle !== "off"
                    scaleFactor: 0.8
                    style: AshuraSettings.lyricsStyle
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
                    visible: !CavaFeed.running && AshuraSettings.visualizerStyle !== "off"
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
                        title: Translation.tr("Visualizer")
                        ConfigSwitch {
                            buttonIcon: "equalizer"
                            text: Translation.tr("Along the bottom edge")
                            checked: AshuraSettings.edgeVisualizer
                            onCheckedChanged: AshuraSettings.edgeVisualizer = checked
                        }
                        ConfigSelectionArray {
                            currentValue: AshuraSettings.visualizerStyle
                            onSelected: v => AshuraSettings.visualizerStyle = v
                            options: [
                                { displayName: Translation.tr("Ripple tide"), icon: "waves", value: "ripple" },
                                { displayName: Translation.tr("Halftone dunes"), icon: "blur_on", value: "dunes" },
                                { displayName: Translation.tr("Silk threads"), icon: "airwave", value: "threads" },
                                { displayName: Translation.tr("Bars"), icon: "equalizer", value: "bars" }
                            ]
                        }
                        ContentSubsectionLabel { text: Translation.tr("Colours") }
                        ConfigSelectionArray {
                            currentValue: AshuraSettings.visualizerColours
                            onSelected: v => AshuraSettings.visualizerColours = v
                            options: [
                                { displayName: Translation.tr("From the wallpaper"), icon: "wallpaper", value: "wallpaper" },
                                { displayName: Translation.tr("Accent"), icon: "palette", value: "accent" },
                                { displayName: Translation.tr("White"), icon: "circle", value: "white" }
                            ]
                        }
                        ConfigSlider {
                            buttonIcon: "height"
                            text: Translation.tr("Height")
                            usePercentTooltip: false
                            value: (AshuraSettings.visualizerHeight - 30) / 170
                            onValueChanged: AshuraSettings.visualizerHeight = Math.round(30 + value * 170)
                        }
                        ConfigSlider {
                            visible: ["ripple", "threads"].includes(AshuraSettings.visualizerStyle)
                            buttonIcon: "layers"
                            text: AshuraSettings.visualizerStyle === "threads" ? Translation.tr("Strings") : Translation.tr("Layers")
                            usePercentTooltip: false
                            value: (AshuraSettings.visualizerLayers - 2) / 5
                            onValueChanged: AshuraSettings.visualizerLayers = Math.round(2 + value * 5)
                        }
                        ConfigSlider {
                            visible: AshuraSettings.visualizerStyle !== "bars"
                            buttonIcon: "speed"
                            text: Translation.tr("Motion")
                            usePercentTooltip: false
                            value: (AshuraSettings.visualizerMotion - 0.4) / 1.4
                            onValueChanged: AshuraSettings.visualizerMotion = Math.round((0.4 + value * 1.4) * 10) / 10
                        }
                        ConfigSwitch {
                            visible: AshuraSettings.visualizerStyle === "dunes"
                            buttonIcon: "open_in_full"
                            text: Translation.tr("Roll out from the middle")
                            subtext: Translation.tr("Off: each column is a pitch, bass in the middle")
                            checked: AshuraSettings.visualizerTravel
                            onCheckedChanged: AshuraSettings.visualizerTravel = checked
                        }
                        ConfigSwitch {
                            visible: AshuraSettings.visualizerStyle === "ripple"
                            buttonIcon: "grain"
                            text: Translation.tr("Halftone dots")
                            checked: AshuraSettings.visualizerDots
                            onCheckedChanged: AshuraSettings.visualizerDots = checked
                        }
                        ConfigSwitch {
                            buttonIcon: "bolt"
                            text: Translation.tr("React to beats and drops")
                            checked: AshuraSettings.visualizerBeats
                            onCheckedChanged: AshuraSettings.visualizerBeats = checked
                        }
                        ConfigSwitch {
                            visible: AshuraSettings.visualizerStyle !== "bars"
                            buttonIcon: "flare"
                            text: Translation.tr("White flash on beats")
                            checked: AshuraSettings.visualizerFlash
                            onCheckedChanged: AshuraSettings.visualizerFlash = checked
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
                            subtext: Translation.tr("Off: windows cover it")
                            checked: AshuraSettings.visualizerOverWindows
                            onCheckedChanged: AshuraSettings.visualizerOverWindows = checked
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
                            currentValue: AshuraSettings.lyricsStyle
                            onSelected: v => AshuraSettings.lyricsStyle = v
                            options: [
                                { displayName: Translation.tr("Ride the wave"), icon: "waves", value: "ride" },
                                { displayName: Translation.tr("Sticker pop"), icon: "sell", value: "sticker" },
                                { displayName: Translation.tr("Lines"), icon: "notes", value: "lines" },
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
