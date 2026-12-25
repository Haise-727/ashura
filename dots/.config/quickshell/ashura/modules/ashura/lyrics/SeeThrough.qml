pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io

// Ashura: lyrics drawn over windows step aside when pointed at. Lay this over the
// words; the window gives it input only while `aside` is false, so the next click
// goes through. It then watches the pointer and brings the words back once the
// pointer has left them. (With no input the window cannot see it leave.)
Item {
    id: root
    required property var screen
    property real windowHeight: screen?.height ?? 0   // for a window that stands on the screen's bottom edge
    property bool aside: false

    HoverHandler { onHoveredChanged: if (hovered) root.aside = true }
    onVisibleChanged: if (!visible) root.aside = false
    Timer { interval: 250; repeat: true; running: root.aside && root.visible; onTriggered: where.running = true }
    Process {
        id: where
        command: ["hyprctl", "cursorpos"]
        stdout: StdioCollector {
            onStreamFinished: {
                const p = text.split(",").map(Number);
                if (p.length < 2 || p.some(isNaN)) return;
                const at = root.mapToItem(null, 0, 0);
                const x = p[0] - (root.screen?.x ?? 0) - at.x;
                const y = p[1] - (root.screen?.y ?? 0) - ((root.screen?.height ?? 0) - root.windowHeight) - at.y;
                if (x < -4 || y < -4 || x > root.width + 4 || y > root.height + 4) root.aside = false;
            }
        }
    }
}
