import QtQuick
import QtQuick.Layouts
import Qt.labs.folderlistmodel
import Quickshell
import qs.services
import qs.modules.common
import qs.modules.common.functions
import qs.modules.common.widgets

// Ashura's own folder (or file) picker, drawn inside the Settings window over
// a dimmed page (FolderChooser opens it). Click a folder to go into it, the
// arrow to go up, type a path and Enter to jump there, then "Choose this
// folder". In file mode the matching files are listed too; click one.
WindowDialog {
    id: root
    // The dialog needs its height up front; settings.qml sets show once loaded.
    backgroundWidth: 560
    backgroundHeight: 540
    onDismiss: FolderChooser.cancel()

    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    property string folder: home
    Component.onCompleted: root.startAt()
    function startAt() {
        // A file to start from: open its folder.
        let s = FileUtils.trimFileProtocol(FolderChooser.start || root.home);
        if (/\.[a-z0-9]{2,5}$/i.test(s)) s = s.slice(0, s.lastIndexOf("/"));
        root.folder = s || root.home;
    }
    function up() {
        const i = root.folder.lastIndexOf("/");
        if (i > 0) root.folder = root.folder.slice(0, i);
        else root.folder = "/";
    }

    FolderListModel {
        id: dirs
        folder: `file://${root.folder}`
        showFiles: FolderChooser.files
        nameFilters: FolderChooser.files ? FolderChooser.filters : []
        showDirsFirst: true
        showDotAndDotDot: false
        showHidden: false
        sortCaseSensitive: false
    }
    // How many pictures are right in this folder (not its subfolders).
    FolderListModel {
        id: pictures
        folder: `file://${root.folder}`
        showDirs: false
        nameFilters: ["*.jpg", "*.jpeg", "*.png", "*.webp", "*.JPG", "*.JPEG", "*.PNG", "*.WEBP"]
    }

    WindowDialogTitle { text: FolderChooser.title || Translation.tr("Choose a folder") }

    // Where we are: up, home, and the path (type one and Enter).
    RowLayout {
        Layout.fillWidth: true
        spacing: 6
        RippleButton {
            implicitWidth: 36; implicitHeight: 36; buttonRadius: 18
            enabled: root.folder !== "/"
            onClicked: root.up()
            contentItem: MaterialSymbol { anchors.centerIn: parent; text: "arrow_upward"; iconSize: 20; color: Appearance.colors.colOnLayer3 }
            StyledToolTip { text: Translation.tr("Up") }
        }
        RippleButton {
            implicitWidth: 36; implicitHeight: 36; buttonRadius: 18
            onClicked: root.folder = root.home
            contentItem: MaterialSymbol { anchors.centerIn: parent; text: "home"; iconSize: 20; color: Appearance.colors.colOnLayer3 }
            StyledToolTip { text: Translation.tr("Home") }
        }
        Rectangle {
            Layout.fillWidth: true
            implicitHeight: 36
            radius: 18
            color: Appearance.colors.colLayer2
            border.width: pathField.activeFocus ? 2 : 0
            border.color: Appearance.colors.colPrimary
            TextInput {
                id: pathField
                anchors.fill: parent
                anchors.leftMargin: 14
                anchors.rightMargin: 14
                verticalAlignment: TextInput.AlignVCenter
                clip: true
                text: root.folder.replace(root.home, "~")
                font.family: Appearance.font.family.monospace
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer2
                selectByMouse: true
                onAccepted: {
                    const p = text.trim().replace(/^~(?=\/|$)/, root.home).replace(/\/+$/, "");
                    root.folder = p === "" ? "/" : p;
                }
            }
        }
    }

    // The folders in it.
    Rectangle {
        Layout.fillWidth: true
        implicitHeight: 300
        radius: Appearance.rounding.normal
        color: Appearance.colors.colLayer2
        clip: true
        StyledListView {
            id: list
            anchors.fill: parent
            anchors.margins: 6
            model: dirs
            spacing: 2
            delegate: RippleButton {
                id: row
                required property string fileName
                required property string filePath
                required property bool fileIsDir
                width: list.width
                implicitHeight: 38
                buttonRadius: Appearance.rounding.small
                colBackground: "transparent"
                onClicked: row.fileIsDir ? root.folder = row.filePath : FolderChooser.choose(row.filePath)
                contentItem: RowLayout {
                    anchors.fill: parent
                    anchors.leftMargin: 10
                    anchors.rightMargin: 10
                    spacing: 10
                    MaterialSymbol { text: !row.fileIsDir ? "image" : row.fileName === "low res" ? "folder_off" : "folder"; fill: 1; iconSize: 20; color: Appearance.colors.colPrimary }
                    StyledText {
                        Layout.fillWidth: true
                        elide: Text.ElideRight
                        text: row.fileName
                        color: Appearance.colors.colOnLayer2
                    }
                    MaterialSymbol { visible: row.fileIsDir; text: "chevron_right"; iconSize: 18; color: Appearance.colors.colSubtext }
                }
            }
        }
        StyledText {
            anchors.centerIn: parent
            visible: dirs.count === 0
            text: FolderChooser.files ? Translation.tr("Nothing to pick here") : Translation.tr("No folders inside this one")
            color: Appearance.colors.colSubtext
        }
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 8
        StyledText {
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: FolderChooser.files ? Translation.tr("Click a file to pick it") : Translation.tr("%1 pictures right in this folder").arg(pictures.count)
            font.pixelSize: Appearance.font.pixelSize.small
            color: Appearance.colors.colSubtext
        }
        DialogButton {
            buttonText: Translation.tr("Cancel")
            onClicked: FolderChooser.cancel()
        }
        DialogButton {
            visible: !FolderChooser.files
            buttonText: Translation.tr("Choose this folder")
            colBackground: Appearance.colors.colPrimary
            colBackgroundHover: Appearance.colors.colPrimaryHover
            colText: Appearance.colors.colOnPrimary
            onClicked: FolderChooser.choose(root.folder)
        }
    }
}
