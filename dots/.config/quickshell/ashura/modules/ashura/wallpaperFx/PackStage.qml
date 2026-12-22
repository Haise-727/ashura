import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell

// The shader pack's change, drawn at the size of this item: the two pictures through
// assets/ashura/shaders/transitions.frag, the title's letters, the photo cutout's box. It
// knows nothing of the wallpaper service, only what it is given, so the same stage draws the
// real change over the desktop (WallpaperFxLayer) and a small preview in Settings.
Item {
    id: stage
    // the pictures and what elige measured about the new one
    property string oldPath: ""
    property string newPath: ""
    property string newStill: ""            // what is drawn for newPath (its first frame for a video)
    property bool oldIsVideo: false
    property bool newIsVideo: false
    property string fieldPath: ""           // the new picture's character map, "" when it has none
    property string linesPath: ""           // the new picture's line art (sketch), "" for none
    property string washPath: ""            // the new picture as watercolour (layered outline), "" for none
    property var heads: []                 // its crosshairs, [cx, cy, w, h] each in its fractions
    property color lineTint: "#3d7aed"      // the layered outline's first line art
    property string strokePath: ""          // the outline's pen order (the character's line map)
    property var charBox: []                // [x0, y0, x1, y1] in the new picture's fractions, [] when none
    property string titleBig: ""
    property string titleSub: ""
    property var titleLines: []
    property string titleName: ""
    // the change
    property string packKey: ""
    property real fx: 0
    property real t: 0
    property real seed: 0
    property real dbg: 0                    // the layered outline: show one layer alone (a dev view)
    property color ember: "orange"
    property color ink: "white"
    // where the picture sits (0-1 of the room its zoom leaves) and how much it is zoomed
    property real fracX: 0.5
    property real fracY: 0.5
    property real zoom: 1
    property real margin: 22                // the cutout's box stays this far inside
    property real topInset: 36              // and clear of the bar

    readonly property bool loaded: oldImg.status === Image.Ready && newImg.status === Image.Ready
        && (stage.fieldPath === "" || fieldImg.status === Image.Ready)
        && (stage.linesPath === "" || linesImg.status !== Image.Loading)
        && (stage.washPath === "" || washImg.status !== Image.Loading)
        && (stage.strokePath === "" || strokeImg.status !== Image.Loading)

    // Decoded whole and at full size, exactly as the background decodes the wallpaper
    // (see WallpaperFxLayer): crop() needs the picture's real shape.
    Image { id: oldImg; visible: false; asynchronous: true; cache: true
        source: stage.oldPath ? "file://" + stage.oldPath : ""; smooth: true; mipmap: true }
    Image { id: newImg; visible: false; asynchronous: true; cache: true
        source: stage.newStill ? "file://" + stage.newStill : ""; smooth: true; mipmap: true }
    Image { id: fieldImg; visible: false; asynchronous: true; cache: false; smooth: true
        source: stage.fieldPath ? "file://" + stage.fieldPath : "" }

    Image { id: linesImg; visible: false; asynchronous: true; cache: false; smooth: true; mipmap: true
        source: stage.linesPath ? "file://" + stage.linesPath : "" }

    Image { id: washImg; visible: false; asynchronous: true; cache: false; smooth: true; mipmap: true
        source: stage.washPath ? "file://" + stage.washPath : "" }

    Image { id: strokeImg; visible: false; asynchronous: true; cache: false; smooth: true
        source: stage.strokePath ? "file://" + stage.strokePath : "" }

    Image { id: xImg; visible: false; asynchronous: true; cache: true; smooth: true; mipmap: true
        source: Quickshell.shellPath("assets/ashura/shaders/brush-x.png") }

    function crop(img, video) {
        const iw = Math.max(img.implicitWidth, 1), ih = Math.max(img.implicitHeight, 1);
        const s = Math.max(stage.width / iw, stage.height / ih) * (video ? 1 : stage.zoom);
        const w = stage.width / (iw * s), h = stage.height / (ih * s);
        const fx = video ? 0.5 : stage.fracX, fy = video ? 0.5 : stage.fracY;
        return Qt.vector4d(fx * (1 - w), fy * (1 - h), w, h);
    }

    // The title change's letters, drawn once into a texture for the shader
    TitleCard {
        id: titleCard
        width: stage.width; height: stage.height
        big: stage.titleBig
        sub: stage.titleSub
        lines: stage.titleLines
        tint: stage.ember
        soft: stage.ink
        onBigChanged: titleSrc.scheduleUpdate()
        onSubChanged: titleSrc.scheduleUpdate()
        onLinesChanged: titleSrc.scheduleUpdate()
        onTintChanged: titleSrc.scheduleUpdate()
        onWidthChanged: titleSrc.scheduleUpdate()
    }
    ShaderEffectSource {
        id: titleSrc
        sourceItem: titleCard
        hideSource: true
        live: false
        format: ShaderEffectSource.RGBA8
    }

    // The character's box in this item's uv (x0, y0, x1, y1): the box elige measured, which is in
    // the new picture's fractions, taken through the same crop the picture is drawn with.
    readonly property bool hasBox: stage.charBox.length === 4
    readonly property vector4d boxUv: {
        const b = stage.charBox, c = stage.crop(newImg, stage.newIsVideo);
        if (b.length !== 4) return Qt.vector4d(0.25, 0.1, 0.75, 0.9);
        const m = (v, o, z) => Math.max(0, Math.min(1, (v - o) / z));
        return Qt.vector4d(m(b[0], c.x, c.z), m(b[1], c.y, c.w), m(b[2], c.x, c.z), m(b[3], c.y, c.w));
    }

    // a crosshair's box through the same crop (w = 0 when there is none)
    function headUv(i) {
        const f = stage.heads[i], c = stage.crop(newImg, stage.newIsVideo);
        if (!f || f.length < 4) return Qt.vector4d(0, 0, 0, 0);
        const h = f[3] / c.w;                       // below 0 marks an eye: a painted X
        return Qt.vector4d((f[0] - c.x) / c.z, (f[1] - c.y) / c.w, f[2] / c.z, f[4] === 1 ? -h : h);
    }

    ShaderEffect {
        anchors.fill: parent
        visible: stage.loaded
        property var oldTex: oldImg
        property var newTex: newImg
        property var fieldTex: fieldImg
        property var titleTex: titleSrc
        property var lineTex: linesImg
        property var washTex: washImg
        property var strokeTex: strokeImg
        property var xTex: xImg
        property real hasStroke: stage.strokePath !== "" && strokeImg.status === Image.Ready ? 1 : 0
        property real mapPx: stage.width / Math.max(1, stage.crop(newImg, stage.newIsVideo).z * fieldImg.implicitWidth)
        property real hasWash: stage.washPath !== "" && washImg.status === Image.Ready ? 1 : 0
        property vector4d head: stage.headUv(0)
        property vector4d head2: stage.headUv(1)
        property vector4d head3: stage.headUv(2)
        property vector4d head4: stage.headUv(3)
        property color lineTint: stage.lineTint
        property real hasLines: stage.linesPath !== "" && linesImg.status === Image.Ready ? 1 : 0
        property real t: stage.t
        property real fx: stage.fx
        property real sw: stage.width
        property real sh: stage.height
        property real seed: stage.seed
        property real hasMask: stage.fieldPath !== "" && stage.hasBox ? 1 : 0
        property real hasTitle: stage.titleBig !== "" ? 1 : 0
        property real dbg: stage.dbg
        property vector4d cropOld: stage.crop(oldImg, stage.oldIsVideo)
        property vector4d cropNew: stage.crop(newImg, stage.newIsVideo)
        property color ember: stage.ember
        property color ink: stage.ink
        property vector4d charBox: stage.boxUv
        fragmentShader: Quickshell.shellPath("assets/ashura/shaders/transitions.v21.frag.qsb")
    }
    // the photo cutout's box, over the shader
    CutoutBox {
        anchors.fill: parent
        visible: stage.packKey === "cutout" && stage.hasBox && stage.loaded
        t: stage.t
        base: stage.ember
        label: stage.titleName
        // kept a little inside, so a character that bleeds off the picture still gets a box you can see
        readonly property real x0: Math.max(stage.margin, stage.boxUv.x * stage.width)
        readonly property real y0: Math.max(stage.margin + stage.topInset, stage.boxUv.y * stage.height)
        target: Qt.rect(x0, y0, Math.min(stage.width - stage.margin, stage.boxUv.z * stage.width) - x0,
            Math.min(stage.height - stage.margin, stage.boxUv.w * stage.height) - y0)
    }
}
