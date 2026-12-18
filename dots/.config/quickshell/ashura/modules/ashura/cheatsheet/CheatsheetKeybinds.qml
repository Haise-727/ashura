pragma ComponentBehavior: Bound

import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import Quickshell

// Ashura: the binds in columns by group (layout A) with a search field first
// (layout B): type a key or what you want to do, and only matching binds
// stay. Esc clears the search, a second Esc closes.
Item {
    id: root
    property real padding: 4
    property string query: ""
    // Esc on an empty search: the cheatsheet window closes itself on this
    signal closeRequested()
    // As wide as all the columns, so the last one is not cut off, but at most
    // 94% of the screen (the rest scrolls sideways). Measured with no search
    // typed, so filtering does not make the window jump in size.
    property real fullContentWidth: 0
    readonly property real screenWidth: QsWindow?.window?.screen.width ?? 0
    implicitWidth: Math.min(screenWidth * 0.94,
        Math.max(screenWidth * 0.7, fullContentWidth + 2 * Appearance.rounding.small))
    implicitHeight: QsWindow?.window?.screen.height * 0.8 ?? 0

    function focusSearch() { searchField.forceActiveFocus(); }
    Component.onCompleted: focusSearch()

    Rectangle {
        id: searchBox
        anchors {
            top: parent.top
            horizontalCenter: parent.horizontalCenter
        }
        width: Math.min(560, parent.width - 40)
        height: 46
        radius: height / 2
        color: Appearance.colors.colLayer1
        border.width: searchField.activeFocus ? 2 : 1
        border.color: searchField.activeFocus ? Appearance.colors.colPrimary : Appearance.colors.colOutlineVariant
        RowLayout {
            anchors.fill: parent
            anchors.leftMargin: 16
            anchors.rightMargin: 16
            spacing: 10
            MaterialSymbol {
                text: "search"
                iconSize: 22
                color: Appearance.colors.colSubtext
            }
            TextInput {
                id: searchField
                Layout.fillWidth: true
                font.family: Appearance.font.family.main
                font.pixelSize: Appearance.font.pixelSize.normal
                color: Appearance.colors.colOnLayer1
                selectionColor: Appearance.colors.colPrimary
                selectedTextColor: Appearance.colors.colOnPrimary
                clip: true
                onTextChanged: root.query = text
                Keys.onPressed: event => {
                    if (event.key !== Qt.Key_Escape) return;
                    // The key does not reach the window's own Esc handler from
                    // here (the swipe view in between keeps it), so ask directly
                    if (text.length > 0) text = "";
                    else root.closeRequested();
                    event.accepted = true;
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: searchField.text.length === 0
                    text: Translation.tr("Search a key or what it does, like \"screenshot\" or \"Super+S\"")
                    color: Appearance.colors.colSubtext
                    font.pixelSize: Appearance.font.pixelSize.normal
                }
            }
            StyledText {
                visible: root.query.length > 0
                text: Translation.tr("Esc to clear")
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }
    }

    StyledFlickable {
        id: flickable
        clip: true
        anchors {
            left: parent.left
            right: parent.right
            bottom: parent.bottom
            top: searchBox.bottom
            topMargin: 14
            leftMargin: Appearance.rounding.small
            rightMargin: Appearance.rounding.small
            bottomMargin: Appearance.rounding.small
        }
        contentHeight: height
        contentWidth: flow.implicitWidth
        onContentWidthChanged: if (root.query.length > 0) contentX = 0
        Flow {
            id: flow
            onImplicitWidthChanged: if (root.query.length === 0) root.fullContentWidth = implicitWidth
            height: flickable.height
            flow: Flow.TopToBottom
            spacing: 10
            Repeater {
                model: [...HyprlandKeybinds.keybindCategories, ""]
                delegate: CheatsheetKeybindsCategory {
                    required property var modelData
                    categoryName: modelData
                    query: root.query
                }
            }
        }
    }

    ScrollEdgeFade {
        target: flickable
        vertical: false
        color: Appearance.colors.colLayer0Base
    }
}
