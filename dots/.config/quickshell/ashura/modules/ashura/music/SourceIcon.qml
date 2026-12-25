import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Ashura: where a song comes from, as a small mark: the YouTube and Spotify logos
// in their own colours, a plain glyph for everything else.
Item {
    id: root
    property string source: ""   // "youtube", "spotify", "local", "soundcloud", "radio", "web" or ""
    property real size: 14
    property color ink: Appearance.colors.colSubtext   // the glyphs that are not logos
    readonly property bool brand: root.source === "youtube" || root.source === "spotify"

    implicitWidth: root.size
    implicitHeight: root.size

    Loader {
        active: root.brand
        anchors.fill: parent
        sourceComponent: CustomIcon {
            source: `${root.source}-symbolic.svg`
            colorize: true
            color: MusicExtras.sourceColour(root.source)
        }
    }
    MaterialSymbol {
        visible: !root.brand
        anchors.centerIn: parent
        iconSize: root.size
        color: root.ink
        text: root.source === "local" ? "folder" : root.source === "soundcloud" ? "cloud"
            : root.source === "radio" ? "radio" : root.source === "web" ? "public" : "music_note"
    }
}
