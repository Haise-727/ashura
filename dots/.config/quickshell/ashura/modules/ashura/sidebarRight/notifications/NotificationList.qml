pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import qs.services
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.Notifications

// Ashura: the sidebar's notifications as compact lines, newest first. Each
// line is the app icon, the title, the start of the text and how long ago.
// Click a line to unfold it: the whole text, the app, the exact time, the
// app's buttons, copy and dismiss.
Item {
    id: root
    property int unfoldedId: -1

    ScriptModel {
        id: notifModel
        values: Notifications.list.slice().reverse()
        objectProp: "notificationId"
    }
    // "Clear all" empties the list in one go, and the model then missed every
    // other row: they stayed drawn, blank (an icon and "Now" over "All caught
    // up"). The view is reset instead, so nothing can be left behind.
    Connections {
        target: Notifications
        function onDiscardAll() {
            list.model = null;
            Qt.callLater(() => list.model = notifModel);
        }
    }

    StyledListView {
        id: list
        anchors {
            left: parent.left
            right: parent.right
            top: parent.top
            bottom: statusRow.top
            bottomMargin: 6
        }
        clip: true
        spacing: 2
        animateAppearance: false
        model: notifModel
        delegate: Line {
            required property var modelData
            required property int index
            width: ListView.view.width
            notif: modelData
            onOpenChanged: if (open) revealTimer.restart()
            Timer {
                id: revealTimer
                interval: 220
                onTriggered: list.positionViewAtIndex(parent.index, ListView.Contain)
            }
        }
    }

    // Empty
    ColumnLayout {
        anchors.centerIn: list
        visible: Notifications.list.length === 0
        spacing: 4
        MaterialSymbol {
            Layout.alignment: Qt.AlignHCenter
            text: "notifications_none"
            iconSize: 32
            color: Appearance.colors.colSubtext
        }
        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: Translation.tr("All caught up")
            color: Appearance.colors.colSubtext
        }
    }

    // Silence, count, clear
    RowLayout {
        id: statusRow
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
        }
        spacing: 6
        RippleButton {
            implicitWidth: 36; implicitHeight: 36; buttonRadius: 18
            toggled: Notifications.silent
            colBackground: Appearance.colors.colLayer2
            onClicked: Notifications.silent = !Notifications.silent
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                text: Notifications.silent ? "notifications_paused" : "notifications"
                iconSize: 20
                color: Notifications.silent ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
            }
            StyledToolTip { text: Notifications.silent ? Translation.tr("Silenced: no popups") : Translation.tr("Silence popups") }
        }
        StyledText {
            Layout.fillWidth: true
            horizontalAlignment: Text.AlignHCenter
            text: Notifications.list.length === 1 ? Translation.tr("1 notification") : Translation.tr("%1 notifications").arg(Notifications.list.length)
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        RippleButton {
            implicitWidth: 36; implicitHeight: 36; buttonRadius: 18
            enabled: Notifications.list.length > 0
            colBackground: Appearance.colors.colLayer2
            onClicked: Notifications.discardAllNotifications()
            contentItem: MaterialSymbol {
                anchors.centerIn: parent
                text: "delete_sweep"
                iconSize: 20
                color: Appearance.colors.colOnLayer2
            }
            StyledToolTip { text: Translation.tr("Clear all") }
        }
    }

    component Line: Rectangle {
        id: line
        required property var notif
        readonly property bool open: root.unfoldedId === (notif?.notificationId ?? -2)
        readonly property string bodyText: NotificationUtils.processNotificationBody(notif?.body ?? "", notif?.appName || notif?.summary)
        implicitHeight: column.implicitHeight + 12
        radius: Appearance.rounding.small
        color: open ? Appearance.colors.colLayer2 : (lineMouse.containsMouse ? Appearance.colors.colLayer1Hover : "transparent")
        Behavior on color { ColorAnimation { duration: 120 } }
        Behavior on implicitHeight { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
        clip: true

        MouseArea {
            id: lineMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: root.unfoldedId = line.open ? -1 : line.notif.notificationId
        }

        ColumnLayout {
            id: column
            anchors {
                left: parent.left
                right: parent.right
                top: parent.top
                margins: 6
                leftMargin: 8
                rightMargin: 8
            }
            spacing: 6

            // The one line
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                NotificationAppIcon {
                    implicitSize: 24
                    appIcon: line.notif?.appIcon ?? ""
                    summary: line.notif?.summary ?? ""
                    image: line.notif?.image ?? ""
                    urgency: line.notif?.notification?.urgency ?? NotificationUrgency.Normal
                }
                StyledText {
                    Layout.maximumWidth: line.open ? -1 : line.width * 0.42 // the line, not the row: no layout loop
                    Layout.fillWidth: line.open
                    elide: Text.ElideRight
                    text: line.notif?.summary ?? ""
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.weight: Font.DemiBold
                    color: Appearance.colors.colOnLayer1
                }
                StyledText {
                    Layout.fillWidth: true
                    visible: !line.open
                    elide: Text.ElideRight
                    text: line.bodyText.replace(/<[^>]*>/g, " ").replace(/\s+/g, " ")
                    font.pixelSize: Appearance.font.pixelSize.small
                    color: Appearance.colors.colSubtext
                }
                StyledText {
                    text: NotificationUtils.getFriendlyNotifTimeString(line.notif?.time ?? Date.now())
                    font.pixelSize: Appearance.font.pixelSize.smaller
                    color: Appearance.colors.colSubtext
                }
            }

            // Unfolded: everything
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 32
                visible: line.open
                text: (line.notif?.appName ?? "") + "  ·  " + Qt.formatDateTime(new Date(line.notif?.time ?? 0), "ddd d MMM, hh:mm")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
            StyledText {
                Layout.fillWidth: true
                Layout.leftMargin: 32
                visible: line.open && line.bodyText !== ""
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: line.bodyText.replace(/\n/g, "<br/>")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
                onLinkActivated: link => Qt.openUrlExternally(link)
            }
            RowLayout {
                Layout.fillWidth: true
                Layout.leftMargin: 32
                visible: line.open
                spacing: 6
                Repeater {
                    model: line.open ? (line.notif?.actions ?? []) : []
                    delegate: SmallButton {
                        required property var modelData
                        caption: modelData.text
                        onClicked: Notifications.attemptInvokeAction(line.notif.notificationId, modelData.identifier)
                    }
                }
                Item { Layout.fillWidth: true }
                SmallButton {
                    symbol: "content_copy"
                    onClicked: Quickshell.clipboardText = `${line.notif.summary}\n${line.notif.body}`
                }
                SmallButton {
                    symbol: "close"
                    onClicked: Notifications.discardNotification(line.notif.notificationId)
                }
            }
        }
    }

    component SmallButton: RippleButton {
        id: small
        property string symbol: ""
        property string caption: ""
        implicitHeight: 28
        implicitWidth: symbol !== "" ? 28 : captionText.implicitWidth + 20
        buttonRadius: 14
        colBackground: Appearance.colors.colLayer3
        contentItem: Item {
            MaterialSymbol {
                anchors.centerIn: parent
                visible: small.symbol !== ""
                text: small.symbol
                iconSize: 16
                color: Appearance.colors.colOnLayer3
            }
            StyledText {
                id: captionText
                anchors.centerIn: parent
                visible: small.caption !== ""
                text: small.caption
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colOnLayer3
            }
        }
    }
}
