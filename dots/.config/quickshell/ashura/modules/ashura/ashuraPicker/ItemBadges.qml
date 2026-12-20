import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// The little round marks on a wallpaper: favourite, has a song, is a video or a shader.
Row {
    id: badges
    property var item: null
    property real size: 28
    spacing: 4
    readonly property var icons: {
        const r = [];
        if (!item) return r;
        if (item.fav) r.push("favorite");
        if (PaperMusic.links[item.path] !== undefined) r.push("music_note");
        if (item.type === "video") r.push("movie");
        if (item.type === "shader") r.push("auto_awesome");
        return r;
    }
    Repeater {
        model: badges.icons
        delegate: Rectangle {
            required property string modelData
            width: badges.size; height: badges.size; radius: badges.size / 2
            color: modelData === "favorite" ? Appearance.colors.colTertiary : Appearance.colors.colPrimary
            MaterialSymbol {
                anchors.centerIn: parent
                text: parent.modelData
                fill: parent.modelData === "favorite" ? 1 : 0
                iconSize: badges.size * 0.62
                color: parent.modelData === "favorite" ? Appearance.colors.colOnTertiary : Appearance.colors.colOnPrimary
            }
        }
    }
}
