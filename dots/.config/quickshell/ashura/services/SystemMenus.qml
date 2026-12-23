pragma Singleton
pragma ComponentBehavior: Bound

import qs
import qs.services
import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth

/*
 * Ashura: the menu levels whose rows come from the machine: Wi-Fi networks,
 * Bluetooth devices, sound devices, default apps, timezone, DNS, packages,
 * agents and reminders. rows() is read inside search's result binding, so a
 * list updates as the thing it shows changes.
 *
 * Anything that changes the system says so in the row's verb, and packages are
 * installed and removed in a terminal where you see and confirm it.
 */
Singleton {
    id: root

    function quote(text) { return "'" + StringUtils.shellSingleQuoteEscape(text) + "'"; }
    // Run a script whose arguments are never read as shell text; say how it went.
    function say(script, args, done, failed) {
        Quickshell.execDetached(["env", `ASHURA_DONE=${done}`, `ASHURA_FAILED=${failed}`, "bash", "-c",
            `if ${script} >/dev/null 2>&1; then notify-send -a Ashura "$ASHURA_DONE"; else notify-send -a Ashura "$ASHURA_FAILED"; fi`,
            "ashura"].concat(args));
    }

    function item(id, label, icon, verb, run, extra) {
        return Object.assign({ id: id, label: label, icon: icon, verb: verb, run: run, dynamic: true, words: [], group: "" }, extra ?? {});
    }

    // ------------------------------------------------------------- loading
    property string level: ""
    // Called when the menu level or the typed text changes.
    function load(path, query) {
        const entered = path !== root.level;
        root.level = path;
        const adapter = Bluetooth.defaultAdapter;
        if (entered && adapter && adapter.enabled) adapter.discovering = path === "set.bluetooth";
        if (entered) {
            if (path === "set.wifi") { Network.rescanWifi(); savedProc.running = true; }
            else if (path === "set.timezone") zoneProc.running = true;
            else if (path === "set.dns") dnsProc.running = true;
            else if (path.startsWith("set.defaults.")) defaultProc.running = true;
            else if (path === "packages.remove") installedProc.running = true;
            else if (path.startsWith("package:")) { root.details = ({}); infoProc.running = false; infoProc.command = [root.pkgScript, "--info", path.slice(8)]; infoProc.running = true; }
            else if (path === "find.reminders") agenda.reload();
        }
    }

    // ------------------------------------------------------------- Wi-Fi
    property var saved: []
    Process {
        id: savedProc
        running: true
        command: ["nmcli", "-g", "NAME", "connection", "show"]
        stdout: StdioCollector { onStreamFinished: root.saved = text.split("\n").filter(x => x) }
    }
    function connect(network) {
        const ssid = network.ssid;
        if (root.saved.indexOf(ssid) >= 0)
            root.say('nmcli connection up id "$1"', [ssid], Translation.tr("Connected to %1").arg(ssid), Translation.tr("Could not connect to %1").arg(ssid));
        else if (network.isSecure)
            SearchIndex.inTerminal(`nmcli --ask device wifi connect ${root.quote(ssid)}`);
        else
            root.say('nmcli device wifi connect "$1"', [ssid], Translation.tr("Connected to %1").arg(ssid), Translation.tr("Could not connect to %1").arg(ssid));
    }
    function wifiRows() {
        return Network.friendlyWifiNetworks.map(n => root.item(`wifi.${n.ssid}`, n.ssid,
            n.strength > 67 ? "network_wifi" : n.strength > 33 ? "network_wifi_2_bar" : "network_wifi_1_bar",
            n.active ? Translation.tr("Hold to disconnect") : Translation.tr("Connect"),
            n.active ? () => Network.disconnectWifiNetwork() : () => root.connect(n),
            {
                words: ["wifi", "network"], hold: n.active, checked: n.active ? true : null,
                group: [n.active ? Translation.tr("connected") : root.saved.indexOf(n.ssid) >= 0 ? Translation.tr("saved") : "",
                        n.isSecure ? "" : Translation.tr("open"), `${n.strength}%`].filter(x => x).join(" · ")
            }));
    }

    // ------------------------------------------------------------- Bluetooth
    function bluetoothRows() {
        const devices = Bluetooth.devices.values.filter(d => d.name && !/^([0-9A-F]{2}-){5}[0-9A-F]{2}$/i.test(d.name));
        return devices.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name)).map(d => {
            const verb = d.connected ? Translation.tr("Disconnect") : d.paired ? Translation.tr("Connect") : Translation.tr("Pair");
            return root.item(`bt.${d.address}`, d.name, d.connected ? "bluetooth_connected" : "bluetooth", verb,
                () => { if (d.connected) d.disconnect(); else if (d.paired) d.connect(); else d.pair(); },
                {
                    words: ["bluetooth", "headphones"], keep: true, checked: d.connected ? true : null,
                    group: [d.connected ? Translation.tr("connected") : d.paired ? Translation.tr("paired") : Translation.tr("nearby"),
                            d.batteryAvailable ? `${Math.round(d.battery * 100)}%` : ""].filter(x => x).join(" · ")
                });
        });
    }

    // ------------------------------------------------------------- sound
    function soundRows(output) {
        const current = output ? Audio.sink : Audio.source;
        return (output ? Audio.outputDevices : Audio.inputDevices).map(node => root.item(
            `${output ? "sink" : "source"}.${node.name}`, Audio.friendlyDeviceName(node), output ? "speaker" : "mic",
            Translation.tr("Use"), () => output ? Audio.setDefaultSink(node) : Audio.setDefaultSource(node),
            {
                words: output ? ["output", "speaker", "sound"] : ["input", "microphone"], keep: true,
                checked: node.id === current?.id ? true : null,
                group: node.id === current?.id ? Translation.tr("in use") : output ? Translation.tr("Sound output") : Translation.tr("Microphone")
            }));
    }

    // ------------------------------------------------------------- default apps
    property var defaults: ({})  // browser, editor, files -> desktop file
    Process {
        id: defaultProc
        command: ["bash", "-c", 'echo "browser $(xdg-settings get default-web-browser)"; echo "editor $(xdg-mime query default text/plain)"; echo "files $(xdg-mime query default inode/directory)"']
        stdout: StdioCollector {
            onStreamFinished: {
                const found = {};
                for (const line of text.split("\n")) { const [k, v] = line.split(" "); if (v) found[k] = v; }
                root.defaults = found;
            }
        }
    }
    function defaultRows(kind) {
        const category = { browser: "WebBrowser", editor: "TextEditor", files: "FileManager", terminal: "TerminalEmulator" }[kind];
        const apps = AppSearch.list.filter(a => (a.categories ?? []).indexOf(category) >= 0 || (kind === "editor" && (a.categories ?? []).indexOf("IDE") >= 0))
            .filter(a => kind !== "terminal" || SearchIndex.hiddenIds.indexOf(`app:${a.id}`) < 0);
        return apps.map(app => {
            const file = app.id.endsWith(".desktop") ? app.id : `${app.id}.desktop`;
            const command = (app.command?.[0] ?? "").split("/").pop();
            const chosen = kind === "terminal" ? Config.options.apps.terminal.split(" ")[0] === command : root.defaults[kind] === file;
            const done = Translation.tr("%1 is now the default").arg(app.name);
            const failed = Translation.tr("Could not change the default");
            return root.item(`default.${kind}.${app.id}`, app.name, app.icon, Translation.tr("Make default"), () => {
                if (kind === "terminal") Config.options.apps.terminal = command;
                else if (kind === "browser") root.say('xdg-settings set default-web-browser "$1"', [file], done, failed);
                else root.say('xdg-mime default "$1" "$2"', [file, kind === "editor" ? "text/plain" : "inode/directory"], done, failed);
                root.defaults = Object.assign({}, root.defaults, { [kind]: file });
            }, { keep: true, system: true, checked: chosen ? true : null, group: chosen ? Translation.tr("default") : "" });
        });
    }

    // ------------------------------------------------------------- timezone, DNS
    property var zones: []
    property string zone: ""
    Process {
        id: zoneProc
        command: ["bash", "-c", "timedatectl show -p Timezone --value; timedatectl list-timezones"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n").filter(x => x);
                root.zone = lines.shift() ?? "";
                root.zones = lines;
            }
        }
    }
    function zoneRows(query) {
        const q = query.trim().toLowerCase().replace(/ /g, "_");
        const found = q ? root.zones.filter(z => z.toLowerCase().includes(q)) : [root.zone].concat(root.zones.filter(z => z !== root.zone));
        return found.slice(0, 30).map(z => root.item(`zone.${z}`, z.replace(/_/g, " "), "schedule", Translation.tr("Use"),
            () => root.say('timedatectl set-timezone "$1"', [z], Translation.tr("Timezone is now %1").arg(z), Translation.tr("Timezone not changed")),
            { checked: z === root.zone ? true : null, group: z === root.zone ? Translation.tr("in use") : "" }));
    }

    property var dns: ({ name: "", servers: "" })
    Process {
        id: dnsProc
        command: ["bash", "-c", 'c=$(nmcli -g NAME,TYPE connection show --active | grep -E "wireless|ethernet" | head -1 | cut -d: -f1); echo "$c"; nmcli -g ipv4.dns connection show "$c"']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.dns = { name: lines[0] ?? "", servers: (lines[1] ?? "").trim() };
            }
        }
    }
    function dnsRows() {
        const con = root.dns.name;
        if (!con) return [];
        const options = [
            { key: "auto", label: Translation.tr("From the network (automatic)"), servers: "" },
            { key: "cloudflare", label: "Cloudflare 1.1.1.1", servers: "1.1.1.1,1.0.0.1" },
            { key: "google", label: "Google 8.8.8.8", servers: "8.8.8.8,8.8.4.4" },
            { key: "quad9", label: "Quad9 9.9.9.9", servers: "9.9.9.9,149.112.112.112" }];
        return options.map(o => root.item(`dns.${o.key}`, o.label, "dns", Translation.tr("Use"), () => {
            root.say('nmcli connection modify "$1" ipv4.dns "$2" ipv4.ignore-auto-dns "$3" && nmcli connection up id "$1"',
                [con, o.servers, o.servers ? "yes" : "no"], Translation.tr("DNS changed"), Translation.tr("DNS not changed"));
            root.dns = { name: con, servers: o.servers };
        }, { keep: true, words: ["dns"], checked: root.dns.servers === o.servers ? true : null, group: con }));
    }

    // ------------------------------------------------------------- packages
    readonly property string pkgScript: Quickshell.shellPath("scripts/ashura/pkg-search")
    readonly property string helper: SearchIndex.programs["yay"] ? "yay" : SearchIndex.programs["paru"] ? "paru" : "sudo pacman"

    property var found: []
    property string foundFor: ""
    property string wanted: ""
    function findPackages(query) {
        const q = query.trim();
        if (q === root.wanted) return;
        root.wanted = q;
        if (q.length >= 2) pkgDebounce.restart();
    }
    Timer {
        id: pkgDebounce
        interval: 350
        onTriggered: {
            if (pkgProc.running) { pkgDebounce.restart(); return; }
            pkgProc.query = root.wanted;
            pkgProc.command = [root.pkgScript].concat(root.wanted.split(/\s+/));
            pkgProc.running = true;
        }
    }
    Process {
        id: pkgProc
        property string query
        stdout: StdioCollector {
            onStreamFinished: {
                if (pkgProc.query !== root.wanted) return;
                try { root.found = JSON.parse(text); root.foundFor = pkgProc.query; } catch (e) {}
            }
        }
    }
    function packageRow(p) {
        return root.item(`package.${p.name}`, p.name, p.installed ? "package_2" : "download", Translation.tr("Details"),
            () => LauncherSearch.openPackage(p.name),
            {
                keep: true, folder: true, about: p.about, checked: null,
                group: [p.repo, p.version, p.installed && p.repo !== "installed" ? Translation.tr("installed") : "",
                        p.size ?? "", p.votes ? Translation.tr("%1 votes").arg(p.votes) : ""].filter(x => x).join(" · ")
            });
    }
    function searchRows(query) {
        const q = query.trim();
        if (q.length < 2) return [root.item("package.hint", Translation.tr("Type a package name"), "search", "", () => {}, { keep: true })];
        if (root.foundFor !== q) return [root.item("package.wait", Translation.tr("Looking in the repos and the AUR…"), "hourglass_empty", "", () => {}, { keep: true })];
        if (root.found.length === 0) return [root.item("package.none", Translation.tr("No package matches"), "search_off", "", () => {}, { keep: true })];
        return root.found.map(p => root.packageRow(p));
    }

    property var installedList: []
    Process {
        id: installedProc
        command: [root.pkgScript, "--installed"]
        stdout: StdioCollector { onStreamFinished: { try { root.installedList = JSON.parse(text); } catch (e) {} } }
    }
    function installedRows(query) {
        const q = query.trim().toLowerCase();
        const match = root.installedList.filter(p => !q || `${p.name} ${p.about}`.toLowerCase().includes(q));
        match.sort((a, b) => (b.name.startsWith(q) - a.name.startsWith(q)) || a.name.localeCompare(b.name));
        return match.slice(0, 40).map(p => root.packageRow(p));
    }

    property var details: ({})
    Process {
        id: infoProc
        stdout: StdioCollector { onStreamFinished: { try { root.details = JSON.parse(text); } catch (e) {} } }
    }
    function packageRows(name) {
        const d = root.details;
        if (!d.Name) return [root.item("package.wait", infoProc.running ? Translation.tr("Reading %1…").arg(name) : Translation.tr("Nothing known about %1").arg(name),
            "hourglass_empty", "", () => {}, { keep: true })];
        const safe = /^[\w@.+-]+$/.test(name) && !name.startsWith("-");
        const out = [];
        const run = command => () => SearchIndex.inTerminal(`${command} -- ${root.quote(name)}`);
        if (safe && d.Installed)
            out.push(root.item("pkg.remove", Translation.tr("Remove %1").arg(name), "delete", Translation.tr("Open in terminal"), run(`${root.helper} -Rns`)));
        if (safe)
            out.push(root.item("pkg.install", d.Installed ? Translation.tr("Reinstall or update %1").arg(name) : Translation.tr("Install %1").arg(name),
                "download", Translation.tr("Open in terminal"), run(`${root.helper} -S`)));
        const web = d.Repository === "aur" || !d.Repository ? `https://aur.archlinux.org/packages/${encodeURIComponent(name)}`
            : `https://archlinux.org/packages/${d.Repository}/${d.Architecture}/${encodeURIComponent(name)}/`;
        out.push(root.item("pkg.web", Translation.tr("Open its web page"), "open_in_new", Translation.tr("Open"), () => SearchIndex.openUrl(web)));
        const fact = (key, label, icon) => {
            const value = d[key];
            if (!value || value === "None") return;
            out.push(root.item(`pkg.${key}`, String(value), icon, Translation.tr("Copy"), () => { Quickshell.clipboardText = String(value); }, { keep: true, group: label }));
        };
        fact("Description", Translation.tr("About"), "info");
        fact("Version", Translation.tr("Version"), "tag");
        fact("Installed", Translation.tr("Installed version"), "check_circle");
        fact("Repository", Translation.tr("From"), "database");
        fact("Installed Size", Translation.tr("Size"), "hard_drive");
        fact("Download Size", Translation.tr("Download"), "cloud_download");
        fact("Depends On", Translation.tr("Needs"), "account_tree");
        fact("Required By", Translation.tr("Needed by"), "link");
        fact("URL", Translation.tr("Project"), "link");
        fact("Maintainer", Translation.tr("Maintainer"), "person");
        fact("Votes", Translation.tr("Votes"), "thumb_up");
        fact("Out-of-date", Translation.tr("Flagged out of date"), "warning");
        return out;
    }

    // ------------------------------------------------------------- agents
    function agentRows() {
        const out = [];
        for (const a of Agents.installed) {
            out.push(root.item(`agent.${a.id}`, a.label, "smart_toy", Translation.tr("Open"), () => Agents.open(a),
                { words: [a.id, a.command], group: a.ask ? Translation.tr("type \"%1 …\" to ask").arg(a.id) : "" }));
            if (a.resume)
                out.push(root.item(`agent.${a.id}.resume`, Translation.tr("Resume %1").arg(a.label), "history", Translation.tr("Open"), () => Agents.resume(a),
                    { words: [`${a.id} resume`, "continue session"] }));
        }
        return out;
    }

    // ------------------------------------------------------------- reminders
    property var reminders: []
    FileView {
        id: agenda
        path: `${Directories.shellConfig}/agenda.json`
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: { try { root.reminders = JSON.parse(text()).items.filter(i => !i.done); } catch (e) { root.reminders = []; } }
    }
    function reminderRows() {
        const list = root.reminders.slice().sort((a, b) => `${a.date} ${a.time ?? ""}`.localeCompare(`${b.date} ${b.time ?? ""}`));
        if (list.length === 0) return [root.item("reminder.none", Translation.tr("Nothing coming up. Try \"remind friday call home\""), "event_available", "", () => {}, { keep: true })];
        return list.map(i => root.item(`reminder.${i.id}`, i.title, "event", Translation.tr("Mark done"),
            () => Quickshell.execDetached([Quickshell.shellPath("scripts/ashura/ashura-agenda"), "done", i.id]),
            { keep: true, group: [i.date, i.time].filter(x => x).join(" ") }));
    }

    // ------------------------------------------------------------- asking
    // Rows for a level, or null when the level is an ordinary one.
    function rows(path, query) {
        if (path === "set.wifi") return root.wifiRows();
        if (path === "set.bluetooth") return root.bluetoothRows();
        if (path === "set.output") return root.soundRows(true);
        if (path === "set.input") return root.soundRows(false);
        if (path.startsWith("set.defaults.")) return root.defaultRows(path.slice(13));
        if (path === "set.timezone") return root.zoneRows(query);
        if (path === "set.dns") return root.dnsRows();
        if (path === "packages.install") return root.searchRows(query);
        if (path === "packages.remove") return root.installedRows(query);
        if (path.startsWith("package:")) return root.packageRows(path.slice(8));
        if (path === "agents") return root.agentRows();
        if (path === "find.reminders") return root.reminderRows();
        return null;
    }
    // These take the typed text themselves; the others are ranked like any list.
    function takesQuery(path) { return path === "set.timezone" || path === "packages.install" || path === "packages.remove"; }

    // Devices worth finding straight from search, by their own names.
    function globalRows() {
        return root.bluetoothRows().filter(r => r.checked || r.verb === Translation.tr("Connect"))
            .concat(root.soundRows(true), root.soundRows(false), root.wifiRows().filter(r => root.saved.indexOf(r.label) >= 0))
            .map(r => Object.assign(r, { boost: -60 }));
    }
}
