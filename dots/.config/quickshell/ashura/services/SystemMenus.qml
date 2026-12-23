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
        if (entered) root.refresh(path);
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
            else if (path === "apps-own.remove") madeProc.running = true;
            else if (path === "style.cursor" || path === "style.icons") themeProc.running = true;
        }
    }

    // ------------------------------------------------------------- your own lists
    // A menu entry with "rows": ["program", "args"] is a level filled by that
    // program. It prints a JSON list of { id, label, icon, verb, note,
    // run: [program, args], hold, keep }; "keep" runs it with the list open.
    property var provided: ({})
    readonly property var providers: Object.keys(SearchIndex.menu).filter(id => {
        const entry = SearchIndex.menu[id];
        return entry.rows && (!entry.needs || SearchIndex.programs[entry.needs]);
    })
    Instantiator {
        id: providerProcs
        model: root.providers
        delegate: Process {
            required property string modelData
            running: true
            command: SearchIndex.menu[modelData]?.rows ?? []
            stdout: StdioCollector {
                onStreamFinished: {
                    let rows = [];
                    try { rows = JSON.parse(text); } catch (e) { console.warn(`[SystemMenus] rows of ${modelData}:`, e); }
                    root.provided = Object.assign({}, root.provided, { [modelData]: rows });
                }
            }
        }
    }
    // One level, or with no argument every list.
    function refresh(path) {
        for (let i = 0; i < providerProcs.count; i++) {
            const proc = providerProcs.objectAt(i);
            if (proc && (path === undefined || proc.modelData === path)) proc.running = true;
        }
    }
    function providedRow(path, row) {
        const id = `row:${path}:${row.id}`;
        const state = root.outcome(id, row.note ?? "", row.verb ?? "", Translation.tr("working on it…"));
        return root.item(id, row.label, row.icon ?? "chevron_right", state.verb, () => {
            if (!row.run) return;
            if (row.keep) root.start(id, 'exec "$@"', row.run, "", () => root.refresh());
            else Quickshell.execDetached(row.run);
        }, { keep: row.keep || !row.run, hold: row.hold ?? false, group: state.note });
    }
    function providedRows(path) {
        if (root.provided[path] === undefined)
            return [root.item(`row:${path}:wait`, Translation.tr("Reading…"), "hourglass_empty", "", () => {}, { keep: true })];
        return root.provided[path].map(row => root.providedRow(path, row));
    }

    // ------------------------------------------------------------- jobs
    // A change that keeps the list open: its row says what is happening, and
    // afterwards how it went, so you can see it and try again.
    property var job: ({ id: "", state: "", why: "" })  // state: busy, ok, failed
    Process {
        id: jobProc
        property string ident
        property string input
        property var after
        environment: ({ LANG: "C", LC_ALL: "C" })
        stdinEnabled: true
        onStarted: { if (input) write(input + "\n"); input = ""; stdinEnabled = false; }
        stdout: StdioCollector { id: jobOut }
        onExited: code => {
            const last = jobOut.text.trim().split("\n").pop().replace(/^Error:\s*/, "");
            root.job = { id: jobProc.ident, state: code === 0 ? "ok" : "failed", why: code === 0 ? "" : last };
            if (jobProc.after) jobProc.after(code === 0);
            if (!GlobalStates.overviewOpen)
                Quickshell.execDetached(["notify-send", "-a", "Ashura", code === 0 ? Translation.tr("Done") : Translation.tr("That did not work"), last]);
        }
    }
    // script sees args as $1…; input, if any, arrives on stdin and nowhere else.
    function start(id, script, args, input, after) {
        if (jobProc.running) return;
        root.job = { id: id, state: "busy", why: "" };
        jobProc.ident = id;
        jobProc.input = input ?? "";
        jobProc.after = after ?? null;
        jobProc.command = ["bash", "-c", `{ ${script}; } 2>&1`, "ashura"].concat(args);
        jobProc.stdinEnabled = true;
        jobProc.running = true;
    }
    // A row's note and verb while its job runs and after it.
    function outcome(id, note, verb, doing) {
        if (root.job.id !== id) return { note: note, verb: verb };
        if (root.job.state === "busy") return { note: doing, verb: "" };
        if (root.job.state === "failed") return { note: Translation.tr("did not work: %1").arg(root.job.why), verb: Translation.tr("Try again") };
        return { note: note, verb: verb };
    }

    // ------------------------------------------------------------- Wi-Fi
    property var saved: []
    Process {
        id: savedProc
        running: true
        command: ["nmcli", "--escape", "no", "-g", "NAME", "connection", "show"]
        stdout: StdioCollector { onStreamFinished: root.saved = text.split("\n").filter(x => x) }
    }
    function refreshWifi() {
        savedProc.running = true;
        Network.refresh();
    }
    function connect(network) {
        const ssid = network.ssid;
        const id = `wifi.${ssid}`;
        const known = root.saved.indexOf(ssid) >= 0;
        if (!known && network.security.includes("802.1X"))
            SearchIndex.inTerminal(`nmcli --ask device wifi connect ${root.quote(ssid)}`);
        else if (!known && network.isSecure)
            LauncherSearch.openDetail(`wifipass:${ssid}`);
        else
            root.start(id, known ? 'nmcli --wait 30 connection up id "$1"' : 'nmcli --wait 30 device wifi connect "$1"', [ssid], "", () => root.refreshWifi());
    }
    // The typed password goes to nmcli on stdin, never on a command line.
    function connectWith(ssid, password) {
        if (password.length < 8) return;
        const known = root.saved.indexOf(ssid) >= 0;
        root.start(`wifi.${ssid}`, known
            ? 'IFS= read -r pw; printf "802-11-wireless-security.psk:%s\\n" "$pw" | nmcli --wait 30 connection up id "$1" passwd-file /dev/stdin'
            : 'nmcli --wait 30 --ask device wifi connect "$1" || { nmcli connection delete id "$1" >/dev/null 2>&1; false; }',
            [ssid], password, () => root.refreshWifi());
        LauncherSearch.menuUp(); // after the job starts, so the list opens on it
    }
    function passwordRows(ssid, typed) {
        return [root.item("wifipass.go", Translation.tr("Connect to %1").arg(ssid), "key",
            typed.length >= 8 ? Translation.tr("Connect") : "", () => root.connectWith(ssid, typed),
            { keep: true, group: typed.length >= 8 ? "" : Translation.tr("type the password, 8 letters or more") })];
    }
    function wifiRows() {
        const out = [];
        for (const n of Network.friendlyWifiNetworks) {
            const id = `wifi.${n.ssid}`;
            const known = root.saved.indexOf(n.ssid) >= 0;
            const note = [n.active ? Translation.tr("connected") : known ? Translation.tr("saved") : "",
                          n.isSecure ? "" : Translation.tr("open"), `${n.strength}%`].filter(x => x).join(" · ");
            const state = root.outcome(id, note, n.active ? Translation.tr("Hold to disconnect") : Translation.tr("Connect"), Translation.tr("connecting…"));
            out.push(root.item(id, n.ssid,
                n.strength > 67 ? "network_wifi" : n.strength > 33 ? "network_wifi_2_bar" : "network_wifi_1_bar",
                state.verb,
                n.active ? () => root.start(id, 'nmcli connection down id "$1"', [n.ssid], "", () => root.refreshWifi()) : () => root.connect(n),
                { words: ["wifi", "network"], keep: true, hold: n.active, checked: n.active ? true : null, group: state.note }));
            if (known && n.isSecure && root.job.id === id && root.job.state === "failed")
                out.push(root.item(`wifinew.${n.ssid}`, Translation.tr("Type a new password for %1").arg(n.ssid), "key", Translation.tr("Open"),
                    () => LauncherSearch.openDetail(`wifipass:${n.ssid}`), { keep: true }));
        }
        return out;
    }

    // ------------------------------------------------------------- Bluetooth
    function bluetoothRows() {
        const devices = Bluetooth.devices.values.filter(d => d.name && !/^([0-9A-F]{2}-){5}[0-9A-F]{2}$/i.test(d.name));
        return devices.sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || a.name.localeCompare(b.name)).map(d => {
            const id = `bt.${d.address}`;
            const note = [d.connected ? Translation.tr("connected") : d.paired ? Translation.tr("paired") : Translation.tr("nearby"),
                          d.batteryAvailable ? `${Math.round(d.battery * 100)}%` : ""].filter(x => x).join(" · ");
            const state = d.pairing ? { note: Translation.tr("pairing…"), verb: "" }
                : root.outcome(id, note, d.connected ? Translation.tr("Disconnect") : d.paired ? Translation.tr("Connect") : Translation.tr("Pair"),
                               d.connected ? Translation.tr("disconnecting…") : Translation.tr("connecting…"));
            return root.item(id, d.name, d.connected ? "bluetooth_connected" : "bluetooth", state.verb, () => {
                if (!d.paired && !d.connected) d.pair();
                else root.start(id, `bluetoothctl ${d.connected ? "disconnect" : "connect"} "$1" | tee /dev/stderr | grep -qi successful`, [d.address]);
            }, { words: ["bluetooth", "headphones"], keep: true, checked: d.connected ? true : null, group: state.note });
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
        return found.slice(0, 30).map(z => {
            const state = root.outcome(`zone.${z}`, z === root.zone ? Translation.tr("in use") : "", Translation.tr("Use"), Translation.tr("changing…"));
            return root.item(`zone.${z}`, z.replace(/_/g, " "), "schedule", state.verb,
                () => root.start(`zone.${z}`, 'timedatectl set-timezone "$1"', [z], "", ok => { if (ok) root.zone = z; }),
                { keep: true, checked: z === root.zone ? true : null, group: state.note });
        });
    }

    property var dns: ({ name: "", servers: "" })
    Process {
        id: dnsProc
        command: ["bash", "-c", 'c=$(nmcli --escape no -g TYPE,NAME connection show --active | grep -E "^[^:]*(wireless|ethernet)" | head -1 | cut -d: -f2-); echo "$c"; nmcli -g ipv4.dns connection show "$c"']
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
        return options.map(o => {
            const id = `dns.${o.key}`;
            const state = root.outcome(id, con, Translation.tr("Use"), Translation.tr("changing…"));
            return root.item(id, o.label, "dns", state.verb, () => root.start(id,
                'nmcli connection modify "$1" ipv4.dns "$2" ipv4.ignore-auto-dns "$3" && nmcli --wait 30 connection up id "$1"',
                [con, o.servers, o.servers ? "yes" : "no"], "", () => dnsProc.running = true),
                { keep: true, words: ["dns"], checked: root.dns.servers === o.servers ? true : null, group: state.note });
        });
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

    // ------------------------------------------------------------- your own apps
    readonly property string appScript: Quickshell.shellPath("scripts/ashura/app-maker")
    property var made: []
    Process {
        id: madeProc
        command: [root.appScript, "list"]
        stdout: StdioCollector { onStreamFinished: { try { root.made = JSON.parse(text); } catch (e) {} } }
    }
    function makeApp(kind, args) {
        Quickshell.execDetached(["bash", "-c",
            'if why=$("$0" "$@" 2>&1); then notify-send -a Ashura "Added" "$2 is in your apps"; else notify-send -a Ashura "Not added" "$why"; fi',
            root.appScript, kind].concat(args));
    }
    // "webapp chat chat.example.com", "tui btop", "tui logs journalctl -f"
    function appRow(query) {
        const words = query.trim().split(/\s+/);
        const kind = words.shift().toLowerCase() === "tui" ? "tui" : "web";
        if (kind === "web" && words.length >= 2) {
            const address = words.pop();
            const name = words.join(" ");
            return root.item("make.web", Translation.tr("Add web app %1").arg(name), "web", Translation.tr("Add"),
                () => root.makeApp("web", [name, address]), { group: address });
        }
        if (kind === "tui" && words.length >= 1) {
            const name = words[0];
            const command = words.length > 1 ? words.slice(1) : words;
            return root.item("make.tui", Translation.tr("Add terminal app %1").arg(name), "terminal", Translation.tr("Add"),
                () => root.makeApp("tui", [name].concat(command)), { group: command.join(" ") });
        }
        return root.item("make.hint", kind === "web" ? Translation.tr("webapp NAME ADDRESS") : Translation.tr("tui NAME COMMAND"),
            "edit", "", () => {}, { keep: true });
    }
    function madeRows() {
        if (root.made.length === 0) return [root.item("made.none", Translation.tr("Nothing added yet"), "apps", "", () => {}, { keep: true })];
        return root.made.map(a => root.item(`made.${a.id}`, a.name, a.kind === "web" ? "web" : "terminal", Translation.tr("Hold to remove"),
            () => { Quickshell.execDetached([root.appScript, "remove", a.id]); root.made = root.made.filter(x => x.id !== a.id); },
            { keep: true, hold: true, group: a.kind === "web" ? Translation.tr("web app") : Translation.tr("terminal app") }));
    }

    // ------------------------------------------------------------- files
    readonly property bool canShare: SearchIndex.programs["localsend"] === true
    function share(args) { Quickshell.execDetached([Quickshell.shellPath("scripts/ashura/share")].concat(args)); }
    function installShare() { LauncherSearch.openPackage("localsend-bin"); }
    function shareRow(id, label, args) {
        return root.item(id, label, "share", root.canShare ? Translation.tr("Send") : Translation.tr("Install LocalSend first"),
            () => root.canShare ? root.share(args) : root.installShare(), { keep: !root.canShare });
    }
    // Choosing a file when you do not remember where it is.
    Process {
        id: pickProc
        property bool sending
        stdout: StdioCollector {
            onStreamFinished: {
                const paths = text.split("\n").filter(p => p);
                if (paths.length === 0) return;
                if (pickProc.sending) { root.share(paths); return; }
                LauncherSearch.packageFrom = { path: "root", query: "" };
                SearchIndex.ipc(["search", "menu", `file:${paths[0]}`]);
            }
        }
    }
    function pickFile(sending) {
        if (sending && !root.canShare) { root.installShare(); return; }
        if (pickProc.running) return;
        pickProc.sending = sending;
        pickProc.command = [Quickshell.shellPath("scripts/ashura/pick-file"), "--title",
                            sending ? Translation.tr("Send with LocalSend") : Translation.tr("Choose a file to convert")]
            .concat(sending ? ["--multiple"] : []);
        pickProc.running = true;
    }
    function pickRow(sending) {
        return root.item(sending ? "pick.share" : "pick.convert",
            sending ? Translation.tr("Choose files to send…") : Translation.tr("Choose a file to convert…"), "folder_open",
            sending && !root.canShare ? Translation.tr("Install LocalSend first") : Translation.tr("Browse"),
            () => root.pickFile(sending), { keep: sending && !root.canShare });
    }
    function kindOf(path) {
        const ext = path.slice(path.lastIndexOf(".") + 1).toLowerCase();
        if (["mp4", "mkv", "webm", "mov", "avi"].includes(ext)) return "video";
        if (["png", "jpg", "jpeg", "webp", "avif", "bmp", "tif", "tiff"].includes(ext)) return "picture";
        if (["mp3", "flac", "wav", "ogg", "m4a", "opus"].includes(ext)) return "sound";
        return "";
    }
    // Everything you can do with one file.
    function fileRows(path) {
        const out = [
            root.item("file.open", Translation.tr("Open"), "open_in_new", Translation.tr("Open"), () => Quickshell.execDetached(["xdg-open", path])),
            root.item("file.folder", Translation.tr("Open its folder"), "folder_open", Translation.tr("Open"),
                () => Quickshell.execDetached(["xdg-open", path.slice(0, path.lastIndexOf("/")) || "/"])),
            root.shareRow("file.share", Translation.tr("Share with LocalSend"), [path]),
            root.item("file.copy", Translation.tr("Copy its path"), "content_copy", Translation.tr("Copy"), () => { Quickshell.clipboardText = path; })];
        const convert = (how, label, icon) => out.push(root.item(`convert.${how}`, label, icon, Translation.tr("Convert"),
            () => Quickshell.execDetached([Quickshell.shellPath("scripts/ashura/convert"), path, how])));
        const kind = root.kindOf(path);
        if (kind === "video") {
            convert("1080p", Translation.tr("MP4, 1080p"), "movie");
            convert("720p", Translation.tr("MP4, 720p (smaller)"), "movie");
            convert("gif", Translation.tr("GIF"), "gif_box");
            convert("mp3", Translation.tr("Only the sound, MP3"), "music_note");
        } else if (kind === "picture") {
            convert("jpg", "JPG", "image");
            convert("png", "PNG", "image");
            convert("webp", "WebP", "image");
            convert("half", Translation.tr("Half the size"), "photo_size_select_small");
        } else if (kind === "sound") {
            convert("mp3", "MP3", "music_note");
            convert("flac", "FLAC", "music_note");
        }
        return out;
    }

    // ------------------------------------------------------------- looks
    readonly property var palettes: [
        ["Nord", "#88c0d0"], ["Gruvbox", "#d79921"], ["Catppuccin", "#cba6f7"], ["Rosé Pine", "#c4a7e7"],
        ["Tokyo Night", "#7aa2f7"], ["Dracula", "#bd93f9"], ["Everforest", "#a7c080"], ["Kanagawa", "#7e9cd8"],
        ["Solarized", "#268bd2"], ["Monokai", "#f92672"]]
    readonly property var schemes: [
        ["auto", "Automatic"], ["scheme-tonal-spot", "Soft"], ["scheme-neutral", "Muted"], ["scheme-content", "True to the picture"],
        ["scheme-expressive", "Expressive"], ["scheme-vibrant", "Vibrant"], ["scheme-monochrome", "Black and white"]]
    function themeRows() {
        const colour = Config.options.appearance.palette.accentColor.toLowerCase();
        const script = Directories.wallpaperSwitchScriptPath;
        const out = [root.item("theme.wallpaper", Translation.tr("Follow the wallpaper"), "wallpaper", Translation.tr("Use"),
            () => Quickshell.execDetached([script, "--noswitch", "--color", "clear"]), { keep: true, checked: colour === "" ? true : null })];
        for (const [name, hex] of root.palettes)
            out.push(root.item(`theme.${name}`, name, "palette", Translation.tr("Use"),
                () => Quickshell.execDetached([script, "--noswitch", "--color", hex]),
                { keep: true, words: ["theme", "colour scheme"], checked: colour === hex ? true : null, group: hex }));
        for (const [type, name] of root.schemes.filter(x => x[0] !== "scheme-vibrant"))
            out.push(root.item(`scheme.${type}`, Translation.tr("Shades: %1").arg(Translation.tr(name)), "tonality", Translation.tr("Use"), () => {
                Config.options.appearance.palette.type = type;
                schemeLater.restart();
            }, { keep: true, checked: Config.options.appearance.palette.type === type ? true : null }));
        return out;
    }
    // The config is written a moment after it changes; the script reads the file.
    Timer { id: schemeLater; interval: 400; onTriggered: Quickshell.execDetached([Directories.wallpaperSwitchScriptPath, "--noswitch"]) }

    property var themes: ({ cursor: [], icons: [], cursorNow: "", iconsNow: "" })
    Process {
        id: themeProc
        command: ["bash", "-c", `for d in /usr/share/icons/* "$HOME"/.local/share/icons/* "$HOME"/.icons/*; do n=\${d##*/}; [ "$n" = default ] && continue
            [ -d "$d/cursors" ] && echo "cursor $n"; [ -f "$d/index.theme" ] && grep -q '^Directories=' "$d/index.theme" && [ "$n" != hicolor ] && echo "icons $n"; done
            echo "cursorNow $(gsettings get org.gnome.desktop.interface cursor-theme | tr -d "'")"
            echo "iconsNow $(gsettings get org.gnome.desktop.interface icon-theme | tr -d "'")"`]
        stdout: StdioCollector {
            onStreamFinished: {
                const found = { cursor: [], icons: [], cursorNow: "", iconsNow: "" };
                for (const line of text.split("\n")) {
                    const at = line.indexOf(" ");
                    const key = line.slice(0, at), name = line.slice(at + 1);
                    if (key === "cursor" || key === "icons") { if (!found[key].includes(name)) found[key].push(name); }
                    else if (key) found[key] = name;
                }
                root.themes = found;
            }
        }
    }
    function iconRows(kind) {
        const now = root.themes[`${kind}Now`];
        return root.themes[kind].sort().map(name => root.item(`${kind}.${name}`, name.replace(/[-_]/g, " "),
            kind === "cursor" ? "arrow_selector_tool" : "interests", Translation.tr("Use"), () => {
                if (kind === "cursor") Quickshell.execDetached([Quickshell.shellPath("scripts/ashura/cursor"), name]);
                else Quickshell.execDetached(["bash", "-c",
                    'gsettings set org.gnome.desktop.interface icon-theme "$1"; command -v kwriteconfig6 >/dev/null && kwriteconfig6 --file kdeglobals --group Icons --key Theme "$1"', "ashura", name]);
                root.themes = Object.assign({}, root.themes, { [`${kind}Now`]: name });
            }, { keep: true, checked: name === now ? true : null, group: kind === "icons" && name === now ? Translation.tr("new windows use it") : "" }));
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
        if (path.startsWith("wifipass:")) return root.passwordRows(path.slice(9), query);
        if (path.startsWith("file:")) return root.fileRows(path.slice(5));
        if (path === "apps-own.remove") return root.madeRows();
        if (SearchIndex.menu[path]?.rows) return root.providedRows(path);
        if (path === "style.theme") return root.themeRows();
        if (path === "style.cursor") return root.iconRows("cursor");
        if (path === "style.icons") return root.iconRows("icons");
        return null;
    }
    // These take the typed text themselves; the others are ranked like any list.
    function takesQuery(path) { return path === "set.timezone" || path === "packages.install" || path === "packages.remove" || path.startsWith("wifipass:"); }

    // Devices worth finding straight from search, by their own names.
    function globalRows() {
        return root.bluetoothRows().filter(r => r.checked || r.verb === Translation.tr("Connect"))
            .concat(root.soundRows(true), root.soundRows(false), root.wifiRows().filter(r => root.saved.indexOf(r.label) >= 0))
            .map(r => Object.assign(r, { boost: -60 }));
    }
}
