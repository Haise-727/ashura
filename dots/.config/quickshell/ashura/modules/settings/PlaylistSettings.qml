import QtQuick
import QtQuick.Layouts
import qs.services
import qs.modules.common
import qs.modules.common.widgets

// Settings, Wallpapers: the playlists and the schedule (services/WallPlaylists).
ColumnLayout {
    id: root
    Layout.fillWidth: true
    spacing: 30

    readonly property var dayNames: ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    component Choice: SelectionGroupButton { leftmost: true; rightmost: true }
    component Note: StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: 8; Layout.rightMargin: 8
        wrapMode: Text.Wrap
        color: Appearance.colors.colSubtext
        font.pixelSize: Appearance.font.pixelSize.small
    }

    ContentSection {
        icon: "queue_music"
        title: Translation.tr("Playlists")
        Note { text: Translation.tr("Wallpapers that change by themselves. Add a picture to a hand-picked list from its details in the picker (I, or a right click).") }

        Repeater {
            // by id, so editing one entry does not rebuild the list under the cursor
            model: WallPlaylists.playlists.map(p => p.id)
            delegate: ContentSubsection {
                id: entry
                required property string modelData
                readonly property var p: WallPlaylists.byId(modelData) ?? ({ name: "", kind: "manual", paths: [], order: "shuffle", minutes: 30, type: "", folder: "", tag: "", favOnly: false })
                readonly property bool playing: WallPlaylists.active === modelData
                title: `${p.name}  ·  ${WallPlaylists.walls(p).length}`
                ConfigTextField {
                    icon: "edit"; text: Translation.tr("Name")
                    value: entry.p.name
                    onCommitted: v => { if (v.trim() !== "") WallPlaylists.update(entry.modelData, { name: v.trim() }); }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 2
                    Choice { buttonText: Translation.tr("Hand-picked"); toggled: entry.p.kind === "manual"; onClicked: WallPlaylists.update(entry.modelData, { kind: "manual" }) }
                    Choice { buttonText: Translation.tr("By filter"); toggled: entry.p.kind === "filter"; onClicked: WallPlaylists.update(entry.modelData, { kind: "filter" }) }
                }
                ColumnLayout {
                    visible: entry.p.kind === "filter"
                    Layout.fillWidth: true
                    Flow {
                        Layout.fillWidth: true; spacing: 2
                        Repeater {
                            model: [{ v: "", n: Translation.tr("Any kind") }, { v: "image", n: Translation.tr("Pictures") }, { v: "video", n: Translation.tr("Videos") }, { v: "shader", n: Translation.tr("Shaders") }]
                            delegate: Choice {
                                required property var modelData
                                buttonText: modelData.n
                                toggled: entry.p.type === modelData.v
                                onClicked: WallPlaylists.update(entry.modelData, { type: modelData.v })
                            }
                        }
                        Choice { buttonText: Translation.tr("Favourites only"); toggled: entry.p.favOnly; onClicked: WallPlaylists.update(entry.modelData, { favOnly: !entry.p.favOnly }) }
                    }
                    ConfigTextField {
                        icon: "folder"; text: Translation.tr("Folder name (empty: any)")
                        value: entry.p.folder
                        onCommitted: v => WallPlaylists.update(entry.modelData, { folder: v.trim() })
                    }
                    ConfigTextField {
                        icon: "sell"; text: Translation.tr("Tag (empty: any)")
                        value: entry.p.tag
                        onCommitted: v => WallPlaylists.update(entry.modelData, { tag: v.trim() })
                    }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 2
                    Choice { buttonText: Translation.tr("Shuffle"); toggled: entry.p.order === "shuffle"; onClicked: WallPlaylists.update(entry.modelData, { order: "shuffle" }) }
                    Choice { buttonText: Translation.tr("In order"); toggled: entry.p.order === "sequence"; onClicked: WallPlaylists.update(entry.modelData, { order: "sequence" }) }
                }
                ConfigTextField {
                    icon: "timer"; text: Translation.tr("Minutes per wallpaper")
                    value: String(entry.p.minutes)
                    onCommitted: v => { const n = parseInt(v); if (n >= 1) WallPlaylists.update(entry.modelData, { minutes: n }); }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    RippleButtonWithIcon {
                        materialIcon: entry.playing ? "stop" : "play_arrow"
                        mainText: entry.playing ? Translation.tr("Stop") : Translation.tr("Play")
                        onClicked: entry.playing ? WallPlaylists.stop() : WallPlaylists.play(entry.modelData)
                    }
                    RippleButtonWithIcon {
                        materialIcon: "delete"
                        mainText: Translation.tr("Delete")
                        onClicked: WallPlaylists.remove(entry.modelData)
                    }
                }
            }
        }
        RippleButtonWithIcon {
            materialIcon: "add"
            mainText: Translation.tr("New playlist")
            onClicked: WallPlaylists.create("")
        }
    }

    ContentSection {
        icon: "event_repeat"
        title: Translation.tr("Schedule")
        ConfigSwitch {
            buttonIcon: "schedule"
            text: Translation.tr("Follow the schedule")
            checked: WallPlaylists.scheduling
            onCheckedChanged: WallPlaylists.scheduling = checked
        }
        Note { text: Translation.tr("Rules are read from the top and the first that fits wins. When none fits, the playlist you started plays. From 18:00 to 06:00 runs over midnight; the same time twice means all day.") }

        Repeater {
            model: WallPlaylists.rules.map(r => r.id)
            delegate: ContentSubsection {
                id: rule
                required property string modelData
                required property int index
                readonly property var r: WallPlaylists.rules.find(x => x.id === modelData) ?? ({ on: false, from: "", to: "", days: [], power: "any", action: "random", target: "" })
                title: Translation.tr("Rule %1").arg(index + 1) + (WallPlaylists.scheduling && WallPlaylists.currentRule()?.id === modelData ? "  ·  " + Translation.tr("in force") : "")
                ConfigTextField {
                    icon: "schedule"; text: Translation.tr("From (HH:MM)")
                    value: rule.r.from
                    onCommitted: v => { if (WallPlaylists.minutesOf(v) >= 0) WallPlaylists.updateRule(rule.modelData, { from: v.trim() }); }
                }
                ConfigTextField {
                    icon: "schedule"; text: Translation.tr("To (HH:MM)")
                    value: rule.r.to
                    onCommitted: v => { if (WallPlaylists.minutesOf(v) >= 0) WallPlaylists.updateRule(rule.modelData, { to: v.trim() }); }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 2
                    Repeater {
                        model: root.dayNames
                        delegate: Choice {
                            required property string modelData
                            required property int index
                            buttonText: Translation.tr(modelData)
                            toggled: rule.r.days.length === 0 || rule.r.days.indexOf(index) >= 0
                            onClicked: {
                                const all = [0, 1, 2, 3, 4, 5, 6];
                                const have = rule.r.days.length === 0 ? all : rule.r.days;
                                const next = have.indexOf(index) >= 0 ? have.filter(d => d !== index) : have.concat([index]);
                                if (next.length > 0) WallPlaylists.updateRule(rule.modelData, { days: next.length === 7 ? [] : next });
                            }
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 2
                    Repeater {
                        model: [{ v: "any", n: Translation.tr("Any power") }, { v: "battery", n: Translation.tr("On battery") }, { v: "plugged", n: Translation.tr("Plugged in") }]
                        delegate: Choice {
                            required property var modelData
                            buttonText: modelData.n
                            toggled: rule.r.power === modelData.v
                            onClicked: WallPlaylists.updateRule(rule.modelData, { power: modelData.v })
                        }
                    }
                }
                Flow {
                    Layout.fillWidth: true; spacing: 2
                    Choice { buttonText: Translation.tr("A random one"); toggled: rule.r.action === "random"; onClicked: WallPlaylists.updateRule(rule.modelData, { action: "random", target: "" }) }
                    Choice {
                        buttonText: Translation.tr("The wallpaper in use now")
                        toggled: rule.r.action === "wallpaper"
                        onClicked: WallPlaylists.updateRule(rule.modelData, { action: "wallpaper", target: Config.options.background.wallpaperPath })
                    }
                    Repeater {
                        model: WallPlaylists.playlists
                        delegate: Choice {
                            required property var modelData
                            buttonText: Translation.tr("Playlist: %1").arg(modelData.name)
                            toggled: rule.r.action === "playlist" && rule.r.target === modelData.id
                            onClicked: WallPlaylists.updateRule(rule.modelData, { action: "playlist", target: modelData.id })
                        }
                    }
                }
                Note { visible: rule.r.action === "wallpaper"; text: rule.r.target.split("/").pop() }
                Flow {
                    Layout.fillWidth: true; spacing: 6
                    RippleButtonWithIcon {
                        materialIcon: rule.r.on ? "toggle_on" : "toggle_off"
                        mainText: rule.r.on ? Translation.tr("On") : Translation.tr("Off")
                        onClicked: WallPlaylists.updateRule(rule.modelData, { on: !rule.r.on })
                    }
                    RippleButtonWithIcon { materialIcon: "arrow_upward"; mainText: Translation.tr("Up"); onClicked: WallPlaylists.moveRule(rule.modelData, -1) }
                    RippleButtonWithIcon { materialIcon: "arrow_downward"; mainText: Translation.tr("Down"); onClicked: WallPlaylists.moveRule(rule.modelData, 1) }
                    RippleButtonWithIcon { materialIcon: "delete"; mainText: Translation.tr("Delete"); onClicked: WallPlaylists.removeRule(rule.modelData) }
                }
            }
        }
        RippleButtonWithIcon {
            materialIcon: "add"
            mainText: Translation.tr("New rule")
            onClicked: WallPlaylists.addRule()
        }
    }
}
