pragma Singleton

import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower

/*
 * Wallpaper playlists and schedules (after the idea of skwd-wall v2's, MIT).
 *
 * A playlist is either hand-picked wallpapers or a filter (folder, tag, kind,
 * favourites), played shuffled or in order, one every few minutes. A schedule
 * is a list of rules read from the top: the first one that fits the time, the
 * weekday and the power source wins, and plays a playlist, shows one wallpaper
 * or picks a random one. With no rule fitting, the playlist started by hand
 * plays, if there is one.
 *
 * Saved in ~/.config/ashura/playlists.json. Only the shell runs the clock
 * (start()); the Settings window just edits the file.
 */
Singleton {
    id: root

    readonly property string path: `${FileUtils.trimFileProtocol(Directories.home)}/.config/ashura/playlists.json`
    property alias playlists: data.playlists
    property alias rules: data.rules
    property alias active: data.active                  // the playlist started by hand, "" for none
    property alias scheduling: data.scheduling
    property bool loaded: false
    property bool engine: false

    FileView {
        path: root.path
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.loaded = true
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) { writeAdapter(); root.loaded = true; } }
        JsonAdapter {
            id: data
            property var playlists: []
            property var rules: []
            property string active: ""
            property bool scheduling: false
            property string lastKey: ""                 // what was playing, so a restart carries on
            property real lastChange: 0
        }
    }

    function newId() { return Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36); }
    function byId(id) { return root.playlists.find(p => p.id === id) ?? null; }

    // ---- editing (arrays are replaced, never changed in place, so the file is written)
    function create(name, extra) {
        const p = Object.assign({ id: root.newId(), name: name || Translation.tr("Playlist %1").arg(root.playlists.length + 1),
            kind: "manual", paths: [], folder: "", tag: "", type: "", favOnly: false, order: "shuffle", minutes: 30 }, extra ?? {});
        root.playlists = root.playlists.concat([p]);
        return p.id;
    }
    function update(id, patch) { root.playlists = root.playlists.map(p => p.id === id ? Object.assign({}, p, patch) : p); }
    function remove(id) {
        root.playlists = root.playlists.filter(p => p.id !== id);
        root.rules = root.rules.filter(r => !(r.action === "playlist" && r.target === id));
        if (root.active === id) root.active = "";
    }
    function contains(id, wall) { return root.byId(id)?.paths.indexOf(wall) >= 0; }
    function toggleIn(id, wall) {
        const p = root.byId(id);
        if (!p) return;
        root.update(id, { paths: p.paths.indexOf(wall) >= 0 ? p.paths.filter(x => x !== wall) : p.paths.concat([wall]) });
    }
    function addRule() {
        root.rules = root.rules.concat([{ id: root.newId(), on: true, from: "18:00", to: "06:00", days: [], power: "any",
            action: "random", target: "" }]);
    }
    function updateRule(id, patch) { root.rules = root.rules.map(r => r.id === id ? Object.assign({}, r, patch) : r); }
    function removeRule(id) { root.rules = root.rules.filter(r => r.id !== id); }
    function moveRule(id, by) {
        const list = root.rules.slice(), i = list.findIndex(r => r.id === id), j = i + by;
        if (i < 0 || j < 0 || j >= list.length) return;
        [list[i], list[j]] = [list[j], list[i]];
        root.rules = list;
    }

    // ---- what a playlist holds, now
    function walls(p) {
        if (!p) return [];
        let out;
        if (p.kind === "manual") out = p.paths.filter(x => WallIndex.byPath[x] !== undefined);
        else out = WallIndex.items.filter(i => (p.type === "" || i.type === p.type)
            && (p.folder === "" || i.folder.toLowerCase() === p.folder.toLowerCase())
            && (p.tag === "" || i.tags.indexOf(p.tag.toLowerCase()) >= 0)
            && (!p.favOnly || i.fav)).map(i => i.path);
        return WorkSafety.visible(out);
    }

    // ---- which rule fits
    function minutesOf(text) {
        const m = /^\s*(\d{1,2}):(\d{2})\s*$/.exec(text ?? "");
        return m && +m[1] < 24 && +m[2] < 60 ? +m[1] * 60 + +m[2] : -1;
    }
    function fits(rule, now, onBattery) {
        if (!rule.on) return false;
        if (rule.power === "battery" && !onBattery) return false;
        if (rule.power === "plugged" && onBattery) return false;
        const a = root.minutesOf(rule.from), b = root.minutesOf(rule.to), t = now.getHours() * 60 + now.getMinutes();
        if (a < 0 || b < 0) return false;
        let day = now.getDay();
        if (a < b) { if (t < a || t >= b) return false; }
        else if (a > b) {                                  // over midnight: the early hours belong to the day before
            if (t >= b && t < a) return false;
            if (t < b) day = (day + 6) % 7;
        }
        return rule.days.length === 0 || rule.days.indexOf(day) >= 0;
    }
    function currentRule() {
        if (!root.scheduling) return null;
        const now = new Date();
        return root.rules.find(r => root.fits(r, now, UPower.onBattery)) ?? null;
    }

    // ---- the clock
    function start() { root.engine = true; }
    function play(id) { root.active = id; data.lastKey = ""; root.tick(); }
    function stop() { root.active = ""; data.lastKey = ""; }

    function next(p) {
        const list = root.walls(p), current = Config.options.background.wallpaperPath;
        if (list.length === 0) return false;
        let pick;
        if (p.order === "sequence") pick = list[(list.indexOf(current) + 1) % list.length];
        else {
            const others = list.filter(x => x !== current);
            pick = others.length > 0 ? others[Math.floor(Math.random() * others.length)] : list[0];
        }
        if (pick !== current) AshuraWallpapers.apply(pick);
        return true;
    }

    function tick() {
        if (!root.engine || !root.loaded || GlobalStates.screenLocked) return;
        const rule = root.currentRule();
        const action = rule ? rule.action : (root.active !== "" ? "playlist" : "");
        if (action === "") { if (data.lastKey !== "") data.lastKey = ""; return; }
        const target = rule ? rule.target : root.active;
        const key = `${rule ? rule.id : "hand"}:${action}:${target}`;
        const fresh = key !== data.lastKey;
        const playlist = action === "playlist" ? root.byId(target) : null;
        if (!fresh && !(playlist && Date.now() - data.lastChange >= Math.max(1, playlist.minutes) * 60000)) return;
        if (WallIndex.items.length === 0) { WallIndex.scan(); return; }      // try again when the list is in
        if (action === "wallpaper") {
            if (target !== "" && target !== Config.options.background.wallpaperPath) AshuraWallpapers.apply(target);
        } else if (action === "random") AshuraWallpapers.random("");
        else if (!root.next(playlist)) return;
        data.lastKey = key;
        data.lastChange = Date.now();
    }

    Timer { running: root.engine && (root.scheduling || root.active !== ""); interval: 15000; repeat: true; triggeredOnStart: true; onTriggered: root.tick() }
    onRulesChanged: Qt.callLater(root.tick)
    onSchedulingChanged: Qt.callLater(root.tick)
    Connections { target: UPower; function onOnBatteryChanged() { Qt.callLater(root.tick); } }
    Connections { target: GlobalStates; function onScreenLockedChanged() { Qt.callLater(root.tick); } }
    // the list of wallpapers came in after a tick asked for it
    Connections { target: WallIndex; enabled: root.engine && data.lastKey === ""; function onItemsChanged() { Qt.callLater(root.tick); } }
    // a wallpaper picked by hand gets its full time before the playlist moves on
    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() { if (root.engine && data.lastKey !== "") data.lastChange = Date.now(); }
    }

    IpcHandler {
        target: "ashuraPlaylists"
        function state(): string {
            return JSON.stringify({ playlists: root.playlists.map(p => ({ id: p.id, name: p.name, count: root.walls(p).length, minutes: p.minutes })),
                active: root.active, scheduling: root.scheduling, rule: root.currentRule()?.id ?? "", lastKey: data.lastKey });
        }
        function next(): void { const r = root.currentRule(); root.next(root.byId(r?.action === "playlist" ? r.target : root.active)); }
        function play(name: string): void { const p = root.playlists.find(x => x.name === name); if (p) root.play(p.id); }
        function stop(): void { root.stop(); }
    }
}
