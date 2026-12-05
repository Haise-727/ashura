pragma ComponentBehavior: Bound
import qs
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions
import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell

// Ashura: browse your own pictures in the left sidebar. Folder chips on top
// (Pictures, Wallpapers, Screenshots, Downloads), then a grid of thumbnails;
// folders open in place, the arrow goes back up.
//   click         open the image in its viewer
//   right click   copy the image to the clipboard
//   hover         buttons to set it as the wallpaper or show it in the file manager
Item {
    id: root
    readonly property string home: FileUtils.trimFileProtocol(Directories.home).replace(/\/$/, "")
    readonly property var places: [
        { name: Translation.tr("Pictures"), path: `${home}/Pictures` },
        { name: Translation.tr("Wallpapers"), path: `${home}/Pictures/Wallpapers` },
        { name: Translation.tr("Screenshots"), path: `${home}/Pictures/Screenshots` },
        { name: Translation.tr("Downloads"), path: `${home}/Downloads` },
    ]
    property string folder: places[0].path
    readonly property int columns: Math.max(2, Math.floor(width / 170))

    function up() {
        const i = root.folder.lastIndexOf("/");
        if (i > 0 && root.folder !== root.home) root.folder = root.folder.slice(0, i);
    }

    FolderListModel {
        id: files
        folder: `file://${root.folder}`
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.gif", "*.bmp", "*.avif"]
        showDirsFirst: true
        showDotAndDotDot: false
        caseSensitive: false
        sortField: FolderListModel.Time
    }

    ColumnLayout {
        anchors.fill: parent
        anchors.margins: 10
        spacing: 8

        // Places
        Flow {
            Layout.fillWidth: true
            spacing: 6
            Repeater {
                model: root.places
                delegate: RippleButton {
                    required property var modelData
                    readonly property bool here: root.folder === modelData.path
                    implicitHeight: 30
                    implicitWidth: chipText.implicitWidth + 24
                    buttonRadius: 15
                    toggled: here
                    colBackground: Appearance.colors.colLayer2
                    onClicked: root.folder = modelData.path
                    contentItem: StyledText {
                        id: chipText
                        anchors.centerIn: parent
                        text: parent.modelData.name
                        font.pixelSize: Appearance.font.pixelSize.small
                        color: parent.here ? Appearance.colors.colOnPrimary : Appearance.colors.colOnLayer2
                    }
                }
            }
        }

        // Where we are
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            RippleButton {
                implicitWidth: 30; implicitHeight: 30; buttonRadius: 15
                enabled: root.folder !== root.home
                onClicked: root.up()
                contentItem: MaterialSymbol { anchors.centerIn: parent; text: "arrow_upward"; iconSize: 18; color: Appearance.colors.colOnLayer1 }
            }
            StyledText {
                Layout.fillWidth: true
                elide: Text.ElideMiddle
                text: root.folder.replace(root.home, "~")
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colSubtext
            }
            StyledText {
                text: Translation.tr("%1 items").arg(files.count)
                font.pixelSize: Appearance.font.pixelSize.smaller
                color: Appearance.colors.colSubtext
            }
        }

        GridView {
            id: grid
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            cellWidth: width / root.columns
            cellHeight: cellWidth
            model: files
            boundsBehavior: Flickable.StopAtBounds
            delegate: Item {
                id: cell
                required property string fileName
                required property string filePath
                required property bool fileIsDir
                // Marked and on a public network (WorkSafety): covered, and it
                // does not open.
                readonly property bool covered: !fileIsDir && WorkSafety.hidden(filePath)
                width: grid.cellWidth
                height: grid.cellHeight

                Rectangle {
                    id: tile
                    anchors.fill: parent
                    anchors.margins: 4
                    radius: Appearance.rounding.small
                    color: Appearance.colors.colLayer2
                    clip: true

                    Image {
                        id: thumb
                        anchors.fill: parent
                        visible: !cell.fileIsDir && !cell.covered
                        source: cell.fileIsDir || cell.covered ? "" : `file://${cell.filePath}`
                        sourceSize.width: 320
                        sourceSize.height: 320
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        cache: true
                    }
                    MaterialSymbol {
                        anchors.centerIn: parent
                        visible: cell.covered
                        text: "visibility_off"
                        iconSize: 32
                        color: Appearance.colors.colSubtext
                    }
                    ColumnLayout {
                        anchors.centerIn: parent
                        visible: cell.fileIsDir
                        width: parent.width - 12
                        MaterialSymbol { Layout.alignment: Qt.AlignHCenter; text: "folder"; fill: 1; iconSize: 40; color: Appearance.colors.colPrimary }
                        StyledText {
                            Layout.fillWidth: true
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            text: cell.fileName
                            font.pixelSize: Appearance.font.pixelSize.small
                            color: Appearance.colors.colOnLayer2
                        }
                    }

                }
                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    onClicked: event => {
                        if (cell.fileIsDir) { root.folder = cell.filePath; return; }
                        if (cell.covered) return;
                        if (event.button === Qt.RightButton) {
                            Quickshell.execDetached(["bash", "-c", `wl-copy < '${StringUtils.shellSingleQuoteEscape(cell.filePath)}'`]);
                            copiedTimerText.restart();
                        } else {
                            Quickshell.execDetached(["xdg-open", cell.filePath]);
                        }
                    }
                }
                HoverHandler { id: cellHover }
                // Hover: name and actions
                Rectangle {
                    visible: !cell.fileIsDir && !cell.covered && cellHover.hovered
                    bottomLeftRadius: tile.radius
                    bottomRightRadius: tile.radius
                    anchors { left: tile.left; right: tile.right; bottom: tile.bottom }
                    height: 34
                    color: ColorUtils.transparentize(Appearance.colors.colLayer0, 0.15)
                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 4
                        spacing: 2
                        StyledText {
                            Layout.fillWidth: true
                            elide: Text.ElideMiddle
                            text: cell.fileName
                            font.pixelSize: Appearance.font.pixelSize.smaller
                            color: Appearance.colors.colOnLayer0
                        }
                        TileButton {
                            symbol: "wallpaper"
                            tip: Translation.tr("Set as wallpaper")
                            onClicked: Wallpapers.select(cell.filePath)
                        }
                        TileButton {
                            symbol: "folder_open"
                            tip: Translation.tr("Show in the file manager")
                            onClicked: Quickshell.execDetached(["xdg-open", root.folder])
                        }
                    }
                }
            }

            StyledText {
                anchors.centerIn: parent
                visible: files.count === 0 && files.status === FolderListModel.Ready
                text: Translation.tr("No pictures here")
                color: Appearance.colors.colSubtext
            }
        }

        StyledText {
            Layout.alignment: Qt.AlignHCenter
            text: copiedTimerText.running ? Translation.tr("Copied to the clipboard") : Translation.tr("Click to open · right click to copy · hover for wallpaper")
            font.pixelSize: Appearance.font.pixelSize.smaller
            color: copiedTimerText.running ? Appearance.colors.colPrimary : Appearance.colors.colSubtext
            Timer { id: copiedTimerText; interval: 1800 }
        }
    }

    component TileButton: RippleButton {
        id: tb
        property string symbol
        property string tip
        implicitWidth: 28
        implicitHeight: 28
        buttonRadius: 14
        colBackground: "transparent"
        contentItem: MaterialSymbol { anchors.centerIn: parent; text: tb.symbol; iconSize: 18; color: Appearance.colors.colOnLayer0 }
        StyledToolTip { text: tb.tip }
    }
}
