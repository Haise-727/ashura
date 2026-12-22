import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import QtQuick
import QtQuick.Controls

// What a wallpaper is: its file, size, a favourite mark and its tags (add one, remove one).
// The back of a flipped slice, and the popup of the grid and the hexagons.
Item {
    id: back
    property string path: ""
    property real radius: 0
    readonly property var item: { WallIndex.version; return WallIndex.itemAt(path); }
    signal closeRequested()
    signal recolourRequested()

    function focusInput() { tagInput.forceActiveFocus(); }

    readonly property var suggestions: {
        const t = tagInput.text.trim().toLowerCase();
        if (!item) return [];
        return WallIndex.allTags.map(x => x.tag).filter(x => item.tags.indexOf(x) < 0 && (t === "" || x.indexOf(t) === 0)).slice(0, 8);
    }
    function megabytes(b) { return (b / 1048576).toFixed(1) + " MB"; }

    Rectangle { anchors.fill: parent; radius: back.radius; color: Appearance.colors.colLayer0 }

    Column {
        anchors { fill: parent; margins: 28 }
        spacing: 14

        StyledText {
            width: parent.width
            text: back.item ? back.item.name : ""
            elide: Text.ElideMiddle
            font.pixelSize: Appearance.font.pixelSize.larger
            font.weight: Font.DemiBold
            color: Appearance.colors.colOnLayer0
        }
        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            color: Appearance.colors.colSubtext
            text: {
                if (!back.item) return "";
                const bits = [back.item.type];
                if (back.item.w > 0) bits.push(`${back.item.w}×${back.item.h}`);
                bits.push(back.megabytes(back.item.size));
                if (back.item.folder) bits.push(back.item.folder);
                if (back.item.applied > 0) bits.push(Translation.tr("used %1×").arg(back.item.applied));
                return bits.join("  ·  ");
            }
        }
        StyledText {
            width: parent.width
            elide: Text.ElideMiddle
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: Appearance.colors.colSubtext
            text: back.item ? back.item.path : ""
        }

        Row {
            spacing: 8
            PickerChip {
                sym: "favorite"
                caption: back.item && back.item.fav ? Translation.tr("Favourite") : Translation.tr("Make favourite")
                toggled: back.item ? back.item.fav : false
                onClicked: WallIndex.toggleFav(back.path)
            }
            PickerChip {
                visible: back.item ? back.item.type === "image" : false
                sym: "palette"
                caption: Translation.tr("Colours")
                colBackground: Appearance.colors.colLayer1
                onClicked: back.recolourRequested()
            }
            PickerChip {
                sym: "check"
                caption: Translation.tr("Done")
                colBackground: Appearance.colors.colLayer1
                onClicked: back.closeRequested()
            }
        }

        StyledText { text: Translation.tr("Playlists"); color: Appearance.colors.colSubtext }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: WallPlaylists.playlists.filter(p => p.kind === "manual")
                delegate: PickerChip {
                    required property var modelData
                    readonly property bool inside: modelData.paths.indexOf(back.path) >= 0
                    implicitHeight: 30
                    buttonRadius: 15
                    sym: inside ? "check" : "add"
                    iconSize: Appearance.font.pixelSize.normal
                    caption: modelData.name
                    colBackground: Appearance.colors.colLayer1
                    toggled: inside
                    onClicked: WallPlaylists.toggleIn(modelData.id, back.path)
                }
            }
            PickerChip {
                implicitHeight: 30
                buttonRadius: 15
                sym: "playlist_add"
                iconSize: Appearance.font.pixelSize.normal
                caption: Translation.tr("New playlist")
                colBackground: Appearance.colors.colLayer1
                onClicked: WallPlaylists.create("", { paths: [back.path] })
            }
        }

        StyledText { text: Translation.tr("Tags"); color: Appearance.colors.colSubtext }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: back.item ? back.item.tags : []
                delegate: PickerChip {
                    required property string modelData
                    implicitHeight: 30
                    buttonRadius: 15
                    sym: "close"
                    iconSize: Appearance.font.pixelSize.normal
                    caption: modelData
                    colBackground: Appearance.colors.colLayer1
                    toggled: true
                    onClicked: WallIndex.removeTag(back.path, modelData)
                }
            }
            StyledText {
                visible: !back.item || back.item.tags.length === 0
                color: Appearance.colors.colSubtext
                text: Translation.tr("none yet")
            }
        }

        Rectangle {
            width: parent.width; height: 38; radius: 19
            color: Appearance.colors.colLayer1
            border.width: tagInput.activeFocus ? 2 : 0
            border.color: Appearance.colors.colPrimary
            TextField {
                id: tagInput
                anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
                background: null
                placeholderText: Translation.tr("Add a tag, press Enter (Tab completes)")
                placeholderTextColor: Appearance.colors.colSubtext
                color: Appearance.colors.colOnLayer1
                font.pixelSize: Appearance.font.pixelSize.small
                Keys.onReturnPressed: { WallIndex.addTag(back.path, text); text = ""; }
                Keys.onEnterPressed: { WallIndex.addTag(back.path, text); text = ""; }
                Keys.onTabPressed: if (back.suggestions.length > 0) text = back.suggestions[0]
                Keys.onEscapePressed: { text = ""; back.closeRequested(); }
            }
        }
        Flow {
            width: parent.width
            spacing: 6
            Repeater {
                model: back.suggestions
                delegate: PickerChip {
                    required property string modelData
                    implicitHeight: 28
                    buttonRadius: 14
                    caption: modelData
                    colBackground: Appearance.colors.colLayer1
                    onClicked: { WallIndex.addTag(back.path, modelData); tagInput.text = ""; }
                }
            }
        }
    }
}
