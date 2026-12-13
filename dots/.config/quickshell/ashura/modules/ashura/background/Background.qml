pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.widgets.widgetCanvas
import qs.modules.common.functions as CF
import QtQuick
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

import qs.modules.ashura.desktopClock // Ashura
import qs.modules.ashura.wallpaperFx // Ashura

Variants {
    id: root
    model: Quickshell.screens

    PanelWindow {
        id: bgRoot

        required property var modelData

        // Hide when fullscreen
        property list<HyprlandWorkspace> workspacesForMonitor: Hyprland.workspaces.values.filter(workspace => workspace.monitor && workspace.monitor.name == monitor.name)
        property var activeWorkspaceWithFullscreen: workspacesForMonitor.filter(workspace => ((workspace.toplevels.values.filter(window => window.wayland?.fullscreen)[0] != undefined) && workspace.active))[0]
        visible: GlobalStates.screenLocked || (!(activeWorkspaceWithFullscreen != undefined)) || !Config?.options.background.hideWhenFullscreen

        // Workspaces
        property HyprlandMonitor monitor: Hyprland.monitorFor(modelData)
        property list<var> relevantWindows: HyprlandData.windowList.filter(win => win.monitor == monitor?.id && win.workspace.id >= 0).sort((a, b) => a.workspace.id - b.workspace.id)
        // Ashura: a window open on the workspace shown here; open panels then
        // leave the wallpaper still (it is mostly hidden, and moving it under
        // the windows only costs frames)
        readonly property bool hasWindows: relevantWindows.some(win => win.workspace.id === monitor?.activeWorkspace?.id)
        property int firstWorkspaceId: relevantWindows[0]?.workspace.id || 1
        property int lastWorkspaceId: relevantWindows[relevantWindows.length - 1]?.workspace.id || 10
        property int workspaceChunkSize: Config?.options.bar.workspaces.shown ?? 10
        property int totalWorkspaces: Math.ceil(lastWorkspaceId / workspaceChunkSize) * workspaceChunkSize
        // Wallpaper
        property bool wallpaperIsVideo: Config.options.background.wallpaperPath.endsWith(".mp4") || Config.options.background.wallpaperPath.endsWith(".webm") || Config.options.background.wallpaperPath.endsWith(".mkv") || Config.options.background.wallpaperPath.endsWith(".avi") || Config.options.background.wallpaperPath.endsWith(".mov")
        // Ashura: a shader wallpaper (.ashura) is drawn by ShaderWallpaper, so
        // there is no picture to load or measure here
        property bool wallpaperIsShader: Config.options.background.wallpaperPath.endsWith(".ashura")
        property string wallpaperPath: wallpaperIsShader ? "" : wallpaperIsVideo ? Config.options.background.thumbnailPath : Config.options.background.wallpaperPath
        readonly property real parallaxRation: Config.options.background.parallax.workspaceZoom
        property real minSuitableScale: 1 // Some reasonable init, to be updated
        property real effectiveWallpaperScale: minSuitableScale * parallaxRation
        property int wallpaperWidth: modelData.width // Some reasonable init value, to be updated
        property int wallpaperHeight: modelData.height // Some reasonable init value, to be updated
        property real scaledWallpaperWidth: wallpaperWidth * effectiveWallpaperScale
        property real scaledWallpaperHeight: wallpaperHeight * effectiveWallpaperScale
        property real parallaxTotalPixelsX: Math.max(0, scaledWallpaperWidth - screen.width)
        property real parallaxTotalPixelsY: Math.max(0, scaledWallpaperHeight - screen.height)
        readonly property bool verticalParallax: (Config.options.background.parallax.autoVertical && wallpaperHeight > wallpaperWidth) || Config.options.background.parallax.vertical
        // Colors
        property bool shouldBlur: (GlobalStates.screenLocked && Config.options.lock.blur.enable)
        property color dominantColor: Appearance.colors.colPrimary // Default, to be changed
        property bool dominantColorIsDark: dominantColor.hslLightness < 0.5
        property color colText: {
            return (GlobalStates.screenLocked && shouldBlur) ? Appearance.colors.colOnLayer0 : CF.ColorUtils.colorWithLightness(Appearance.colors.colPrimary, (dominantColorIsDark ? 0.8 : 0.12));
        }
        Behavior on colText {
            animation: Appearance.animation.elementMoveFast.colorAnimation.createObject(this)
        }

        // Layer props
        screen: modelData
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.layer: (GlobalStates.screenLocked && !scaleAnim.running) ? WlrLayer.Overlay : WlrLayer.Bottom
        // WlrLayershell.layer: WlrLayer.Bottom
        WlrLayershell.namespace: "quickshell:background"
        anchors {
            top: true
            bottom: true
            left: true
            right: true
        }
        color: "transparent"

        onWallpaperPathChanged: {
            bgRoot.updateZoomScale();
            // Clock position gets updated after zoom scale is updated
        }

        // Wallpaper zoom scale
        function updateZoomScale() {
            if (!bgRoot.wallpaperPath) return;
            getWallpaperSizeProc.path = bgRoot.wallpaperPath;
            getWallpaperSizeProc.running = true;
        }
        Process {
            id: getWallpaperSizeProc
            property string path: bgRoot.wallpaperPath
            command: ["magick", "identify", "-format", "%w %h", path]
            stdout: StdioCollector {
                id: wallpaperSizeOutputCollector
                onStreamFinished: {
                    const output = wallpaperSizeOutputCollector.text;
                    const [width, height] = output.split(" ").map(Number);
                    const [screenWidth, screenHeight] = [bgRoot.screen.width, bgRoot.screen.height];
                    bgRoot.wallpaperWidth = width;
                    bgRoot.wallpaperHeight = height;

                    // Perfect image; scale = 1
                    // Small picture; scale > 1; will zoom in the picture
                    // Big picture; scale < 1; will zoom out the picture
                    // Choose max number so every side will fit
                    bgRoot.minSuitableScale = Math.max(screenWidth / width, screenHeight / height);
                }
            }
        }

        Item {
            anchors.fill: parent

            // Wallpaper
            StyledImage {
                id: wallpaper
                visible: opacity > 0 && !blurLoader.active
                // Ashura: also hidden while a shader live wallpaper draws underneath
                opacity: (status === Image.Ready && !bgRoot.wallpaperIsVideo && !ShaderWallpaper.active) ? 1 : 0
                cache: false
                // Ashura: decoded at full size (StyledImage decodes at the drawn
                // size rounded to whole pixels, 2035.2 x 1144.8 -> 2035 x 1144:
                // a slightly different shape) and filtered with mipmaps, exactly
                // as the transition layer draws it, so the hand-over between
                // them cannot move an edge.
                sourceSize: undefined
                smooth: true
                mipmap: true

                property int workspaceIndex: (bgRoot.monitor.activeWorkspace?.id ?? 1) - 1
                property real middleFraction: 0.5
                // Ashura: where the picture rests. A picture much wider (or
                // taller) than the screen is centred on its character (wallfx's
                // cut-out, through HeaderBanner), so an ultrawide shows the
                // person, not the middle of the scenery; with no character it
                // stays centred, and a screen wide enough shows it all anyway.
                readonly property bool focusKnown: HeaderBanner.hasCharacter
                    && HeaderBanner.focusFor === Config.options.background.wallpaperPath
                function restOn(focus, scaled, screenSize, room) {
                    if (!focusKnown || room <= 0 || scaled < screenSize * 1.15) return middleFraction;
                    return Math.max(0, Math.min(1, (focus * scaled - screenSize / 2) / room));
                }
                readonly property real middleX: restOn(HeaderBanner.focusX, bgRoot.scaledWallpaperWidth, bgRoot.screen.width, bgRoot.parallaxTotalPixelsX)
                readonly property real middleY: restOn(HeaderBanner.focusY, bgRoot.scaledWallpaperHeight, bgRoot.screen.height, bgRoot.parallaxTotalPixelsY)
                property real fraction: {
                    // 0 - start of the picture
                    // 1 - end of the picture
                    if (bgRoot.totalWorkspaces <= 1) {
                        return middleFraction;
                    }
                    return Math.max(0, Math.min(1, workspaceIndex / (bgRoot.totalWorkspaces - 1)));
                }

                // Ashura: workspaces move it a little (within the middle of the
                // room the zoom leaves), open panels push it further, away from
                // the side they open on: sidebars sideways, the bar's panels and
                // the music player up or down. By default only on an empty
                // workspace (parallax.panelsOnlyWhenEmpty).
                readonly property var px: Config.options.background.parallax
                readonly property bool panelsMove: px.enableSidebar && !(px.panelsOnlyWhenEmpty && bgRoot.hasWindows)
                readonly property real panelShift: px.panelShift ?? 0.22
                // the workspace offset, added to the resting point of its axis
                property real workspaceShift: (fraction - middleFraction) * 2 * (px.workspaceRange ?? 0.3)
                property real usedFractionX: {
                    let usedFraction = middleX;
                    if (px.enableWorkspace && !bgRoot.verticalParallax) usedFraction = middleX + workspaceShift;
                    if (panelsMove)
                        usedFraction += panelShift * (GlobalStates.sidebarRightOpen - GlobalStates.sidebarLeftOpen);
                    return Math.max(0, Math.min(1, usedFraction));
                }
                property real usedFractionY: {
                    let usedFraction = middleY;
                    if (px.enableWorkspace && bgRoot.verticalParallax) usedFraction = middleY + workspaceShift;
                    if (panelsMove) {
                        // +1: something open on the top edge, -1: on the bottom edge
                        const barSide = GlobalStates.barPanelsOpen > 0 ? 1 : 0, farSide = GlobalStates.musicPlayerOpen ? 1 : 0;
                        const push = (barSide - farSide) * (Config.options.bar.bottom ? -1 : 1);
                        usedFraction -= panelShift * push;      // top panel: the wallpaper moves down
                    }
                    return Math.max(0, Math.min(1, usedFraction));
                }

                x: {
                    if (bgRoot.screen.width > width) {
                        // Center the picture
                        return (bgRoot.screen.width - width) / 2;
                    }
                    return - bgRoot.parallaxTotalPixelsX * usedFractionX;
                }
                y: {
                    if (bgRoot.screen.height > height) {
                        // Center the picture
                        return (bgRoot.screen.height - height) / 2;
                    }
                    return - bgRoot.parallaxTotalPixelsY * usedFractionY;
                }

                // Blank for a moment after the file was upscaled in place, so
                // the sharp version is read again (Upscaler.reload).
                source: Upscaler.reloading ? "" : bgRoot.wallpaperPath
                fillMode: Image.PreserveAspectCrop
                Behavior on x {
                    NumberAnimation {
                        duration: 600
                        easing.type: Easing.OutCubic
                    }
                }
                Behavior on y {
                    NumberAnimation {
                        duration: 600
                        easing.type: Easing.OutCubic
                    }
                }
                width: bgRoot.scaledWallpaperWidth
                height: bgRoot.scaledWallpaperHeight
            }

            Loader {
                id: blurLoader
                active: Config.options.lock.blur.enable && (GlobalStates.screenLocked || scaleAnim.running)
                anchors.fill: wallpaper
                scale: GlobalStates.screenLocked ? Config.options.lock.blur.extraZoom : 1
                Behavior on scale {
                    NumberAnimation {
                        id: scaleAnim
                        duration: 400
                        easing.type: Easing.BezierSpline
                        easing.bezierCurve: Appearance.animationCurves.expressiveDefaultSpatial
                    }
                }
                sourceComponent: GaussianBlur {
                    source: wallpaper
                    radius: GlobalStates.screenLocked ? Config.options.lock.blur.radius : 0
                    samples: radius * 2 + 1

                    Rectangle {
                        opacity: GlobalStates.screenLocked ? 1 : 0
                        anchors.fill: parent
                        color: CF.ColorUtils.transparentize(Appearance.colors.colLayer0, 0.7)
                    }
                }
            }

            // Ashura: the wallpaper's character follows the pointer (empty desktop only)
            CharacterParallax {
                wallpaperItem: wallpaper
                monitor: bgRoot.monitor
            }

            // Ashura: wallpaper transitions, drawn right above the wallpaper image
            WallpaperFxLayer { fracX: wallpaper.usedFractionX; fracY: wallpaper.usedFractionY }

            WidgetCanvas {
                id: widgetCanvas
                width: parent.width
                height: parent.height
                readonly property real parallaxFactor: {
                    var f = Config.options.background.parallax.widgetsFactor;
                    return f / bgRoot.parallaxRation;
                }
                readonly property real baseWallpaperOffsetX: (bgRoot.screen.width - wallpaper.width) / 2
                readonly property real baseWallpaperOffsetY: (bgRoot.screen.height - wallpaper.height) / 2
                readonly property real wallpaperTotalOffsetX: wallpaper.x - baseWallpaperOffsetX
                readonly property real wallpaperTotalOffsetY: wallpaper.y - baseWallpaperOffsetY
                readonly property bool locked: GlobalStates.screenLocked
                x: wallpaperTotalOffsetX * parallaxFactor * !locked
                y: wallpaperTotalOffsetY * parallaxFactor * !locked

                transitions: Transition {
                    PropertyAnimation {
                        properties: "width,height"
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                    AnchorAnimation {
                        duration: Appearance.animation.elementMove.duration
                        easing.type: Appearance.animation.elementMove.type
                        easing.bezierCurve: Appearance.animation.elementMove.bezierCurve
                    }
                }
            }

            // Ashura: the desktop clock, above the wallpaper and its transitions
            DesktopClock {}
        }
    }
}
