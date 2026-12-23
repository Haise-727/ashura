#!/usr/bin/env python3
"""Drives search and the menu in a nested Hyprland session and checks what comes
out: typed queries, menu navigation, a switch flipping in place, hold to run,
odd input. The Wi-Fi connect checks run only when the session's shell was
started with fake-nmcli (copied to a folder as `nmcli`, first on its PATH), so
no real network is ever touched. Needs wtype, and QA_RUN set to a command that runs its arguments
inside that session (never point it at your live desktop: it types and toggles).

    QA_RUN=~/ricelab/in.sh ashura/qa/search_qa.py [screenshot-dir]
"""
import json, os, shlex, subprocess, sys, tempfile, time

RUN = os.environ.get("QA_RUN")
if not RUN:
    sys.exit(__doc__)
RUN = shlex.split(os.path.expanduser(RUN))
SHOTS = sys.argv[1] if len(sys.argv) > 1 else None
failed = []
total = 0


def run(*args):
    return subprocess.run(RUN + list(args), capture_output=True, text=True).stdout.rstrip("\n")


def ipc(*args):
    return run("qs", "-c", "ashura", "ipc", "call", "search", *args)


def rows():
    out = ipc("rows")
    return [] if out in ("", "closed") else [line.split("\t") for line in out.split("\n")]


def names():
    return [r[0] for r in rows()]


def wait_for(test, seconds=3.0):
    end = time.time() + seconds
    while True:
        value = test()
        if value or time.time() > end:
            return value
        time.sleep(0.15)


def check(name, ok, detail=""):
    global total
    total += 1
    if not ok:
        failed.append(name)
        print(f"FAIL {name} {detail}")


def key(name):
    run("wtype", "-k", name)
    time.sleep(0.25)


def type_(text):
    run("wtype", "-d", "20", "--", text)


def clear():
    run("wtype", "-M", "ctrl", "-k", "a", "-m", "ctrl", "-k", "BackSpace")
    time.sleep(0.3)


def shot(name):
    if SHOTS:
        time.sleep(0.6)
        run("grim", os.path.join(os.path.abspath(SHOTS), name + ".png"))


def fresh():
    if ipc("rows") != "closed":
        ipc("close")
        time.sleep(0.8)
    ipc("open")
    time.sleep(1.5)


def first(query, *want, label=None):
    type_(query)
    ok = wait_for(lambda: names()[:1] and names()[0] in want)
    check(label or f"first row for {query!r}", ok, f"got {names()[:4]}")
    shot("q_" + "".join(c if c.isalnum() else "_" for c in query))
    clear()


fresh()
check("empty box has no rows", rows() == [])
first("reco", "Record a region")
first("lens", "Google Lens")
first("keys", "Keybind list")
first("terminal", "kitty")
first("wallpap", "Pick a wallpaper")
first("brightness", "Set the brightness")
first("volume 40", "Set volume to 40%")
first("45*12", "540")
first("shut", "Shut down")

type_("5 km to miles")
check("units answer is one number", wait_for(lambda: names()[:1] and names()[0].endswith("mi") and "+" not in names()[0]), str(names()[:2]))
clear()
type_("zzqxv")
check("nonsense only offers the web", wait_for(lambda: [r[1] for r in rows()] == ["Search the web"]), str(rows()))
clear()
type_("     ")
time.sleep(0.6)
check("blank input has no rows", rows() == [], str(rows()))
clear()
type_("\"'`$(x) \\ <b>& 日本語")
check("odd characters stay text", wait_for(lambda: [r[1] for r in rows()] == ["Search the web"]), str(rows()))
clear()
type_("a" * 200)
check("long input answers", wait_for(lambda: len(rows()) == 1), str(len(rows())))
clear()
type_(">fire")
check("> keeps to apps", wait_for(lambda: names()[:1] == ["Firefox"]), str(names()))
clear()

type_("/su")
check("/ suggests actions by their start", wait_for(lambda: "/superpaste" in names()), str(names()[:4]))
clear()

# The menu, by keyboard only.
ipc("close")
time.sleep(0.8)
ipc("menu", "root")
top = wait_for(lambda: len(names()) > 5 and names())
check("menu shows its folders", top and {"Capture", "Toggles", "System", "Settings"} <= set(top), str(top))
shot("menu_root")
for _ in range(top.index("Toggles") if top else 0):
    key("Down")
key("Return")
check("Enter opens a folder", wait_for(lambda: "Do not disturb" in names()), str(names()[:4]))
check("switches say where they stand", all(r[2] in ("0", "1") for r in rows()), str(rows()[:3]))
before = dict((r[0], r[2]) for r in rows())["Do not disturb"]
for _ in range(names().index("Do not disturb")):
    key("Down")
key("Return")
check("a switch flips and the menu stays",
      wait_for(lambda: dict((r[0], r[2]) for r in rows()).get("Do not disturb") not in (None, before)))
key("Return")  # the selection stayed on the row, so this puts it back
check("and flips back", wait_for(lambda: dict((r[0], r[2]) for r in rows()).get("Do not disturb") == before))
key("BackSpace")
check("Backspace goes up", wait_for(lambda: "Capture" in names()), str(names()[:4]))
type_("night")
check("typing filters the level", wait_for(lambda: "Night light" in names()[:2]), str(names()))
clear()
ipc("menu", "root")
check("asking again closes", wait_for(lambda: ipc("rows") == "closed"))

# Hold to run, on a harmless entry of its own. Never hold a real power row.
menu = os.path.expanduser(run("sh", "-c", 'echo "$HOME/.config/ashura/menu.json"'))
flag = os.path.join(tempfile.mkdtemp(), "held")
had = open(menu).read() if os.path.exists(menu) else None
try:
    os.makedirs(os.path.dirname(menu), exist_ok=True)
    with open(menu, "w") as f:
        json.dump({"system.qahold": {"label": "Qahold probe", "icon": "science", "hold": True,
                                     "words": ["qahold"], "action": "sh:touch " + shlex.quote(flag)}}, f)
    time.sleep(1.0)
    fresh()
    type_("qahold")
    check("own entries are searched", wait_for(lambda: names()[:1] == ["Qahold probe"]), str(names()[:3]))
    time.sleep(0.5)
    run("wtype", "-P", "Return", "-s", "250", "-p", "Return")
    time.sleep(1.2)
    check("a tap does not run a held entry", not os.path.exists(flag) and ipc("rows") != "closed")
    run("wtype", "-P", "Return", "-s", "350", "-k", "Down", "-s", "800", "-p", "Return")
    time.sleep(1.0)
    check("moving away cancels the hold", not os.path.exists(flag))
    key("Up")
    run("wtype", "-P", "Return", "-s", "1300", "-p", "Return")
    check("a full hold runs it", wait_for(lambda: os.path.exists(flag)))
finally:
    if had is None:
        os.remove(menu)
    else:
        with open(menu, "w") as f:
            f.write(had)

# Pickers and packages. Only looked at: these rows would change the real machine.
def level(path):
    ipc("close")
    time.sleep(0.8)
    ipc("menu", path)
    time.sleep(1.0)


level("set.output")
check("sound output marks the one in use", wait_for(lambda: [r[2] for r in rows()].count("1") == 1), str(rows()))
level("set.timezone")
type_("kolkata")
check("timezones filter as you type", wait_for(lambda: names()[:1] == ["Asia/Kolkata"], 6), str(names()[:3]))
level("set.wifi")
check("Wi-Fi level offers its settings", wait_for(lambda: "Network settings" in names(), 6), str(names()))

fresh()
first("wif", "Wi-Fi networks")
type_("install zbar")
check("packages are searched", wait_for(lambda: names()[:1] == ["zbar"], 20), str(names()[:3]))
key("Return")  # the details, which install nothing by themselves
check("Enter shows a package's details", wait_for(lambda: {"Install zbar", "Reinstall or update zbar"} & set(names()), 20), str(names()[:4]))
shot("package")
key("BackSpace")
check("Backspace returns to the results", wait_for(lambda: names()[:1] == ["zbar"], 10), str(names()[:3]))
clear()
type_("claude why is it slow")
check("a question for an agent comes first", wait_for(lambda: names()[:1] == ["why is it slow"]), str(names()[:3]))
clear()

# An agent of your own, one that only creates the file it is given.
agents = os.path.expanduser(run("sh", "-c", 'echo "$HOME/.config/ashura/agents.json"'))
asked = os.path.join(tempfile.mkdtemp(), "asked")
had = open(agents).read() if os.path.exists(agents) else None
try:
    with open(agents, "w") as f:
        json.dump({"qaprobe": {"label": "Probe", "command": "touch", "ask": ["{prompt}"]}}, f)
    time.sleep(1.0)
    fresh()
    type_("qaprobe " + asked)
    check("your own agent is offered", wait_for(lambda: names()[:1] == [asked]), str(names()[:3]))
    key("Return")
    check("and gets the question", wait_for(lambda: os.path.exists(asked), 8))
finally:
    if had is None:
        os.remove(agents)
    else:
        with open(agents, "w") as f:
            f.write(had)

# Your own apps, and acting on a file. Both live in the session's home folder.
home = run("sh", "-c", 'echo "$HOME"')
apps = os.path.join(home, ".local/share/applications")
fresh()
type_("webapp qaprobe example.org")
check("a website can be made an app", wait_for(lambda: names()[:1] == ["Add web app qaprobe"]), str(names()[:2]))
key("Return")
made = os.path.join(apps, "ashura-web-qaprobe.desktop")
check("and it is written", wait_for(lambda: os.path.exists(made)))
if os.path.exists(made):
    os.remove(made)
downloads = os.path.join(home, "Downloads")
os.makedirs(downloads, exist_ok=True)
picture = os.path.join(downloads, "qaconvert.png")
run("magick", "-size", "40x30", "xc:red", picture)
fresh()
type_("convert qaconvert")
check("convert finds the file", wait_for(lambda: names()[:1] == ["qaconvert.png"], 8), str(names()[:3]))
key("Return")
check("and offers formats", wait_for(lambda: "WebP" in names()), str(names()))
for _ in range(names().index("WebP") if "WebP" in names() else 0):
    key("Down")
key("Return")
result = os.path.join(downloads, "qaconvert.webp")
check("and converts it", wait_for(lambda: os.path.exists(result), 10))
for path in (picture, result):
    if os.path.exists(path):
        os.remove(path)

for word, row in (("convert", "Choose a file to convert…"), ("share", "Choose files to send…")):
    fresh()
    type_(word)
    check(f"{word} alone offers a file picker first", wait_for(lambda: names()[:1] == [row]), str(names()[:3]))
    clear()

level("style.theme")
check("colour themes are listed", wait_for(lambda: {"Nord", "Gruvbox", "Follow the wallpaper"} <= set(names())), str(names()[:4]))

# Connecting, against the stand-in nmcli only.
level("set.wifi")
if wait_for(lambda: "HomeNet" in names(), 5):
    run("sh", "-c", 'rm -f "$HOME/ricelab-fake-active" "$HOME/ricelab-fake-log"')
    level("set.wifi")
    state = lambda name: next((r[1] for r in rows() if r[0] == name), "")
    for _ in range(names().index("Cafe")):
        key("Down")
    key("Return")
    type_("wrongpassword")
    key("Return")
    check("the list stays while connecting", wait_for(lambda: "Cafe" in names()), str(names()))
    check("a failure is said on the row", wait_for(lambda: "did not work" in str(rows()), 8), str(rows()))
    key("Return")  # try again, from the same row
    type_("goodpassword")
    key("Return")
    check("retrying connects", wait_for(lambda: dict((r[0], r[2]) for r in rows()).get("Cafe") == "1", 10), str(rows()))
    check("the password was never an argument",
          "goodpassword" not in run("sh", "-c", 'cat "$HOME/ricelab-fake-log"'))

ipc("close")
print(f"{total - len(failed)}/{total} passed")
sys.exit(1 if failed else 0)
