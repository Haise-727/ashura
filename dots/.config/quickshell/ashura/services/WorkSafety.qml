pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell

/*
 * Hidden pictures (Settings, System). A picture can be marked as anime or
 * 18+ in two ways, whichever is easier for it:
 *
 *   by name     a tag right before the extension: Makima.anime.png,
 *               Whatever.sus.jpg. The file stays a normal png or jpg; only
 *               the name changes.
 *   by folder   everything inside a folder chosen for that kind (and in its
 *               subfolders).
 *
 * With a kind's "hide" switch on, its pictures are left out of the wallpaper
 * picker (Super+Shift+W) and the random wallpaper (Super+W). Nothing else
 * changes: the current wallpaper stays as it is.
 */
Singleton {
    id: root

    readonly property var options: Config.options.workSafety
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
    // Whether the pickers should leave this picture out.
    function hidden(path) {
        const k = root.kind(path);
        return k !== "" && (root.options[k]?.hide ?? false);
    }
    // A list of paths without the hidden ones.
    function visible(paths) {
        if (!root.options.anime.hide && !root.options.adult.hide) return paths;
        return Array.from(paths).filter(p => !root.hidden(p));
    }
}
