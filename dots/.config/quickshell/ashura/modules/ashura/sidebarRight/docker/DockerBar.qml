import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts

// The sidebar's Docker bar: one line at the bottom with a summary, and a
// badge counting what changed since it was last open (Docker.news: containers
// added, removed or changed state, new images or volumes). Clicking it opens
// the full view (DockerWidget) above the line; the view, and the sizes it
// fetches, only exist while it is open.
Rectangle {
    id: root
    property bool open: false
    readonly property int barHeight: 48
    // Open and on screen: what it shows has been seen
    readonly property bool looking: open && GlobalStates.sidebarRightOpen

    radius: Appearance.rounding.normal
    color: Appearance.colors.colLayer1
    clip: true

    onLookingChanged: if (looking) Docker.markSeen()
    Connections {
        target: Docker
        function onNewsChanged() {
            if (root.looking && Docker.news.length > 0)
                Docker.markSeen();
        }
    }

    readonly property string summary: {
        if (!Docker.daemonRunning)
            return Translation.tr("not running");
        const parts = [Translation.tr("%1/%2 running").arg(Docker.running).arg(Docker.total)];
        if (Docker.imageCount >= 0)
            parts.push(Translation.tr("%1 images").arg(Docker.imageCount));
        if (Docker.volumeCount >= 0)
            parts.push(Translation.tr("%1 volumes").arg(Docker.volumeCount));
        return parts.join("  ·  ");
    }

    Loader {
        anchors {
            top: parent.top
            left: parent.left
            right: parent.right
            bottom: bar.top
            margins: 4
            bottomMargin: 0
        }
        active: root.open
        visible: active
        sourceComponent: DockerWidget {}
    }

    RippleButton {
        id: bar
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        implicitHeight: root.barHeight
        buttonRadius: root.radius
        onClicked: root.open = !root.open
        StyledToolTip {
            extraVisibleCondition: Docker.news.length > 0
            text: Translation.tr("New since you last looked:") + "\n" + Docker.news.join("\n")
        }

        contentItem: RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 14
            anchors.rightMargin: 10
            spacing: 8

            MaterialSymbol {
                text: "deployed_code"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                text: "Docker"
                color: Appearance.colors.colOnLayer1
            }
            StyledText {
                Layout.fillWidth: true
                text: root.summary
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            // What changed since the bar was last open
            Rectangle {
                id: badge
                visible: Docker.news.length > 0
                implicitWidth: Math.max(implicitHeight, badgeText.implicitWidth + 10)
                implicitHeight: 20
                radius: 10
                color: Appearance.colors.colPrimary
                StyledText {
                    id: badgeText
                    anchors.centerIn: parent
                    text: Docker.news.length
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnPrimary
                }
            }
            MaterialSymbol {
                text: root.open ? "expand_more" : "expand_less"
                iconSize: Appearance.font.pixelSize.larger
                color: Appearance.colors.colOnLayer1
            }
        }
    }
}
