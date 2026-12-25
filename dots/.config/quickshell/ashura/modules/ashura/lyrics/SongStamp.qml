import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// After the last words have left: the song's name in a small frame, then gone.
Rectangle {
    id: stamp
    required property var m
    property color ink: "white"
    property real scaleFactor: 1
    property bool framed: true
    readonly property real shownAs: stamp.m.phase !== "end" || (stamp.m.songName ?? "") === "" ? 0
        : Math.max(0, Math.min(1, (stamp.m.over - 3.9) / 0.4)) * (1 - Math.max(0, Math.min(1, (stamp.m.over - 8.7) / 0.6)))

    visible: opacity > 0
    opacity: stamp.shownAs
    color: "transparent"
    radius: 4
    border.width: stamp.framed ? 1.5 : 0
    border.color: stamp.ink
    implicitWidth: label.implicitWidth + (stamp.framed ? 20 : 0) * stamp.scaleFactor
    implicitHeight: label.implicitHeight + (stamp.framed ? 8 : 0) * stamp.scaleFactor

    StyledText {
        id: label
        anchors.centerIn: parent
        textFormat: Text.StyledText
        text: {
            const esc = s => String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;");
            const by = (stamp.m.songArtist ?? "") !== "" ? Translation.tr("by %1").arg(esc(stamp.m.songArtist)) : "";
            return `<b>${esc(stamp.m.songName)}</b> ${by}`;
        }
        font.pixelSize: 15 * stamp.scaleFactor
        color: stamp.ink
    }
}
