import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// Ashura: one new notification as a toast at the top right. A thin line along
// the bottom runs out as it times out; hovering stops the clock (and the
// line refills), leaving starts it again. Click the text to read all of it,
// the buttons run the app's actions, the cross dismisses.
Rectangle {
    id: root
    required property var notif
    property bool expanded: false
    readonly property bool critical: (notif?.urgency ?? "") === NotificationUrgency.Critical.toString()
    readonly property Timer timer: notif?.timer ?? null
    readonly property int timeoutMs: timer?.interval ?? 0

    implicitHeight: content.implicitHeight + 24
    radius: Appearance.rounding.large
    color: Appearance.colors.colLayer0
    border.width: 1
    border.color: root.critical ? Appearance.colors.colError : Appearance.colors.colOutlineVariant
    clip: true

    // Progress of the timeout, 1 full to 0 gone
    property real remaining: 1
    NumberAnimation on remaining {
        id: runOut
        running: root.timer !== null && !hover.hovered
        from: 1; to: 0
        duration: root.timeoutMs
    }
    HoverHandler {
        id: hover
        onHoveredChanged: {
            if (!root.timer) return;
            if (hovered) { root.timer.stop(); root.remaining = 1; }
            else root.timer.restart();
        }
    }

    ColumnLayout {
        id: content
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            margins: 12
        }
        spacing: 8

        RowLayout {
            Layout.fillWidth: true
            spacing: 12

            NotificationAppIcon {
                Layout.alignment: Qt.AlignTop
                appIcon: root.notif?.appIcon ?? ""
                summary: root.notif?.summary ?? ""
                urgency: root.notif?.notification?.urgency ?? NotificationUrgency.Normal
                image: root.notif?.image ?? ""
            }

            ColumnLayout {
                Layout.fillWidth: true
                spacing: 2
                RowLayout {
                    Layout.fillWidth: true
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: root.notif?.summary ?? ""
                        font.pixelSize: Appearance.font.pixelSize.normal
                        font.weight: Font.DemiBold
                        color: Appearance.colors.colOnLayer0
                    }
                    RippleButton {
                        implicitWidth: 24
                        implicitHeight: 24
                        buttonRadius: 12
                        onClicked: Notifications.discardNotification(root.notif.notificationId)
                        contentItem: MaterialSymbol {
                            anchors.centerIn: parent
                            text: "close"
                            iconSize: 16
                            color: Appearance.colors.colSubtext
                        }
                    }
                }
                StyledText {
                    Layout.fillWidth: true
                    elide: Text.ElideRight
                    text: (root.notif?.appName ?? "") + "  ·  " + Translation.tr("now")
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    Layout.fillWidth: true
                    Layout.topMargin: 2
                    visible: text !== ""
                    wrapMode: Text.Wrap
                    maximumLineCount: root.expanded ? 12 : 2
                    elide: Text.ElideRight
                    textFormat: Text.StyledText
                    text: NotificationUtils.processNotificationBody(root.notif?.body ?? "", root.notif?.appName || root.notif?.summary).replace(/\n/g, "<br/>")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colOnLayer0
                    onLinkActivated: link => Qt.openUrlExternally(link)
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton
                        cursorShape: parent.truncated || root.expanded ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: root.expanded = !root.expanded
                    }
                }
            }
        }

        // The app's own buttons
        RowLayout {
            Layout.fillWidth: true
            visible: (root.notif?.actions?.length ?? 0) > 0
            spacing: 6
            Repeater {
                model: root.notif?.actions ?? []
                delegate: RippleButton {
                    required property var modelData
                    Layout.fillWidth: true
                    implicitHeight: 32
                    buttonRadius: Appearance.rounding.full
                    colBackground: Appearance.colors.colLayer2
                    onClicked: Notifications.attemptInvokeAction(root.notif.notificationId, modelData.identifier)
                    contentItem: StyledText {
                        anchors.fill: parent
                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter
                        text: modelData.text
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: Appearance.colors.colOnLayer2
                    }
                }
            }
        }
    }

    // The timeout line
    Rectangle {
        visible: root.timer !== null
        anchors { left: parent.left; bottom: parent.bottom; leftMargin: root.radius; bottomMargin: 2 }
        height: 3
        width: (parent.width - root.radius * 2) * root.remaining
        radius: 1.5
        color: root.critical ? Appearance.colors.colError : Appearance.colors.colPrimary
    }
}
