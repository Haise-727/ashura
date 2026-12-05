pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell

/*
 * Privacy in public (Settings, System). Pictures can be marked as anime or
 * 18+ in two ways, whichever is easier for a given picture:
 *
 *   by name     a tag right before the extension: Makima.anime.png,
 *               Whatever.sus.jpg. The file stays a normal png or jpg; only
 *               the name changes.
 *   by folder   everything inside a folder chosen for that kind (and in its
 *               subfolders).
 *
 * On a public network (its name has one of the network words, or "every
 * network" is on), a marked picture of a kind that is set to hide is hidden:
 * the wallpaper turns to a plain colour, the wallpaper pickers leave it out
 * and the Images tab covers it.
 */
Singleton {
    id: root

    readonly property var options: Config.options.workSafety
    readonly property string networkName: Network.networkName.toLowerCase()

    // On a network where marked pictures should not show.
    readonly property bool inPublic: root.options.everywhere
        || (root.networkName !== "" && StringUtils.stringListContainsSubstring(root.networkName, root.options.triggerCondition.networkNameKeywords))

    readonly property var tags: ({ anime: ["anime"], adult: ["sus"] })

    // "anime", "adult", or "" for a picture that is not marked.
    function kind(path) {
        const p = FileUtils.trimFileProtocol(String(path ?? ""));
        if (p === "") return "";
        const name = p.slice(p.lastIndexOf("/") + 1).toLowerCase();
        const dot = name.lastIndexOf(".");
        const stem = dot > 0 ? name.slice(0, dot) : name;
        for (const k of ["adult", "anime"]) {
            if (root.tags[k].some(t => stem.endsWith(`.${t}`))) return k;
            if ((root.options[k]?.folders ?? []).some(f => root.inFolder(p, f))) return k;
        }
        return "";
    }
    function inFolder(path, folder) {
        let f = FileUtils.trimFileProtocol(String(folder)).replace(/^~(?=\/|$)/, FileUtils.trimFileProtocol(Directories.home));
        if (f === "") return false;
        if (!f.endsWith("/")) f += "/";
        return path.startsWith(f);
    }
    // Whether this picture should be kept off the screen right now.
    function hidden(path) {
        if (!root.inPublic) return false;
        const k = root.kind(path);
        return k !== "" && (root.options[k]?.hide ?? false);
    }
    // A list of paths without the hidden ones.
    function visible(paths) {
        if (!root.inPublic) return paths;
        return Array.from(paths).filter(p => !root.hidden(p));
    }
}
