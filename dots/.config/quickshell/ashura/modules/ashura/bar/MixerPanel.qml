import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.ashura.sidebarRight.volumeMixer
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// Ashura: hover the bar's volume icon for the mixer. The master slider is
// always on top; under it three tabs:
//   Output   pick the speakers or headphones that play everything
//   Apps     one slider per app that is playing sound (the default tab)
//   Mic      the microphone level, the input device, and apps that record
HoverPanel {
    id: root
    namespace: "quickshell:mixerPanel"
    contentWidth: 380
    contentHeight: 430

    property int tab: 1 // 0 output, 1 apps, 2 mic

    // A device's icon from its name and bus.
    function deviceIcon(node, isSink) {
        const text = `${node?.description ?? ""} ${node?.name ?? ""}`.toLowerCase();
        if ((node?.properties?.["device.api"] ?? "") === "bluez5" || text.includes("bluez")) return isSink ? "headphones" : "headset_mic";
        if (text.includes("hdmi") || text.includes("displayport")) return "tv";
        if (text.includes("headphone") || text.includes("headset")) return isSink ? "headphones" : "headset_mic";
        return isSink ? "speaker" : "mic";
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 16
        spacing: 10

        // Title and where the sound goes now
        RowLayout {
            Layout.fillWidth: true
            StyledText {
                text: Translation.tr("Volume")
                font.pixelSize: Appearance.font.pixelSize.larger
                font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer1
            }
            Item { Layout.fillWidth: true }
            StyledText {
                Layout.maximumWidth: 200
                elide: Text.ElideRight
                text: Audio.sink ? Audio.friendlyDeviceName(Audio.sink) : ""
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
        }

        // Master: always here, whatever the tab
        LevelRow {
            Layout.fillWidth: true
            node: Audio.sink
            onIcon: "volume_up"
            offIcon: "volume_off"
        }

        // Tabs
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: height / 2
            color: Appearance.colors.colLayer2
            RowLayout {
                anchors.fill: parent
                anchors.margins: 3
                spacing: 3
                Repeater {
                    model: [Translation.tr("Output"), Translation.tr("Apps"), Translation.tr("Mic")]
                    delegate: Rectangle {
                        required property string modelData
                        required property int index
                        readonly property bool current: root.tab === index
                        Layout.fillWidth: true
                        Layout.fillHeight: true
                        radius: height / 2
                        color: current ? Appearance.colors.colPrimary
                            : tabMouse.containsMouse ? Appearance.colors.colLayer2Hover : "transparent"
                        Behavior on color { ColorAnimation { duration: 120 } }
                        StyledText {
                            anchors.centerIn: parent
                            text: parent.modelData
                            font.pixelSize: Appearance.font.pixelSize.small
                            font.weight: parent.current ? Font.DemiBold : Font.Normal
                            color: parent.current ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                        }
                        MouseArea {
                            id: tabMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.tab = parent.index
                        }
                    }
                }
            }
        }

        StackLayout {
            Layout.fillWidth: true
            Layout.fillHeight: true
            currentIndex: root.tab

            // Output: the devices, the current one marked
            DeviceList { isSink: true }

            // Apps playing sound
            Item {
                StyledListView {
                    anchors.fill: parent
                    clip: true
                    spacing: 8
                    animateAppearance: false
                    model: ScriptModel { values: Audio.outputAppNodes }
                    delegate: VolumeMixerEntry {
                        required property var modelData
                        width: ListView.view.width
                        node: modelData
                    }
                }
                Empty {
                    shown: Audio.outputAppNodes.length === 0
                    icon: "music_off"
                    text: Translation.tr("No app is playing sound")
                }
            }

            // Mic: level, device, apps recording
            ColumnLayout {
                spacing: 8
                LevelRow {
                    Layout.fillWidth: true
                    node: Audio.source
                    onIcon: "mic"
                    offIcon: "mic_off"
                }
                DeviceList {
                    isSink: false
                    Layout.fillWidth: true
                    Layout.preferredHeight: Math.min(contentHeight + 4, 120)
                }
                StyledText {
                    visible: Audio.inputAppNodes.length > 0
                    text: Translation.tr("Apps listening")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                StyledListView {
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 8
                    animateAppearance: false
                    model: ScriptModel { values: Audio.inputAppNodes }
                    delegate: VolumeMixerEntry {
                        required property var modelData
                        width: ListView.view.width
                        node: modelData
                    }
                }
            }
        }
    }

    // Mute button, slider and percent for one node
    component LevelRow: RowLayout {
        id: level
        property PwNode node
        property string onIcon
        property string offIcon
        readonly property bool muted: node?.audio?.muted ?? false
        spacing: 10
        PwObjectTracker { objects: level.node ? [level.node] : [] }
        RippleButton {
            implicitWidth: 36
            implicitHeight: 36
            buttonRadius: 18
            colBackground: level.muted ? Appearance.colors.colErrorContainer : Appearance.colors.colLayer2
            onClicked: if (level.node) level.node.audio.muted = !level.node.audio.muted
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                text: level.muted ? level.offIcon : level.onIcon
                iconSize: Appearance.font.pixelSize.larger
                fill: 1
                color: level.muted ? Appearance.colors.colOnErrorContainer : Appearance.colors.colOnLayer2
            }
        }
        StyledSlider {
            Layout.fillWidth: true
            from: 0
            to: Audio.maxVolume
            value: level.node?.audio.volume ?? 0
            tooltipContent: `${Math.round(value * 100)}%`
            onMoved: if (level.node) level.node.audio.volume = value
        }
        StyledText {
            Layout.preferredWidth: 42
            horizontalAlignment: Text.AlignRight
            text: `${Math.round((level.node?.audio.volume ?? 0) * 100)}%`
            color: Appearance.colors.colOnLayer1
        }
    }

    // Output or input devices; click one to make it the default
    component DeviceList: StyledListView {
        id: list
        property bool isSink
        clip: true
        spacing: 4
        animateAppearance: false
        model: ScriptModel { values: list.isSink ? Audio.outputDevices : Audio.inputDevices }
        delegate: Rectangle {
            id: row
            required property var modelData
            readonly property bool current: modelData.id === (list.isSink ? Pipewire.defaultAudioSink?.id : Pipewire.defaultAudioSource?.id)
            width: ListView.view.width
            implicitHeight: 44
            radius: Appearance.rounding.normal
            color: current ? Appearance.colors.colSecondaryContainer
                : rowMouse.containsMouse ? Appearance.colors.colLayer2Hover : Appearance.colors.colLayer2
            Behavior on color { ColorAnimation { duration: 120 } }
            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                spacing: 10
                MaterialSymbol {
                    text: root.deviceIcon(row.modelData, list.isSink)
                    iconSize: 22
                    fill: row.current ? 1 : 0
                    color: row.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: Audio.friendlyDeviceName(row.modelData)
                    color: row.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer2
                }
                MaterialSymbol {
                    visible: row.current
                    text: "check"
                    iconSize: 20
                    color: Appearance.colors.colOnSecondaryContainer
                }
            }
            MouseArea {
                id: rowMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: list.isSink ? Audio.setDefaultSink(row.modelData) : Audio.setDefaultSource(row.modelData)
            }
        }
    }

    // A calm empty state
    component Empty: ColumnLayout {
        property bool shown
        property string icon
        property string text
        anchors.centerIn: parent
        visible: shown
        spacing: 6
        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: parent.icon
            iconSize: 36
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: parent.text
            color: Appearance.colors.colSubtext
        }
    }
}
