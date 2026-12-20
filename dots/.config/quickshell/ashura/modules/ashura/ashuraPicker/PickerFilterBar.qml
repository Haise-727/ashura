import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls

// The picker's top bar (after skwd-wall's filter bar, MIT, github.com/liixini/skwd-wall):
// the look of the list, what kind of wallpaper, favourites, how it is sorted, the colour
// strip, a folder, a search box and the tags.
Column {
    id: bar
    property string style: "slices"
    property bool tagsOpen: false
    property alias searchField: searchField
    property int shown: 0
    signal styleChosen(string style)

    spacing: 10

    // ---- row 1: look, type, favourites, sort
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 22

        Row {
            spacing: 4
            Repeater {
                model: [
                    { key: "slices", icon: "view_carousel", tip: "Slices" },
                    { key: "grid", icon: "grid_view", tip: "Grid" },
                    { key: "hex", icon: "hexagon", tip: "Hexagons" },
                    { key: "depth", icon: "layers", tip: "Depth" },
                    { key: "hand", icon: "style", tip: "Hand" },
                    { key: "wall", icon: "dashboard", tip: "Wall" }
                ]
                delegate: PickerChip {
                    required property var modelData
                    sym: modelData.icon
                    toggled: bar.style === modelData.key
                    onClicked: bar.styleChosen(modelData.key)
                    StyledToolTip { text: modelData.tip }
                }
            }
        }
        Row {
            spacing: 4
            Repeater {
                model: [
                    { key: "", icon: "apps", label: Translation.tr("All") },
                    { key: "image", icon: "image", label: Translation.tr("Images") },
                    { key: "video", icon: "movie", label: Translation.tr("Videos") },
                    { key: "shader", icon: "auto_awesome", label: Translation.tr("Shaders") }
                ]
                delegate: PickerChip {
                    required property var modelData
                    sym: modelData.icon
                    caption: modelData.label
                    toggled: WallIndex.typeFilter === modelData.key
                    onClicked: WallIndex.typeFilter = modelData.key
                }
            }
        }
        PickerChip {
            sym: "favorite"
            caption: Translation.tr("Favourites")
            toggled: WallIndex.favOnly
            onClicked: WallIndex.favOnly = !WallIndex.favOnly
        }
        Row {
            spacing: 4
            Repeater {
                model: [
                    { key: "colour", icon: "palette", tip: Translation.tr("Sort by colour") },
                    { key: "recent", icon: "schedule", tip: Translation.tr("Newest first") },
                    { key: "name", icon: "sort_by_alpha", tip: Translation.tr("By name") },
                    { key: "used", icon: "trending_up", tip: Translation.tr("Most used first") }
                ]
                delegate: PickerChip {
                    required property var modelData
                    sym: modelData.icon
                    toggled: WallIndex.sortMode === modelData.key
                    onClicked: AshuraWallpapers.pickerSort = modelData.key
                    StyledToolTip { text: modelData.tip }
                }
            }
        }
    }

    // ---- row 2: colours, folder, search, tags
    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 18

        Row {
            spacing: 4
            anchors.verticalCenter: parent.verticalCenter
            Repeater {
                model: 13
                delegate: Rectangle {
                    id: sw
                    required property int index
                    readonly property int group: index < 12 ? index : 99
                    readonly property bool on: WallIndex.colorFilter === group
                    width: on ? 30 : 26; height: 26; radius: 13
                    anchors.verticalCenter: parent.verticalCenter
                    color: group === 99 ? Qt.hsla(0, 0, 0.5, 1) : Qt.hsla((group * 30 + 15) / 360, 0.68, 0.52, 1)
                    border.width: on ? 3 : 0
                    border.color: Appearance.colors.colOnLayer0
                    Behavior on width { NumberAnimation { duration: 140; easing.type: Easing.OutBack } }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: WallIndex.colorFilter = sw.on ? -1 : sw.group
                    }
                }
            }
        }

        ComboBox {
            id: folderBox
            implicitHeight: 36
            implicitWidth: 190
            model: [Translation.tr("All folders")].concat(WallIndex.folders)
            currentIndex: Math.max(0, WallIndex.folders.indexOf(WallIndex.folderFilter) + 1)
            onActivated: i => WallIndex.folderFilter = i === 0 ? "" : WallIndex.folders[i - 1]
            font.pixelSize: Appearance.font.pixelSize.small
            background: Rectangle {
                radius: 18
                color: WallIndex.folderFilter !== "" ? Appearance.colors.colPrimary : Appearance.colors.colLayer0
            }
            contentItem: StyledText {
                leftPadding: 16; rightPadding: 28
                verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: folderBox.displayText
                color: WallIndex.folderFilter !== "" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
            }
            indicator: MaterialSymbol {
                x: folderBox.width - width - 10; y: (folderBox.height - height) / 2
                text: "keyboard_arrow_down"; iconSize: Appearance.font.pixelSize.larger
                color: WallIndex.folderFilter !== "" ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer0
            }
            popup: Popup {
                y: folderBox.height + 4
                width: folderBox.width
                implicitHeight: Math.min(contentItem.implicitHeight + 16, 360)
                padding: 8
                background: Rectangle { radius: 16; color: Appearance.colors.colLayer1; border.width: 1; border.color: Appearance.colors.colLayer0Border }
                contentItem: ListView {
                    clip: true
                    implicitHeight: contentHeight
                    model: folderBox.popup.visible ? folderBox.delegateModel : null
                    ScrollIndicator.vertical: ScrollIndicator {}
                }
            }
            delegate: ItemDelegate {
                required property int index
                required property var modelData
                width: folderBox.width - 16
                height: 34
                contentItem: StyledText {
                    text: modelData
                    verticalAlignment: Text.AlignVCenter
                    color: Appearance.colors.colOnLayer1
                    elide: Text.ElideRight
                }
                background: Rectangle { radius: 12; color: highlighted || hovered ? Appearance.colors.colLayer1Hover : "transparent" }
                highlighted: folderBox.highlightedIndex === index
            }
        }

        Rectangle {
            implicitWidth: 300
            implicitHeight: 36
            radius: 18
            color: Appearance.colors.colLayer0
            border.width: searchField.activeFocus ? 2 : 0
            border.color: Appearance.colors.colPrimary
            MaterialSymbol {
                id: lens
                anchors { left: parent.left; leftMargin: 12; verticalCenter: parent.verticalCenter }
                text: "search"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colSubtext
            }
            TextField {
                id: searchField
                anchors { left: lens.right; right: clearBtn.left; verticalCenter: parent.verticalCenter }
                background: null
                placeholderText: Translation.tr("Search (press /)")
                placeholderTextColor: Appearance.colors.colSubtext
                color: Appearance.colors.colOnLayer0
                font.pixelSize: Appearance.font.pixelSize.small
                text: WallIndex.search
                onTextChanged: if (text !== WallIndex.search) WallIndex.search = text
                Keys.onEscapePressed: { WallIndex.search = ""; text = ""; focus = false; }
                Keys.onReturnPressed: focus = false
            }
            MaterialSymbol {
                id: clearBtn
                anchors { right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
                visible: searchField.text !== ""
                text: "close"; iconSize: Appearance.font.pixelSize.larger; color: Appearance.colors.colSubtext
                MouseArea { anchors.fill: parent; onClicked: { WallIndex.search = ""; searchField.text = ""; } }
            }
        }

        PickerChip {
            sym: "sell"
            caption: WallIndex.tagFilter.length > 0 ? Translation.tr("Tags (%1)").arg(WallIndex.tagFilter.length) : Translation.tr("Tags")
            toggled: bar.tagsOpen || WallIndex.tagFilter.length > 0
            onClicked: bar.tagsOpen = !bar.tagsOpen
        }
        PickerChip {
            visible: WallIndex.filtering
            sym: "filter_alt_off"
            caption: Translation.tr("Clear")
            onClicked: WallIndex.clearFilters()
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            color: "white"
            text: WallIndex.scanning && WallIndex.pending > 0
                ? Translation.tr("Preparing %1…").arg(WallIndex.pending)
                : Translation.tr("%1 of %2").arg(bar.shown).arg(WallIndex.items.length)
            opacity: 0.85
        }
    }

    // ---- row 3: the tags (opens with the Tags button)
    Row {
        visible: bar.tagsOpen
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: 8
        PickerChip {
            sym: WallIndex.tagsAny ? "join_full" : "join_inner"
            caption: WallIndex.tagsAny ? Translation.tr("Any tag") : Translation.tr("All tags")
            onClicked: WallIndex.tagsAny = !WallIndex.tagsAny
        }
        Flow {
            width: Math.min(implicitWidth, 1100)
            spacing: 6
            Repeater {
                model: WallIndex.allTags.slice(0, 24)
                delegate: PickerChip {
                    required property var modelData
                    implicitHeight: 30
                    buttonRadius: 15
                    caption: `${modelData.tag} · ${modelData.count}`
                    toggled: WallIndex.tagFilter.indexOf(modelData.tag) >= 0
                    onClicked: WallIndex.toggleTag(modelData.tag)
                }
            }
            StyledText {
                visible: WallIndex.allTags.length === 0
                color: "white"
                text: Translation.tr("No tags yet: right click a wallpaper to add some")
            }
        }
    }
}
