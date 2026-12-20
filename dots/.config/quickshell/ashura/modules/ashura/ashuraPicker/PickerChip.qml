import qs.modules.common
import qs.modules.common.widgets
import QtQuick

// A small round button for the picker's filter bar: an icon, a label, or both.
RippleButton {
    id: chip
    property string sym: ""
    property string caption: ""
    property real iconSize: Appearance.font.pixelSize.larger
    implicitHeight: 36
    implicitWidth: row.implicitWidth + (caption !== "" ? 26 : 18)
    buttonRadius: 18
    colBackground: Appearance.colors.colLayer0
    colBackgroundToggled: Appearance.colors.colPrimary
    contentItem: Row {
        id: row
        anchors.centerIn: parent
        spacing: 6
        MaterialSymbol {
            visible: chip.sym !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: chip.sym
            iconSize: chip.iconSize
            color: chip.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
        }
        StyledText {
            visible: chip.caption !== ""
            anchors.verticalCenter: parent.verticalCenter
            text: chip.caption
            color: chip.toggled ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
        }
    }
}
