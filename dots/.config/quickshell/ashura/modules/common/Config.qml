pragma Singleton
pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import qs.modules.common.functions

Singleton {
    id: root
    property string filePath: Directories.shellConfigPath
    property alias options: configOptionsJsonAdapter
    property bool ready: false
    property int readWriteDelay: 50 // milliseconds
    property bool blockWrites: false

    function setNestedValue(nestedKey, value) {
        let keys = nestedKey.split(".");
        let obj = root.options;
        let parents = [obj];

        // Traverse and collect parent objects
        for (let i = 0; i < keys.length - 1; ++i) {
            if (!obj[keys[i]] || typeof obj[keys[i]] !== "object") {
                obj[keys[i]] = {};
            }
            obj = obj[keys[i]];
            parents.push(obj);
        }

        // Convert value to correct type using JSON.parse when safe
        let convertedValue = value;
        if (typeof value === "string") {
            let trimmed = value.trim();
            if (trimmed === "true" || trimmed === "false" || !isNaN(Number(trimmed))) {
                try {
                    convertedValue = JSON.parse(trimmed);
                } catch (e) {
                    convertedValue = value;
                }
            }
        }

        obj[keys[keys.length - 1]] = convertedValue;
    }

    Timer {
        id: fileReloadTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.reload()
        }
    }

    Timer {
        id: fileWriteTimer
        interval: root.readWriteDelay
        repeat: false
        onTriggered: {
            configFileView.writeAdapter()
        }
    }

    FileView {
        id: configFileView
        path: root.filePath
        watchChanges: true
        blockWrites: root.blockWrites
        onFileChanged: fileReloadTimer.restart()
        onAdapterUpdated: fileWriteTimer.restart()
        onLoaded: root.ready = true
        onLoadFailed: error => {
            if (error == FileViewError.FileNotFound) {
                writeAdapter();
            }
        }

        JsonAdapter {
            id: configOptionsJsonAdapter

            property JsonObject policies: JsonObject {
                property int weeb: 1 // 0: No | 1: Open | 2: Closet
            }

            property JsonObject appearance: JsonObject {
                property bool extraBackgroundTint: true
                // How much of the wallpaper's deep accent colour the panels take (0-0.4).
                property real wallpaperTint: 0.2
                property int fakeScreenRounding: 2 // 0: None | 1: Always | 2: When not fullscreen
                property JsonObject fonts: JsonObject {
                    property string main: "Google Sans Flex"
                    property string numbers: "Google Sans Flex"
                    property string title: "Google Sans Flex"
                    property string iconNerd: "JetBrains Mono NF"
                    property string monospace: "JetBrains Mono NF"
                    property string reading: "Readex Pro"
                    property string expressive: "Space Grotesk"
                }
                property JsonObject transparency: JsonObject {
                    property bool enable: false
                    property bool automatic: true
                    property real backgroundTransparency: 0.11
                    property real contentTransparency: 0.57
                }
                property JsonObject wallpaperTheming: JsonObject {
                    property bool enableAppsAndShell: true
                    property bool enableTerminal: true
                    property JsonObject terminalGenerationProps: JsonObject {
                        property real harmony: 0.6
                        property real harmonizeThreshold: 100
                        property real termFgBoost: 0.35
                        property bool forceDarkMode: false
                    }
                }
                property JsonObject palette: JsonObject {
                    property string type: "auto" // Allowed: auto, scheme-content, scheme-expressive, scheme-fidelity, scheme-fruit-salad, scheme-monochrome, scheme-neutral, scheme-rainbow, scheme-tonal-spot
                    property string accentColor: ""
                }
            }

            property JsonObject audio: JsonObject {
                // Values in %
                property JsonObject protection: JsonObject {
                    // Prevent sudden bangs
                    property bool enable: false
                    property real maxAllowedIncrease: 10
                    property real maxAllowed: 99
                }
            }

            property JsonObject apps: JsonObject {
                property string bluetooth: "blueman-manager"
                property string changePassword: "kitty -1 --hold=yes fish -i -c 'passwd'"
                property string network: "nm-connection-editor"
                property string networkEthernet: "nm-connection-editor"
                property string taskManager: "gnome-system-monitor"
                property string terminal: "kitty -1" // This is only for shell actions
                property string volumeMixer: `~/.config/hypr/hyprland/scripts/launch_first_available.sh "pavucontrol-qt" "pavucontrol"`
            }

            property JsonObject background: JsonObject {
                property string wallpaperPath: ""
                property string thumbnailPath: ""
                property bool hideWhenFullscreen: true
                // Small wallpapers: services/Upscaler.qml, scripts/ashura/ashura-upscale
                property JsonObject upscale: JsonObject {
                    property bool ask: true          // offer it for pictures smaller than the screen
                    property string target: "screen" // upscale to: "screen", "1440p" or "4k" (never below the screen)
                    property string engine: "ashura" // "ashura" (PyTorch models) or "upscayl" (Upscayl's, Vulkan)
                    property string upscayl: "u-digitalart" // the model with the Upscayl engine
                    property string anime: "ultrasharp2"
                    property string flat: "ultrasharp2"
                    property string photo: "unidat"
                    property list<string> skip: []   // pictures you said never for
                }
                // Wallpaper music: services/PaperMusic.qml, links kept by the wallsong tool
                property JsonObject music: JsonObject {
                    property bool enabled: true
                    property real volume: 0.6        // all wallpaper music, before each link's own volume
                    property int delay: 3000         // ms a wallpaper must stay before its music loads
                    property string duck: "silence"  // when other apps make sound: "silence", "quieter" or "off"
                    property real quieter: 0.3       // share of the volume kept when duck is "quieter"
                }
                property JsonObject parallax: JsonObject {
                    property bool vertical: false
                    property bool autoVertical: false
                    property bool enableWorkspace: true
                    property real workspaceZoom: 1.12 // Relative to wallpaper size
                    property bool enableSidebar: true
                    property bool panelsOnlyWhenEmpty: true   // Ashura: panels leave it still while a window is open
                    // Ashura: how far workspaces and panels slide it, as a share of
                    // the room the zoom leaves (0.5 would reach the edge on its own).
                    property real workspaceRange: 0.3   // workspaces span the middle 60 %
                    property real panelShift: 0.22      // an open panel pushes it this far
                    property real widgetsFactor: 1.2
                }
            }

            property JsonObject bar: JsonObject {
                property JsonObject autoHide: JsonObject {
                    property bool enable: false
                    property int hoverRegionWidth: 2
                    property bool pushWindows: false
                    property JsonObject showWhenPressingSuper: JsonObject {
                        property bool enable: true
                        property int delay: 140
                    }
                }
                property bool bottom: false // Instead of top
                // Ashura: slide the bar away after this long with no input; any
                // key or pointer movement brings it back. Windows take its space.
                property JsonObject idleHide: JsonObject {
                    property bool enable: true
                    property int seconds: 10
                }
                // Ashura: the bar's look. "line": one plain full bar; "outline":
                // the same pieces, each group in its own outlined pill;
                // "island": one small island in the middle that grows for news
                // (notifications, a new song, the battery) and for the pointer;
                // "classic": rounded pills in a full bar.
                property string style: "island"
                // Frosted glass: the fills let a blurred wallpaper through, as
                // much as the text allows (services/BarGlass.qml).
                property bool glass: true
                // The tray and status icons rest at a lower strength and come
                // up when the pointer is on the bar or something needs you.
                property bool quietIcons: true
                property int cornerStyle: 0 // 0: Hug | 1: Float | 2: Plain rectangle
                property bool floatStyleShadow: true // Show shadow behind bar when cornerStyle == 1 (Float)
                property bool borderless: false // true for no grouping of items
                property string topLeftIcon: "ashura" // "ashura" (the kanji), "distro", or any icon name in assets/icons
                property bool verbose: true
                property bool vertical: false
                property list<string> screenList: [] // List of names, like "eDP-1", find out with 'hyprctl monitors' command
                property JsonObject workspaces: JsonObject {
                    property bool monochromeIcons: true
                    property int shown: 10
                    property bool showAppIcons: true
                    property bool alwaysShowNumbers: false
                    property list<string> numberMap: ["1", "2"] // Characters to show instead of numbers on workspace indicator
                    property bool useNerdFont: false
                }
                property JsonObject indicators: JsonObject {
                    property JsonObject notifications: JsonObject {
                        property bool showUnreadCount: false
                    }
                }
                property JsonObject tooltips: JsonObject {
                    property bool clickToShow: false
                }
            }

            property JsonObject battery: JsonObject {
                property int low: 20
                property int critical: 5
                property int full: 101
                property bool automaticSuspend: true
                property int suspend: 3
            }

            property JsonObject cheatsheet: JsonObject {
                // Use a nerdfont to see the icons
                // 0: 󰖳  | 1: 󰌽 | 2: 󰘳 | 3:  | 4: 󰨡
                // 5:  | 6:  | 7: 󰣇 | 8:  | 9: 
                // 10:  | 11:  | 12:  | 13:  | 14: 󱄛
                property string superKey: ""
                property bool useMacSymbol: false
                property bool splitButtons: false
                property bool useMouseSymbol: false
                property bool useFnSymbol: false
                property JsonObject fontSize: JsonObject {
                    property int key: Appearance.font.pixelSize.smaller
                    property int comment: Appearance.font.pixelSize.smaller
                }
            }

            property JsonObject conflictKiller: JsonObject {
                property bool autoKillNotificationDaemons: false
                property bool autoKillTrays: false
            }

            property JsonObject games: JsonObject { // the Games window (gamepit)
                property string icon: "distro" // beside the title: "distro", "ashura" or "none"
                property string coverSize: "medium" // "small", "medium", "large" or "huge"
                property string banner: "medium" // "compact", "medium" or "large"
                property bool names: false // each game's name under its cover
                property bool about: true // the description on the banner
                property string textSize: "normal" // "small", "normal" or "large"
                property string font: "" // empty: the shell's font
                property string titleFont: "" // empty: the shell's title font
                property string order: "recent" // of the covers: "recent", "name" or "time"
            }

            property JsonObject interactions: JsonObject {
                property JsonObject scrolling: JsonObject {
                    property bool fasterTouchpadScroll: false // Enable faster scrolling with touchpad
                    property int mouseScrollDeltaThreshold: 120 // delta >= this then it gets detected as mouse scroll rather than touchpad
                    property int mouseScrollFactor: 120
                    property int touchpadScrollFactor: 450
                }
                property JsonObject deadPixelWorkaround: JsonObject { // Hyprland leaves out 1 pixel on the right for interactions
                    property bool enable: false
                }
            }

            property JsonObject language: JsonObject {
                property JsonObject translator: JsonObject {
                    property string targetLanguage: "auto" // Run `trans -list-all` for available languages
                    property string sourceLanguage: "auto"
                }
            }

            property JsonObject musicPlayer: JsonObject {
                // Ashura: extra sources added with the full player's + button
                // ("soundcloud", "radio")
                property list<string> extraSources: []
            }

            property JsonObject light: JsonObject {
                property JsonObject night: JsonObject {
                    property bool automatic: true
                    property string from: "19:00" // Format: "HH:mm", 24-hour time
                    property string to: "06:30"   // Format: "HH:mm", 24-hour time
                    property int colorTemperature: 5000
                }
                property JsonObject antiFlashbang: JsonObject {
                    property bool enable: false
                }
            }

            property JsonObject lock: JsonObject {
                property bool useHyprlock: false
                property bool launchOnStartup: false
                property JsonObject blur: JsonObject {
                    property bool enable: true
                    property real radius: 100
                    property real extraZoom: 1.1
                }
                property JsonObject security: JsonObject {
                    property bool unlockKeyring: true
                    property bool requirePasswordToPower: false
                }
                property bool materialShapeChars: true
            }

            property JsonObject media: JsonObject {
                // Ashura: starting one player pauses the others
                property bool onlyOnePlays: true
                // Ashura: other sound (a video, a game, a call) pauses Spotify and the
                // music bar's player, which resume once it is quiet (AutoPause).
                property bool priorityPause: true
                // ... and resumes it afterwards (the music bar's resume button)
                property bool autoResume: true
                // Attempt to remove dupes (the aggregator playerctl one and browsers' native ones when there's plasma browser integration)
                property bool filterDuplicatePlayers: true
            }

            property JsonObject networking: JsonObject {
                property string userAgent: "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/123.0.0.0 Safari/537.36"
            }

            property JsonObject notifications: JsonObject {
                property int timeout: 7000
                property JsonObject forceMonitor: JsonObject {
                    property bool enable: false
                    property string name: "" // Name of the monitor to show notifications on, like "eDP-1". Find out with 'hyprctl monitors' command
                }
            }

            property JsonObject osk: JsonObject {
                property string layout: "English (US)"
                property bool pinnedOnStartup: false
            }

            property JsonObject overview: JsonObject {
                property bool enable: true
                property real scale: 0.18 // Relative to screen size
                property real rows: 2
                property real columns: 5
                property bool orderRightLeft: false
                property bool orderBottomUp: false
                property bool centerIcons: true
            }

            property JsonObject regionSelector: JsonObject {
                property JsonObject targetRegions: JsonObject {
                    property bool windows: true
                    property bool layers: false
                    property bool content: true
                    property real opacity: 0.3
                    property real contentRegionOpacity: 0.8
                    property int selectionPadding: 5
                }
                property JsonObject circle: JsonObject {
                    property int strokeWidth: 6
                    property int padding: 10
                }
                property JsonObject annotation: JsonObject {
                    property bool useSatty: false
                }
            }

            property JsonObject resources: JsonObject {
                property int updateInterval: 3000
                property int historyLength: 60
            }

            property JsonObject tray: JsonObject {
                property bool monochromeIcons: true
                property bool showItemId: false
                property bool invertPinnedItems: true // Makes the below a whitelist for the tray and blacklist for the pinned area
                property list<var> pinnedItems: [ "Fcitx" ]
                property bool filterPassive: true
            }

            property JsonObject musicRecognition: JsonObject {
                property int timeout: 16
                property int interval: 4
            }

            property JsonObject search: JsonObject {
                property int nonAppResultDelay: 30 // This prevents lagging when typing
                property string engineBaseUrl: "https://www.google.com/search?q="
                property list<string> excludedSites: ["quora.com", "facebook.com"]
                property bool sloppy: false // Uses levenshtein distance based scoring instead of fuzzy sort. Very weird.
                property JsonObject prefix: JsonObject {
                    property bool showDefaultActionsWithoutPrefix: true
                    property string action: "/"
                    property string app: ">"
                    property string clipboard: ";"
                    property string emojis: ":"
                    property string math: "="
                    property string shellCommand: "$"
                    property string webSearch: "?"
                }
                property JsonObject imageSearch: JsonObject {
                    property bool useCircleSelection: false
                }
            }

            property JsonObject sidebar: JsonObject {
                property bool keepRightSidebarLoaded: true
                property JsonObject translator: JsonObject {
                    property bool enable: false
                    property int delay: 300 // Delay before sending request. Reduces (potential) rate limits and lag.
                }
                property JsonObject booru: JsonObject {
                    property int limit: 20
                    property JsonObject zerochan: JsonObject {
                        property string username: "[unset]"
                    }
                }
                property JsonObject quickToggles: JsonObject {
                    property string style: "classic" // Options: classic, android
                    // Ashura: the classic look is a grid of round buttons with
                    // labels. Pick which toggles show (and their order) with the
                    // sidebar's edit button; perRow sets how many fit a row.
                    property JsonObject classic: JsonObject {
                        property int perRow: 5
                        property list<string> toggles: ["network", "bluetooth", "audio", "mic", "notifications", "nightLight", "gameMode", "idleInhibitor", "darkMode", "onScreenKeyboard"]
                    }
                    property JsonObject android: JsonObject {
                        // Ashura: four columns so every row is full: two wide
                        // pills, then a wide pill and two squares.
                        property int columns: 4
                        property list<var> toggles: [
                            { "size": 2, "type": "network" },
                            { "size": 2, "type": "bluetooth"  },
                            { "size": 2, "type": "audio" },
                            { "size": 2, "type": "mic" },
                            { "size": 1, "type": "idleInhibitor" },
                            { "size": 1, "type": "screenSnip" },
                            { "size": 1, "type": "onScreenKeyboard" },
                            { "size": 1, "type": "darkMode" }
                        ]
                    }
                }

                property JsonObject quickSliders: JsonObject {
                    property bool enable: false
                    property bool showMic: false
                    property bool showVolume: true
                    property bool showBrightness: true
                }

                // Ashura: the header banner (services/HeaderBanner.qml): the
                // wallpaper, with its character cut out and standing over it
                property JsonObject banner: JsonObject {
                    property bool enable: true
                    property bool character: true
                    property int height: 330            // whole header, buttons included
                    property int blurWithCharacter: 55  // percent, the wallpaper behind a character
                    property int blurAlone: 18          // percent, the wallpaper when it has none
                }

                // Ashura: the Docker bar at the bottom (opens into the full view)
                property JsonObject docker: JsonObject {
                    property bool enable: true
                }
            }

            property JsonObject screenRecord: JsonObject {
                property string savePath: Directories.videos.replace("file://","") // strip "file://"
            }

            property JsonObject screenSnip: JsonObject {
                property string savePath: "" // only copy to clipboard when empty
            }

            property JsonObject sounds: JsonObject {
                property bool battery: false
                property string theme: "freedesktop"
            }

            property JsonObject time: JsonObject {
                // https://doc.qt.io/qt-6/qtime.html#toString
                property string format: "hh:mm"
                property string shortDateFormat: "dd/MM"
                property string dateWithYearFormat: "dd/MM/yyyy"
                property string dateFormat: "ddd dd/MM"
                property bool secondPrecision: false
            }

            property JsonObject wallpaperSelector: JsonObject {
                property bool useSystemFileDialog: false
            }
            
            property JsonObject windows: JsonObject {
                property bool showTitlebar: true // Client-side decoration for shell apps
                property bool centerTitle: true
            }

            property JsonObject hacks: JsonObject {
                property int arbitraryRaceConditionDelay: 20 // milliseconds
            }

            // Hidden pictures: services/WorkSafety.qml
            property JsonObject workSafety: JsonObject {
                // Pictures marked by a name tag (Name.anime.png, Name.sus.jpg)
                // or kept in one of these folders; hide = left out of the
                // wallpaper picker and the random wallpaper.
                property JsonObject anime: JsonObject {
                    property bool hide: false
                    property list<string> folders: []
                }
                property JsonObject adult: JsonObject {
                    property bool hide: false
                    property list<string> folders: []
                }
                property JsonObject enable: JsonObject {
                    property bool clipboard: false
                }
                property JsonObject triggerCondition: JsonObject {
                    property list<string> linkKeywords: ["hentai", "porn", "sukebei", "hitomi.la", "rule34", "gelbooru", "fanbox", "dlsite"]
                }
            }

        }
    }
}
