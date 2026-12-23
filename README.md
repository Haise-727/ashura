# Ashura

A Hyprland desktop built around how I work: repo cockpits that bring a
project's windows back the way I left them, Docker in the sidebar, panels that
open from the screen edges, and music that shows on the desktop while it plays.
The shell is written in QML on [Quickshell](https://quickshell.org).

![The island opens, the dashboard grows out of it, and its four tabs](ashura/screenshots/island-dashboard.webp)

<sub>The island widens under the pointer. From the screen's top edge the
dashboard grows out of it: Dashboard, Performance, Apps and Cockpits.</sub>

## A look around

![The four bar looks](ashura/screenshots/bar-looks.webp)

<sub>The bar's looks, from Settings, Bar: the Island at rest and open, Line,
Pills and Classic.</sub>

<table>
<tr>
<td width="50%"><img src="ashura/screenshots/wallpaper.webp" alt="Picking a wallpaper"><br>
<sub>Super+W: the picker. The new wallpaper's character is outlined
first, then the colours of the whole desktop follow it.</sub></td>
<td width="50%"><img src="ashura/screenshots/edges.webp" alt="The screen edges"><br>
<sub>The edges: volume and brightness on the right, tools on the left, the
music bar at the bottom.</sub></td>
</tr>
<tr>
<td><img src="ashura/screenshots/desktop.webp" alt="Desktop in dark mode"><br>
<sub>Dark mode, with a terminal and files open.</sub></td>
<td><img src="ashura/screenshots/sidebar.webp" alt="The right sidebar"><br>
<sub>The right sidebar: the wallpaper's character as a banner, quick toggles,
notifications and the Docker line.</sub></td>
</tr>
<tr>
<td><img src="ashura/screenshots/overview.webp" alt="Overview and search"><br>
<sub>Tap Super: search, the overview of every workspace.</sub></td>
<td><img src="ashura/screenshots/player.webp" alt="The music player"><br>
<sub>The full player: YouTube, Spotify, local files and radio, with a real
queue.</sub></td>
</tr>
<tr>
<td><img src="ashura/screenshots/cockpits.webp" alt="Cockpit picker"><br>
<sub>Super+Space: pick a repo to put on stage.</sub></td>
<td><img src="ashura/screenshots/settings.webp" alt="Settings"><br>
<sub>Settings, with a search over every option.</sub></td>
</tr>
<tr>
<td><img src="ashura/screenshots/keys.webp" alt="Every key"><br>
<sub>Super+/ lists every key, searchable.</sub></td>
<td><img src="ashura/screenshots/login-picker.webp" alt="Login screen picker"><br>
<sub>Pick the login screen from animated previews.</sub></td>
</tr>
</table>

## What's in it

| | |
|---|---|
| **Top bar** | Four looks in Settings, Bar. **Island**, the default: one small island in the middle that widens on hover and for news (a notification, a new song, the battery passing each 10 percent, the charger) and keeps the time centred. **Line**: one plain bar. **Pills**: every group in its own pill. **Classic**. Frosted glass lets the blurred wallpaper through as far as the text stays readable, and turns solid while a panel or a window touches the bar. The window title sits in a fixed slot so nothing moves when it changes, the song's pill is its own progress bar, and the bar can slide away after 10 seconds with no input. Top or bottom of the screen. |
| **Dashboard** | Hover the screen edge above the island or the clock, or click it. It grows out of the island, the clock pill or the bar, and the pointer can cross the gap to it freely. **Dashboard:** a clock inside a ring that fills as the day goes, you with your picture, a month where days with deadlines carry a dot (click a day to see, tick and add its items), and the player inside its visualizer ring. **Performance:** CPU, GPU, disks with free space, network, memory, and a battery card in the colour of the power profile. **Apps:** every app as a bar as long as its memory, with its icon, CPU, and close or kill on hover. **Cockpits:** each repo's unpushed commits on a small git line, with changed files, CI, pull requests and any coding agent working in it. **Agents:** below. |
| **Repo cockpits** | A space of its own, workspaces 101 to 110, apart from your own 1 to 10. Super+D goes in and out, Super+Space picks a repo, and Super+1..0 stay inside the cockpit. Everything opened there belongs to the repo on stage: switching repo parks its windows and brings the next repo's back to the same slots. Ctrl+Super+D closes a repo. Driven by [devpit](https://github.com/Haise-727/devpit), included here as a submodule. |
| **Coding agents** | With Claude Code connected (`ashura/install.sh --agents`, or `devpit agent setup` later), the island says when a session needs you or has finished, and a click goes to its window. The dashboard's Agents tab shows your session and weekly limits, tokens over the last 7 days by project and model, and the sessions running now. Cockpit rows show the same state. |
| **Right sidebar** | A banner cut from the wallpaper (its character stands out of the top), quick toggles, notifications, and a Docker line at the bottom. The line counts running containers, images and volumes, with a badge for what changed since you last looked; click it for containers grouped by compose project with start, stop, restart and logs, and images and volumes with their sizes. It never deletes anything. |
| **Edge panels** | Right edge: a dial out of the edge with volume and brightness arcs, their values riding the tips; drag or scroll to change them. Volume and brightness keys send a ripple out of the edge with the new value. Left edge: a rail of icons for the translator, booru and screen translation. Bottom edge: the music bar with lyrics and seeking (the top edge when the bar is at the bottom). Each edge can be switched in Settings, Desktop and edges. |
| **Music** | The music bar opens into a full player: YouTube and Spotify playlists and search, local files, SoundCloud and internet radio, liked songs and a queue you can reorder. While something plays: a wave round the focused window, thin bars along the bottom edge, synced lyrics on the desktop ([LRCLIB](https://lrclib.net)) as a karaoke line (a bouncing note in instrumental parts) or as stickers, and a ring round the cover in the dashboard. All of it from one shared cava, all of it off when nothing plays. The player's Settings tab (the gear at the bottom of its list) sets the bars' height and thickness and the lyrics, with a live preview. |
| **Who plays first** | A video, a game or a call comes first: it pauses Spotify and the player with a short fade, and they fade back in a few seconds after it goes quiet. Wallpaper music fades under both. Within each kind, one player plays at a time. A button on the music bar turns the coming back off. |
| **Wallpapers** | Super+Shift+W picks a random one (a picture, a video or a shader, never the one in use or one you hid), Super+W opens the picker: five looks you can tick in Settings (slanted slices, hexagons, one big picture over a strip that turns to dust as you move, a justified wall, and a fan of wedges round a hub that can sit at eight places), with filters for kind, folder, favourites and tags in a bar that hangs from the top edge when the pointer goes there (the looks dim behind it), a colour rail under the list that shows where the wallpaper in use sits in the colours, a search box and a details card where you add tags. Changes are drawn: tick the ones you want in Settings (several are taken in turn, one fixes it) from the outline of the new wallpaper's character, dust (three swipes: the old pixels dust away, the character lands alone, then the background), sand swirl (the picture turns about the middle), sketch (the wallpaper's line art is drawn, then the colour fills in), photo cutout (a colour-coded box closes on the character), a layered outline (the new character's outline with a crosshair on each head, or a painted X over the eyes in a close-up, line art in the wallpaper's own colour, black line art, watercolour, then the picture), the wallpaper's name in big letters that dusts away into the new picture, and a few plainer ones, in three length classes (quick, standard, long) you set in Settings, and preview each there. The fan has a change of its own: the chosen wedge opens out over the screen. Live wallpapers are videos and shaders that react to music and the mouse. Press C in the picker to recolour a picture with a palette (nord, gruvbox, catppuccin, and more) and keep a copy. Playlists (hand-picked, or by folder, tag, kind and favourites; shuffled or in order) change the wallpaper every few minutes, and a schedule picks one by time, weekday and power source. Every wallpaper recolours the shell, the terminal, GTK and Qt apps. A wallpaper smaller than the screen can be upscaled when you say yes; the original is kept in a `low res` folder beside it. |
| **Wallpaper music** | A wallpaper can have its own song. It starts 3 seconds after the wallpaper settles and fades in; a video wallpaper's song starts where the video is. It fades to silence when any other app makes sound, pauses on the lock screen, and shows in the music bar like any player. Links are kept by [wallsong](https://github.com/Haise-727/wallsong), included here as a submodule. |
| **Games** (optional) | [gamepit](https://github.com/Haise-727/gamepit), included as a submodule, keeps a library of the games you choose: Steam ones, and Windows ones through Proton. Run `gamepit/install.sh` and you get a Games window (Super+Shift+G), a Games tab in the left sidebar and a Games page in the menu. The window has the chosen game's banner over your covers, your Steam achievements, options for each game, adding by .exe, setup file or folder, a page for disk space and Proton versions, sharing saves with Windows, a couch mode for a controller, and its own cover size, text, font and icon settings. There is no Epic, GOG or Amazon sign-in. Nothing of it is installed otherwise. |
| **Settings** | Super+I. One window for the look, the bar, sidebars and popups, desktop and edges, wallpapers, music, wallpaper music, cockpits, lock and battery, and the system, with a search over every option. |
| **Launch workspace** | Workspace 10 is a full screen dashboard: profile, clock, media with cava, a lofi radio, notifications and system stats. |
| **Login screen picker** | `/logintheme` in search: pick any [qylock](https://github.com/Darkkal44/qylock) SDDM theme from animated previews. |
| **Lock** | An on screen keyboard on the lock screen. If the shell crashes or reloads while locked, hyprlock takes over the lock, so you can always type your password. |
| **Desktop clock** | Sits in the wallpaper's quietest spot and slides there when the wallpaper changes. |
| **No Alt key needed** | Every bind works without Alt, and Right Alt acts as Super. Built for a laptop whose Alt keys failed. |

## Keys

**Super+/** shows every key with what it does. The main ones:

| Key | Does |
|---|---|
| Super (tap) | Search and the overview |
| Super+G | The menu: the same things as a tree |
| Super+Shift+G | Game library (with gamepit installed) |
| Super+Space | Pick a cockpit (repo) |
| Super+D | Into the cockpit and back out |
| Ctrl+Super+D | Close the repo on stage |
| Ctrl+Super+Shift+D | Send a window to the same slot in the other space (3 and 103) |
| Super+Shift+W | Random wallpaper |
| Super+W | Wallpaper picker |
| Ctrl+Super+T | Grid wallpaper picker (any folder) |
| Super+Backspace | Close a window |
| Super+Shift+D | Maximize |
| Super+R | Browser |
| Ctrl+Super+Left or Right, Super+scroll, 3 finger swipe | Next or previous workspace, staying inside the current group |
| Volume keys | Steps of 5%, up to 200% |
| Super+I | Settings |
| Super+Escape | Session menu |

## Install

Arch Linux with Hyprland 0.56 or newer (Lua config) and Quickshell:

```sh
git clone --recursive https://github.com/Haise-727/ashura
cd ashura
ashura/install.sh --dry-run   # see what it would do
ashura/install.sh
```

Two big extras are left out unless you ask for them (both also have an Install
button in Settings, Wallpapers):

```sh
ashura/install.sh --models    # wallpaper transition models, about 5 GB
ashura/install.sh --upscale   # wallpaper upscaler, about 8 GB
```

`ashura/install.sh --agents` connects Claude Code: hooks in
`~/.claude/settings.json` (merged, with a copy of the old file kept) and a skill
that tells the agent how the desktop is put together.
`devpit agent setup --remove` takes the hooks out, and the skill is one link,
`~/.claude/skills/ashura`.

The installer adds the packages it needs, then backs up everything it replaces
into `~/.local/state/ashura/backup-<time>/` with a `rollback.sh`. Your own
`kitty.conf` and fish config stay. Log out and back in afterwards, using the
same Hyprland login entry.

### First login

- **Super+Shift+W** picks a wallpaper, which sets the colours for everything.
- Tap **Super** for search and the overview. **Super+/** shows every key.
- Hover the screen edges: right for volume and brightness, left for a second
  for the translator and booru, bottom for the music bar, the edge above the
  island for the dashboard. Settings (Super+I), Bar picks the bar's look.
- Cockpits need [devpit](https://github.com/Haise-727/devpit). The installer
  links the copy in `devpit/` when nothing else provides it.
- Wallpaper music needs [wallsong](https://github.com/Haise-727/wallsong), linked
  from `wallsong/` the same way. Give a wallpaper a song with
  `wallsong link <wallpaper> <music file or URL>`; `wallsong help` lists the rest.
- The wallpapers in the screenshots are backed up in
  [ashura-wallpapers](https://github.com/Haise-727/ashura-wallpapers). Each series is a zip in its release; `./wallpapers restore` there puts
  them in `~/Pictures/Wallpapers`, and `./wallpapers backup` uploads what changed.

### Updating

`ashura/sync.sh` copies the repo's Hyprland and shell files over the installed
ones and reloads Hyprland; the shell reloads itself. It never deletes files and
never touches the generated colour files. `--dry-run` lists what would change.
It refuses to run while the screen is locked, because a shell reload under the
lock drops the lock screen.

### If something goes wrong

- Run the `rollback.sh` the installer printed, then log out and in.
- A crashed lock screen fixes itself: within a few seconds a plain password
  prompt (hyprlock) takes over. Type your password and the shell comes back.

## Search and menu

Tap **Super** and type what you want. Nothing needs a symbol.

- **Apps, actions and switches**, by their name or by what you would call them:
  `terminal`, `record`, `lens`, `keys`, `wallpaper`. A switch shows whether it
  is on, and flips without closing the list. Rows with a key binding show it.
- **Settings**: every page and section, opened at that spot.
- **Wi-Fi, Bluetooth and sound**: pick a network, connect headphones, switch
  speakers or microphone. Also default apps, timezone and DNS.
- **Packages**: `install firefox` searches the repos and the AUR, `remove x`
  what you installed. Enter shows a package's details; installing and removing
  happen in a terminal where you confirm.
- **Web and terminal apps**: `webapp Chat chat.example.com` or `tui btop` adds
  one to your apps.
- **Files**: `share notes` sends a file with LocalSend (install `localsend-bin`
  from the AUR), `convert clip` turns videos, pictures and sound into other
  formats without touching the original. Type just `share` or `convert` to
  choose the file in your file picker.
- **Looks**: colour themes (Nord, Gruvbox, Catppuccin and more), cursor and
  icon theme. Also QR codes, and internet and disk speed tests.
- **Agents**: `claude why is my bar slow` starts Claude Code with that question
  (also `codex`, `gemini` and others you have installed; `ask` takes the first).
  In a cockpit it starts in that repo. Add your own in
  `~/.config/ashura/agents.json`.
- **Open windows**, and **files** in your home folder (hidden ones left out).
- **Values**: `volume 40`, `brightness 60`, `timer 10m`, `accent #7aa2f7`,
  `remind friday 6pm call home`.
- **Sums and units**: `45*12`, `5 km to miles`. Enter copies the answer.
- The web is always the last row, and it takes you to the browser.

**Super+G** shows the same things as a menu you walk with the arrows: Enter
opens a folder, Backspace goes back, and typing filters the level you are on.

A network or device you pick stays on screen and says whether it worked.

Shut down, restart, log out, disconnecting Wi-Fi and removing a web app or a
game run only while Enter is held. Let go early and the bar drains back. The eye
on a row hides it from search, and Settings, Search brings it back.

Symbols still narrow the list: `;` clipboard, `:` emoji, `>` apps, `$` command,
`?` web, `=` sums, `/` your scripts.

Your own entries go in `~/.config/ashura/menu.json`, laid over the shipped
[menu.json](dots/.config/quickshell/ashura/assets/ashura/menu.json):

```json
{
  "my": { "label": "Mine", "icon": "star" },
  "my.youtube": { "label": "YouTube", "words": ["yt"], "icon": "smart_display",
                  "action": "sh:xdg-open https://youtube.com" },
  "app:org.kde.okular": { "words": ["textbooks"] }
}
```

An entry with `"rows": ["program", "args"]` is a level that program fills. It
prints a JSON list of `{ id, label, icon, verb, note, run, hold, keep }`, where
`run` is the command for the row as a list. With `"search": true` its rows are
also found from the top of the menu.

## Agenda

Deadlines and to-dos live in `~/.config/ashura/agenda.json`, one list for the
whole shell: the dashboard calendar shows and edits it, and anything else
(a checklist, reminders) can read and write the same file.

## Booru

The left sidebar's image board starts on Konachan, which needs no key.
Gelbooru needs an API key: copy `~/.config/ashura/booru-keys.json.example` to
`booru-keys.json`, add your key (Gelbooru, My Account, Options), then type
`/mode gelbooru`. Tags you never want to see go in
`~/.config/ashura/booru-blacklist.txt`, one per line.

## Wallpaper changes and their models

Several changes are drawn from what is in the new wallpaper: the outline, photo
cutout and dust changes (and the desktop parallax) need its character cut out,
the sketch and layered outline changes need its line art, and the layered
outline puts a crosshair on each head, or a painted X over the eyes in a
close-up. Small models do this on your own computer. Install them from Settings,
Wallpapers, with `ashura/install.sh --models`, or later with:

```sh
~/.config/quickshell/ashura/scripts/ashura/wallfx instalar
```

| Model | Used for | Licence |
|---|---|---|
| [ToonOut](https://huggingface.co/joelseytre/toonout), [BiRefNet](https://huggingface.co/onnx-community/BiRefNet-ONNX) | cutting the character out | MIT |
| [LaMa](https://huggingface.co/Carve/LaMa-ONNX) | filling in behind the character | Apache-2.0 |
| [Depth Anything V2 Base](https://huggingface.co/onnx-community/depth-anything-v2-base) | desktop parallax layers | CC-BY-NC-4.0 |
| [Informative Drawings](https://github.com/carolineec/informative-drawings) | line art | MIT |
| [deepghs head](https://huggingface.co/deepghs/anime_head_detection) and [eye detection](https://huggingface.co/deepghs/anime_eye_detection) | crosshairs and X marks | MIT, OpenRAIL |

They take about 5 GB with their Python environment, and `uv` is needed (the
installer adds it). An Nvidia card makes them quick; on other graphics they run
on the processor, which is slow. None of the models is stored in this repo.
Each wallpaper is prepared once and kept in `~/.cache/wallfx`; the picker
prepares new ones in the background.

When it outlines the wrong thing (in a wide scene with a small figure it can
pick a big object in the foreground), give it a box around the character, as
fractions of the picture from the left and top edges:

```sh
wallfx focus "<wallpaper>" 0.36 0.22 0.64 0.70   # left top right bottom
wallfx focus "<wallpaper>" clear                   # back to the whole picture
```

The box is kept in `~/.config/wallfx/focus.json` and follows the picture's
content, so moving or renaming it keeps the box. A wallpaper that should never
get an outline (the model finds a building or a field) goes in
`~/.config/wallfx/sin-perfil`, one file name per line; it then spreads in
instead.

### File names and the title change

The title change writes the character's name big on the left. It reads the name from the
file name: the capitalised words at the start, at most three, stop at the first lower case
word. So `Hatsune Miku playing a winged piano.jpg` shows HATSUNE and MIKU on two lines,
`Kirito and Asuna lying together.jpg` shows KIRITO, and `Amiya at dawn.jpg` shows AMIYA.
Write the scene after the name in lower case and it never shows.

A file name that does not start with a name (`pink haired girl in flowers.jpg`, or one that
starts with a word like girl, the or a colour) gets one kanji for the picture's colour
instead, with its English word in a small filled box under it. A file with a name gets the
scene words from its file name in that box (`Amiya at dawn.jpg` gives AMIYA and AT DAWN). Each colour has several
words and the file name picks one, so a wallpaper always gets the same one:

| colour | words |
| --- | --- |
| red | 血 blood, 紅 crimson, 朱 vermilion, 怒 rage, 緋 scarlet, 烈 fierce, 熱 heat |
| orange | 炎 fire, 焔 flame, 燃 burn, 暁 dawn, 夕 evening, 橙 orange, 灯 lamp, 秋 autumn, 暖 warm |
| yellow | 光 light, 金 gold, 陽 sun, 輝 radiance, 黄 yellow, 穂 grain, 昼 daytime |
| lime | 葉 leaf, 芽 sprout, 若 youth, 風 wind, 新 fresh, 草 grass |
| green | 森 forest, 緑 green, 樹 tree, 命 life, 林 grove, 山 mountain, 蔓 vine |
| teal | 翠 jade, 泉 spring, 苔 moss, 静 stillness, 湖 lake, 清 clear, 水 water |
| cyan | 海 sea, 波 wave, 氷 ice, 潮 tide, 川 river, 涼 cool, 露 dew |
| azure | 空 sky, 雲 cloud, 雨 rain, 雪 snow, 天 heaven, 虹 rainbow, 朝 morning |
| blue | 蒼 azure, 夜 night, 星 star, 深 deep, 藍 indigo, 暗 dark, 銀 silver, 宙 space |
| violet | 夢 dream, 紫 violet, 月 moon, 幻 illusion, 霞 haze, 暮 twilight, 魔 demon |
| magenta | 桜 blossom, 艶 gloss, 恋 love, 華 bloom, 美 beauty, 魅 charm, 舞 dance |
| pink | 花 flower, 姫 princess, 桃 peach, 春 spring, 蕾 bud, 愛 affection |
| grey | 影 shadow, 無 nothing, 灰 ash, 霧 mist, 闇 darkness, 死 death, 虚 void, 黒 black, 白 white, 静 silence, 雨 rain, 雲 cloud, 夜 night, 骨 bone, 冷 cold, 孤 alone, 鋼 steel, 煙 smoke |

The folder is never used. The one saying on the right (with its meaning in a box under it) is picked from a
list for the picture's colour, by a hash of the file name. Its words are not in the file name. What they mean:

| colour | sayings |
| --- | --- |
| warm (red, orange, yellow) | 烈火燎原 a fierce fire sweeping the plain; 夕焼け小焼け evening glow, sunset glow; 灼熱の夢 a scorching dream; 炎のように like a flame; 烽火连天 beacon fires reach the sky; 朱夏の候 the season of red summer; 日出江花红胜火 at sunrise the river flowers are redder than fire; 火树银花 fire trees and silver flowers: a dazzling night of lights; 红日东升 the red sun rises in the east; 星火燎原 one spark can start a prairie fire; 夕阳无限好 the setting sun is endlessly lovely; 朝焼け morning glow; 熱血 hot blood: passion; 浴火重生 reborn from the fire; 如日中天 like the sun at noon: at the peak; 红尘 the red dust: the mortal world; 炎天下 under the blazing sky; 赤心 a sincere heart |
| green (lime, green, teal) | 森羅万象 all things in the universe; 山清水秀 clear mountains, fair waters; 新緑の風 wind of fresh green; 万物生长 all things grow; 木漏れ日 sunlight through the trees; 青山不改 the green hills do not change; 草木皆兵 every bush looks like a soldier; 绿水青山 green waters, green mountains; 生生不息 life that never stops; 春风化雨 spring wind turns to rain; 柳暗花明 willows dark, flowers bright: hope after a hard turn; 若葉 young leaves; 風薫る a scented breeze; 草长莺飞 grass grows, orioles fly; 郁郁葱葱 lush and green; 山高水长 high mountains, long rivers; 一叶知秋 one leaf tells you autumn has come; 緑陰 the shade of green trees |
| blue (cyan, azure, blue) | 碧海蓝天 blue sea, blue sky; 雨過天青 the sky clears after rain; 星河滚烫 the star river burns; 蒼き空 the blue sky; 潮騒 the sound of the tide; 静水深流 still waters run deep; 海内存知己 a true friend anywhere in the seas; 海阔天空 wide sea, open sky; 波光粼粼 sparkling ripples; 青い鳥 the blue bird; 天高云淡 high sky, thin clouds; 万里无云 ten thousand miles without a cloud; 水天一色 water and sky, one colour; 乘风破浪 ride the wind, break the waves; 凪 calm; 蒼穹 the vault of heaven; 澄み渡る clear and far-reaching; 深海 the deep sea |
| pink and violet (violet, magenta, pink) | 花落知多少 how many flowers have fallen; 夢幻泡影 dream, illusion, bubble, shadow; 桜吹雪 a storm of cherry petals; 月下独酌 drinking alone under the moon; 紫電清霜 purple lightning, clear frost; 朧月夜 a hazy moonlit night; 一花一世界 a world in a flower; 花好月圆 flowers in bloom, a full moon: perfect happiness; 春暖花开 spring is warm, flowers open; 花鳥風月 flowers, birds, wind, moon: the beauty of nature; 散る桜 falling cherry blossoms; 夜桜 cherry blossoms at night; 月明星稀 the moon is bright, the stars are few; 儚い fleeting; 紫气东来 purple air comes from the east: a good omen; 水月镜花 moon in water, flower in a mirror: an illusion; 夢の跡 traces of a dream; 繁花似锦 flowers like brocade; 月光如水 moonlight like water |
| grey | 一期一会 one time, one meeting; 月影 moonlight; 寂静之间 in the silence; 無常 impermanence; 影は光の裏 shadow is the other side of light; 空山不见人 an empty mountain, no one in sight; 沈黙は金 silence is golden; 万籁俱寂 every sound is silent; 諸行無常 all things pass; 空即是色 emptiness is form; 心如止水 a heart like still water; 静中有动 motion within stillness; 雨音 the sound of the rain; 霧の中 in the mist; 夜の帳 the veil of night; 風花 snowflakes drifting on the wind; 曇り空 a cloudy sky; 孤独 solitude; 闇夜 a dark night |

## Wallpaper picker

Super+W opens it over the desktop. Arrow keys move, Enter applies, Esc closes.

| Key | What it does |
|---|---|
| / | Search names, folders and tags |
| F | Favourite or not |
| I, Space, right click | Details: file, size, tags (type one and press Enter) |
| Shift+Down | The tag strip (click tags to filter) |
| C | Recolour the picture (needs [gowall](https://github.com/Achno/gowall)) |
| 1 to 5 | The looks that are ticked in Settings, in the bar's order: slices, hexagons, sandy, wall, fan |
| H | Move the fan's hub to the next of eight places (or drag the hub with the mouse; it settles at the nearest) |
| Wheel, touchpad swipe | Along the slices, hexagons, sandy strip and fan (up, down or sideways), by rows in the wall |
| Pointer near the top | The filter bar comes down (the looks dim a little); it also shows while you search |

Thumbnails and colours are made once for each wallpaper and kept in
`~/.cache/ashura/wallindex`. Favourites, tags and use counts are in
`~/.config/ashura/wallindex.json` and follow a wallpaper when it is moved or
renamed. Settings, Wallpapers has the looks to use, the order, an optional video
in the chosen slice, and the changes to use with a preview of each and their length.

`ashura/qa/picker_qa.py` drives the picker and the wallpaper changes like a person
would (keys, the wheel, a touchpad swipe, clicks, rapid presses) inside the
`~/ricelab` sandbox and checks what really happens; run it after changing either.

## Known issues

See [ashura/ISSUES.md](ashura/ISSUES.md).

## Credits

Each line says what the thing is, where it comes from, and what it does here.

- **Shell and Hyprland config**: [end-4/dots-hyprland](https://github.com/end-4/dots-hyprland) (illogical-impulse, [GPL-3.0](LICENSE)). Ashura began as a fork of it and keeps much of its code. Thanks to end-4 and its contributors.
- **Wallpaper selector and transitions**: designs and ideas from [skwd-wall](https://github.com/liixini/skwd-wall) and [skwd-wall v2](https://github.com/liixini/skwd-wall/tree/v2) by liixini ([MIT](licenses/skwd-wall-MIT.txt)). The picker's looks, slice layout, spring, colour groups, filter bar and details card, playlists and schedules, and the layered outline, title, sand, drawing and photo cutout changes (the changes are written again here).
- **First wallpaper transitions and coverflow picker**: [pocket-dots](https://github.com/diegoMalagrida/pocket-dots) by diegoMalagrida (GPL-3.0).
- **Shader transitions**: [gl-transitions](https://github.com/gl-transitions/gl-transitions) (MIT), their ideas and names.
- **File manager and file picker**: [Luciole](https://github.com/noctalia-dev/luciole) by Noctalia (MIT). Browses files and shows the Open and Save dialogs, in the wallpaper's colours. The installer adds it.
- **Shapes**: [rounded-polygon-qmljs](https://github.com/end-4/rounded-polygon-qmljs) (Apache-2.0), copied into `modules/common/widgets/shapes` with its licence.
- **Services, sliders and pets**: [caelestia-dots/shell](https://github.com/caelestia-dots/shell) (GPL-3.0). Parts of the network, brightness and icon services, the edge sliders, the kurukuru gif and the bongo cat.
- **Recolouring**: [gowall](https://github.com/Achno/gowall) (MIT), its palettes.
- **Character cut-out**: [ToonOut](https://huggingface.co/joelseytre/toonout) and [BiRefNet](https://huggingface.co/onnx-community/BiRefNet-ONNX) (MIT). Find the character in a wallpaper.
- **Line art**: [Informative Drawings](https://github.com/carolineec/informative-drawings), anime weights (MIT). Draws the lines in the sketch and layered outline changes.
- **Crosshairs and X marks**: deepghs [head](https://huggingface.co/deepghs/anime_head_detection) (MIT) and [eye](https://huggingface.co/deepghs/anime_eye_detection) (OpenRAIL) detection. Find where the layered outline's marks go.
- **Desktop parallax**: [LaMa](https://huggingface.co/Carve/LaMa-ONNX) (Apache-2.0) and [Depth Anything V2](https://huggingface.co/onnx-community/depth-anything-v2-base) (CC-BY-NC-4.0). Fill in behind the character and judge depth.
- **Login screen**: [qylock](https://github.com/Darkkal44/qylock) by Darkkal44. SDDM themes and their previews.

## Licence

GPL-3.0. See [LICENSE](LICENSE); third party licences are in [licenses/](licenses/).
