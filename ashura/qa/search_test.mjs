// Ashura search ranking: type a word, the right thing comes first.
//   node ashura/qa/search_test.mjs
// Runs the shell's own ranking (services/search) over the shipped menu entries
// and a list of apps like the ones on a normal desktop.
import { readFileSync } from "node:fs";

const shell = new URL("../../dots/.config/quickshell/ashura/", import.meta.url);
const read = p => readFileSync(new URL(p, shell), "utf8");
const lib = (p, names) => new Function(read(p).replace(/^\.pragma library$/m, "") + `\nreturn {${names}};`)();
const { normalize, prepare, rank, isMath, parseValue } = lib("services/search/rank.js", "normalize, prepare, rank, isMath, parseValue");
const { wordsFor } = lib("services/search/apps.js", "wordsFor");
const menu = JSON.parse(read("assets/ashura/menu.json"));
const appData = JSON.parse(read("assets/ashura/app-words.json"));

const APPS = {
    kitty: "kitty", firefox: "Firefox", "dev.noctalia.luciole": "Luciole", "org.gnome.Nautilus": "Files",
    code: "Visual Studio Code", vesktop: "Vesktop", "spotify-launcher": "Spotify (Launcher)", steam: "Steam",
    "com.obsproject.Studio": "OBS Studio", vlc: "VLC media player", mpv: "mpv Media Player",
    "libreoffice-writer": "LibreOffice Writer", "libreoffice-calc": "LibreOffice Calc",
    "libreoffice-impress": "LibreOffice Impress", "libreoffice-draw": "LibreOffice Draw",
    "org.darktable.darktable": "Darktable", viewnior: "Viewnior", btop: "btop++", "pavucontrol-qt": "PulseAudio Volume Control",
    "blueman-manager": "Bluetooth Manager", "nm-connection-editor": "Advanced Network Configuration",
    "virt-manager": "Virtual Machine Manager", "org.gnome.FileRoller": "File Roller", "org.openrgb.OpenRGB": "OpenRGB",
    "re.fossplant.songrec": "SongRec", "org.neovim.nvim": "Neovim", "nvidia-settings": "NVIDIA X Server Settings",
    "xfce-display-settings": "Display", "rofi-theme-selector": "Rofi Theme Selector", rofi: "Rofi", foot: "Foot",
    lstopo: "Hardware Locality lstopo", "xfce4-terminal-emulator": "Terminal Emulator",
};
const DEFAULTS = ["kitty", "firefox", "dev.noctalia.luciole", "code"];

const entries = [];
for (const [id, e] of Object.entries(menu))
    entries.push(prepare({ id, label: e.label, words: e.words ?? [], group: menu[id.split(".")[0]]?.label, boost: e.boost ?? (e.action ? 10 : 0) }));
for (const [id, name] of Object.entries(APPS))
    if (!appData.hidden.includes(id))
        entries.push(prepare({ id: `app:${id}`, label: name, words: wordsFor(id, appData.words), group: "Apps",
                               boost: DEFAULTS.includes(id) ? 80 : 0 }));

const CASES = `
keys = find.keys
keybinds = find.keys
keybind = find.keys
key binds = find.keys
shortcuts = find.keys
hotkeys = find.keys
cheat = find.keys
cheatsheet = find.keys
help = find.keys
lens = capture.lens
google lens = capture.lens
wallpap = style.wallpaper
wallpaper = style.wallpaper
brightness = set.brightness
theme = style.theme
nord = style.theme
cursor = style.cursor
icon theme = style.icons
qr = capture.qr
scan code = capture.qr
scan = capture.ocr capture.qr
share = share
localsend = share share.receive
convert = share.convert
transcode = share.convert
sync ashura = system.sync
update ashura = system.sync
backup = system.backup
wallpaper backup = system.backup
speedtest = system.speedtest system.speedtest.net
internet speed = system.speedtest.net
webapp = apps-own apps-own.web
tui = apps-own apps-own.tui
wif = set.wifi
change wifi = set.wifi
headphones = set.bluetooth set.output
uninstall = packages.remove
default browser = set.defaults.browser
bright = set.brightness toggle.light style.light
volume = set.volume
google = capture.lens
image search = capture.lens
reverse image = capture.lens
ocr = capture.ocr
copy text = capture.ocr
text from screen = capture.ocr
text recognition = capture.ocr
extract text = capture.ocr
record = capture.record
reco = capture.record
rec = capture.record
screen record = capture.record
screencast = capture.record
record sound = capture.record-sound
record with sound = capture.record-sound
record full = capture.record-full
record whole screen = capture.record-full
stop rec = capture.record-stop
stop recording = capture.record-stop
screenshot = capture.screenshot
screen shot = capture.screenshot
snip = capture.screenshot
ss = capture.screenshot
full screenshot = capture.screen
color picker = capture.color
colour pick = capture.color
eyedropper = capture.color
hex = capture.color
shazam = capture.song app:re.fossplant.songrec
song = capture.song app:re.fossplant.songrec
clipboard = find.clipboard
clip = find.clipboard
paste = find.clipboard
emoji = find.emoji
smiley = find.emoji
wallpaper = style.wallpaper
wall = style.wallpaper
random wall = style.random
light = style.light
light mode = style.light
dark = style.dark
dark mode = style.dark
accent = style.accent
login theme = style.login
sddm = style.login
island = style.bar.island
pills = style.bar.outline
night = toggle.nightlight
night light = toggle.nightlight
blue light = toggle.nightlight
caffeine = toggle.awake
keep awake = toggle.awake
dnd = toggle.dnd
do not disturb = toggle.dnd
silent = toggle.dnd
autohide = toggle.barhide
blur = toggle.glass
cava = toggle.visualizer
visualizer = toggle.visualizer
lyrics = toggle.lyrics
clock = toggle.clock
keyboard = toggle.osk
wifi = set.wifi
wi-fi = set.wifi
bluetooth = set.bluetooth
mute = toggle.mute
mute mic = toggle.mic
pause = music.play
play = music.play
next song = music.next
skip = music.next
previous = music.previous
player = music.player
settings = set.settings
preferences = set.settings
vpn = set.wifi.advanced
pair device = set.bluetooth
mixer = set.audio
task manager = set.tasks
performance mode = set.power.performance
battery saver = set.power.saver
notifications = panels.right
quick settings = panels.right
translate = panels.translator
calendar = panels.dashboard
temperature = panels.performance
claude = panels.agents
usage = panels.agents
lock = system.lock
sleep = system.suspend
suspend = system.suspend
logout = system.logout
log out = system.logout
reboot = system.reboot
restart = system.reboot
shutdown = system.poweroff
shut down = system.poweroff
power off = system.poweroff
bios = system.firmware
update = system.update
reload = system.reload
terminal = app:kitty
term = app:kitty
console = app:kitty
shell = app:kitty
command line = app:kitty
kitty = app:kitty
browser = app:firefox
internet = app:firefox
fire = app:firefox
files = app:dev.noctalia.luciole
file manager = app:dev.noctalia.luciole
explorer = app:dev.noctalia.luciole
folders = app:dev.noctalia.luciole
vscode = app:code
vs code = app:code
editor = app:code
code = app:code
vsc = app:code
discord = app:vesktop
ves = app:vesktop
spotify = app:spotify-launcher
spot = app:spotify-launcher
steam = app:steam
games = app:steam
obs = app:com.obsproject.Studio
word = app:libreoffice-writer
excel = app:libreoffice-calc
spreadsheet = app:libreoffice-calc
ppt = app:libreoffice-impress
powerpoint = app:libreoffice-impress
presentation = app:libreoffice-impress
photoshop = !
lightroom = app:org.darktable.darktable
image viewer = app:viewnior
htop = app:btop
zip = app:org.gnome.FileRoller
unzip = app:org.gnome.FileRoller
rgb = app:org.openrgb.OpenRGB
virtual machine = app:virt-manager
vim = app:org.neovim.nvim
monitor = app:xfce-display-settings
frefox = app:firefox
fierfox = app:firefox
screnshot = capture.screenshot
recrod = capture.record
clipbaord = find.clipboard
seetings = set.settings
RECORD = capture.record
  lens   = capture.lens
qqqqqq = !
zxcvbn = !
asdfgh = !
`;

let failed = 0, total = 0;
const top = q => rank(q, entries, null, 8);
for (const line of CASES.split("\n")) {
    if (!line.includes("=")) continue;
    const at = line.lastIndexOf("=");
    const q = line.slice(0, at), want = line.slice(at + 1).trim();
    const got = top(q)[0]?.id ?? "!";
    total++;
    if (!want.split(" ").includes(got)) { failed++; console.log(`FAIL ${JSON.stringify(q.trim())}: want ${want}, got ${top(q).slice(0, 4).map(e => e.id).join(", ") || "!"}`); }
}

const check = (name, ok) => { total++; if (!ok) { failed++; console.log(`FAIL ${name}`); } };
// No junk: what the old search did with these words.
check("reco finds no Rofi", !top("reco").some(e => e.id.includes("rofi")));
check("d is not led by a hidden app", !["app:foot", "app:lstopo"].includes(top("d")[0]?.id));
check("never more than 8", top("s").length <= 8);
check("hidden apps stay out", !entries.some(e => e.id === "app:foot"));
check("empty finds nothing", top("").length === 0 && top("   ").length === 0);
check("symbols alone find nothing", top("!!!").length === 0);
check("long text is safe", top("a".repeat(5000)).length === 0);
check("quotes are safe", top("\"'`$(rm)").length >= 0);
check("other scripts are safe", top("日本語").length === 0);
check("accents are folded", normalize("Café") === "cafe");
for (const s of ["2+2", "12*(3+4)", "=sqrt(2)", "10 km to miles", "5 usd in inr", "50% ", "2^10", "sin(30)", "5!", "3 x 4"])
    check(`maths: ${s}`, isMath(s));
for (const s of ["reco", "d", "terminal", "3", "2026", "firefox", "-", "1.2.3", "vs code", "mp4", "5 ways to go"])
    check(`not maths: ${s}`, !isMath(s));
const v = (s, kind, more = {}) => {
    const r = parseValue(s);
    check(`value: ${s}`, r?.kind === kind && Object.entries(more).every(([k, x]) => r[k] === x));
};
v("volume 40", "volume", { value: 40 }); v("accent #FF8800", "accent", { value: "#ff8800" }); v("colour 12ab34", "accent", { value: "#12ab34" }); v("vol 500", "volume", { value: 150 });
v("brightness 60%", "brightness", { value: 60 }); v("brightness 0", "brightness", { value: 1 });
v("timer 10m tea", "timer", { value: 600, text: "tea" }); v("timer 90s", "timer", { value: 90 }); v("timer 2h", "timer", { value: 7200 });
v("remind friday submit DA", "remind", { date: "friday", text: "submit DA" });
v("remind me tomorrow at 5pm call home", "remind", { date: "tomorrow", time: "5pm", text: "call home" });
v("remind next fri 17:00 lab", "remind", { date: "next fri", time: "17:00", text: "lab" });
v("remind buy milk", "remind", { date: "today", text: "buy milk" });
for (const s of ["volume", "volume up", "timer", "timer 0m", "remind", "record 4"]) check(`no value: ${s}`, !parseValue(s));
// Every entry can be found by its own name.
for (const e of entries) check(`own name: ${e.label}`, top(e.label).slice(0, 2).some(x => x.id === e.id));

console.log(`${total - failed}/${total} passed`);
process.exit(failed ? 1 : 0);
