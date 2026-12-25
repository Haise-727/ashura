import qs
import qs.services
import qs.modules.common
import qs.modules.ashura.ashuraPicker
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

            readonly property real zoom: Config.options.background.parallax.workspaceZoom

            // The outline and the colonies (the pack's stage is below)
            OutlineStage {
                id: outlineStage
                readonly property bool mine: AshuraWallpapers.active && (AshuraWallpapers.kind === "perfil" || AshuraWallpapers.kind === "contagio")
                anchors.fill: parent
                visible: mine && loaded
                opacity: AshuraWallpapers.fade
                oldPath: mine ? AshuraWallpapers.oldPath : ""
                newStill: mine ? AshuraWallpapers.newStill : ""
                oldIsVideo: AshuraWallpapers.oldIsVideo
                newIsVideo: AshuraWallpapers.isVideo(AshuraWallpapers.newPath)
                fieldPath: mine ? AshuraWallpapers.fieldPath : ""
                linePath: mine ? AshuraWallpapers.linePath : ""
                contagion: AshuraWallpapers.kind === "contagio"
                t: AshuraWallpapers.t
                seed: AshuraWallpapers.seed
                ember: AshuraWallpapers.ember
                ink: AshuraWallpapers.ink
                fracX: win.fracX; fracY: win.fracY
                zoom: win.zoom
                onLoadedChanged: if (loaded && mine) AshuraWallpapers.screenReady()
            }

            // No drawn effect (a video in a change that has none): the old picture
            // dissolves into the new one, each framed as the wallpaper will be.
            Item {
                id: plainStage
                readonly property bool mine: AshuraWallpapers.active && AshuraWallpapers.kind === "plain"
                readonly property bool loaded: mine && plainOld.status === Image.Ready && plainNew.status === Image.Ready
                anchors.fill: parent
                visible: loaded
                opacity: AshuraWallpapers.fade
                ScreenPicture {
                    id: plainOld
                    anchors.fill: parent
                    source: plainStage.mine ? "file://" + AshuraWallpapers.oldPath : ""
                    video: AshuraWallpapers.oldIsVideo
                    decodeW: 0; decodeH: 0
                    fadeIn: false
                }
                ScreenPicture {
                    id: plainNew
                    anchors.fill: parent
                    source: plainStage.mine ? "file://" + AshuraWallpapers.newStill : ""
                    video: AshuraWallpapers.isVideo(AshuraWallpapers.newPath)
                    decodeW: 0; decodeH: 0
                    fadeIn: false
                    opacity: AshuraWallpapers.t
                }
                onLoadedChanged: if (loaded) AshuraWallpapers.screenReady()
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
                linesPath: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.linesPath : ""
                washPath: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.washPath : ""
                heads: AshuraWallpapers.kind === "pack" ? AshuraWallpapers.heads : []
                lineTint: AshuraWallpapers.lineTint
                strokePath: AshuraWallpapers.packKey === "layers" && AshuraWallpapers.kind === "pack"
                    && AshuraWallpapers.linePath !== AshuraWallpapers.fieldPath ? AshuraWallpapers.linePath : ""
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


}
