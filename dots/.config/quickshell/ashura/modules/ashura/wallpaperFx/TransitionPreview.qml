import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import Quickshell
import Quickshell.Io

// A small stage in Settings that plays one of the shader changes on two of your wallpapers
// (the one in use, and another), so you can see what a change does before you tick it.
// It is the same stage that draws the real change (PackStage), at preview size.
Item {
    id: pv
    property string fx: ""
    readonly property bool busy: elige.running || anim.running
    property string status: ""
    property string pickedNew: ""
    property string pickedOld: ""

    implicitWidth: 480
    implicitHeight: 270

    Rectangle {
        anchors.fill: parent
        radius: 14
        color: Appearance.colors.colLayer1
        border.width: 1; border.color: Appearance.colors.colLayer0Border
        StyledText {
            anchors.centerIn: parent
            visible: pv.fx === ""
            text: Translation.tr("Pick a change above to see it")
            color: Appearance.colors.colSubtext
        }
    }
    // Clipped to round corners with a mask-free trick: the stage is inset by the border radius
    OutlineStage {
        id: outline
        anchors.fill: parent
        anchors.margins: 1
        visible: pv.fx === "character" && loaded
        ember: stage.ember
        ink: stage.ink
    }
    PackStage {
        id: stage
        anchors.fill: parent
        anchors.margins: 1
        visible: pv.fx !== "" && pv.fx !== "character" && loaded
        margin: 8; topInset: 0
        ember: AshuraWallpapers.lifted(Appearance.colors.colPrimary)
        ink: Appearance.m3colors.m3onSurface
    }
    StyledText {
        anchors { left: parent.left; bottom: parent.bottom; margins: 10 }
        visible: pv.status !== ""
        text: pv.status
        color: "white"
        style: Text.Outline; styleColor: "#99000000"
    }

    function still(p) { return Config.options.background.wallpaperPath === p ? Config.options.background.thumbnailPath : p; }
    function isImage(p) { return AshuraWallpapers.isStill(p); }

    function play(key) {
        if (pv.busy) return;
        pv.fx = key;
        const current = Config.options.background.wallpaperPath;
        const old = AshuraWallpapers.isVideo(current) ? Config.options.background.thumbnailPath : current;
        // another picture: any still the index knows that is not the one in use
        const others = WallIndex.items.filter(i => i.type === "image" && i.path !== old).map(i => i.path);
        if (!AshuraWallpapers.isStill(old) || others.length === 0) { pv.status = Translation.tr("Needs a picture as the wallpaper, and another in the folder"); return; }
        pv.pickedOld = old;
        pv.pickedNew = others[Math.floor(Math.random() * others.length)];
        stage.t = 0;
        stage.oldPath = pv.pickedOld; stage.newPath = pv.pickedNew; stage.newStill = pv.pickedNew;
        stage.packKey = key;
        stage.fx = Math.max(0, AshuraWallpapers.fxList.findIndex(f => f.key === key) - 1);
        stage.seed = Math.random() * 100;
        const t = AshuraWallpapers.titleFor(pv.pickedNew);
        stage.titleBig = t.big; stage.titleSub = t.sub; stage.titleLines = t.lines; stage.titleName = t.name;
        stage.fieldPath = ""; stage.charBox = []; stage.linesPath = ""; stage.washPath = ""; stage.head = []; stage.strokePath = "";
        outline.t = 0; outline.fieldPath = ""; outline.linePath = "";
        outline.oldPath = old; outline.newStill = pv.pickedNew;
        if (AshuraWallpapers.mapKeys.indexOf(key) >= 0) {
            pv.status = Translation.tr("Reading the character…");      // a new picture can take ~10 s the first time
            elige.command = ["python3", AshuraWallpapers.wallfx, "elige", pv.pickedNew].concat(AshuraWallpapers.eligeFlags(key));
            elige.running = true;
        } else {
            pv.start();
        }
    }
    function start() {
        pv.status = "";
        if (!(pv.fx === "character" ? outline : stage).loaded) { waitLoad.restart(); return; }
        anim.duration = AshuraWallpapers.lengthFor(pv.fx);
        anim.restart();
    }
    Timer { id: waitLoad; interval: 80; repeat: true; running: false
        onTriggered: if ((pv.fx === "character" ? outline : stage).loaded) { running = false; pv.start(); } }

    Process {
        id: elige
        stdout: StdioCollector {
            onStreamFinished: {
                const words = text.trim().split(/\s+/);
                const p = words.filter(w => w.indexOf("=") < 0);
                const extra = k => words.find(w => w.startsWith(k + "="))?.slice(k.length + 1) ?? "";
                stage.linesPath = extra("traco");
                stage.washPath = extra("aguada");
                stage.head = extra("head") ? extra("head").split(",").map(Number) : [];
                if (pv.fx === "character") {
                    outline.contagion = p[0] !== "perfil";
                    outline.fieldPath = p[1] ?? "";
                    outline.linePath = p[2] ?? "";
                }
                // "perfil <map> <line> <box> [frame]" or "contagio <map> <smooth> - [frame]"
                if (p.length >= 4 && p[0] === "perfil") {
                    stage.fieldPath = p[1];
                    stage.strokePath = pv.fx === "layers" ? p[2] : "";
                    stage.charBox = p[3] === "-" ? [] : p[3].split(",").map(Number);
                }
                stage.lineTint = extra("tinta") ? "#" + extra("tinta") : "#3d7aed";
                pv.start();
            }
        }
    }
    SequentialAnimation {
        id: anim
        property real duration: 1800
        NumberAnimation { target: pv.fx === "character" ? outline : stage; property: "t"; from: 0; to: 1; duration: anim.duration; easing.type: Easing.Linear }
        PauseAnimation { duration: 900 }
        ScriptAction { script: { stage.t = 0; outline.t = 0; } }          // back to the first picture, ready to play again
    }
}
