pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import Quickshell.Services.Mpris

// Ashura: the title is the progress bar. A pill with the song's name in big
// outline (or glass) letters; the part already played is filled with the accent
// colour and there the letters are solid. Drag it like any slider: it shows where
// you would land and seeks once, on release. Pointing shows the time under the
// pointer. A song with no length (a radio stream, some web pages) shows the name
// plainly and cannot be dragged.
Item {
    id: root
    property MprisPlayer player: null
    property string title: ""
    property string subtitle: ""
    property real titleSize: 27
    property bool wheelSeeks: false        // the music bar handles the wheel itself
    property bool live: true               // false while off screen: stop following the song
    property bool tipBelow: false          // no room above: the time goes under the pill
    readonly property string look: AshuraSettings.titleStyle

    implicitHeight: 64
    implicitWidth: 420

    readonly property bool timed: MprisController.timesKnown(root.player)
    readonly property bool seekable: root.timed && (root.player?.canSeek ?? false)
    readonly property real length: root.timed ? root.player.length : 0
    property real position: 0
    property real dragTo: -1        // 0..1 while dragging
    property real hoverAt: -1       // 0..1 under the pointer
    readonly property real fraction: root.dragTo >= 0 ? root.dragTo
        : root.length > 0 ? Math.max(0, Math.min(1, root.position / root.length)) : 0
    readonly property real edge: root.fraction * root.width
    readonly property real pad: Math.round(root.height * 0.42)

    function read() {
        if (!root.player) { root.position = 0; return; }
        root.player.positionChanged();
        root.position = root.player.position;
    }
    function seek(seconds) {
        if (!root.seekable) return;
        const to = Math.max(0, Math.min(root.length - 0.5, seconds));
        root.player.position = to;
        root.position = to;
    }
    onPlayerChanged: root.read()
    onTitleChanged: root.read()
    Timer {
        interval: 200; repeat: true; triggeredOnStart: true
        running: root.live && root.visible && root.player !== null
        onTriggered: root.read()
    }

    // The words, drawn twice at the same places: on the bare pill and on the filled part
    component Words: Item {
        id: words
        property color ink
        property color faint          // the time and the artist
        property bool hollow: false   // letters not filled (the part still to play)
        readonly property bool glass: words.hollow && root.look === "glass"
        width: root.width
        height: root.height
        StyledText {
            id: name
            x: root.pad
            y: Math.round((root.height - height - (meta.visible ? meta.implicitHeight - 2 : 0)) / 2)
            width: root.width - root.pad * 2
            elide: Text.ElideRight
            maximumLineCount: 1
            animateChange: false
            text: root.title
            font.family: Appearance.font.family.title
            font.pixelSize: root.titleSize
            font.weight: Font.Bold
            color: words.glass ? Qt.alpha(words.ink, 0.3) : words.hollow ? "transparent" : words.ink
            style: words.hollow ? Text.Outline : Text.Normal
            styleColor: words.glass ? Qt.alpha(words.ink, 0.6) : words.ink
        }
        Item {
            id: meta
            visible: root.subtitle !== "" || root.timed
            implicitHeight: time.implicitHeight
            x: root.pad
            y: name.y + name.height - 2
            width: root.width - root.pad * 2
            StyledText {
                anchors.left: parent.left
                width: parent.width - time.implicitWidth - 12
                elide: Text.ElideRight
                text: root.subtitle
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: words.faint
            }
            StyledText {
                id: time
                anchors.right: parent.right
                animateChange: false
                text: !root.timed ? (root.player && Lofi.isStation(root.player.metadata?.["xesam:url"]) ? Translation.tr("Live") : "")
                    : `${StringUtils.friendlyTimeForSeconds((root.dragTo >= 0 ? root.dragTo * root.length : root.position))} / ${StringUtils.friendlyTimeForSeconds(root.length)}`
                font.pixelSize: Appearance.font.pixelSize.smaller
                font.family: Appearance.font.family.numbers
                color: words.faint
            }
        }
    }

    Rectangle {
        id: track
        anchors.fill: parent
        radius: height / 2
        color: Appearance.colors.colSecondaryContainer
        Words {
            ink: Appearance.colors.colOnSecondaryContainer
            faint: Appearance.colors.colOnSecondaryContainer
            hollow: root.seekable || root.timed
        }
    }
    // the played part: the same pill in the accent colour, cut off where the song is
    Item {
        width: root.edge
        height: root.height
        clip: true
        visible: root.timed
        Rectangle {
            width: root.width
            height: root.height
            radius: height / 2
            color: Appearance.colors.colPrimary
            Words {
                ink: Appearance.colors.colOnPrimary
                faint: Appearance.colors.colOnPrimary
            }
        }
    }
    Rectangle {   // the handle
        visible: root.seekable
        width: 4
        radius: 2
        x: Math.max(6, Math.min(root.width - 10, root.edge - 2))
        anchors.verticalCenter: parent.verticalCenter
        // it follows the pill's round ends, so it never sticks out of them
        readonly property real inset: Math.max(0, Math.min(x + 2, root.width - x - 2, root.height / 2))
        property real margin: mouse.pressed || mouse.containsMouse ? 8 : 16
        height: Math.max(8, Math.min(root.height - margin, 2 * Math.sqrt(inset * (root.height - inset)) - 6))
        color: Appearance.colors.colOnLayer0
        Behavior on margin { animation: Appearance.animation.elementMoveFast.numberAnimation.createObject(this) }
    }
    // where the pointer is, in time
    Rectangle {
        readonly property real at: root.dragTo >= 0 ? root.dragTo : root.hoverAt
        visible: root.seekable && at >= 0
        x: Math.max(0, Math.min(root.width - width, at * root.width - width / 2))
        y: root.tipBelow ? root.height + 6 : -height - 6
        z: 5
        width: tipText.implicitWidth + 16
        height: tipText.implicitHeight + 6
        radius: 7
        color: Appearance.colors.colOnLayer0
        StyledText {
            id: tipText
            anchors.centerIn: parent
            animateChange: false
            text: StringUtils.friendlyTimeForSeconds(Math.max(0, parent.at) * root.length)
            font.pixelSize: Appearance.font.pixelSize.smaller
            font.family: Appearance.font.family.numbers
            color: Appearance.colors.colLayer0
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.seekable
        hoverEnabled: true
        preventStealing: true
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        function at(x) { return Math.max(0, Math.min(1, x / root.width)); }
        onPressed: e => root.dragTo = at(e.x)
        onPositionChanged: e => {
            root.hoverAt = at(e.x);
            if (pressed) root.dragTo = at(e.x);
        }
        onReleased: {
            if (root.dragTo >= 0) root.seek(root.dragTo * root.length);
            root.dragTo = -1;
        }
        onCanceled: root.dragTo = -1
        onExited: root.hoverAt = -1
    }
    WheelHandler {
        enabled: root.wheelSeeks && root.seekable
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.seek(root.position + ((event.angleDelta.y > 0 || event.pixelDelta.y > 0) ? 5 : -5))
    }
}
