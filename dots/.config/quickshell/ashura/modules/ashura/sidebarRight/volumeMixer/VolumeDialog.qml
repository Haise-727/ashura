pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Pipewire

// Ashura: sound output or microphone. The header's switch mutes or unmutes;
// under it the level, the devices to pick from (click one to use it) and the
// apps playing or recording, each with its own slider.
WindowDialog {
    id: root
    property bool isSink: true
    backgroundHeight: 600
    backgroundWidth: 380

    readonly property PwNode node: root.isSink ? Audio.sink : Audio.source
    readonly property bool muted: root.node?.audio?.muted ?? false
    readonly property var devices: root.isSink ? Audio.outputDevices : Audio.inputDevices
    readonly property var apps: root.isSink ? Audio.outputAppNodes : Audio.inputAppNodes
    PwObjectTracker { objects: root.node ? [root.node] : [] }

    ToggleDialogHeader {
        icon: root.isSink ? (root.muted ? "volume_off" : "volume_up") : (root.muted ? "mic_off" : "mic")
        title: root.isSink ? Translation.tr("Sound") : Translation.tr("Microphone")
        subtitle: root.node ? Audio.friendlyDeviceName(root.node) + (root.muted ? "  ·  " + Translation.tr("muted") : "") : ""
        on: !root.muted
        onSwitched: on => { if (root.node) root.node.audio.muted = !on; }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 10
        StyledSlider {
            Layout.fillWidth: true
            from: 0
            to: Audio.maxVolume
            value: root.node?.audio.volume ?? 0
            tooltipContent: `${Math.round(value * 100)}%`
            onMoved: if (root.node) root.node.audio.volume = value
        }
        StyledText {
            Layout.preferredWidth: 42
            horizontalAlignment: Text.AlignRight
            text: `${Math.round((root.node?.audio.volume ?? 0) * 100)}%`
            color: Appearance.colors.colOnSurface
        }
    }

    StyledText {
        text: root.isSink ? Translation.tr("Play through") : Translation.tr("Record from")
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colSubtext
    }
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 4
        Repeater {
            model: ScriptModel { values: root.devices }
            delegate: Rectangle {
                id: row
                required property var modelData
                readonly property bool current: modelData.id === (root.isSink ? Pipewire.defaultAudioSink?.id : Pipewire.defaultAudioSource?.id)
                Layout.fillWidth: true
                implicitHeight: 42
                radius: Appearance.rounding.normal
                color: current ? Appearance.colors.colSecondaryContainer
                    : rowMouse.containsMouse ? Appearance.colors.colLayer3Hover : Appearance.colors.colLayer3
                RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 12
                    anchors.rightMargin: 12
                    spacing: 10
                    MaterialSymbol {
                        text: root.isSink ? "speaker" : "mic"
                        iconSize: 20
                        fill: row.current ? 1 : 0
                        color: row.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer3
                    }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: Audio.friendlyDeviceName(row.modelData)
                        color: row.current ? Appearance.colors.colOnSecondaryContainer : Appearance.colors.colOnLayer3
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
                    onClicked: root.isSink ? Audio.setDefaultSink(row.modelData) : Audio.setDefaultSource(row.modelData)
                }
            }
        }
    }

    StyledText {
        text: root.isSink ? Translation.tr("Apps playing") : Translation.tr("Apps listening")
        font.pixelSize: Appearance.font.pixelSize.small
        font.weight: Font.DemiBold
        color: Appearance.colors.colSubtext
    }
    Item {
        Layout.fillWidth: true
        Layout.fillHeight: true
        StyledListView {
            anchors.fill: parent
            clip: true
            spacing: 8
            animateAppearance: false
            model: ScriptModel { values: root.apps }
            delegate: VolumeMixerEntry {
                required property var modelData
                width: ListView.view.width
                node: modelData
            }
        }
        StyledText {
            anchors.centerIn: parent
            visible: root.apps.length === 0
            text: root.isSink ? Translation.tr("No app is playing sound") : Translation.tr("No app is using the microphone")
            color: Appearance.colors.colSubtext
        }
    }

    WindowDialogButtonRow {
        DialogButton {
            buttonText: Translation.tr("Mixer app")
            onClicked: {
                Quickshell.execDetached(["bash", "-c", `${Config.options.apps.volumeMixer}`]);
                GlobalStates.sidebarRightOpen = false;
            }
        }
        Item {
            Layout.fillWidth: true
        }
        DialogButton {
            buttonText: Translation.tr("Done")
            onClicked: root.dismiss()
        }
    }
}
