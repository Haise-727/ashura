import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io

// Recolour a wallpaper with one of gowall's palettes (nord, gruvbox, catppuccin...) or
// invert / grayscale it, with a live preview (scripts/ashura/wallcolour). The idea
// follows skwd-wall's effects panel (MIT, github.com/liixini/skwd-wall); the work is
// done by gowall (github.com/Achno/gowall). Set as wallpaper saves the picture in
// <wallpapers>/Recoloured and applies it; the original is never touched.
Item {
    id: panel
    property string path: ""
    signal closeRequested()
    signal useRequested(string path)

    readonly property string script: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/wallcolour`
    readonly property string saveFolder: `${AshuraWallpapers.normalFolder}/Recoloured`
    property var choices: []
    property string chosen: ""
    property string previewPath: ""
    property string pending: ""             // the newest choice made while one was rendering
    property bool busy: false
    property bool saving: false
    property string message: ""
    readonly property var item: { WallIndex.version; return WallIndex.itemAt(path); }

    visible: path !== ""
    onPathChanged: {
        if (path === "") return;
        chosen = ""; previewPath = ""; pending = ""; message = "";
        if (choices.length === 0) listProc.running = true;
    }

    function choose(key) {
        panel.chosen = key;
        panel.message = "";
        if (panel.busy) { panel.pending = key; return; }
        panel.render(key);
    }
    function render(key) {
        panel.busy = true;
        panel.pending = "";
        previewProc.key = key;
        previewProc.command = ["python3", panel.script, "preview", panel.path, key];
        previewProc.running = true;
    }
    // Up and down the list with the arrow keys
    function stepChoice(d) {
        if (panel.choices.length === 0) return;
        const i = panel.choices.findIndex(c => c.key === panel.chosen);
        const n = i < 0 ? (d > 0 ? 0 : panel.choices.length - 1) : (i + d + panel.choices.length) % panel.choices.length;
        panel.choose(panel.choices[n].key);
    }
    function save(thenUse) {
        if (panel.chosen === "" || panel.saving) return;
        panel.saving = true;
        panel.message = Translation.tr("Saving the full size picture…");
        saveProc.thenUse = thenUse;
        saveProc.command = ["python3", panel.script, "save", panel.path, panel.chosen, panel.saveFolder];
        saveProc.running = true;
    }

    Process {
        id: listProc
        command: ["python3", panel.script, "list"]
        stdout: StdioCollector {
            onStreamFinished: { try { panel.choices = JSON.parse(text); } catch (e) { panel.message = Translation.tr("gowall is not installed"); } }
        }
    }
    Process {
        id: previewProc
        property string key: ""
        stdout: StdioCollector {
            onStreamFinished: { if (previewProc.key === panel.chosen && text.trim() !== "") panel.previewPath = text.trim(); }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") panel.message = text.trim() }
        onExited: {
            panel.busy = false;
            if (panel.pending !== "") panel.render(panel.pending);
        }
    }
    Process {
        id: saveProc
        property bool thenUse: false
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim();
                panel.saving = false;
                if (out === "") return;
                WallIndex.scan();
                if (saveProc.thenUse) panel.useRequested(out);
                else panel.message = Translation.tr("Saved: %1").arg(out.split("/").pop());
            }
        }
        stderr: StdioCollector { onStreamFinished: if (text.trim() !== "") { panel.saving = false; panel.message = text.trim(); } }
    }

    Rectangle { anchors.fill: parent; color: "#99000000" }
    MouseArea { anchors.fill: parent; onClicked: panel.closeRequested() }

    Rectangle {
        id: card
        anchors.centerIn: parent
        width: Math.min(parent.width - 120, 1180)
        height: Math.min(parent.height - 160, 660)
        radius: 24
        color: Appearance.colors.colLayer0
        border.width: 1; border.color: Appearance.colors.colLayer0Border
        clip: true
        MouseArea { anchors.fill: parent }

        // ---- the picture: the original, the recoloured one over it; hold to compare
        Item {
            id: shot
            anchors { left: parent.left; top: parent.top; bottom: bar.top; margins: 22 }
            width: parent.width * 0.62
            Rectangle { anchors.fill: parent; radius: 16; color: Appearance.colors.colLayer1 }
            Item {
                anchors.fill: parent
                layer.enabled: true
                layer.effect: MultiEffect { maskEnabled: true; maskSource: shotMask; maskThresholdMin: 0.5; maskSpreadAtMin: 1 }
                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    source: panel.item ? WallIndex.thumbOf(panel.item) : ""
                    asynchronous: true
                }
                Image {
                    anchors.fill: parent
                    fillMode: Image.PreserveAspectFit
                    source: panel.previewPath !== "" ? "file://" + panel.previewPath : ""
                    asynchronous: true; cache: false
                    opacity: hold.pressed ? 0 : 1
                    Behavior on opacity { NumberAnimation { duration: 120 } }
                }
            }
            Item { id: shotMask; anchors.fill: parent; visible: false; layer.enabled: true
                Rectangle { anchors.fill: parent; radius: 16 } }
            MouseArea { id: hold; anchors.fill: parent; cursorShape: Qt.PointingHandCursor }
            Rectangle {
                anchors { left: parent.left; bottom: parent.bottom; margins: 12 }
                radius: 14; color: "#aa000000"
                implicitWidth: hint.implicitWidth + 24; implicitHeight: hint.implicitHeight + 12
                StyledText {
                    id: hint; anchors.centerIn: parent; color: "white"
                    font.pixelSize: Appearance.font.pixelSize.small
                    text: panel.busy ? Translation.tr("Rendering…") : (panel.chosen === "" ? Translation.tr("Pick a colour scheme") : Translation.tr("Hold to see the original"))
                }
            }
        }

        // ---- the choices
        Column {
            anchors { left: shot.right; right: parent.right; top: parent.top; bottom: bar.top; margins: 22 }
            spacing: 10
            StyledText {
                width: parent.width; elide: Text.ElideRight
                text: panel.item ? panel.item.name : ""
                font.pixelSize: Appearance.font.pixelSize.larger; font.weight: Font.DemiBold
                color: Appearance.colors.colOnLayer0
            }
            StyledText {
                width: parent.width; wrapMode: Text.Wrap
                color: Appearance.colors.colSubtext
                text: Translation.tr("Up and down try the next one. The original stays as it is; a recoloured copy is saved in the Recoloured folder.")
            }
            Flickable {
                width: parent.width
                height: parent.height - y
                contentHeight: flow.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Flow {
                    id: flow
                    width: parent.width
                    spacing: 6
                    Repeater {
                        model: panel.choices
                        delegate: PickerChip {
                            required property var modelData
                            implicitHeight: 32
                            buttonRadius: 16
                            caption: modelData.name
                            colBackground: Appearance.colors.colLayer1
                            toggled: panel.chosen === modelData.key
                            onClicked: panel.choose(modelData.key)
                        }
                    }
                }
            }
        }

        // ---- the buttons
        Row {
            id: bar
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: 22 }
            height: 40
            spacing: 8
            PickerChip {
                sym: "wallpaper"
                caption: Translation.tr("Set as wallpaper")
                enabled: panel.chosen !== "" && !panel.saving
                toggled: true
                onClicked: panel.save(true)
            }
            PickerChip {
                sym: "save"
                caption: Translation.tr("Save a copy")
                colBackground: Appearance.colors.colLayer1
                enabled: panel.chosen !== "" && !panel.saving
                onClicked: panel.save(false)
            }
            PickerChip {
                sym: "close"
                caption: Translation.tr("Close")
                colBackground: Appearance.colors.colLayer1
                onClicked: panel.closeRequested()
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - 4
                elide: Text.ElideMiddle
                color: Appearance.colors.colSubtext
                text: panel.message
            }
        }
    }
}
