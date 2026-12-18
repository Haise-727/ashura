import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import qs.services
import qs.modules.common
import qs.modules.common.widgets
import qs.modules.common.functions

// Ashura: music. Players and sources are in the main config; the visuals in
// ~/.config/ashura/settings.json (services/AshuraSettings); the Spotify
// sign-in is scripts/ashura/ashura-spotify.
ContentPage {
    id: page
    forceWidth: true

    readonly property string spotifyScript: `${FileUtils.trimFileProtocol(Directories.scriptPath)}/ashura/ashura-spotify`
    property bool spotifyConfigured: false
    property bool spotifySignedIn: false
    property bool spotifyKnown: false
    property int checksLeft: 0

    readonly property var extras: [
        { key: "soundcloud", icon: "cloud", label: "SoundCloud", about: Translation.tr("Search and play SoundCloud tracks") },
        { key: "radio", icon: "radio", label: Translation.tr("Internet radio"), about: Translation.tr("Stations from radio-browser.info") }
    ]
    function setExtra(key, on) {
        const list = Array.from(Config.options.musicPlayer.extraSources).filter(k => k !== key);
        if (on) list.push(key);
        Config.options.musicPlayer.extraSources = list;
    }

    Component.onCompleted: spotifyStatus.running = true
    Process {
        id: spotifyStatus
        command: [page.spotifyScript, "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const s = JSON.parse(text);
                    page.spotifyConfigured = s.configured === true;
                    page.spotifySignedIn = s.signedIn === true;
                    page.spotifyKnown = true;
                } catch (e) {}
                if (page.spotifySignedIn) page.checksLeft = 0;
            }
        }
    }
    // After "Sign in", look again every few seconds until it is done
    Timer {
        interval: 3000
        repeat: true
        running: page.checksLeft > 0
        onTriggered: {
            page.checksLeft -= 1;
            spotifyStatus.running = true;
        }
    }

    ContentSection {
        icon: "queue_music"
        title: Translation.tr("Players")

        ConfigSwitch {
            buttonIcon: "pause_circle"
            text: Translation.tr("Only one player plays at a time")
            subtext: Translation.tr("Starting one pauses the others of its kind: one browser tab or video at a time, one song at a time")
            checked: Config.options.media.onlyOnePlays
            onCheckedChanged: Config.options.media.onlyOnePlays = checked
        }
        ConfigSwitch {
            buttonIcon: "low_priority"
            text: Translation.tr("Videos and games come first")
            subtext: Translation.tr("Sound from a browser, a video, a game or a call pauses Spotify and the music bar's player; they resume a few seconds after it goes quiet. Wallpaper music fades under both.")
            checked: Config.options.media.priorityPause
            onCheckedChanged: Config.options.media.priorityPause = checked
        }
        ConfigSwitch {
            buttonIcon: "filter_none"
            text: Translation.tr("Hide duplicate players")
            subtext: Translation.tr("Some apps show up twice, once on their own and once through the browser")
            checked: Config.options.media.filterDuplicatePlayers
            onCheckedChanged: Config.options.media.filterDuplicatePlayers = checked
        }
    }

    ContentSection {
        icon: "library_music"
        title: Translation.tr("Sources in the full player")
        description: Translation.tr("YouTube and Spotify are always there. Click the very bottom edge to open the player.")

        Repeater {
            model: page.extras
            delegate: ConfigSwitch {
                required property var modelData
                buttonIcon: modelData.icon
                text: modelData.label
                subtext: modelData.about
                checked: Config.options.musicPlayer.extraSources.includes(modelData.key)
                onCheckedChanged: if (checked !== Config.options.musicPlayer.extraSources.includes(modelData.key)) page.setExtra(modelData.key, checked)
            }
        }
    }

    ContentSection {
        icon: "account_circle"
        title: "Spotify"
        description: Translation.tr("Signing in lets the player browse your playlists, search and like songs. Playback still goes through the Spotify app.")

        RowLayout {
            Layout.fillWidth: true
            Layout.margins: 8
            spacing: 12
            Rectangle {
                implicitWidth: 10
                implicitHeight: 10
                radius: 5
                color: page.spotifySignedIn ? "#1db954" : page.spotifyConfigured ? Appearance.colors.colTertiary : Appearance.colors.colOutline
            }
            StyledText {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                font.pixelSize: Appearance.font.pixelSize.small
                color: Appearance.colors.colOnLayer1
                text: !page.spotifyKnown ? Translation.tr("Checking…")
                    : page.spotifySignedIn ? Translation.tr("Signed in")
                    : page.checksLeft > 0 ? Translation.tr("Waiting for the browser sign-in to finish…")
                    : page.spotifyConfigured ? Translation.tr("Not signed in")
                    : Translation.tr("No developer app yet: put its Client ID in ~/.config/ashura/spotify.json as {\"client_id\": \"…\"}")
            }
        }
        RowLayout {
            Layout.leftMargin: 8
            Layout.bottomMargin: 4
            spacing: 6
            RippleButtonWithIcon {
                visible: page.spotifyConfigured && !page.spotifySignedIn
                materialIcon: "login"
                mainText: Translation.tr("Sign in")
                onClicked: {
                    Quickshell.execDetached([page.spotifyScript, "login"]);
                    page.checksLeft = 40; // two minutes
                }
                StyledToolTip { text: Translation.tr("Opens the browser once") }
            }
            RippleButtonWithIcon {
                visible: page.spotifySignedIn
                materialIcon: "logout"
                mainText: Translation.tr("Sign out")
                onClicked: {
                    Quickshell.execDetached(["rm", "-f", `${FileUtils.trimFileProtocol(Directories.home)}/.local/state/ashura/spotify-token.json`]);
                    page.spotifySignedIn = false;
                }
                StyledToolTip { text: Translation.tr("Forgets the sign-in on this computer") }
            }
            RippleButtonWithIcon {
                visible: !page.spotifyConfigured
                materialIcon: "open_in_new"
                mainText: Translation.tr("Make a developer app")
                onClicked: Qt.openUrlExternally("https://developer.spotify.com/dashboard")
                StyledToolTip { text: Translation.tr("Redirect URI: http://127.0.0.1:8898/callback, API: Web API") }
            }
            RippleButtonWithIcon {
                materialIcon: "refresh"
                mainText: Translation.tr("Check again")
                onClicked: spotifyStatus.running = true
            }
        }
    }

    ContentSection {
        icon: "graphic_eq"
        title: Translation.tr("While music plays")

        ConfigSwitch {
            buttonIcon: "border_outer"
            text: Translation.tr("Wave around the focused window")
            subtext: Translation.tr("When two or more windows are open")
            checked: AshuraSettings.waveBorder
            onCheckedChanged: AshuraSettings.waveBorder = checked
        }
        ConfigSwitch {
            buttonIcon: "equalizer"
            text: Translation.tr("Bars along the bottom edge")
            subtext: Translation.tr("Their height and thickness, and the lyrics: the music player's Settings tab (the gear at the bottom of its list)")
            checked: AshuraSettings.edgeVisualizer
            onCheckedChanged: AshuraSettings.edgeVisualizer = checked
        }
        ConfigSwitch {
            enabled: AshuraSettings.edgeVisualizer
            buttonIcon: "layers_clear"
            text: Translation.tr("Hide them when two or more windows are open")
            subtext: Translation.tr("The wave shows then instead")
            checked: AshuraSettings.edgeVisualizerHideWithWindows
            onCheckedChanged: AshuraSettings.edgeVisualizerHideWithWindows = checked
        }
    }

    ContentSection {
        icon: "music_cast"
        title: Translation.tr("Song recognition")
        description: Translation.tr("Listens to what is playing (or the mic) and names the song.")

        ConfigSpinBox {
            icon: "timer_off"
            text: Translation.tr("Give up after (s)")
            value: Config.options.musicRecognition.timeout
            from: 10
            to: 100
            stepSize: 2
            onValueChanged: Config.options.musicRecognition.timeout = value
        }
        ConfigSpinBox {
            icon: "av_timer"
            text: Translation.tr("Try every (s)")
            value: Config.options.musicRecognition.interval
            from: 2
            to: 10
            stepSize: 1
            onValueChanged: Config.options.musicRecognition.interval = value
        }
    }
}
