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
    // what the preview's lyrics show: the song playing, or made up lines
    readonly property var moment: page.realLyrics && Lyrics.desktopReady ? Lyrics : demo
    QtObject {
        id: demo
        readonly property string phase: "live"
        readonly property string current: page.sample[page.sampleIndex]
        readonly property string next: page.sample[(page.sampleIndex + 1) % 3]
        readonly property real sung: Math.min(1, page.sampleProgress)
        readonly property string waiting: ""
        readonly property real lead: 0
        readonly property real gapLeft: 0
        readonly property bool intro: false
        readonly property real over: 0
        readonly property bool inChorus: false
        readonly property real dropGlow: 0
        readonly property bool playing: true
        readonly property string songName: ""
        readonly property string songArtist: ""
    }
    FrameAnimation {
        running: GlobalStates.musicPlayerOpen && page.visible && !page.realLyrics
        onTriggered: {
            page.sampleProgress += frameTime / 3;
            if (page.sampleProgress > 1.15) { page.sampleProgress = 0; page.sampleIndex = page.sampleIndex === 1 ? 2 : 1; }
        }
    }
    readonly property bool classic: Lyrics.desktopStyle === "ride" || Lyrics.desktopStyle === "sticker"
    readonly property real floor: Math.min(preview.height - 92, AshuraSettings.edgeHeight) + 12   // (the words stay inside)
    // the height setting of the style on show
    readonly property string heightKey: AshuraSettings.visualizerStyle === "waves" ? "wavesHeight"
        : AshuraSettings.visualizerStyle === "lines" ? "linesHeight" : "barsHeight"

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
                    height: Math.min(parent.height, AshuraSettings.edgeHeight)
                    visible: AshuraSettings.edgeVisualizer
                }
                LyricsView {
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: page.floor - pad
                    x: sticker ? 30 : Math.round((parent.width - width) / 2)
                    width: implicitWidth
                    height: implicitHeight
                    visible: page.classic
                    scaleFactor: 0.8
                    style: Lyrics.desktopStyle
                    previous: page.realLyrics ? Lyrics.previous : page.sample[page.sampleIndex - 1]
                    current: page.realLyrics ? Lyrics.current : page.sample[page.sampleIndex]
                    next: page.realLyrics ? Lyrics.next : page.sample[(page.sampleIndex + 1) % 3]
                    showNext: AshuraSettings.lyricsShowNext
                    progress: page.realLyrics ? realProgress : page.sampleProgress
                    property real realProgress: 0
                    FrameAnimation {
                        running: GlobalStates.musicPlayerOpen && page.visible && page.realLyrics && page.classic
                        onTriggered: parent.realProgress = Lyrics.lineProgress()
                    }
                }
                OutlineLyrics {
                    visible: Lyrics.desktopStyle === "outline"
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: page.floor }
                    width: implicitWidth
                    height: implicitHeight
                    m: page.moment
                    scaleFactor: 0.8
                    maxWidth: preview.width - 40
                }
                CaptionPlate {
                    visible: Lyrics.desktopStyle === "caption"
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: page.floor }
                    width: implicitWidth
                    height: implicitHeight
                    m: page.moment
                    scaleFactor: 0.8
                }
                LyricTab {
                    visible: Lyrics.desktopStyle === "edge"
                    anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom }
                    width: implicitWidth
                    height: implicitHeight
                    m: page.moment
                    art: PlayQueue.now?.art ?? ""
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
                        title: Translation.tr("Along the edge")
                        ConfigSelectionArray {
                            currentValue: AshuraSettings.visualizerStyle === "waves" || AshuraSettings.visualizerStyle === "lines"
                                ? AshuraSettings.visualizerStyle : "bars"
                            onSelected: v => AshuraSettings.visualizerStyle = v
                            options: [
                                { displayName: Translation.tr("Bars"), icon: "equalizer", value: "bars" },
                                { displayName: Translation.tr("Waves"), icon: "water", value: "waves" },
                                { displayName: Translation.tr("Lines"), icon: "airwave", value: "lines" }
                            ]
                        }
                        ConfigSwitch {
                            buttonIcon: "equalizer"
                            text: Translation.tr("Along the bottom edge")
                            checked: AshuraSettings.edgeVisualizer
                            onCheckedChanged: AshuraSettings.edgeVisualizer = checked
                        }
                        // one slider a style, so each keeps its own height
                        Repeater {
                            model: [ { key: "barsHeight", low: 20, high: 180 }, { key: "wavesHeight", low: 40, high: 260 },
                                     { key: "linesHeight", low: 40, high: 260 } ]
                            delegate: ConfigSlider {
                                id: tall
                                required property var modelData
                                visible: page.heightKey === tall.modelData.key
                                buttonIcon: "height"
                                text: Translation.tr("Height")
                                usePercentTooltip: false
                                value: (AshuraSettings[tall.modelData.key] - tall.modelData.low) / (tall.modelData.high - tall.modelData.low)
                                onValueChanged: AshuraSettings[tall.modelData.key] = Math.round(tall.modelData.low + value * (tall.modelData.high - tall.modelData.low))
                            }
                        }
                        ConfigSlider {
                            visible: AshuraSettings.visualizerStyle !== "waves" && AshuraSettings.visualizerStyle !== "lines"
                            buttonIcon: "format_line_spacing"
                            text: Translation.tr("Thickness")
                            usePercentTooltip: false
                            value: (AshuraSettings.barsThickness - 4) / 28
                            onValueChanged: AshuraSettings.barsThickness = Math.round(4 + value * 28)
                        }
                        ConfigSwitch {
                            buttonIcon: "music_cast"
                            text: Translation.tr("Chorus and drop")
                            subtext: Translation.tr("A quiet change in the lyrics and the waves")
                            checked: AshuraSettings.chorusMode
                            onCheckedChanged: AshuraSettings.chorusMode = checked
                        }
                        ConfigSwitch {
                            visible: AshuraSettings.visualizerStyle !== "waves" && AshuraSettings.visualizerStyle !== "lines"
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
                                { displayName: Translation.tr("Outline line"), icon: "border_color", value: "outline" },
                                { displayName: Translation.tr("Caption"), icon: "subtitles", value: "caption" },
                                { displayName: Translation.tr("Music edge"), icon: "bottom_panel_open", value: "edge" },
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
                                contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "remove"; iconSize: 18; color: Appearance.colors.colOnLayer2 }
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
                                contentItem: MaterialSymbol { horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter; text: "add"; iconSize: 18; color: Appearance.colors.colOnLayer2 }
                                StyledToolTip { text: Translation.tr("Lines come later") }
                            }
                        }
                        StyledText {
                            visible: text !== ""
                            Layout.fillWidth: true
                            Layout.leftMargin: 8
                            Layout.rightMargin: 8
                            wrapMode: Text.WordWrap
                            text: Lyrics.desktopStyle === "outline" ? (AshuraSettings.lyricsOnTop ? "" : Translation.tr("With windows open the line moves beside the island."))
                                : Lyrics.desktopStyle === "caption" ? Translation.tr("The same plate everywhere. Point at it and it gets out of the way.")
                                : Lyrics.desktopStyle === "edge" ? Translation.tr("A tab on the music edge. Point at it for the music bar.") : ""
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                        ConfigSwitch {
                            visible: Lyrics.desktopStyle === "outline" || page.classic
                            buttonIcon: "skip_next"
                            text: Translation.tr("Show the next line")
                            checked: AshuraSettings.lyricsShowNext
                            onCheckedChanged: AshuraSettings.lyricsShowNext = checked
                        }
                        ConfigSwitch {
                            visible: Lyrics.desktopStyle === "caption"
                            buttonIcon: "fullscreen"
                            text: Translation.tr("Also over fullscreen")
                            checked: AshuraSettings.lyricsFullscreen
                            onCheckedChanged: AshuraSettings.lyricsFullscreen = checked
                        }
                        ConfigSwitch {
                            visible: page.classic || Lyrics.desktopStyle === "outline"
                            buttonIcon: "flip_to_front"
                            text: Translation.tr("Over windows")
                            subtext: Lyrics.desktopStyle === "outline" ? Translation.tr("The line stays at the bottom, over your windows")
                                : Translation.tr("Off: windows cover the lyrics")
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
                        icon: "music_note"
                        title: Translation.tr("Player")
                        ConfigSelectionArray {
                            currentValue: AshuraSettings.titleStyle
                            onSelected: v => AshuraSettings.titleStyle = v
                            options: [
                                { displayName: Translation.tr("Outline title"), icon: "border_color", value: "outline" },
                                { displayName: Translation.tr("Glass title"), icon: "blur_on", value: "glass" }
                            ]
                        }
                        ConfigSwitch {
                            buttonIcon: "schedule"
                            text: Translation.tr("Queue on a clock")
                            subtext: Translation.tr("Along the bottom of the full player")
                            checked: AshuraSettings.queueClock
                            onCheckedChanged: AshuraSettings.queueClock = checked
                        }
                    }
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
