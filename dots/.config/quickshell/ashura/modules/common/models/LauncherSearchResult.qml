import QtQuick
import Quickshell

QtObject {
    enum IconType { Material, Text, System, None }
    enum FontType { Normal, Monospace }

    // General stuff
    property string type: ""
    property var fontType: LauncherSearchResult.FontType.Normal
    property string name: ""
    property string rawValue: ""
    property string iconName: ""
    property var iconType: LauncherSearchResult.IconType.None
    property string verb: ""
    property bool blurImage: false
    property var execute: () => {
        print("Not implemented");
    }
    property var actions: []
    
    // Stuff needed for DesktopEntry 
    property string id: ""
    property bool shown: true
    property string comment: ""
    property bool runInTerminal: false
    property string genericName: ""
    property list<string> keywords: []

    // Ashura search and menu (services/SearchIndex)
    property string entryId: ""
    property string entryKey: name
    property string status
    property bool picker: false
    property string about
    property bool wraps: false
    property string group: ""       // shown dim at the right: where it is from
    property string hint: ""        // its keybind
    property int checkedState: -1   // -1 not a switch, 0 off, 1 on
    property bool keepOpen: false   // search stays up after running it
    property bool hold: false       // Enter has to be held
    property bool folder: false     // opens a menu level

    // Extra stuff to allow for more flexibility
    property string category: type
}
