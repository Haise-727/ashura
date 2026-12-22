import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell

// The outline and colonies change, drawn at the size of this item: the two pictures and the
// two maps through assets/ashura/shaders/wallfx.frag. Like PackStage it only draws what it
// is given, so the same stage serves the real change (WallpaperFxLayer) and the preview in
// Settings.
Item {
    id: stage
    property string oldPath: ""
    property string newStill: ""            // the new picture (a video: its first frame)
    property bool oldIsVideo: false
    property bool newIsVideo: false
    property string fieldPath: ""           // the outline map, or a contagion map
    property string linePath: ""            // the outline's line map, or the smooth contagion
    property bool contagion: false          // no character: colonies or ink instead of an outline
    property real t: 0
    property real seed: 0
    property color ember: "orange"
    property color ink: "white"
    property real fracX: 0.5
    property real fracY: 0.5
    property real zoom: 1

    readonly property bool loaded: oldImg.status === Image.Ready && newImg.status === Image.Ready
        && fieldImg.status === Image.Ready && lineImg.status === Image.Ready

    // Decoded whole and at full size, exactly as the background decodes
    // the wallpaper: crop() needs the picture's real shape (decoded
    // cropped to the screen, a picture that is not 16:9 was framed off),
    // and sampled from the same pixels with the same filtering, the
    // hand-over cannot shift an edge by a fraction of a pixel.
    Image { id: oldImg; visible: false; asynchronous: true; cache: true   // cached: a chained change reuses the last new image
        source: stage.oldPath ? "file://" + stage.oldPath : ""; smooth: true; mipmap: true }
    Image { id: newImg; visible: false; asynchronous: true; cache: true
        source: stage.newStill ? "file://" + stage.newStill : ""; smooth: true; mipmap: true }
    // The maps hold numbers, not colours: contagion's are read texel by
    // texel (no filtering), the outline's are interpolated on purpose.
    Image { id: fieldImg; visible: false; asynchronous: true; cache: false
        smooth: !stage.contagion
        source: stage.fieldPath ? "file://" + stage.fieldPath : "" }
    Image { id: lineImg; visible: false; asynchronous: true; cache: false
        source: stage.linePath ? "file://" + stage.linePath : "" }

    // Frame it exactly as what is on screen does, or the picture jumps when the layer
    // steps aside. A still: cover, zoom by the parallax zoom, and sit where the
    // background has it (not centred: workspaces and panels move it). A video: as
    // mpvpaper shows it, covering, centred, no zoom.
    function crop(img, video) {
        const iw = Math.max(img.implicitWidth, 1), ih = Math.max(img.implicitHeight, 1);
        const s = Math.max(stage.width / iw, stage.height / ih) * (video ? 1 : stage.zoom);
        const w = stage.width / (iw * s), h = stage.height / (ih * s);
        const fx = video ? 0.5 : stage.fracX, fy = video ? 0.5 : stage.fracY;
        return Qt.vector4d(fx * (1 - w), fy * (1 - h), w, h);
    }

    ShaderEffect {
        anchors.fill: parent
        visible: stage.loaded
        property var oldTex: oldImg
        property var newTex: newImg
        property var fieldTex: fieldImg
        property var lineTex: lineImg
        property real t: stage.t
        // 1 outline; for the rest 2 = ink (soft) or 0 = pixel colonies
        property real mode: !stage.contagion ? 1 : (AshuraWallpapers.spreadStyle === "pixels" ? 0 : 2)
        property real sw: stage.width
        property real sh: stage.height
        property real fw: Math.max(fieldImg.implicitWidth, 1)
        property real fh: Math.max(fieldImg.implicitHeight, 1)
        property real lw: Math.max(lineImg.implicitWidth, 1)
        property real lh: Math.max(lineImg.implicitHeight, 1)
        property real glow: 0.9
        property real lineW: 1.5
        property real sdRange: 16
        property real seed: stage.seed
        property vector4d cropOld: stage.crop(oldImg, stage.oldIsVideo)
        property vector4d cropNew: stage.crop(newImg, stage.newIsVideo)
        property color ember: stage.ember
        property color ink: stage.ink
        fragmentShader: Quickshell.shellPath("assets/ashura/shaders/wallfx.v3.frag.qsb")
    }
}
