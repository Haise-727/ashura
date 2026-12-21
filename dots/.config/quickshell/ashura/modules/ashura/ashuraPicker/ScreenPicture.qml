import qs
import qs.services
import QtQuick

// A picture framed exactly as the wallpaper is on this screen: covering it, zoomed by the
// parallax zoom and sitting where the background has it now (AshuraWallpapers.fracX/Y, zoom);
// a video is centred with no zoom, as mpvpaper shows it. The fan puts this in its chosen wedge
// and over the screen when it opens, so what you see in the picker is the very picture and
// place the wallpaper will be, and nothing jumps when the wallpaper changes underneath.
Item {
    id: pic
    property string source: ""
    property bool video: false
    property int decodeW: 1920
    property int decodeH: 1080
    property bool fadeIn: true
    property bool cacheImage: true
    // the room the picture is shown in (the screen)
    property real roomW: width
    property real roomH: height
    readonly property alias status: img.status

    readonly property real iw: Math.max(img.implicitWidth, 1)
    readonly property real ih: Math.max(img.implicitHeight, 1)
    readonly property real zoom: video ? 1 : AshuraWallpapers.zoom
    readonly property real s: Math.max(roomW / iw, roomH / ih) * zoom
    readonly property real fx: video ? 0.5 : AshuraWallpapers.fracX
    readonly property real fy: video ? 0.5 : AshuraWallpapers.fracY

    Image {
        id: img
        source: pic.source
        asynchronous: true; cache: pic.cacheImage; mipmap: true; retainWhileLoading: true
        fillMode: Image.Stretch
        sourceSize: Qt.size(pic.decodeW, pic.decodeH)
        width: pic.iw * pic.s; height: pic.ih * pic.s
        x: -(width - pic.roomW) * pic.fx
        y: -(height - pic.roomH) * pic.fy
        opacity: status === Image.Ready ? 1 : 0
        Behavior on opacity { enabled: pic.fadeIn; NumberAnimation { duration: 200 } }
    }
}
