import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// Text that crossfades to a new value inside a box that never changes size:
// the old text fades out and sinks a little, the new one rises in. Nothing
// next to it moves, whatever the new text's length (it is elided at the box's
// edge). Used for the window title and the song title on the bar.
Item {
    id: root
    property string target: ""
    property color color: Appearance.colors.colBarInk
    property real pixelSize: Appearance.font.pixelSize.small
    property int weight: Font.Normal
    property int duration: 220
    property int current: 0                 // which of the two texts is showing
    implicitHeight: first.implicitHeight

    component Line: StyledText {
        width: root.width
        elide: Text.ElideRight
        color: root.color
        font.pixelSize: root.pixelSize
        font.weight: root.weight
    }
    Line { id: first; text: root.target }
    Line { id: second; opacity: 0 }

    onTargetChanged: {
        const incoming = root.current === 0 ? second : first;
        const outgoing = root.current === 0 ? first : second;
        swap.complete();
        incoming.text = root.target;
        swap.incoming = incoming;
        swap.outgoing = outgoing;
        root.current = 1 - root.current;
        swap.start();
    }
    ParallelAnimation {
        id: swap
        property Item incoming
        property Item outgoing
        NumberAnimation { target: swap.incoming; property: "opacity"; from: 0; to: 1; duration: root.duration; easing.type: Easing.OutCubic }
        NumberAnimation { target: swap.incoming; property: "y"; from: 5; to: 0; duration: root.duration; easing.type: Easing.OutCubic }
        NumberAnimation { target: swap.outgoing; property: "opacity"; to: 0; duration: root.duration; easing.type: Easing.OutCubic }
        NumberAnimation { target: swap.outgoing; property: "y"; to: -5; duration: root.duration; easing.type: Easing.OutCubic }
    }
}
