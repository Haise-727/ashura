import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.bar
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Widgets

// Ashura: the music recognition card. It drops in under the bar while SongRec
// listens (the launcher's music button), Shazam style: a round button with
// bars around it that move with what is being heard (the dashboard's CoverRing
// on the shared cava) and a countdown. Then it shows the song with Shazam and
// YouTube buttons, or "No match". Click the round button to stop listening;
// a result leaves by itself after 12 s, or on the close button.
Scope {
    id: root
    readonly property string status: SongRec.status
    readonly property bool shown: status !== "idle"
    readonly property bool listening: status === "listening"
    readonly property int total: SongRec.timeoutDuration

    // Seconds left while listening.
    property int left: total
    Timer {
        running: root.listening
        interval: 250; repeat: true; triggeredOnStart: true
        onTriggered: root.left = Math.max(0, Math.ceil(root.total - (Date.now() - SongRec.startedAt) / 1000))
    }
    // A result stays 12 s, unless the pointer is on the card.
    Timer {
        id: leaveTimer
        interval: 12000
        running: (root.status === "found" || root.status === "none") && !cardHover.hovered
        onTriggered: SongRec.dismiss()
    }

    Binding { target: CavaFeed; property: "wantListen"; value: root.listening }

    PanelWindow {
        id: win
        visible: root.shown || card.opacity > 0
        screen: Quickshell.screens.find(s => s.name === Hyprland?.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors.top: true
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:songRec"
        WlrLayershell.layer: WlrLayer.Overlay
        color: "transparent"
        implicitWidth: card.width + 40
        implicitHeight: card.height + Appearance.sizes.barHeight + 40
        mask: Region { item: root.shown ? card : null }

        Rectangle {
            id: card
            property real slide: root.shown ? 0 : -16
            anchors.horizontalCenter: parent.horizontalCenter
            y: Appearance.sizes.barHeight + 10 + slide
            width: 380
            height: 112
            radius: Appearance.rounding.large
            color: Appearance.colors.colLayer0
            border.width: 1
            border.color: Appearance.colors.colOutlineVariant
            opacity: root.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on slide { NumberAnimation { duration: 320; easing.type: Easing.OutQuint } }

            HoverHandler { id: cardHover }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 8
                anchors.rightMargin: 14
                spacing: 10

                // The round button with the bars around it.
                Item {
                    Layout.preferredWidth: 96
                    Layout.preferredHeight: 96
                    CoverRing {
                        anchors.centerIn: parent
                        innerRadius: 33
                        maxLength: 13
                        count: 48
                        active: root.listening
                        visible: root.listening
                        color: Appearance.colors.colPrimary
                    }
                    ClippingRectangle {
                        id: disc
                        readonly property bool cover: root.status === "found" && coverImg.status === Image.Ready
                        anchors.centerIn: parent
                        // a circle while listening, a rounded album cover once found
                        width: cover ? 76 : 60; height: width
                        radius: cover ? Appearance.rounding.normal : width / 2
                        Behavior on width { NumberAnimation { duration: 260; easing.type: Easing.OutQuint } }
                        color: root.status === "none" ? Appearance.colors.colLayer2 : Appearance.colors.colPrimary
                        // breathes with the bass while listening
                        scale: root.listening ? 1 + CavaFeed.bass * 0.12 : 1
                        Behavior on scale { NumberAnimation { duration: 90 } }

                        Image {
                            id: coverImg
                            anchors.fill: parent
                            visible: disc.cover
                            source: root.status === "found" ? (SongRec.recognizedTrack.cover ?? "") : ""
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: true
                        }
                        MaterialSymbol {
                            anchors.centerIn: parent
                            visible: !disc.cover
                            text: root.status === "none" ? "music_off" : "music_cast"
                            iconSize: 30
                            fill: 1
                            color: root.status === "none" ? Appearance.colors.colOnLayer0 : Appearance.colors.colOnPrimary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                                if (root.listening) SongRec.toggleRunning(false);
                                else if (root.status === "found") SongRec.openShazam();
                            }
                        }
                    }
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    Layout.rightMargin: 18          // room for the close button
                    spacing: 2

                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        font.pixelSize: Appearance.font.pixelSize.larger
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                        text: root.listening ? Translation.tr("Listening…")
                            : root.status === "found" ? SongRec.recognizedTrack.title
                            : Translation.tr("No match")
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        // Shazam only knows released music: covers, edits and other
                        // YouTube-only songs are not in it (two lines for that hint).
                        wrapMode: root.status === "none" ? Text.WordWrap : Text.NoWrap
                        maximumLineCount: 2
                        font.pixelSize: root.status === "none" ? Appearance.font.pixelSize.smaller : Appearance.font.pixelSize.small
                        color: Appearance.colors.colSubtext
                        text: root.listening ? Translation.tr("%1 s left · click the circle to stop").arg(root.left)
                            : root.status === "found" ? SongRec.recognizedTrack.subtitle
                            : Translation.tr("Could be out only on YouTube. Try Google's \"Search a song\" on your phone.")
                    }

                    // Countdown line while listening; buttons once there is a song.
                    Rectangle {
                        visible: root.listening
                        Layout.topMargin: 8
                        Layout.fillWidth: true
                        implicitHeight: 4
                        radius: 2
                        color: Appearance.colors.colLayer2
                        Rectangle {
                            height: parent.height
                            radius: 2
                            color: Appearance.colors.colPrimary
                            width: parent.width * (root.total > 0 ? root.left / root.total : 0)
                            Behavior on width { NumberAnimation { duration: 250 } }
                        }
                    }
                    RowLayout {
                        visible: !root.listening
                        Layout.topMargin: 6
                        spacing: 6
                        Repeater {
                            model: root.status === "found"
                                ? [{ text: "Shazam", act: () => SongRec.openShazam() },
                                   { text: "YouTube", act: () => SongRec.openYouTube() }]
                                : [{ text: Translation.tr("Try again"), act: () => SongRec.toggleRunning(true) }]
                            delegate: RippleButton {
                                required property var modelData
                                implicitHeight: 30
                                implicitWidth: label.implicitWidth + 24
                                buttonRadius: Appearance.rounding.full
                                colBackground: Appearance.colors.colLayer2
                                onClicked: { modelData.act(); if (root.status === "found") SongRec.dismiss(); }
                                contentItem: StyledText {
                                    id: label
                                    anchors.centerIn: parent
                                    text: modelData.text
                                    font.pixelSize: Appearance.font.pixelSize.smaller
                                    color: Appearance.colors.colOnLayer0
                                }
                            }
                        }
                        Item { Layout.fillWidth: true }
                    }
                }
            }

            // Close
            RippleButton {
                visible: !root.listening
                anchors { top: parent.top; right: parent.right; margins: 6 }
                implicitWidth: 26; implicitHeight: 26
                buttonRadius: Appearance.rounding.full
                onClicked: SongRec.dismiss()
                contentItem: MaterialSymbol {
                    anchors.centerIn: parent
                    text: "close"
                    iconSize: 16
                    color: Appearance.colors.colSubtext
                }
            }
        }
    }
}
