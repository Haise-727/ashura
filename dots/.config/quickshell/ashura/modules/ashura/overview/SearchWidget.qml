pragma ComponentBehavior: Bound

import Qt.labs.synchronizer
import Qt5Compat.GraphicalEffects
import QtQuick
import QtQuick.Layouts
import Quickshell

import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

Item { // Wrapper
    id: root

    readonly property string xdgConfigHome: Directories.config
    readonly property int typingDebounceInterval: 200
    readonly property int typingResultLimit: 15 // Should be enough to cover the whole view

    property string searchingText: LauncherSearch.query
    // Ashura: launcher at bottom-centre. Results then sit above the
    // input and the box grows upwards; rows are ordered by Layout.row below.
    property bool atBottom: false
    property bool showResults: searchingText != "" || LauncherSearch.menuPath !== ""
    property string shownFor: "" // the query and menu level the list was built for

    Connections {
        target: LauncherSearch
        function onTextRequested(text) {
            searchBar.searchInput.text = text;
            searchBar.searchInput.cursorPosition = text.length;
            root.focusSearchInput();
        }
    }
    implicitWidth: searchWidgetContent.implicitWidth + Appearance.sizes.elevationMargin * 2
    implicitHeight: searchWidgetContent.implicitHeight + searchBar.verticalPadding * 2 + Appearance.sizes.elevationMargin * 2

    function focusFirstItem() {
        appResults.currentIndex = 0;
    }

    function focusSearchInput() {
        searchBar.forceFocus();
    }

    function disableExpandAnimation() {
        searchBar.animateWidth = false;
    }

    function cancelSearch() {
        searchBar.searchInput.selectAll();
        LauncherSearch.query = "";
        LauncherSearch.menuPath = "";
        searchBar.animateWidth = true;
    }

    function setSearchingText(text) {
        searchBar.searchInput.text = text;
        LauncherSearch.query = text;
    }

    Keys.onPressed: event => {
        // Prevent Esc and Backspace from registering
        if (event.key === Qt.Key_Escape)
            return;

        // Handle Backspace: focus and delete character if not focused
        if (event.key === Qt.Key_Backspace) {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                if (event.modifiers & Qt.ControlModifier) {
                    // Delete word before cursor
                    let text = searchBar.searchInput.text;
                    let pos = searchBar.searchInput.cursorPosition;
                    if (pos > 0) {
                        // Find the start of the previous word
                        let left = text.slice(0, pos);
                        let match = left.match(/(\s*\S+)\s*$/);
                        let deleteLen = match ? match[0].length : 1;
                        searchBar.searchInput.text = text.slice(0, pos - deleteLen) + text.slice(pos);
                        searchBar.searchInput.cursorPosition = pos - deleteLen;
                    }
                } else {
                    // Delete character before cursor if any
                    if (searchBar.searchInput.cursorPosition > 0) {
                        searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition - 1) + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                        searchBar.searchInput.cursorPosition -= 1;
                    }
                }
                // Always move cursor to end after programmatic edit
                searchBar.searchInput.cursorPosition = searchBar.searchInput.text.length;
                event.accepted = true;
            }
            // If already focused, let TextField handle it
            return;
        }

        // Only handle visible printable characters (ignore control chars, arrows, etc.)
        if (event.text && event.text.length === 1 && event.key !== Qt.Key_Enter && event.key !== Qt.Key_Return && event.key !== Qt.Key_Delete && event.text.charCodeAt(0) >= 0x20) // ignore control chars like Backspace, Tab, etc.
        {
            if (!searchBar.searchInput.activeFocus) {
                root.focusSearchInput();
                // Insert the character at the cursor position
                searchBar.searchInput.text = searchBar.searchInput.text.slice(0, searchBar.searchInput.cursorPosition) + event.text + searchBar.searchInput.text.slice(searchBar.searchInput.cursorPosition);
                searchBar.searchInput.cursorPosition += 1;
                event.accepted = true;
                root.focusFirstItem();
            }
        }
    }

    StyledRectangularShadow {
        target: searchWidgetContent
    }
    Rectangle { // Background
        id: searchWidgetContent
        anchors {
            top: root.atBottom ? undefined : parent.top
            bottom: root.atBottom ? parent.bottom : undefined
            horizontalCenter: parent.horizontalCenter
            topMargin: Appearance.sizes.elevationMargin
            bottomMargin: Appearance.sizes.elevationMargin
        }
        clip: true
        implicitWidth: columnLayout.implicitWidth
        implicitHeight: columnLayout.implicitHeight
        radius: searchBar.height / 2 + searchBar.verticalPadding
        color: Appearance.colors.colBackgroundSurfaceContainer

        Behavior on implicitHeight {
            id: searchHeightBehavior
            enabled: GlobalStates.overviewOpen && root.showResults
            animation: Appearance.animation.elementMove.numberAnimation.createObject(this)
        }

        GridLayout { // Ashura: a one-column grid so the row order can flip
            id: columnLayout
            anchors {
                top: root.atBottom ? undefined : parent.top
                bottom: root.atBottom ? parent.bottom : undefined
                horizontalCenter: parent.horizontalCenter
            }
            columns: 1
            rowSpacing: 0
            columnSpacing: 0

            // clip: true
            layer.enabled: true
            layer.effect: OpacityMask {
                maskSource: Rectangle {
                    width: searchWidgetContent.width
                    height: searchWidgetContent.width
                    radius: searchWidgetContent.radius
                }
            }

            SearchBar {
                id: searchBar
                property real verticalPadding: 4
                Layout.row: root.atBottom ? 2 : 0
                Layout.fillWidth: true
                Layout.leftMargin: 10
                Layout.rightMargin: 4
                Layout.topMargin: verticalPadding
                Layout.bottomMargin: verticalPadding
                Synchronizer on searchingText {
                    property alias source: root.searchingText
                }
            }

            Rectangle {
                // Separator
                Layout.row: 1
                visible: root.showResults
                Layout.fillWidth: true
                height: 1
                color: Appearance.colors.colOutlineVariant
            }

            ListView { // App results
                id: appResults
                Layout.row: root.atBottom ? 0 : 2
                // Ashura: at the bottom, the best match sits right above the input
                verticalLayoutDirection: root.atBottom ? ListView.BottomToTop : ListView.TopToBottom
                KeyNavigation.down: root.atBottom ? searchBar : null
                visible: root.showResults
                Layout.fillWidth: true
                implicitHeight: Math.min(600, appResults.contentHeight + topMargin + bottomMargin)
                clip: true
                topMargin: 10
                bottomMargin: 10
                spacing: 2
                KeyNavigation.up: searchBar
                highlightMoveDuration: 100

                property point pointerAt: Qt.point(-1, -1)
                onVisibleChanged: pointerAt = Qt.point(-1, -1)

                // A new query or menu level starts at the top; a row changing
                // under you (a switch, a late file) leaves the selection alone.
                function fill() {
                    const now = `${LauncherSearch.menuPath}|${LauncherSearch.query}`;
                    const same = now === root.shownFor;
                    // Coming back to a list while something in it is running, start there.
                    const chosen = same ? appResults.currentItem?.entry?.entryId
                        : SystemMenus.job.state === "busy" ? SystemMenus.job.id : "";
                    let keep = same ? appResults.currentIndex : 0;
                    root.shownFor = now;
                    const all = LauncherSearch.results ?? [];
                    // Menus, clipboard history and emoji are lists to scroll; only a search is cut.
                    const list = LauncherSearch.menuPath !== "" || [Config.options.search.prefix.clipboard, Config.options.search.prefix.emojis]
                        .some(p => LauncherSearch.query.startsWith(p));
                    resultModel.values = list ? all : all.slice(0, root.typingResultLimit);
                    const at = chosen ? resultModel.values.findIndex(r => r.entryId === chosen) : -1;
                    if (at >= 0) keep = at;
                    appResults.currentIndex = Math.max(0, Math.min(keep, resultModel.values.length - 1));
                    if (keep === 0) {
                        appResults.positionViewAtBeginning();
                        appResults.contentY -= appResults.topMargin; // the line above leaves the margin out
                    }
                }

                Connections {
                    target: LauncherSearch
                    function onResultsChanged() { appResults.fill(); }
                }

                model: ScriptModel {
                    id: resultModel
                    objectProp: "entryKey"
                }

                delegate: SearchItem {
                    id: searchItem
                    // The selectable item for each search result
                    required property var modelData
                    anchors.left: parent?.left
                    anchors.right: parent?.right
                    entry: modelData
                    query: StringUtils.cleanOnePrefix(root.searchingText, [Config.options.search.prefix.action, Config.options.search.prefix.app, Config.options.search.prefix.clipboard, Config.options.search.prefix.emojis, Config.options.search.prefix.math, Config.options.search.prefix.shellCommand, Config.options.search.prefix.webSearch])
                }
            }

            // What the keys do here
            StyledText {
                Layout.row: 3
                Layout.fillWidth: true
                Layout.leftMargin: 20
                Layout.rightMargin: 20
                Layout.bottomMargin: 8
                visible: root.showResults
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideLeft
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
                text: (LauncherSearch.menuPath === "" ? "" : `${LauncherSearch.menuTitle}      ${Translation.tr("⌫ back")}   `)
                    + Translation.tr("↑↓ move   ↵ run   Tab complete   Esc close")
            }
        }
    }
}
