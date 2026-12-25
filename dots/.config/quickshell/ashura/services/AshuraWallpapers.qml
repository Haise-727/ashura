pragma Singleton

import qs.modules.common
import qs.modules.common.functions
import QtQuick
import Quickshell
import Quickshell.Io

/*
 * Ashura wallpapers: the folders, the lists, and the change itself.
 *
 * Folders (settings in ~/.config/ashura/wallpapers.json, its own file because
 * the main config loader drops keys it does not know):
 *   normalFolder  images; subfolders count too
 *   liveFolder    videos and .ashura shader wallpapers; subfolders count too
 *
 * The change: a still image or a video replacing a still image or a video
 * gets a drawn transition (a video takes part through a still: the old one
 * through its thumbnail, the new one through its first frame, which wallfx
 * grabs and cuts out; the video then plays on from that frame), adapted from pocket-dots' wallfx
 * (GPL-3.0, github.com/diegoMalagrida/pocket-dots): if the new wallpaper has a
 * character, a thin line draws its outline first and the rest grows out of it;
 * otherwise it spreads in as pixel colonies. scripts/ashura/wallfx makes the
 * maps (the cut-out is cached per image; `prepare()` does a whole folder ahead
 * of time). The layer that draws it is modules/ashura/wallpaperFx.
 *
 * Hand-over with the background: the layer fades in showing the OLD wallpaper, the
 * apply (switchwall.sh: image + colours) runs underneath, the transition plays,
 * and the layer steps aside only once the config names the new wallpaper.
 *
 * Videos: a still and a video only ever swap on the same frame, so nothing
 * jumps. A video leaving is stopped first and the frame it stopped on is the old
 * picture; a video arriving is held on its first frame under the layer and let
 * go once the layer has faded away (scripts/ashura/livepaper). This holds for every change
 * with a video in it, drawn or not.
 * Anything that goes wrong falls back to a plain change: the wallpaper must
 * change even when the effect cannot be shown.
 */
Singleton {
    id: root

    // ---------------------------------------------------------------- settings
    readonly property string home: FileUtils.trimFileProtocol(Directories.home)
    readonly property string settingsPath: `${home}/.config/ashura/wallpapers.json`
    property alias normalFolder: settings.normalFolder
    property alias liveFolder: settings.liveFolder
    property alias transitions: settings.transitions
    // For wallpapers without a character: "ink" (a soft bleed) or "pixels"
    // (pocket-dots' pixel colonies).
    property alias spreadStyle: settings.spreadStyle
    // The picker (modules/ashura/ashuraPicker): the look it was last left on, and the
    // looks that are switched on (a comma list of lookList keys); its sorting ("colour",
    // "recent", "name" or "used"); how dark the veil behind it is (0 to 1); where the fan's
    // hub sits; whether the chosen slice plays its video.
    property alias pickerStyle: settings.pickerStyle
    property alias pickerLooks: settings.pickerLooks
    property alias fanHub: settings.fanHub
    property alias videoPreview: settings.videoPreview
    property alias incognitoButton: settings.incognitoButton      // show the incognito button in the picker
    property alias pickerSort: settings.pickerSort
    property alias pickerHints: settings.pickerHints              // the line of key hints at the bottom
    property alias pickerRail: settings.pickerRail                // the rail under the list
    property alias pickerVeil: settings.pickerVeil
    // The drawn changes that are switched on (names from fxList): one fixes it, several are
    // taken in turn at random (never the same twice in a row).
    property alias transitionPool: settings.transitionPool      // comma separated names
    // how long a change runs, by kind: quick (crosswarp, glitch, ripple, squares, shatter), standard (the
    // outline, sketch, cutout, layered outline) and long (dust, sand swirl, title and sand: the ones
    // that are many small steps and need the time), in ms
    property alias msQuick: settings.msQuick
    property alias msStandard: settings.msStandard
    property alias msLong: settings.msLong

    FileView {
        id: settingsFile
        path: root.settingsPath
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.migrate()
        onAdapterUpdated: writeAdapter()
        onLoadFailed: error => { if (error === FileViewError.FileNotFound) writeAdapter(); }
        JsonAdapter {
            id: settings
            property string normalFolder: `${FileUtils.trimFileProtocol(Directories.home)}/Pictures/Wallpapers`
            property string liveFolder: `${FileUtils.trimFileProtocol(Directories.home)}/Pictures/Wallpapers/Live`
            property bool transitions: true
            property string spreadStyle: "ink"
            property string pickerStyle: "slices"
            property string pickerLooks: "slices,hex,sandy,wall,fan"
            property string fanHub: "right"
            property bool videoPreview: false
            property bool incognitoButton: true
            property string pickerSort: "colour"
            property bool pickerHints: true
            property bool pickerRail: true
            property real pickerVeil: 0
            property string transitionPool: "character,ripple,shatter,dust,sketch,sand,cutout,layers,title"
            property int poolVersion: 1          // 7 once migrate() has run
            property int msQuick: 1300
            property int msStandard: 2200
            property int msLong: 3400
        }
    }

    function migrate() {
        if (settings.poolVersion < 4) {
            // v4: some changes dropped, tick-lists for the pool and the looks, no dimming
            const fresh = ["character", "ripple", "shatter", "dust", "sketch", "sand", "cutout", "layers", "title"];
            settings.transitionPool = fresh.join(",");
            settings.pickerVeil = 0;
            settings.pickerStyle = ({ grid: "wall", hand: "slices" })[settings.pickerStyle] ?? settings.pickerStyle;
            if (!root.lookList.some(l => l.key === settings.pickerStyle)) settings.pickerStyle = "slices";
            settings.poolVersion = 4;
        }
        if (settings.poolVersion < 5) {                // v5: three lengths instead of one
            settings.msQuick = 1300; settings.msStandard = 2200; settings.msLong = 3400;
            settings.poolVersion = 5;
        }
        if (settings.poolVersion < 7) {                // v7: Sandy took the depth stack's place
            const looks = settings.pickerLooks.split(",").map(k => k === "depth" ? "sandy" : k);
            settings.pickerLooks = root.lookList.map(l => l.key).filter(k => looks.indexOf(k) >= 0).join(",");
            if (settings.pickerStyle === "depth") settings.pickerStyle = "sandy";
            settings.poolVersion = 7;
        }
    }

    // ---------------------------------------------------------------- lists
    readonly property list<string> imageExts: ["jpg", "jpeg", "png", "webp", "avif", "bmp"]
    readonly property list<string> liveExts: ["mp4", "webm", "mkv", "mov", "avi", "ashura"]
    property list<string> images: []
    property list<string> lives: []

    function rescan() { scanImages.running = false; scanImages.running = true; scanLives.running = false; scanLives.running = true; }
    onNormalFolderChanged: rescan()
    onLiveFolderChanged: rescan()
    Component.onCompleted: rescan()
    function load() {}

    function findCmd(folder, exts, exclude) {
        const names = exts.map(e => `-iname '*.${e}'`).join(" -o ");
        // Originals that ashura-upscale kept in a "low res" folder are not listed.
        const skip = (exclude ? `-not -path '${StringUtils.shellSingleQuoteEscape(exclude)}/*' ` : "") + "-not -path '*/low res/*'";
        return ["bash", "-c", `find -L '${StringUtils.shellSingleQuoteEscape(folder)}' -type f \\( ${names} \\) ${skip} 2>/dev/null | sort`];
    }
    Process {
        id: scanImages
        // The live folder may sit inside the normal one (it does by default):
        // its thumbnails and previews are not wallpapers of the normal kind.
        command: root.findCmd(root.normalFolder, root.imageExts, root.liveFolder)
        stdout: StdioCollector { onStreamFinished: root.images = text.split("\n").filter(l => l.length > 0) }
    }
    Process {
        id: scanLives
        command: root.findCmd(root.liveFolder, root.liveExts, "")
        // The built-in shader wallpapers (.ashura) go last, after the user's own.
        stdout: StdioCollector { onStreamFinished: {
            const all = text.split("\n").filter(l => l.length > 0);
            const builtIn = p => /\.ashura$/i.test(p);
            root.lives = all.filter(p => !builtIn(p)).concat(all.filter(builtIn));
        } }
    }

    // A random wallpaper: from everything the picker lists (pictures, videos and
    // shader wallpapers; kind "image", "video" or "shader" narrows it), never one
    // Settings hides (WorkSafety), never the one in use, and not one of the last few
    // random ones, so pressing it again and again walks through the collection
    // instead of bouncing between a handful.
    property var recentRandom: []
    function random(kind) {
        const pick = root.pickRandom(kind);
        if (pick !== "") root.apply(pick);
    }
    function pickRandom(kind) {
        kind = (kind === true) ? "video" : (kind === false ? "image" : (kind ?? ""));
        let paths = WallIndex.items.length > 0
            ? WallIndex.items.filter(i => kind === "" || kind === "any" || i.type === kind).map(i => i.path)
            : (kind === "video" ? root.lives : kind === "image" ? root.images : root.images.concat(root.lives));   // index not ready yet
        paths = WorkSafety.visible(paths);
        const current = Config.options.background.wallpaperPath;
        paths = paths.filter(p => p !== current);
        if (paths.length === 0) return "";
        const remember = Math.min(12, Math.floor(paths.length / 2));
        let fresh = paths.filter(p => root.recentRandom.indexOf(p) < 0);
        if (fresh.length === 0) fresh = paths;
        const pick = fresh[Math.floor(Math.random() * fresh.length)];
        root.recentRandom = root.recentRandom.concat([pick]).slice(-Math.max(1, remember));
        return pick;
    }

    // ---------------------------------------------------------------- which change
    // "character" is the outline / colonies change (it reads the cut-out maps);
    // the rest are the shader pack (assets/ashura/shaders/transitions.frag), in
    // the order of its `fx` number.
    readonly property var fxList: [
        { key: "character", name: "Outline", speed: "standard", note: "the outline of the character, or colonies" },
        { key: "crosswarp", speed: "quick", name: "Crosswarp" }, { key: "glitch", speed: "quick", name: "Glitch" },
        { key: "ripple", speed: "quick", name: "Ripple" }, { key: "squares", speed: "quick", name: "Squares" }, { key: "shatter", speed: "quick", name: "Shatter" },
        { key: "dust", speed: "long", name: "Dust", note: "the pixels blow away as a swarm, then the character lands alone, then the background" },
        { key: "sketch", speed: "standard", name: "Sketch", note: "the line art is drawn, then the colour fills in" },
        { key: "sand", speed: "long", name: "Sand swirl", note: "a swarm of grains loops through; the character gathers first" },
        { key: "cutout", speed: "standard", name: "Photo cutout", note: "a box with a label closes round the character, which steps out with a frame" },
        { key: "layers", speed: "long", name: "Layered outline", note: "the outline with a crosshair on each head (painted Xs on the eyes in a close-up), then coloured line art, black line art, watercolour and the picture, each starting before the last has finished" },
        { key: "title", speed: "long", name: "Title and sand", note: "the wallpaper's name in big letters, the character lands on it, the letters turn to sand and become the background" }
    ]
    // The picker's looks, in the order of its bar and keys 1 to 5
    readonly property var lookList: [
        { key: "slices", name: "Slices", icon: "view_carousel" },
        { key: "hex", name: "Hexagons", icon: "hexagon" },
        { key: "sandy", name: "Sandy", icon: "grain" },
        { key: "wall", name: "Wall", icon: "dashboard" },
        { key: "fan", name: "Fan", icon: "radar" }
    ]
    readonly property var looksOn: lookList.filter(l => pickerLooks.split(",").indexOf(l.key) >= 0)
    function lookOn(key) { return root.looksOn.some(l => l.key === key); }
    function toggleLook(key) {
        const on = root.looksOn.map(l => l.key);
        const next = root.lookOn(key) ? on.filter(k => k !== key) : on.concat([key]);
        if (next.length > 0) root.pickerLooks = root.lookList.filter(l => next.indexOf(l.key) >= 0).map(l => l.key).join(",");
    }
    // Where the fan's hub can sit (a key to step through them in the picker)
    readonly property var hubList: ["right", "left", "top", "bottom", "top-right", "top-left", "bottom-right", "bottom-left"]
    // which of them read the character map (the rest need only the two pictures)
    readonly property var mapKeys: ["character", "dust", "sand", "sketch", "cutout", "layers", "title"]
    readonly property var poolKeys: root.transitionPool.split(",").filter(k => root.fxList.some(f => f.key === k))
    function inPool(key) { return root.poolKeys.indexOf(key) >= 0; }
    // the ticked ones become exactly these (a speed class, or all)
    function setPoolTo(speed) {
        const keys = root.fxList.filter(f => speed === "all" || f.speed === speed).map(f => f.key);
        if (keys.length > 0) root.transitionPool = keys.join(",");
    }
    function onlyPool(key) { root.transitionPool = key; }
    function togglePool(key) {
        const next = root.inPool(key) ? root.poolKeys.filter(k => k !== key) : root.poolKeys.concat([key]);
        if (next.length > 0) root.transitionPool = next.join(",");     // never an empty pool
    }
    // Not the same one twice in a row.
    property string lastFx: ""
    property string forcedFx: ""          // set by `ipc transition NAME` (a test, a preview); "" = the pool
    function pickEffect() {
        let key = root.forcedFx;
        if (!root.fxList.some(f => f.key === key)) {
            const pool = root.poolKeys.length > 0 ? root.poolKeys : ["character"];
            const other = pool.filter(k => k !== root.lastFx);
            const from = other.length > 0 ? other : pool;
            key = from[Math.floor(Math.random() * from.length)];
        }
        root.lastFx = key;
        return key;
    }

    // ---------------------------------------------------------------- the title card
    // The title change writes the wallpaper's name in big letters: its first word (for a
    // character, her first name is enough), and a few short Chinese and Japanese lines in the
    // wallpaper's mood, picked by its colour.
    // old sayings, each with what it means (shown under it): "saying|meaning"
    readonly property var quotes: ({
        warm: ["烈火燎原|A fierce fire sweeping the plain", "夕焼け小焼け|Evening glow, sunset glow", "灼熱の夢|A scorching dream", "炎のように|Like a flame",
            "烽火连天|Beacon fires reach the sky", "朱夏の候|The season of red summer", "日出江花红胜火|At sunrise the river flowers are redder than fire",
            "火树银花|Fire trees and silver flowers: a dazzling night of lights", "红日东升|The red sun rises in the east", "星火燎原|One spark can start a prairie fire",
            "夕阳无限好|The setting sun is endlessly lovely", "朝焼け|Morning glow", "熱血|Hot blood: passion", "浴火重生|Reborn from the fire",
            "如日中天|Like the sun at noon: at the peak", "红尘|The red dust: the mortal world", "炎天下|Under the blazing sky", "赤心|A sincere heart"],
        leaf: ["森羅万象|All things in the universe", "山清水秀|Clear mountains, fair waters", "新緑の風|Wind of fresh green", "万物生长|All things grow",
            "木漏れ日|Sunlight through the trees", "青山不改|The green hills do not change", "草木皆兵|Every bush looks like a soldier",
            "绿水青山|Green waters, green mountains", "生生不息|Life that never stops", "春风化雨|Spring wind turns to rain", "柳暗花明|Willows dark, flowers bright: hope after a hard turn",
            "若葉|Young leaves", "風薫る|A scented breeze", "草长莺飞|Grass grows, orioles fly", "郁郁葱葱|Lush and green", "山高水长|High mountains, long rivers",
            "一叶知秋|One leaf tells you autumn has come", "緑陰|The shade of green trees"],
        sea: ["碧海蓝天|Blue sea, blue sky", "雨過天青|The sky clears after rain", "星河滚烫|The star river burns", "蒼き空|The blue sky",
            "潮騒|The sound of the tide", "静水深流|Still waters run deep", "海内存知己|A true friend anywhere in the seas",
            "海阔天空|Wide sea, open sky", "波光粼粼|Sparkling ripples", "青い鳥|The blue bird", "天高云淡|High sky, thin clouds", "万里无云|Ten thousand miles without a cloud",
            "水天一色|Water and sky, one colour", "乘风破浪|Ride the wind, break the waves", "凪|Calm", "蒼穹|The vault of heaven", "澄み渡る|Clear and far-reaching", "深海|The deep sea"],
        bloom: ["花落知多少|How many flowers have fallen", "夢幻泡影|Dream, illusion, bubble, shadow", "桜吹雪|A storm of cherry petals", "月下独酌|Drinking alone under the moon",
            "紫電清霜|Purple lightning, clear frost", "朧月夜|A hazy moonlit night", "一花一世界|A world in a flower",
            "花好月圆|Flowers in bloom, a full moon: perfect happiness", "春暖花开|Spring is warm, flowers open", "花鳥風月|Flowers, birds, wind, moon: the beauty of nature",
            "散る桜|Falling cherry blossoms", "夜桜|Cherry blossoms at night", "月明星稀|The moon is bright, the stars are few", "儚い|Fleeting",
            "紫气东来|Purple air comes from the east: a good omen", "水月镜花|Moon in water, flower in a mirror: an illusion", "夢の跡|Traces of a dream", "繁花似锦|Flowers like brocade", "月光如水|Moonlight like water"],
        ash: ["一期一会|One time, one meeting", "月影|Moonlight", "寂静之间|In the silence", "無常|Impermanence",
            "影は光の裏|Shadow is the other side of light", "空山不见人|An empty mountain, no one in sight", "沈黙は金|Silence is golden",
            "万籁俱寂|Every sound is silent", "諸行無常|All things pass", "空即是色|Emptiness is form", "心如止水|A heart like still water", "静中有动|Motion within stillness",
            "雨音|The sound of the rain", "霧の中|In the mist", "夜の帳|The veil of night", "風花|Snowflakes drifting on the wind", "曇り空|A cloudy sky", "孤独|Solitude", "闇夜|A dark night"]
    })
    property string titleBig: ""
    property string titleSub: ""
    property var titleLines: []
    property string titleName: ""             // the whole name, for the cutout's label
    // Words that say what a picture shows, not whose it is: a name that starts with one (and has no
    // name further on) uses the folder instead ("pink haired girl lying in flowers" in
    // Arknights titles as ARKNIGHTS, not PINK).
    readonly property var plainWords: ["the", "a", "an", "of", "and", "in", "on", "at", "with", "by", "for", "to",
        "girl", "boy", "woman", "man", "lady", "anime", "picture", "wallpaper", "art", "image", "photo",
        "pink", "blue", "red", "white", "black", "green", "purple", "silver", "golden", "gold", "dark", "light",
        "haired", "eyed", "long", "short", "cute", "beautiful", "lonely", "young", "little", "big"]
    // What a picture with no name in its file name is called instead: one word in kanji, by its colour
    // (hue bins 0 to 11 are red, orange, yellow, lime, green, teal, cyan, azure, blue, violet, magenta, pink)
    // one list for each hue bin; a file name picks one by its letters, so the same wallpaper always gets the same word
    readonly property var colourWords: [
        ["血|BLOOD", "紅|CRIMSON", "朱|VERMILION", "怒|RAGE", "緋|SCARLET", "烈|FIERCE", "熱|HEAT"],
        ["炎|FIRE", "焔|FLAME", "燃|BURN", "暁|DAWN", "夕|EVENING", "橙|ORANGE", "灯|LAMP", "秋|AUTUMN", "暖|WARM"],
        ["光|LIGHT", "金|GOLD", "陽|SUN", "輝|RADIANCE", "黄|YELLOW", "穂|GRAIN", "昼|DAYTIME"],
        ["葉|LEAF", "芽|SPROUT", "若|YOUTH", "風|WIND", "新|FRESH", "草|GRASS"],
        ["森|FOREST", "緑|GREEN", "樹|TREE", "命|LIFE", "林|GROVE", "山|MOUNTAIN", "蔓|VINE"],
        ["翠|JADE", "泉|SPRING", "苔|MOSS", "静|STILLNESS", "湖|LAKE", "清|CLEAR", "水|WATER"],
        ["海|SEA", "波|WAVE", "氷|ICE", "潮|TIDE", "川|RIVER", "涼|COOL", "露|DEW"],
        ["空|SKY", "雲|CLOUD", "雨|RAIN", "雪|SNOW", "天|HEAVEN", "虹|RAINBOW", "朝|MORNING"],
        ["蒼|AZURE", "夜|NIGHT", "星|STAR", "深|DEEP", "藍|INDIGO", "暗|DARK", "銀|SILVER", "宙|SPACE"],
        ["夢|DREAM", "紫|VIOLET", "月|MOON", "幻|ILLUSION", "霞|HAZE", "暮|TWILIGHT", "魔|DEMON"],
        ["桜|BLOSSOM", "艶|GLOSS", "恋|LOVE", "華|BLOOM", "美|BEAUTY", "魅|CHARM", "舞|DANCE"],
        ["花|FLOWER", "姫|PRINCESS", "桃|PEACH", "春|SPRING", "蕾|BUD", "愛|AFFECTION"]
    ]
    readonly property var greyWords: ["影|SHADOW", "無|NOTHING", "灰|ASH", "霧|MIST", "闇|DARKNESS", "死|DEATH", "虚|VOID", "黒|BLACK", "白|WHITE", "静|SILENCE",
        "雨|RAIN", "雲|CLOUD", "夜|NIGHT", "骨|BONE", "冷|COLD", "孤|ALONE", "鋼|STEEL", "煙|SMOKE"]
    // The name is the capitalised words at the start of the file name (Hatsune Miku playing a winged
    // piano gives HATSUNE MIKU), at most three, each on its own line. A file name that does not start
    // with one (pink haired girl lying in flowers) gets a colour word instead.
    function titleFor(path) {
        const it = WallIndex.byPath[path];
        const file = path.split("/").pop().replace(/\.[^.]+$/, "");
        const words = file.split(/[\s_]+/).filter(w => w.length > 0);
        const plain = w => root.plainWords.indexOf(w.toLowerCase()) >= 0;
        const named = w => !plain(w) && /^[A-Z\u00C0-\u024F0-9]/.test(w);
        const lead = [];
        for (const w of words) { if (!named(w) || lead.length >= 3) break; lead.push(w); }
        let k = 7;
        for (const c of file) k = (k * 31 + c.charCodeAt(0)) >>> 0;
        k = (Math.imul(k ^ (k >>> 15), 2246822519) >>> 0) >>> 3;           // spread similar names apart
        const pool = !it || it.hue === 99 ? root.greyWords : root.colourWords[Math.max(0, Math.min(11, it.hue))];
        const [kanji, gloss] = pool[k % pool.length].split("|");
        let first, sub;
        if (lead.length > 0) {
            // a name: the rest of the file name (the scene) is the subtitle, or the colour word when there is none
            first = lead.join("\n");
            let rest = words.slice(lead.length).join(" ").toUpperCase();
            if (rest.length > 30) rest = rest.slice(0, 30).replace(/\s+\S*$/, "");
            sub = rest !== "" ? rest : gloss;
        } else { first = kanji; sub = gloss; }
        const hue = it ? it.hue : 99;
        const mood = hue === 99 ? "ash" : hue <= 2 ? "warm" : hue <= 5 ? "leaf" : hue <= 8 ? "sea" : "bloom";
        let h = 7;
        for (const ch of file) h = (h * 131 + ch.charCodeAt(0)) >>> 0;
        h = (Math.imul(h ^ (h >>> 13), 3266489917) >>> 0) >>> 3;
        const qpool = root.quotes[mood], out = [];
        for (let i = 0; out.length < 3 && i < 12; i++) {
            const q = qpool[(h + i * 3) % qpool.length];
            if (out.indexOf(q) < 0) out.push(q);
        }
        return { big: first.toUpperCase(), sub: sub, lines: out, name: file };
    }
    function setTitle(path) {
        const t = root.titleFor(path);
        root.titleName = t.name; root.titleBig = t.big; root.titleSub = t.sub; root.titleLines = t.lines;
    }
    // how long each change runs: by its kind (fxList speed)
    function lengthFor(key) {
        const f = root.fxList.find(x => x.key === key);
        const sp = f?.speed ?? "standard";
        if (key === "layers") return Math.round(root.msLong * 1.2);      // one step more than the others
        return sp === "quick" ? root.msQuick : sp === "long" ? root.msLong : root.msStandard;
    }

    // ---------------------------------------------------------------- change
    readonly property string wallfx: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/wallfx`
    function isStill(p) { return /\.(jpe?g|png|webp|bmp)$/i.test(p ?? ""); }
    function isVideo(p) { return /\.(mp4|webm|mkv|mov|avi)$/i.test(p ?? ""); }
    // What a transition can bring in: a still, or a video (through its first frame).
    function canFx(p) { return root.isStill(p) || root.isVideo(p); }

    // A change asked for while one is running interrupts it: the running one
    // rushes to its end (~150 ms) and the new one starts from that very frame,
    // with the effect covering the screen throughout. Nothing waits in a queue,
    // and pressing again and again always follows the latest press.
    property string retarget: ""

    // Pressing again and again (the random key held down, a script): a change is
    // not started until the presses stop for a moment, so only the last one is drawn
    // and nothing flickers through the ones in between. A change already running
    // is not cut off at once either: it finishes quickly, then the latest follows.
    property string queued: ""
    Timer { id: calm; interval: 200; onTriggered: root.start(root.queued) }
    Timer {
        id: calmActive
        interval: 220
        onTriggered: {
            if (!root.active || !root.retarget) return;
            if (run.running) {
                run.stop();
                rush.from = root.t;
                rush.duration = Math.max(260, (1 - root.t) * 420);
                rush.restart();                        // -> chain()
            } else if (!rush.running) {
                root.chain();
            }
        }
    }

    // ---------------------------------------------------------------- videos
    readonly property string livepaper: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/livepaper`
    readonly property var monitors: Quickshell.screens.map(s => s.name)
    property bool holding: false              // the arriving video is held until the layer is gone
    property bool frozenOld: false            // the leaving video is stopped on the change's first frame
    property bool wantPlain: false            // this change is to have no drawn effect
    property int startAt: 0                   // seconds into the arriving video it is held on
    // a change is on its way (the picker then leaves a paused video to it)
    readonly property bool changing: root.queued !== "" || root.active || choose.running || framer.running || freezer.running
    function playVideo() { Quickshell.execDetached(["python3", root.livepaper, "play"].concat(root.monitors)); }
    function pauseVideo() { Quickshell.execDetached(["python3", root.livepaper, "pause"].concat(root.monitors)); }

    function apply(path) {
        path = FileUtils.trimFileProtocol(path);
        // the video already playing is left alone (restarting it would jump back)
        if (!root.changing && root.isVideo(path) && path === Config.options.background.wallpaperPath) return;
        root.wantPlain = false;
        if ((choose.running || freezer.running) && !root.active) {          // still choosing: it picks up the new one
            WallIndex.noteApplied(path);
            root.pendingNew = path;
            return;
        }
        if (root.active) {
            if (path === root.newPath) { root.retarget = ""; calmActive.stop(); return; }   // back to what is already coming
            WallIndex.noteApplied(path);
            root.retarget = path;           // the latest wins; the running change is carried to its end
            calmActive.restart();           // once the presses stop (a burst makes one hand-over, not many)
            return;
        }
        root.queued = path;
        calm.restart();
    }
    // A change with no drawn effect (the fan's own opening is the effect); a change already
    // running takes it like any other press.
    function applyPlain(path) {
        path = FileUtils.trimFileProtocol(path);
        if (root.changing) { root.apply(path); return; }
        root.wantPlain = true;
        root.start(path);
    }
    function start(path) {
        root.queued = "";
        if (root.active || choose.running || framer.running || freezer.running) { root.apply(path); return; }
        const current = Config.options.background.wallpaperPath;
        if (root.isVideo(path) && path === current) { root.playVideo(); return; }
        WallIndex.noteApplied(path);
        const oldStill = root.isVideo(current) ? Config.options.background.thumbnailPath : current;
        const moving = root.isVideo(path) || root.isVideo(current);
        const drawn = root.transitions && !root.wantPlain;
        if (!root.canFx(path) || !root.isStill(oldStill) || path === current || (!drawn && !moving)) {
            root.wantPlain = false;
            Wallpapers.apply(path);
            return;
        }
        root.pendingOld = oldStill;
        root.pendingOldVideo = root.isVideo(current);
        root.pendingNew = path;
        root.begin(path);
    }
    // Which change this one gets: the character one asks wallfx for its maps, the
    // pack ones need nothing but the two pictures (a video: its first frame).
    property int started: 0                   // how many changes were begun (the QA script counts them)
    function begin(path) {
        const key = root.wantPlain || !root.transitions ? "plain" : root.pickEffect();
        if (key !== "plain") root.started++;
        root.packKey = key;
        // The fan has just opened the video's thumbnail over the screen: that picture is
        // the new one, and the video starts on the frame it was cut from (1 s in).
        const thumb = root.wantPlain && root.isVideo(path) ? (WallIndex.byPath[path]?.thumb ?? "") : "";
        root.startAt = thumb !== "" ? 1 : 0;
        if (thumb !== "") { root.prepare(root.pendingOld, path, "pack", "", "", thumb); return; }
        if (root.mapKeys.indexOf(key) >= 0) { root.startChoose(path); return; }
        if (root.isVideo(path)) {
            framer.forPath = path;
            framer.command = ["python3", root.wallfx, "frame", path];
            framer.running = true;
            chooseWatchdog.restart();
        } else {
            root.prepare(root.pendingOld, path, "pack", "", "", "");
        }
    }
    property string packKey: ""
    property int fxIndex: 0
    Process {
        id: framer
        property string forPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                chooseWatchdog.stop();
                if (root.pendingNew && framer.forPath !== root.pendingNew) {      // a newer one was asked for
                    Qt.callLater(() => root.begin(root.pendingNew));
                    return;
                }
                const still = text.trim();
                if (still === "" || !root.pendingNew) { root.plain(root.pendingNew); return; }
                root.prepare(root.pendingOld, root.pendingNew, "pack", "", "", still);
            }
        }
    }
    // Never killed half-way (a killed run reported an empty answer and broke the
    // state): if a newer wallpaper was asked for meanwhile, the answer is dropped
    // and the newer one is prepared instead.
    function startChoose(path) {
        choose.forPath = path;
        choose.command = ["python3", root.wallfx, "elige", path].concat(root.eligeFlags(root.packKey));
        choose.running = true;
        chooseWatchdog.restart();
    }
    // what a change needs made about the new picture, beyond its character map
    function boxesOf(word) { return word ? word.split(";").map(b => b.split(",").map(Number)) : []; }
    function eligeFlags(key) { return key === "sketch" ? ["--traco"] : (key === "layers" ? ["--capas"] : []); }
    property string linesPath: ""             // the new picture's line art (sketch, layered outline)
    property string pendingLines: ""
    property string washPath: ""              // the new picture as watercolour (layered outline)
    property string pendingWash: ""
    property var heads: []                    // where its crosshairs go, [cx, cy, w, h] each in fractions
    property var pendingHeads: []
    property color lineTint: "#3d7aed"        // the colour of its first line art
    property string pendingTint: ""
    property string pendingBox: ""            // the new picture's character box, as elige gave it ("x0,y0,x1,y1")
    property var charBox: []                  // the same as numbers (fractions of the picture), [] when there is none
    property string pendingOld: ""
    property bool pendingOldVideo: false      // the old one is a video (drawn as mpvpaper frames it)
    property string pendingNew: ""
    Process {
        id: choose
        property string forPath: ""
        stdout: StdioCollector {
            onStreamFinished: {
                chooseWatchdog.stop();
                if (root.pendingNew && choose.forPath !== root.pendingNew) {
                    Qt.callLater(() => root.startChoose(root.pendingNew));
                    return;
                }
                // "perfil <map> <line> <box> [frame]" or "contagio <map> <smooth> - [frame]"
                const words = text.trim().split(/\s+/);
                const p = words.filter(w => w.indexOf("=") < 0);
                const extra = k => words.find(w => w.startsWith(k + "="))?.slice(k.length + 1) ?? "";
                root.pendingLines = extra("traco");
                root.pendingWash = extra("aguada");
                root.pendingTint = extra("tinta");
                root.pendingHeads = root.boxesOf(extra("mira"));
                if (p.length < 4 || !root.pendingNew) { root.plain(root.pendingNew); return; }
                const still = p[4] ?? "";
                // A video: the last word is its first frame, which is what gets drawn.
                if (root.isVideo(root.pendingNew) && still === "") { root.plain(root.pendingNew); return; }
                root.pendingBox = p[0] === "perfil" ? p[3] : "";
                // A pack change that wants the character map takes it if there is one (else it is blind to it)
                if (root.packKey !== "character") root.prepare(root.pendingOld, root.pendingNew, "pack", p[0] === "perfil" ? p[1] : "",
                    p[0] === "perfil" && root.packKey === "layers" ? p[2] : "", still);
                else root.prepare(root.pendingOld, root.pendingNew, p[0], p[1], p[2], still);
            }
        }
    }
    // A new wallpaper is cut out on the spot (~10 s on the CPU) the first time;
    // past this, it changes plainly instead.
    Timer {
        id: chooseWatchdog
        interval: 30000
        onTriggered: { choose.running = false; framer.running = false; root.plain(root.pendingNew); }
    }
    function plain(p) {
        if (p) Wallpapers.apply(p);
        else if (root.frozenOld) root.playVideo();
        root.pendingNew = "";
        root.frozenOld = false;
    }

    // The running transition stands at its end (the screen shows its new
    // wallpaper through the effect): start the next one from there.
    property bool chaining: false
    function chain() {
        if (!root.retarget) return;
        // The stages go blank for a frame while they take new pictures, and under them is
        // the video just applied: wait until it is up (arrived() leads back here).
        if (root.isVideo(root.newPath) && !root.swapped && root.phase !== "loading") {
            root.phase = "held";
            watchdog.restart();
            return;
        }
        const next = root.retarget;
        root.retarget = "";
        fadeIn.stop(); fadeOut.stop(); settle.stop(); liveWait.running = false;
        root.fade = 1;
        root.t = 1;
        // What is on the screen now: the new picture of the change that was running, or,
        // when that one has not drawn a frame yet (still loading), its old picture. Taking
        // the unseen new one as "old" made the screen jump to a picture it never showed.
        const unseen = root.phase === "loading";
        root.chaining = true;
        root.pendingOld = unseen ? root.oldPath : (root.newStill || root.newPath);   // a video: the frame it showed
        root.pendingOldVideo = unseen ? root.oldIsVideo : root.isVideo(root.newPath);
        root.pendingNew = next;
        if (!root.canFx(next) || (!root.transitions && !root.pendingOldVideo && !root.isVideo(next))) {      // nothing to draw (a shader, or transitions off): step aside
            root.chaining = false;
            root.finish();
            Wallpapers.apply(next);
            return;
        }
        watchdog.restart();                           // never stuck covering the screen
        if (!choose.running && !framer.running && !freezer.running) root.begin(next);  // else its answer hands over to `next`
    }
    NumberAnimation { id: rush; target: root; property: "t"; to: 1; duration: 260; easing.type: Easing.InOutQuad
        onFinished: root.chain() }

    // ---- the transition's state, read by modules/ashura/wallpaperFx
    property int msFade: 130
    property string oldPath: ""
    property string newPath: ""
    property string newStill: ""              // what is drawn for newPath (its first frame for a video)
    property bool oldIsVideo: false           // the old one is a video: framed as mpvpaper shows it
    property string kind: "contagio"          // "contagio" | "perfil" | "pack" | "plain" (no effect, a dissolve)
    property string fieldPath: ""
    property string linePath: ""
    property string phase: "idle"             // idle, loading, run, held, fadeout
    readonly property bool active: phase !== "idle"
    property real t: 0
    property real fade: 0
    property bool swapped: false
    property color ember: "orange"
    property color ink: "white"
    property real seed: 0
    property int screensReady: 0

    // A leaving video is stopped now, at the last moment, and the frame it stopped
    // on is the old picture. (Chained: what is on screen is already a still.)
    function prepare(o, n, k, f, l, still) {
        if (!root.pendingOldVideo || root.chaining) { root.stage(o, n, k, f, l, still); return; }
        const last = root.frozenPath;
        if (last !== "") Quickshell.execDetached(["rm", "-f", last]);
        // (a new name each time: the picture is cached by its path)
        root.frozenPath = `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/ashura-frame-${Date.now()}.jpg`;
        freezer.fallback = o;
        freezer.args = [n, k, f, l, still];
        freezer.command = ["python3", root.livepaper, "freeze", root.frozenPath].concat(root.monitors);
        freezer.running = true;
    }
    property string frozenPath: ""
    Process {
        id: freezer
        property var args: []
        property string fallback: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const a = freezer.args, got = text.trim();
                if (root.pendingNew !== a[0]) {                  // a newer one was asked for, or none
                    if (root.pendingNew) Qt.callLater(() => root.begin(root.pendingNew));
                    else root.playVideo();
                    return;
                }
                root.stage(got !== "" ? got : freezer.fallback, a[0], a[1], a[2], a[3], a[4]);
                root.frozenOld = got !== "";
            }
        }
    }
    function stage(o, n, k, f, l, still) {
        run.stop(); rush.stop(); calmActive.stop();      // nothing left running from the change this replaces
        const chained = root.chaining;
        root.chaining = false;
        if (root.active && !chained) root.finish();
        root.oldPath = o; root.newPath = n; root.newStill = still || n;
        root.oldIsVideo = root.pendingOldVideo;
        root.kind = root.packKey === "plain" ? "plain" : k === "perfil" ? "perfil" : (k === "pack" ? "pack" : "contagio");
        root.fxIndex = Math.max(0, root.fxList.findIndex(f => f.key === root.packKey) - 1);   // "character" is not in the shader
        root.fieldPath = f; root.linePath = l || f;
        root.charBox = root.pendingBox === "" || root.pendingBox === "-" ? [] : root.pendingBox.split(",").map(Number);
        root.pendingBox = "";
        root.linesPath = root.pendingLines;
        root.washPath = root.pendingWash;
        root.heads = root.pendingHeads;
        root.lineTint = root.pendingTint ? "#" + root.pendingTint : "#3d7aed";
        root.pendingTint = "";
        root.pendingLines = ""; root.pendingWash = ""; root.pendingHeads = [];
        if (root.packKey === "title" || root.packKey === "cutout") root.setTitle(n);
        root.t = 0; root.swapped = false; root.screensReady = 0;
        if (!chained) root.fade = 0;              // chained: the effect keeps covering
        root.phase = "loading";
        watchdog.restart();
    }
    // Each screen's layer reports when its four images have loaded.
    function screenReady() {
        if (root.phase !== "loading") return;
        // A press chained a newer wallpaper while this one was loading: this change is stale
        // and must not start (it would draw while the next is being prepared).
        if (root.chaining || (root.pendingNew !== "" && root.pendingNew !== root.newPath)) return;
        root.screensReady++;
        if (root.screensReady < Quickshell.screens.length) return;
        watchdog.stop();
        root.go();
    }
    function lifted(c) {
        return Qt.hsla(c.hslHue, Math.max(c.hslSaturation, 0.55), Math.min(Math.max(c.hslLightness, 0.62), 0.82), 1);
    }
    function go() {
        // Captured now, not bound: the palette changes halfway through.
        root.ember = root.lifted(Appearance.colors.colPrimary);
        root.ink = Appearance.m3colors.m3onSurface;
        root.seed = Math.random() * 100;
        root.phase = "run";
        run.duration = root.kind === "plain" ? 250 : root.kind === "pack" ? root.lengthFor(root.packKey) : root.msStandard;
        run.restart();
        // Already covering (chained): switch the background underneath right away.
        if (root.fade >= 0.99) root.put();
        else fadeIn.restart();
    }
    function maybeFinish() {
        if (run.running || rush.running) return;
        if (root.retarget) { root.chain(); return; }
        if (!root.swapped) { root.phase = "held"; watchdog.restart(); return; }
        root.phase = "fadeout";
        fadeOut.restart();           // a held video is let go by finish(): the layer is then gone
    }
    function finish() {
        fadeIn.stop(); run.stop(); fadeOut.stop(); watchdog.stop(); settle.stop(); liveWait.running = false;
        root.phase = "idle"; root.fade = 0; root.t = 0;
        root.oldPath = ""; root.newPath = ""; root.newStill = ""; root.fieldPath = ""; root.linePath = ""; root.linesPath = "";
        root.washPath = ""; root.heads = [];
        root.pendingNew = "";
        root.retarget = "";
        root.chaining = false;
        root.wantPlain = false;
        // nothing may stay paused behind a change that is over or given up
        if (root.holding || root.frozenOld) root.playVideo();
        root.holding = false;
        root.frozenOld = false;
        rush.stop();
    }

    // Fully covered: switch the background's wallpaper underneath.
    NumberAnimation { id: fadeIn; target: root; property: "fade"; from: 0; to: 1; duration: root.msFade; easing.type: Easing.OutQuad
        onFinished: root.put() }
    NumberAnimation { id: run; target: root; property: "t"; from: 0; to: 1; easing.type: Easing.Linear
        onFinished: root.maybeFinish() }
    NumberAnimation { id: fadeOut; target: root; property: "fade"; from: 1; to: 0; duration: root.msFade; easing.type: Easing.OutQuad
        onFinished: root.finish() }

    // The new wallpaper goes in under the layer; a video starts held.
    function put() {
        const video = root.isVideo(root.newPath), there = Config.options.background.wallpaperPath === root.newPath;
        root.frozenOld = false;                       // the old player is on its way out
        root.holding = video;
        Wallpapers.apply(root.newPath, Appearance.m3colors.darkmode, video);
        if (there) root.arrived();                    // the config will not change: do not wait for it
    }
    // The new path is written to the config once the background has the image;
    // give it a moment to draw it before anything uncovers it. A video is there
    // when its players have it up.
    function arrived() {
        if (!root.isVideo(root.newPath)) { settle.restart(); return; }
        liveWait.running = false;
        liveWait.command = ["python3", root.livepaper, "wait", `--at=${root.startAt}`, root.newPath].concat(root.monitors);
        liveWait.running = true;
    }
    Process {
        id: liveWait
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.active || text.trim() !== root.newPath) return;      // an earlier one, or it never came
                root.swapped = true;
                root.maybeFinish();
            }
        }
    }
    Connections {
        target: Config.options.background
        function onWallpaperPathChanged() {
            if (root.active && Config.options.background.wallpaperPath === root.newPath) root.arrived();
        }
    }
    // The background measures the new image after loading it and then animates its size and
    // position for 600 ms; stay on the (identical) last frame until that is over.
    Timer { id: settle; interval: 1400; onTriggered: { root.swapped = true; root.maybeFinish(); } }

    // Stuck loading: change plainly. Stuck waiting for the background: step aside anyway.
    Timer {
        id: watchdog
        interval: 6000
        onTriggered: {
            // the newest thing asked for must not be lost with the change given up
            const n = root.retarget || root.newPath, unapplied = root.retarget !== "" || root.phase === "loading";
            root.finish();
            if (unapplied && n) Wallpapers.apply(n);
        }
    }

    // ---------------------------------------------------------------- prepare
    // Cut out the characters of both folders ahead of time (pictures, and the
    // first frames of the live wallpapers), so no change has to wait for it.
    // Settings has a button for this; it also runs when a folder setting
    // changes. The maps are cached by content, so moving files keeps them.
    // The models those maps need (wallfx instalar). Settings asks with checkModels().
    property bool modelsReady: true           // until the first answer, so nothing flashes "missing"
    property bool modelsPartial: false
    property bool modelsInstalling: false
    function checkModels() { if (!modelCheck.running) modelCheck.running = true; }
    // Install opens a terminal; Settings keeps asking until it is all there.
    function installModels() {
        Quickshell.execDetached(["bash", "-c", `${Config.options.apps.terminal} -e python3 '${root.wallfx}' instalar --pause`]);
        root.modelsInstalling = true;
    }
    Timer {
        interval: 4000; repeat: true
        running: root.modelsInstalling
        onTriggered: root.checkModels()
    }
    Process {
        id: modelCheck
        command: ["python3", root.wallfx, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    root.modelsReady = s.ready;
                    root.modelsPartial = s.partial;
                    if (s.ready) root.modelsInstalling = false;
                } catch (e) {}
            }
        }
    }
    property bool preparing: preparer.running
    property string prepareLog: ""
    function prepareAll() {
        if (preparer.running) return;
        root.prepareLog = "";
        preparer.command = ["nice", "-n", "19", "bash", "-c", 'python3 "$0" warm "$1"; python3 "$0" warm "$2"',
            root.wallfx, root.normalFolder, root.liveFolder];
        preparer.running = true;
    }
    Process {
        id: preparer
        stdout: SplitParser { onRead: line => root.prepareLog = line }
        onExited: (code) => root.prepareLog = code === 0 ? Translation.tr("All wallpapers are ready") : Translation.tr("Stopped (code %1)").arg(code)
    }

    // where the background has the picture now (0-1 of the room its zoom leaves) and how much it is zoomed,
    // told by the change layer, so the picker can show a picture exactly as the wallpaper is framed
    property real fracX: 0.5
    property real fracY: 0.5
    readonly property real zoom: Config.options.background.parallax.workspaceZoom
    property real dbgLayer: 0                 // the layered outline's one-layer view (0 = off)
    property bool tracing: false
    property var traceLog: []
    function gapsOf(log) {
        const late = [];
        let worst = 0;
        for (let i = 1; i < log.length; i++) {
            const gap = log[i].ms - log[i - 1].ms;
            worst = Math.max(worst, gap);
            if (gap > 25 && late.length < 100) late.push([log[i].ms - log[0].ms, gap, log[i].phase ?? ""]);
        }
        return JSON.stringify({ frames: log.length, worst: worst, late: late });
    }
    FrameAnimation {
        running: root.tracing
        onTriggered: root.traceLog.push({ ms: Date.now(), phase: root.phase, kind: root.kind, fx: root.fxIndex, t: Math.round(root.t * 1000) / 1000,
            fade: Math.round(root.fade * 100) / 100, old: root.oldPath.split("/").pop().slice(0, 12), new: root.newPath.split("/").pop().slice(0, 12), swapped: root.swapped,
            pOld: root.pendingOld.split("/").pop().slice(0, 12), pNew: root.pendingNew.split("/").pop().slice(0, 12), retarget: root.retarget.split("/").pop().slice(0, 12), choosing: choose.running, chaining: root.chaining })
    }
    IpcHandler {
        target: "ashuraWallpapers"
        function random(): void { root.random(""); }                 // anything
        function pickRandom(kind: string): string { return root.pickRandom(kind); }   // chooses, does not apply (QA)
        function randomImage(): void { root.random("image"); }
        function randomLive(): void { root.random("video"); }
        function apply(path: string): void { root.apply(path); }
        function applyPlain(path: string): void { root.applyPlain(path); }     // as the fan does (QA)
        function transition(name: string): void { root.forcedFx = name === "random" ? "" : name; }     // a name from fxList forces it for now; "random" goes back to the pool
        // QA / tests: one number for all three lengths (the quick one; the others in proportion)
        function duration(ms: int): void { root.msQuick = ms; root.msStandard = Math.round(ms * 1.7); root.msLong = Math.round(ms * 2.6); }
        function debugLayer(n: int): void { root.dbgLayer = n; }
        function prepare(): void { root.prepareAll(); }
        function trace(on: bool): void { if (on) root.traceLog = []; root.tracing = on; }      // QA: per frame record
        function traceDump(): string { return JSON.stringify(root.traceLog); }
        // the same record boiled down to its late frames (a long one is too big to send)
        function traceGaps(): string { return AshuraWallpapers.gapsOf(root.traceLog); }
        function state(): string {
            return JSON.stringify({ phase: root.phase, busy: choose.running || framer.running || freezer.running, started: root.started, fx: root.lastFx, kind: root.kind,
                holding: root.holding,
                t: root.t, fade: root.fade, newPath: root.newPath, queued: root.queued,
                inUse: Config.options.background.wallpaperPath, style: root.forcedFx, pool: root.poolKeys });
        }
        function count(): string { return `${root.images.length} images, ${root.lives.length} live`; }
    }
}
