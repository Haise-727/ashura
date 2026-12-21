import qs
import qs.services
import qs.modules.common
import QtQuick
import Quickshell

// Ashura: draws a wallpaper change (state in services/AshuraWallpapers). Adapted
// from pocket-dots' WallpaperFx.qml (GPL-3.0, github.com/diegoMalagrida/pocket-
// dots); the shader is theirs too (assets/ashura/shaders/wallfx.frag).
// Drawn INSIDE the background window, right above the wallpaper image (a
// layer of its own shared the Bottom level with it, and the stacking order was
// whichever mapped last).
Item {
    id: win
    anchors.fill: parent
    // Where the background has the picture right now (0-1 of the room its
    // zoom leaves: workspaces and open panels move it); Background.qml binds
    // these, so a change in Settings carries over at once.
    property real fracX: 0.5
    property real fracY: 0.5
    onFracXChanged: AshuraWallpapers.fracX = fracX
    onFracYChanged: AshuraWallpapers.fracY = fracY

            // the pack needs only the two pictures; the character change also its maps
            // the outline and the colonies need both pictures and both maps; the pack's stage
            // reports for itself (PackStage)
            readonly property bool loaded: oldImg.status === Image.Ready && newImg.status === Image.Ready
                && fieldImg.status === Image.Ready && lineImg.status === Image.Ready
            onLoadedChanged: if (loaded && AshuraWallpapers.kind !== "pack") AshuraWallpapers.screenReady()

            // Decoded whole and at full size, exactly as the background decodes
            // the wallpaper: crop() needs the picture's real shape (decoded
            // cropped to the screen, a picture that is not 16:9 was framed off),
            // and sampled from the same pixels with the same filtering, the
            // hand-over cannot shift an edge by a fraction of a pixel.
            Image { id: oldImg; visible: false; asynchronous: true; cache: true   // cached: a chained change reuses the last new image
                source: AshuraWallpapers.oldPath ? "file://" + AshuraWallpapers.oldPath : ""
                smooth: true; mipmap: true }
            Image { id: newImg; visible: false; asynchronous: true; cache: true
                source: AshuraWallpapers.newStill ? "file://" + AshuraWallpapers.newStill : ""
                smooth: true; mipmap: true }
            // The maps hold numbers, not colours: contagion's are read texel by
            // texel (no filtering), the outline's are interpolated on purpose.
            Image { id: fieldImg; visible: false; asynchronous: true; cache: false
                smooth: AshuraWallpapers.kind !== "contagio"
                source: AshuraWallpapers.fieldPath ? "file://" + AshuraWallpapers.fieldPath : "" }
            Image { id: lineImg; visible: false; asynchronous: true; cache: false
                source: AshuraWallpapers.linePath ? "file://" + AshuraWallpapers.linePath : "" }

            // Frame it exactly as what is on screen does, or the picture jumps
            // when the layer steps aside. A still: cover the screen, zoom by the
            // parallax zoom, and sit where the background has it now (not
            // centred: workspaces and panels move it). A video: as mpvpaper
            // shows it, covering the screen, centred, no zoom.
            readonly property real zoom: Config.options.background.parallax.workspaceZoom
            function crop(img, video) {
                const iw = Math.max(img.implicitWidth, 1), ih = Math.max(img.implicitHeight, 1);
                const s = Math.max(win.width / iw, win.height / ih) * (video ? 1 : win.zoom);
                const w = win.width / (iw * s), h = win.height / (ih * s);
                const fx = video ? 0.5 : win.fracX, fy = video ? 0.5 : win.fracY;
                return Qt.vector4d(fx * (1 - w), fy * (1 - h), w, h);
            }

            // The shader pack's changes (everything but the outline and the colonies)
            PackStage {
                id: packStage
                anchors.fill: parent
                visible: AshuraWallpapers.active && AshuraWallpapers.kind === "pack" && loaded
                opacity: AshuraWallpapers.fade
                oldPath: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.oldPath : ""
                newPath: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.newPath : ""
                newStill: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.newStill : ""
                oldIsVideo: AshuraWallpapers.oldIsVideo
                newIsVideo: AshuraWallpapers.isVideo(AshuraWallpapers.newPath)
                fieldPath: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.fieldPath : ""
                charBox: AshuraWallpapers.charBox
                titleBig: AshuraWallpapers.titleBig
                titleSub: AshuraWallpapers.titleSub
                titleLines: AshuraWallpapers.titleLines
                titleName: AshuraWallpapers.titleName
                packKey: AshuraWallpapers.packKey
                fx: AshuraWallpapers.fxIndex
                t: AshuraWallpapers.t
                seed: AshuraWallpapers.seed
                dbg: AshuraWallpapers.dbgLayer
                ember: AshuraWallpapers.ember
                ink: AshuraWallpapers.ink
                fracX: win.fracX; fracY: win.fracY
                zoom: win.zoom
                onLoadedChanged: if (loaded && AshuraWallpapers.kind === "pack") AshuraWallpapers.screenReady()
            }

            ShaderEffect {
                anchors.fill: parent
                visible: win.loaded && AshuraWallpapers.active && AshuraWallpapers.kind !== "pack"
                opacity: AshuraWallpapers.fade
                property var oldTex: oldImg
                property var newTex: newImg
                property var fieldTex: fieldImg
                property var lineTex: lineImg
                property real t: AshuraWallpapers.t
                // 1 outline; for the rest 2 = ink (soft) or 0 = pixel colonies
                property real mode: AshuraWallpapers.kind === "perfil" ? 1 : (AshuraWallpapers.spreadStyle === "pixels" ? 0 : 2)
                property real sw: win.width
                property real sh: win.height
                property real fw: Math.max(fieldImg.implicitWidth, 1)
                property real fh: Math.max(fieldImg.implicitHeight, 1)
                property real lw: Math.max(lineImg.implicitWidth, 1)
                property real lh: Math.max(lineImg.implicitHeight, 1)
                property real glow: 0.9
                property real lineW: 1.5
                property real sdRange: 16
                property real seed: AshuraWallpapers.seed
                property vector4d cropOld: win.crop(oldImg, AshuraWallpapers.oldIsVideo)
                property vector4d cropNew: win.crop(newImg, AshuraWallpapers.isVideo(AshuraWallpapers.newPath))
                property color ember: AshuraWallpapers.ember
                property color ink: AshuraWallpapers.ink
                fragmentShader: Quickshell.shellPath("assets/ashura/shaders/wallfx.v3.frag.qsb")
            }

}
