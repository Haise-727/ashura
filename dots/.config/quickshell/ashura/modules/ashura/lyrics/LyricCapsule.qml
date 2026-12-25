import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.modules.ashura.bar
import QtQuick

// The outline line with windows open: a small capsule in the top band, beside the
// island, where it covers nothing. It keeps one width; a long line slides inside.
BarFill {
    id: capsule
    property var m: Lyrics
    readonly property bool live: capsule.m.phase === "live"
    readonly property bool counting: capsule.m.phase === "count"
    readonly property bool ending: capsule.m.phase === "end"

    implicitWidth: 420
    implicitHeight: 32
    radius: Config.options.bar.cornerStyle === 2 ? 8 : height / 2
    border.width: 1
    border.color: ColorUtils.transparentize(Appearance.colors.colBarInk, 0.86)
    clip: true

    SlidingLine {
        anchors { left: parent.left; right: parent.right; leftMargin: 18; rightMargin: 18; verticalCenter: parent.verticalCenter }
        text: capsule.live || capsule.ending ? capsule.m.current : capsule.counting ? capsule.m.waiting : ""
        progress: capsule.live ? capsule.m.sung : capsule.ending ? 1 : 0
        leaving: capsule.ending ? capsule.m.over : -1
        pixelSize: 15
        weight: Font.Medium
        full: Appearance.colors.colBarAccent
        pale: Appearance.colors.colBarQuiet
        opacity: capsule.m.playing ? 1 : 0.55
        Behavior on opacity { NumberAnimation { duration: 300 } }
    }

    // the thin rule: a count in, a break running out, the chorus, or a drop drawn once
    Rectangle {
        id: rule
        readonly property bool dropping: !capsule.live && capsule.m.dropGlow > 0
        opacity: rule.dropping ? Math.min(1, capsule.m.dropGlow * 2) : 1
        readonly property real share: rule.dropping ? Math.min(1, (1 - capsule.m.dropGlow) * 3)
            : capsule.live ? (capsule.m.inChorus ? 1 : 0)
            : capsule.ending ? 0
            : capsule.m.gapLeft
        anchors { horizontalCenter: parent.horizontalCenter; bottom: parent.bottom; bottomMargin: 3 }
        width: (capsule.width - 36) * Math.max(0, share)
        height: 2
        radius: 1
        color: Appearance.colors.colBarAccent
        Behavior on width { enabled: capsule.live; NumberAnimation { duration: 300; easing.type: Easing.OutCubic } }
    }

    SongStamp {
        anchors { left: parent.left; leftMargin: 18; verticalCenter: parent.verticalCenter }
        m: capsule.m
        framed: false
        ink: Appearance.colors.colBarInk
    }
}
