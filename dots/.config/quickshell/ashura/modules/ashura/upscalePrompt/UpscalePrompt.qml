import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

// Ashura: "this wallpaper is small, upscale it?" (services/Upscaler.qml).
// It slides in at the right, under the bar (above it when the bar is at the
// bottom). The kind of picture is guessed and can be changed; the model
// follows the kind (Settings, Wallpapers) and can be changed too, with what
// each one is for under it. Upscale, Not now, or Never for this picture.
// While it works the wallpaper stays as it is; the sharp copy takes its
// place when ready.
Scope {
    id: root
    readonly property var pending: Upscaler.pending
    readonly property bool shown: root.pending !== null && !GlobalStates.screenLocked
    readonly property bool done: root.pending !== null && Upscaler.lastDone === root.pending.path
    readonly property bool atBottom: Config.options.bar.bottom

    // The choices on the card; they follow the guess until changed by hand.
    property string kind: ""
    property string model: ""
    readonly property var kindInfo: Upscaler.kindInfo(root.kind || "anime")
    Connections {
        target: Upscaler
        function onPendingKindChanged() {
            if (Upscaler.pendingKind === "") return;
            root.kind = Upscaler.pendingKind;
            root.model = Upscaler.modelFor(root.kind);
        }
        function onPendingChanged() {
            if (Upscaler.pending && Upscaler.pendingKind === "") { root.kind = ""; root.model = ""; }
        }
    }
    function pickKind(k) { root.kind = k; root.model = Upscaler.modelFor(k); }

    // Done: it says so for a few seconds, then leaves (not while pointed at).
    Timer {
        interval: 5000
        running: root.done && !cardHover.hovered
        onTriggered: Upscaler.dismiss()
    }

    PanelWindow {
        id: win
        visible: root.shown || card.opacity > 0
        screen: Quickshell.screens.find(s => s.name === Hyprland?.focusedMonitor?.name) ?? Quickshell.screens[0]
        anchors { top: !root.atBottom; bottom: root.atBottom; right: true }
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "quickshell:upscalePrompt"
        WlrLayershell.layer: WlrLayer.Overlay
        color: "transparent"
        implicitWidth: card.width + 40
        implicitHeight: card.height + Appearance.sizes.barHeight + 40
        mask: Region { item: root.shown ? card : null }

        Rectangle {
            id: card
            property real slide: root.shown ? 0 : 24
            x: 20 + slide
            y: root.atBottom ? win.height - Appearance.sizes.barHeight - 10 - height : Appearance.sizes.barHeight + 10
            width: 400
            height: body.implicitHeight + 28
            radius: Appearance.rounding.large
            color: Appearance.colors.colLayer0
            border.width: 1
            border.color: Appearance.colors.colOutlineVariant
            opacity: root.shown ? 1 : 0
            Behavior on opacity { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
            Behavior on slide { NumberAnimation { duration: 320; easing.type: Easing.OutQuint } }
            Behavior on height { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
            clip: true

            HoverHandler { id: cardHover }

            ColumnLayout {
                id: body
                anchors { left: parent.left; right: parent.right; top: parent.top; margins: 14 }
                spacing: 10

                // ---- the picture and what it is
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 12
                    StyledImage {
                        Layout.preferredWidth: 96
                        Layout.preferredHeight: 54
                        fillMode: Image.PreserveAspectCrop
                        source: root.pending ? `file://${root.pending.path}` : ""
                        layer.enabled: true
                        Rectangle { anchors.fill: parent; color: "transparent"; radius: 8; border.width: 1; border.color: Appearance.colors.colOutlineVariant }
                    }
                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            text: root.done ? Translation.tr("Upscaled")
                                : Upscaler.working ? Translation.tr("Upscaling…")
                                : Translation.tr("Wallpaper: %1 × %2").arg(root.pending?.w ?? 0).arg(root.pending?.h ?? 0)
                            font.pixelSize: Appearance.font.pixelSize.normal
                            font.weight: Font.DemiBold
                            color: Appearance.colors.colOnLayer0
                            elide: Text.ElideRight
                        }
                        StyledText {
                            Layout.fillWidth: true
                            wrapMode: Text.Wrap
                            // Already big enough: the line below says so.
                            visible: text !== ""
                            text: (root.pending?.big ?? false) ? ""
                                : root.done ? Translation.tr("Made with %1. The original is in the \"low res\" folder next to it; Settings, Wallpapers can put it back.").arg(Upscaler.modelName(root.model))
                                : Upscaler.working ? (Upscaler.modelInstalled(root.model)
                                    ? Translation.tr("With %1, to %2 × %3. The wallpaper changes when it is ready (seconds for small pictures, a minute or two for 4K).").arg(Upscaler.modelName(root.model)).arg(Upscaler.targetSize.w).arg(Upscaler.targetSize.h)
                                    : Translation.tr("Downloading %1 first, then upscaling.").arg(Upscaler.modelName(root.model)))
                                : Upscaler.partial ? Translation.tr("It is smaller than your %1 × %2 screen. The upscaling install stopped half way; Install finishes it in a terminal.").arg(Upscaler.screenSize.w).arg(Upscaler.screenSize.h)
                                : !Upscaler.ready && Upscaler.upscayl ? Translation.tr("It is smaller than your %1 × %2 screen. Upscayl is chosen in Settings but not here yet: Install downloads its upscaler (4 MB) and two of its models (40 MB).").arg(Upscaler.screenSize.w).arg(Upscaler.screenSize.h)
                                : !Upscaler.ready ? Translation.tr("It is smaller than your %1 × %2 screen. Upscaling is not installed yet: Install opens a terminal and downloads about 8 GB (PyTorch, CLIP to guess the kind of picture, two models). Then this card can upscale it.").arg(Upscaler.screenSize.w).arg(Upscaler.screenSize.h)
                                : Translation.tr("Upscale it to %1 × %2 so it stays sharp? The original is kept in a \"low res\" folder.").arg(Upscaler.targetSize.w).arg(Upscaler.targetSize.h)
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colSubtext
                        }
                    }
                }

                // ---- working: a moving bar
                Rectangle {
                    visible: Upscaler.working
                    Layout.fillWidth: true
                    implicitHeight: 4
                    radius: 2
                    color: Appearance.colors.colLayer2
                    clip: true
                    Rectangle {
                        width: parent.width * 0.3
                        height: parent.height
                        radius: 2
                        color: Appearance.colors.colPrimary
                        SequentialAnimation on x {
                            running: Upscaler.working
                            loops: Animation.Infinite
                            NumberAnimation { from: -card.width * 0.3; to: card.width; duration: 1200; easing.type: Easing.InOutQuad }
                        }
                    }
                }

                // ---- the choices
                ColumnLayout {
                    visible: Upscaler.ready && !Upscaler.working && !root.done && !(root.pending?.big ?? false)
                    Layout.fillWidth: true
                    spacing: 6
                    StyledText {
                        visible: Upscaler.kinds.length > 1   // Upscayl: no kinds
                        text: Upscaler.guessing ? Translation.tr("Kind: guessing…")
                            : root.kind === Upscaler.pendingKind ? Translation.tr("Kind (guessed)") : Translation.tr("Kind")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                    RowLayout {
                        visible: Upscaler.kinds.length > 1
                        spacing: 6
                        Repeater {
                            model: Upscaler.kinds
                            delegate: Chip {
                                required property var modelData
                                label: modelData.name
                                glyph: modelData.icon
                                on: root.kind === modelData.key
                                onClicked: root.pickKind(modelData.key)
                            }
                        }
                    }
                    StyledText {
                        Layout.topMargin: 2
                        text: Upscaler.upscayl ? Translation.tr("Upscayl model") : Translation.tr("Model")
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colSubtext
                    }
                    Flow {
                        Layout.fillWidth: true
                        spacing: 6
                        Repeater {
                            model: root.kind === "" ? [] : root.kindInfo.models
                            delegate: Chip {
                                required property var modelData
                                label: Upscaler.modelName(modelData)
                                glyph: Upscaler.modelInstalled(modelData) ? "" : "download"
                                on: root.model === modelData
                                onClicked: root.model = modelData
                            }
                        }
                    }
                    StyledText {
                        Layout.fillWidth: true
                        visible: root.model !== ""
                        wrapMode: Text.Wrap
                        text: Upscaler.modelPurpose(root.model)
                        font.pixelSize: Appearance.font.pixelSize.smaller
                        color: Appearance.colors.colOnLayer0
                    }
                }

                StyledText {
                    visible: Upscaler.error !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    text: Upscaler.error
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.m3colors.m3error
                }

                // ---- buttons
                RowLayout {
                    visible: !Upscaler.working
                    Layout.fillWidth: true
                    spacing: 6
                    Item { Layout.fillWidth: true }
                    TextButton {
                        visible: !root.done && !(root.pending?.big ?? false)
                        label: Translation.tr("Never for this one")
                        onClicked: Upscaler.never()
                    }
                    TextButton {
                        label: root.done ? Translation.tr("Close") : Translation.tr("Not now")
                        onClicked: Upscaler.dismiss()
                    }
                    TextButton {
                        visible: !root.done && !(root.pending?.big ?? false)
                        primary: true
                        enabled: !Upscaler.ready || (root.model !== "" && !Upscaler.guessing)
                        label: Upscaler.ready ? Translation.tr("Upscale") : Translation.tr("Install")
                        onClicked: {
                            if (Upscaler.ready) Upscaler.accept(root.kind, root.model);
                            else {
                                Upscaler.install();
                                Upscaler.dismiss();
                            }
                        }
                    }
                }
            }
        }
    }

    component Chip: RippleButton {
        id: chip
        property string label
        property string glyph: ""
        property bool on: false
        implicitHeight: 30
        implicitWidth: chipRow.implicitWidth + 22
        buttonRadius: 15
        colBackground: on ? Appearance.colors.colPrimary : Appearance.colors.colSecondaryContainer
        colBackgroundHover: on ? Appearance.colors.colPrimaryHover : Appearance.colors.colSecondaryContainerHover
        contentItem: RowLayout {
            id: chipRow
            anchors.centerIn: parent
            spacing: 4
            MaterialSymbol {
                visible: chip.glyph !== ""
                text: chip.glyph
                iconSize: 16
                color: chip.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
            }
            StyledText {
                text: chip.label
                font.pixelSize: Appearance.font.pixelSize.small
                color: chip.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSecondaryContainer
            }
        }
    }
    component TextButton: RippleButton {
        id: tb
        property string label
        property bool primary: false
        implicitHeight: 34
        implicitWidth: tbText.implicitWidth + 28
        buttonRadius: 17
        opacity: enabled ? 1 : 0.5
        colBackground: primary ? Appearance.colors.colPrimary : "transparent"
        colBackgroundHover: primary ? Appearance.colors.colPrimaryHover : Appearance.colors.colLayer1Hover
        contentItem: StyledText {
            id: tbText
            anchors.centerIn: parent
            text: tb.label
            font.pixelSize: Appearance.font.pixelSize.small
            color: tb.primary ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
        }
    }
}
