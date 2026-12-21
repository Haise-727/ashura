pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * The wallpaper list behind the picker: every wallpaper in the two folders with
 * its thumbnail, colour group, size, tags, favourite mark and use count.
 * scripts/ashura/wallindex does the slow work (thumbnails, colours) and keeps
 * your data; this file holds the list, the filters and the sorting. The
 * picker's filter bar and its three views read `filtered`.
 *
 * Colour groups: 0 to 11 are hue bins (red, orange, yellow, lime, green, teal,
 * cyan, sky, blue, indigo, violet, pink), 99 is "no dominant colour".
 * The list, groups and filters follow skwd-wall (MIT, github.com/liixini/skwd-wall).
 */
Singleton {
    id: root

    readonly property string script: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/wallindex`

    // ---------------------------------------------------------------- the list
    property var items: []                  // every wallpaper, as wallindex describes it
    property bool scanning: false
    property int pending: 0                 // not analysed yet (thumbnail and colours coming)
    property int version: 0                 // bumps whenever an item changes

    function scan() {
        if (scanner.running) return;
        root.scanning = true;
        root._seen = ({});
        scanner.command = ["nice", "-n", "19", "python3", root.script, "scan", AshuraWallpapers.normalFolder, AshuraWallpapers.liveFolder];
        scanner.running = true;
    }

    // Lines arrive one wallpaper at a time; they are gathered and applied together.
    property var _staged: ({})
    property var _seen: ({})                // every path this scan named
    Process {
        id: scanner
        stdout: SplitParser {
            onRead: line => {
                let o;
                try { o = JSON.parse(line); } catch (e) { return; }
                if (o.done) { root._flush(); root._dropGone(); root.scanning = false; return; }
                root._seen[o.path] = true;
                root._staged[o.path] = o;
                flushTimer.restart();
            }
        }
        onExited: root.scanning = false
    }
    Timer { id: flushTimer; interval: 120; onTriggered: root._flush() }

    function _flush() {
        const staged = root._staged;
        root._staged = ({});
        const keys = Object.keys(staged);
        if (keys.length === 0) return;
        const byPath = {};
        const out = [];
        // Lines add wallpapers and complete the ones already there.
        for (const it of root.items) byPath[it.path] = it;
        for (const k of keys) byPath[k] = staged[k];
        for (const k in byPath) out.push(byPath[k]);
        root.items = out;
        root.pending = out.filter(i => !i.ready).length;
        root.version++;
    }

    // A scan names every wallpaper there is: what it did not name is gone.
    function _dropGone() {
        const before = root.items.length;
        root.items = root.items.filter(i => root._seen[i.path]);
        if (root.items.length !== before) root.version++;
    }

    // ---------------------------------------------------------------- filters
    property string typeFilter: ""            // "", "image", "video", "shader"
    // Incognito: the pictures Settings hides (WorkSafety) are listed too, until the picker closes.
    property bool incognito: false
    property int colorFilter: -1              // -1 all, 0 to 11, 99
    property string folderFilter: ""
    property bool favOnly: false
    property string search: ""
    property var tagFilter: []
    property bool tagsAny: false
    property string sortMode: AshuraWallpapers.pickerSort   // "colour" | "recent" | "name" | "used"

    readonly property var folders: {
        root.version;
        const set = {};
        for (const i of root.items) if (i.folder) set[i.folder] = true;
        return Object.keys(set).sort((a, b) => a.localeCompare(b));
    }
    // Tags with how many wallpapers carry each, most used first.
    readonly property var allTags: {
        root.version;
        const n = {};
        for (const i of root.items) for (const t of i.tags) n[t] = (n[t] ?? 0) + 1;
        return Object.keys(n).sort((a, b) => n[b] - n[a] || a.localeCompare(b)).map(t => ({ tag: t, count: n[t] }));
    }
    readonly property bool filtering: typeFilter !== "" || colorFilter !== -1 || folderFilter !== ""
        || favOnly || search.trim() !== "" || tagFilter.length > 0

    function clearFilters() {
        typeFilter = ""; colorFilter = -1; folderFilter = ""; favOnly = false; search = ""; tagFilter = [];
    }
    function toggleTag(tag) {
        const i = root.tagFilter.indexOf(tag);
        root.tagFilter = i >= 0 ? root.tagFilter.filter(t => t !== tag) : root.tagFilter.concat([tag]);
    }
    // Shift+Left and Shift+Right: through all, 0 to 11, grey, and back to all.
    function stepColour(dir) {
        const order = [-1, 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 99];
        const i = order.indexOf(root.colorFilter);
        root.colorFilter = order[(i + dir + order.length) % order.length];
    }
    function stepType(dir) {
        const order = ["", "image", "video", "shader"];
        root.typeFilter = order[(order.indexOf(root.typeFilter) + dir + order.length) % order.length];
    }

    function _matches(i, words) {
        if (root.typeFilter !== "" && i.type !== root.typeFilter) return false;
        if (root.colorFilter !== -1 && i.hue !== root.colorFilter) return false;
        if (root.folderFilter !== "" && i.folder !== root.folderFilter) return false;
        if (root.favOnly && !i.fav) return false;
        if (root.tagFilter.length > 0) {
            const has = t => i.tags.indexOf(t) >= 0;
            if (root.tagsAny ? !root.tagFilter.some(has) : !root.tagFilter.every(has)) return false;
        }
        if (words.length > 0) {
            const hay = (i.name + " " + i.folder + " " + i.tags.join(" ")).toLowerCase();
            for (const w of words) if (hay.indexOf(w) < 0) return false;
        }
        return true;
    }

    function _compare(a, b) {
        switch (root.sortMode) {
        case "recent": return b.mtime - a.mtime || a.name.localeCompare(b.name);
        case "name": return a.name.localeCompare(b.name);
        case "used": return b.applied - a.applied || b.last - a.last || a.name.localeCompare(b.name);
        default: {
            // By colour: the hue groups in order, grey last, the stronger colour first.
            const ha = a.hue === 99 ? 100 : a.hue, hb = b.hue === 99 ? 100 : b.hue;
            return ha - hb || b.sat - a.sat || a.name.localeCompare(b.name);
        }
        }
    }

    // What the picker shows: filtered, sorted, without the pictures Settings hides.
    readonly property var filtered: {
        root.version;
        const words = root.search.toLowerCase().split(/\s+/).filter(w => w.length > 0);
        const ok = root.items.filter(i => root._matches(i, words));
        if (root.incognito) return ok.sort(root._compare);
        const shown = new Set(WorkSafety.visible(ok.map(i => i.path)));
        return ok.filter(i => shown.has(i.path)).sort(root._compare);
    }

    // The picker's views get paths, not items, so that editing a tag or a favourite
    // (which makes new item objects) does not rebuild their cards: the list of paths
    // only changes when the shown set or its order does.
    property var filteredPaths: []
    property string _pathsKey: ""
    // While the picker is open, colours and thumbnails still being worked out must not move the
    // cards: a change that only reorders the same set waits (unless it is the sort that was changed).
    property bool frozen: false
    property bool _force: false
    onSortModeChanged: { root._force = true; root._syncPaths(); }
    onFrozenChanged: if (!frozen) root._syncPaths()
    function _syncPaths() {
        const p = root.filtered.map(i => i.path);
        const key = p.join("\n");
        if (key === root._pathsKey) return;
        if (root.frozen && !root._force && p.length === root.filteredPaths.length) {
            const have = new Set(root.filteredPaths);
            if (p.every(x => have.has(x))) return;
        }
        root._force = false;
        root._pathsKey = key;
        root.filteredPaths = p;
    }
    onFilteredChanged: _syncPaths()
    Component.onCompleted: _syncPaths()

    readonly property var byPath: {
        root.version;
        const m = {};
        for (const i of root.items) m[i.path] = i;
        return m;
    }
    // What a card shows while its wallpaper is not (yet) in the list.
    readonly property var blank: ({ path: "", name: "", type: "image", folder: "", hue: 99, sat: 0, w: 0, h: 0,
        size: 0, tags: [], fav: false, applied: 0, last: 0, thumb: "", mtime: 0, ready: false })

    // The colour of a wallpaper as the rail and the fan's ring show it: its hue group, as vivid as the picture is
    function colourOf(path) {
        const it = root.byPath[path];
        if (!it) return Qt.hsla(0, 0, 0.4, 1);
        if (it.hue === 99) return Qt.hsla(0, 0, 0.34 + 0.3 * Math.min(1, it.sat ?? 0), 1);
        return Qt.hsla((it.hue * 30 + 15) / 360, 0.40 + 0.5 * Math.min(1, it.sat ?? 0.6), 0.56, 1);
    }
    // The rail and the fan's ring colour the list by how it is sorted: by colour, the picture's own colour;
    // by date, the accent from bright (newest) to dim; by name, a hue stepping through the alphabet; by
    // use, the accent as hot as the wallpaper is used (never used: dim).
    readonly property var _stats: {
        root.version;
        let lo = Infinity, hi = -Infinity, ap = 1;
        for (const i of root.items) { lo = Math.min(lo, i.mtime); hi = Math.max(hi, i.mtime); ap = Math.max(ap, i.applied); }
        return { lo: lo, hi: Math.max(hi, lo + 1), ap: ap };
    }
    function railColourOf(path) {
        const it = root.byPath[path];
        if (!it) return Qt.hsla(0, 0, 0.4, 1);
        const acc = Appearance.colors.colPrimary;
        const dim = Qt.hsla(acc.hslHue < 0 ? 0 : acc.hslHue, 0.15, 0.22, 1);
        const mixc = (a, b, f) => Qt.rgba(a.r + (b.r - a.r) * f, a.g + (b.g - a.g) * f, a.b + (b.b - a.b) * f, 1);
        switch (root.sortMode) {
        case "recent": return mixc(dim, acc, Math.pow((it.mtime - root._stats.lo) / (root._stats.hi - root._stats.lo), 1.6));
        case "used": return it.applied <= 0 ? dim : mixc(dim, acc, 0.35 + 0.65 * Math.min(1, it.applied / root._stats.ap));
        case "name": {
            const c = (it.name.charAt(0) || "a").toLowerCase().charCodeAt(0);
            const k = c >= 97 && c <= 122 ? (c - 97) / 25 : 1;
            return Qt.hsla(0.58 + 0.5 * k, 0.45, 0.6, 1);
        }
        default: return root.colourOf(path);
        }
    }
    // The boxes of the rail (and the label in the fan's hub) when the list is not sorted by colour: the
    // group a wallpaper is in. By name the first letter, by date the month, by use how much it is used.
    readonly property bool boxed: root.sortMode !== "colour"
    function groupOf(path) {
        const it = root.byPath[path];
        if (!it) return "";
        switch (root.sortMode) {
        case "name": { const c = (it.name.charAt(0) || "#").toUpperCase(); return /[A-Z]/.test(c) ? c : "#"; }
        case "recent": {
            const d = new Date(it.mtime * 1000);
            const m = d.toLocaleString(Qt.locale(), "MMM");
            return d.getFullYear() === new Date().getFullYear() ? m : m + " " + String(d.getFullYear()).slice(2);
        }
        case "used": { const a = it.applied; return a >= 10 ? "10+" : a >= 5 ? "5+" : a >= 3 ? "3+" : a >= 1 ? String(a) : "Never"; }
        default: return "";
        }
    }
    // the two ends of the list, so it is clear where it starts and which way it goes
    readonly property var sortEnds: ({ name: ["A", "Z"], recent: ["Newest", "Oldest"], used: ["Most used", "Never used"] })[root.sortMode] ?? ["", ""]
    function itemAt(path) { return root.byPath[path] ?? null; }
    function indexOfPath(path) { return root.filtered.findIndex(i => i.path === path); }

    // ---------------------------------------------------------------- your data
    function _replace(path, change) {
        root.items = root.items.map(i => i.path === path ? Object.assign({}, i, change(i)) : i);
        root.version++;
    }
    function toggleFav(path) {
        const it = root.itemAt(path);
        if (!it) return;
        const on = !it.fav;
        root._replace(path, () => ({ fav: on }));
        Quickshell.execDetached(["python3", root.script, "fav", path, on ? "on" : "off"]);
    }
    function addTag(path, tag) {
        tag = tag.trim().toLowerCase();
        const it = root.itemAt(path);
        if (!it || tag === "" || it.tags.indexOf(tag) >= 0) return;
        root._replace(path, i => ({ tags: i.tags.concat([tag]) }));
        Quickshell.execDetached(["python3", root.script, "tag", path, "add", tag]);
    }
    function removeTag(path, tag) {
        const it = root.itemAt(path);
        if (!it) return;
        root._replace(path, i => ({ tags: i.tags.filter(t => t !== tag) }));
        Quickshell.execDetached(["python3", root.script, "tag", path, "remove", tag]);
    }
    // One more use of this wallpaper (feeds the "most used" sort).
    function noteApplied(path) {
        if (!root.itemAt(path)) return;
        root._replace(path, i => ({ applied: i.applied + 1, last: Math.floor(Date.now() / 1000) }));
        Quickshell.execDetached(["python3", root.script, "applied", path]);
    }

    // The picture the picker draws for an item: its thumbnail, or for a shader
    // wallpaper the preview that ships with it.
    function thumbOf(item) {
        if (!item) return "";
        if (item.type === "shader") {
            const name = item.name.replace(/\.ashura$/i, "");
            return Quickshell.shellPath(`assets/ashura/shaders/${name}.png`);
        }
        return item.thumb !== "" ? "file://" + item.thumb : "";
    }
}
