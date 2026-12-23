// pragma NativeMethodBehavior: AcceptThisObject
import qs
import qs.services
import qs.modules.common
import qs.modules.common.models
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Widgets
import Quickshell.Hyprland

RippleButton {
    id: root
    property LauncherSearchResult entry
    property string query
    property bool entryShown: entry?.shown ?? true
    property string itemType: entry?.type ?? Translation.tr("App")
    property string itemName: entry?.name ?? ""
    property var iconType: entry?.iconType
    property string iconName: entry?.iconName ?? ""
    property var itemExecute: entry?.execute
    property var fontType: switch(entry?.fontType) {
        case LauncherSearchResult.FontType.Monospace:
            return "monospace"
        case LauncherSearchResult.FontType.Normal:
            return "main"
        default:
            return "main"
    }
    property string itemClickActionName: entry?.verb ?? "Open"
    property string bigText: entry?.iconType === LauncherSearchResult.IconType.Text ? entry?.iconName ?? "" : ""
    property string materialSymbol: entry.iconType === LauncherSearchResult.IconType.Material ? entry?.iconName ?? "" : ""
    property string cliphistRawString: entry?.rawValue ?? ""
    property bool blurImage: entry?.blurImage ?? false
    
    visible: root.entryShown
    property int horizontalMargin: 10
    property int buttonHorizontalPadding: 10
    property int buttonVerticalPadding: 6
    property bool keyboardDown: false
    readonly property bool selected: root.focus || ListView.isCurrentItem
    readonly property bool hold: entry?.hold ?? false
    property real holdProgress: 0
    readonly property int holdTime: 800
    property string heldKey: ""

    function fire() {
        if (!(root.entry?.keepOpen ?? false)) GlobalStates.overviewOpen = false;
        root.itemExecute();
    }
    // Enter or the mouse going down and up again. A held entry only runs once
    // its bar has filled.
    function press() {
        if (root.hold) {
            // carries on from where the bar is, if it was still draining
            drainAnimation.stop();
            root.heldKey = root.entry.entryKey;
            holdAnimation.from = root.holdProgress;
            holdAnimation.duration = root.holdTime * (1 - root.holdProgress);
            holdAnimation.restart();
        } else root.fire();
    }
    // Let go early and the bar drains at the pace it filled.
    function release() {
        if (!root.hold) return;
        holdAnimation.stop();
        if (drainAnimation.running || root.holdProgress <= 0) return;
        drainAnimation.from = root.holdProgress;
        drainAnimation.duration = root.holdTime * root.holdProgress;
        drainAnimation.start();
    }
    // For a row that now shows something else, or a list that closed.
    function reset() {
        holdAnimation.stop();
        drainAnimation.stop();
        root.holdProgress = 0;
    }
    onDownChanged: if (root.hold) root.down ? root.press() : root.release()
    required property int index

    // The selection follows the mouse only when the mouse itself moves, so a
    // list that opens under a resting pointer does not change what Enter runs.
    HoverHandler {
        onPointChanged: {
            const view = root.ListView.view;
            if (!hovered || !view) return;
            const at = point.scenePosition;
            const last = view.pointerAt;
            view.pointerAt = Qt.point(at.x, at.y);
            if (last.x >= 0 && (Math.abs(at.x - last.x) > 1 || Math.abs(at.y - last.y) > 1))
                view.currentIndex = root.index;
        }
    }
    function runNamed(name) {
        root.entry.actions.find(action => action.name == Translation.tr(name))?.execute();
    }

    // A hold must not outlive the key: the release can get lost when the
    // selection moves, the row is reused or the search closes.
    readonly property bool current: ListView.isCurrentItem
    onCurrentChanged: if (!current) root.release()
    onEntryChanged: if (root.entry?.entryKey !== root.heldKey) root.reset()
    Connections {
        target: GlobalStates
        function onOverviewOpenChanged() { root.reset(); }
    }

    NumberAnimation {
        id: holdAnimation
        target: root
        property: "holdProgress"
        to: 1
        onFinished: { root.holdProgress = 0; root.fire(); }
    }
    NumberAnimation { id: drainAnimation; target: root; property: "holdProgress"; to: 0 }

    Rectangle {
        anchors { left: parent.left; top: parent.top; bottom: parent.bottom; leftMargin: root.horizontalMargin }
        width: (parent.width - root.horizontalMargin * 2) * root.holdProgress
        visible: root.holdProgress > 0
        radius: root.buttonRadius
        color: ColorUtils.transparentize(Appearance.colors.colError, 0.45)
    }

    implicitHeight: rowLayout.implicitHeight + root.buttonVerticalPadding * 2
    implicitWidth: rowLayout.implicitWidth + root.buttonHorizontalPadding * 2
    buttonRadius: Appearance.rounding.normal
    colBackground: (root.down || root.keyboardDown) ? Appearance.colors.colPrimaryContainerActive : 
        (selected ? Appearance.colors.colPrimaryContainer : 
        ColorUtils.transparentize(Appearance.colors.colPrimaryContainer, 1))
    colBackgroundHover: root.colBackground
    colRipple: Appearance.colors.colPrimaryContainerActive
    property color colForeground: selected ? Appearance.colors.colOnPrimaryContainer : Appearance.m3colors.m3onSurface

    readonly property string highlightPrefix: `<u><font color="${Appearance.colors.colPrimary}">`
    readonly property string highlightSuffix: `</font></u>`
    // Underline the stretch of the name that was typed.
    function highlightContent(content, query) {
        const at = query && fontType !== "monospace" ? content.toLowerCase().indexOf(query.toLowerCase()) : -1;
        if (at < 0 || content.length === query.length) return StringUtils.escapeHtml(content);
        return StringUtils.escapeHtml(content.slice(0, at)) + root.highlightPrefix
            + StringUtils.escapeHtml(content.slice(at, at + query.length)) + root.highlightSuffix
            + StringUtils.escapeHtml(content.slice(at + query.length));
    }
    property string displayContent: highlightContent(root.itemName, root.query)

    property list<string> urls: {
        if (!root.itemName) return [];
        // Regular expression to match URLs
        const urlRegex = /https?:\/\/[^\s<>"{}|\\^`[\]]+/gi;
        const matches = root.itemName?.match(urlRegex)
            ?.filter(url => !url.includes("…")) // Elided = invalid
        return matches ? matches : [];
    }
    
    PointingHandInteraction {}

    background {
        anchors.fill: root
        anchors.leftMargin: root.horizontalMargin
        anchors.rightMargin: root.horizontalMargin
    }

    onClicked: if (!root.hold) root.fire()
    Keys.onPressed: (event) => {
        if (event.key === Qt.Key_Delete && event.modifiers === Qt.ShiftModifier) {
            root.runNamed("Delete")
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true;
            if (event.isAutoRepeat) return;
            root.keyboardDown = true
            root.press()
        }
    }
    Keys.onReleased: (event) => {
        if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            event.accepted = true;
            if (event.isAutoRepeat) return;
            root.keyboardDown = false
            root.release()
        }
    }

    RowLayout {
        id: rowLayout
        spacing: iconLoader.sourceComponent === null ? 0 : 10
        anchors.fill: parent
        anchors.leftMargin: root.horizontalMargin + root.buttonHorizontalPadding
        anchors.rightMargin: root.horizontalMargin + root.buttonHorizontalPadding

        // Icon
        Loader {
            id: iconLoader
            active: true
            sourceComponent: switch(root.iconType) {
                case LauncherSearchResult.IconType.Material:
                    return materialSymbolComponent
                case LauncherSearchResult.IconType.Text:
                    return bigTextComponent
                case LauncherSearchResult.IconType.System:
                    return iconImageComponent
                case LauncherSearchResult.IconType.None:
                    return null
                default:
                    return null
            }
        }

        Component {
            id: iconImageComponent
            IconImage {
                source: Quickshell.iconPath(root.iconName, "image-missing")
                width: 35
                height: 35
            }
        }

        Component {
            id: materialSymbolComponent
            MaterialSymbol {
                text: root.materialSymbol
                iconSize: 30
                color: root.colForeground
            }
        }

        Component {
            id: bigTextComponent
            StyledText {
                text: root.bigText
                font.pixelSize: Appearance.font.pixelSize.larger
                color: root.colForeground
            }
        }

        // Main text
        ColumnLayout {
            id: contentColumn
            Layout.fillWidth: true
            Layout.alignment: Qt.AlignVCenter
            spacing: 0
            StyledText {
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
                visible: root.itemType && root.itemType != Translation.tr("App")
                text: root.itemType
            }
            RowLayout {
                Loader { // Checkmark for copied clipboard entry
                    visible: itemName == Quickshell.clipboardText && root.cliphistRawString
                    active: itemName == Quickshell.clipboardText && root.cliphistRawString
                    sourceComponent: Rectangle {
                        implicitWidth: activeText.implicitHeight
                        implicitHeight: activeText.implicitHeight
                        radius: Appearance.rounding.full
                        color: Appearance.colors.colPrimary
                        MaterialSymbol {
                            id: activeText
                            anchors.centerIn: parent
                            text: "check"
                            font.pixelSize: Appearance.font.pixelSize.normal
                            color: Appearance.m3colors.m3onPrimary
                        }
                    }
                }
                Repeater { // Favicons for links
                    model: root.query == root.itemName ? [] : root.urls
                    Favicon {
                        required property var modelData
                        size: parent?.height ?? 0
                        url: modelData
                    }
                }
                StyledText { // Item name/content
                    Layout.fillWidth: true
                    id: nameText
                    textFormat: Text.StyledText // RichText also works, but StyledText ensures elide work
                    font.pixelSize: Appearance.font.pixelSize.small
                    font.family: Appearance.font.family[root.fontType]
                    color: root.colForeground
                    horizontalAlignment: Text.AlignLeft
                    elide: Text.ElideRight
                    wrapMode: root.entry?.wraps ? Text.Wrap : Text.NoWrap
                    text: root.selected ? StringUtils.escapeHtml(root.itemName) : root.displayContent
                }
            }
            StyledText { // What a package is
                Layout.fillWidth: true
                visible: text.length > 0
                text: root.entry?.about ?? ""
                elide: Text.ElideRight
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
            }
            Loader { // Clipboard image preview
                active: root.cliphistRawString && Cliphist.entryIsImage(root.cliphistRawString)
                sourceComponent: CliphistImage {
                    Layout.fillWidth: true
                    entry: root.cliphistRawString
                    maxWidth: contentColumn.width
                    maxHeight: 90
                    blur: root.blurImage
                }
            }
        }

        // Where it is from and its keys, quietly
        StyledText {
            Layout.fillWidth: false
            Layout.maximumWidth: 220
            elide: Text.ElideMiddle
            visible: text.length > 0
            text: [root.selected || LauncherSearch.menuPath !== "" ? "" : root.entry?.group ?? "", root.entry?.hint ?? ""].filter(x => x).join("   ")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
        }

        // A network's signal, a package's version: always worth seeing
        StyledText {
            Layout.fillWidth: false
            Layout.maximumWidth: 240
            elide: Text.ElideRight
            visible: text.length > 0
            text: root.entry?.status ?? ""
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: root.selected ? Appearance.colors.colOnPrimaryContainer : Appearance.colors.colSubtext
        }

        // A switch shows where it stands
        MaterialSymbol {
            visible: (root.entry?.checkedState ?? -1) >= 0
            text: root.entry?.picker ? "check"
                : root.entry?.checkedState === 1 ? "toggle_on" : "toggle_off"
            fill: root.entry?.checkedState === 1 ? 1 : 0
            iconSize: 30
            color: root.entry?.checkedState === 1 && !root.selected ? Appearance.colors.colPrimary : root.colForeground
        }

        MaterialSymbol {
            visible: root.entry?.folder ?? false
            text: "chevron_right"
            iconSize: 22
            color: root.colForeground
        }

        // Action text
        StyledText {
            Layout.fillWidth: false
            visible: root.selected
            id: clickAction
            font.pixelSize: Appearance.font.pixelSize.normal
            color: Appearance.colors.colOnPrimaryContainer
            horizontalAlignment: Text.AlignRight
            text: root.itemClickActionName
        }

        RowLayout {
            visible: root.selected
            Layout.alignment: Qt.AlignTop
            Layout.topMargin: root.buttonVerticalPadding
            Layout.bottomMargin: -root.buttonVerticalPadding // Why is this necessary? Good question.
            spacing: 4
            Repeater {
                model: (root.entry.actions ?? []).slice(0, 4)
                delegate: RippleButton {
                    id: actionButton
                    required property var modelData
                    property var iconType: modelData.iconType
                    property string iconName: modelData.iconName ?? ""
                    implicitHeight: 34
                    implicitWidth: 34

                    colBackgroundHover: Appearance.colors.colSecondaryContainerHover
                    colRipple: Appearance.colors.colSecondaryContainerActive

                    contentItem: Item {
                        id: actionContentItem
                        anchors.centerIn: parent
                        Loader {
                            anchors.centerIn: parent
                            active: actionButton.iconType === LauncherSearchResult.IconType.Material || actionButton.iconName === ""
                            sourceComponent: MaterialSymbol {
                                text: actionButton.iconName || "video_settings"
                                font.pixelSize: Appearance.font.pixelSize.hugeass
                                color: root.colForeground
                            }
                        }
                        Loader {
                            anchors.centerIn: parent
                            active: actionButton.iconType === LauncherSearchResult.IconType.System && actionButton.iconName !== ""
                            sourceComponent: IconImage {
                                source: Quickshell.iconPath(actionButton.iconName)
                                implicitSize: 20
                            }
                        }
                    }

                    onClicked: modelData.execute()

                    StyledToolTip {
                        text: modelData.name
                    }
                }
            }
        }

    }
}
