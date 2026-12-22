pragma ComponentBehavior: Bound
import qs
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import qs.services
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Qt5Compat.GraphicalEffects
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Hyprland

// Options toolbar
Toolbar {
    id: root

    // Use a synchronizer on these
    property var action
    property var selectionMode
    // Signals
    signal dismiss()

    ToolbarTabBar {
        id: tabBar
        tabButtonList: [
            {"icon": "activity_zone", "name": Translation.tr("Rect")},
            {"icon": "gesture", "name": Translation.tr("Circle")}
        ]
        currentIndex: root.selectionMode === RegionSelection.SelectionMode.RectCorners ? 0 : 1
        onCurrentIndexChanged: {
            root.selectionMode = currentIndex === 0 ? RegionSelection.SelectionMode.RectCorners : RegionSelection.SelectionMode.Circle;
        }
    }

    // A lone on/off button with its own look: filled with the accent when on
    // (a lone tab button has no tab bar to draw the highlight behind it).
    component ToggleChip: RippleButton {
        id: chip
        property bool on: false
        property string symbol
        property string label
        implicitHeight: 40
        implicitWidth: chipRow.implicitWidth + 20
        buttonRadius: height / 2
        colBackground: on ? Appearance.colors.colPrimary : ColorUtils.transparentize(Appearance.colors.colSurfaceContainer)
        colBackgroundHover: on ? Appearance.colors.colPrimaryHover : ColorUtils.transparentize(Appearance.colors.colOnSurface, 0.95)
        contentItem: Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: 6
            MaterialSymbol {
                anchors.verticalCenter: parent.verticalCenter
                iconSize: 22
                text: chip.symbol
                fill: chip.on ? 1 : 0
                color: chip.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                text: chip.label
                color: chip.on ? Appearance.colors.colOnPrimary : Appearance.colors.colOnSurface
            }
        }
    }

    // Screenshots: on, the shot goes to Google Lens; off, it is copied.
    ToggleChip {
        visible: root.action === RegionSelection.SnipAction.Copy || root.action === RegionSelection.SnipAction.Search
        on: root.action === RegionSelection.SnipAction.Search
        symbol: "image_search"
        label: Translation.tr("Lens")
        onClicked: root.action = on ? RegionSelection.SnipAction.Copy : RegionSelection.SnipAction.Search
    }

    // Recording: on, what the speakers play is recorded too.
    ToggleChip {
        visible: root.action === RegionSelection.SnipAction.Record || root.action === RegionSelection.SnipAction.RecordWithSound
        on: root.action === RegionSelection.SnipAction.RecordWithSound
        symbol: on ? "volume_up" : "volume_off"
        label: Translation.tr("Sound")
        onClicked: root.action = on ? RegionSelection.SnipAction.Record : RegionSelection.SnipAction.RecordWithSound
    }
}
