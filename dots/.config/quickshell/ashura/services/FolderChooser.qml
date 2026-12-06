pragma Singleton

import QtQuick
import Quickshell

/*
 * Asks for a folder inside the Settings window (settings.qml draws the
 * picker: modules/common/widgets/FolderPicker.qml), instead of a separate
 * KDE or GTK dialog.
 *
 *   FolderChooser.open(startFolder, title, folder => { ... })
 *   FolderChooser.openFile(startFolder, title, ["*.gif", ...], file => { ... })
 */
Singleton {
    id: root
    property bool shown: false
    property string start: ""
    property string title: ""
    property var callback: null
    property bool files: false          // pick a file (filters) instead of a folder
    property var filters: []

    function openFile(start, title, filters, callback) {
        root.files = true;
        root.filters = filters;
        root._open(start, title, callback);
    }
    function open(start, title, callback) {
        root.files = false;
        root.filters = [];
        root._open(start, title, callback);
    }
    function _open(start, title, callback) {
        root.start = start;
        root.title = title;
        root.callback = callback;
        root.shown = true;
    }
    function choose(folder) {
        const cb = root.callback;
        root.shown = false;
        root.callback = null;
        if (cb) cb(folder);
    }
    function cancel() {
        root.shown = false;
        root.callback = null;
    }
}
