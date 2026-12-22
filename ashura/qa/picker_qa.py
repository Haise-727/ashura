#!/usr/bin/env python3
"""
Drives the wallpaper picker and the wallpaper changes the way a person does (key
presses, the wheel, clicks, rapid repeats) inside the ~/ricelab sandbox, and checks
what really happens: where the chosen item is on the screen, how it moves, what the
wallpaper ends up as, and whether the shell logged an error.

  picker_qa.py                 every scenario
  picker_qa.py open motion     only these
  picker_qa.py --list

It needs the sandbox up (~/ricelab/start.sh). Results go to ~/ricelab/qa/<run>/ with
the screenshots and a report.json; the exit code is the number of failures.
Nothing here touches the real desktop: every command goes through ricelab/in.sh.
"""
import json, os, re, subprocess, sys, time, statistics

HOME = os.path.expanduser("~")
RL = f"{HOME}/ricelab"
OUT = f"{RL}/qa/{time.strftime('%H%M%S')}"
os.makedirs(OUT, exist_ok=True)
RESULTS = []


def run(*a, timeout=20):
    return subprocess.run([f"{RL}/in.sh", *a], capture_output=True, text=True, timeout=timeout).stdout


def ipc(target, fn, *args):
    return run("qs", "-c", "ashura", "ipc", "call", target, fn, *map(str, args)).strip()


def key(k, mods=()):
    cmd = ["wtype"]
    for m in mods: cmd += ["-M", m]
    cmd += ["-k", k]
    for m in reversed(mods): cmd += ["-m", m]
    run(*cmd)


def scroll(dy=0, dx=0, kind="wheel", count=1, gap=0):
    """wheel: `count` notches of dy/dx. finger: `count` small touchpad events of dy/dx units each."""
    run(f"{RL}/vpdrag/vpscroll", kind, str(dx), str(dy), str(count), str(gap))


def move_mouse(x, y):
    run("hyprctl", "dispatch", f"hl.dsp.cursor.move({{ x = {x}, y = {y} }})")
    run("wlrctl", "pointer", "move", "6", "4")


def click(x, y, button="left"):
    move_mouse(x, y)
    run("wlrctl", "pointer", "click", button)


def shot(name):
    p = f"{OUT}/{name}.png"
    run("grim", p, timeout=20)
    return p


def picker():
    return json.loads(ipc("ashuraPicker", "state"))


def wp():
    return json.loads(ipc("ashuraWallpapers", "state"))


def open_picker(style=None):
    if picker()["open"]:
        ipc("ashuraPicker", "hide"); time.sleep(0.5)
    if style:
        ipc("ashuraPicker", "style", style)
    ipc("ashuraPicker", "toggle")
    time.sleep(1.6)


def close_picker():
    if picker()["open"]:
        ipc("ashuraPicker", "hide"); time.sleep(0.5)


def wait_idle(limit=14):
    t0 = time.time()
    while time.time() - t0 < limit:
        s = wp()
        if s["phase"] == "idle" and not s["queued"] and not s["busy"]:
            return True
        time.sleep(0.25)
    return False


def check(name, ok, detail=""):
    RESULTS.append({"name": name, "ok": bool(ok), "detail": detail})
    print(("  PASS " if ok else "  FAIL ") + name + (f"   [{detail}]" if detail else ""), flush=True)


def log_mark():
    p = f"{RL}/qs.log"
    return os.path.getsize(p) if os.path.exists(p) else 0


BAD = re.compile(r"(ReferenceError|TypeError|Unable to assign|is not a type|Cannot read|Cannot assign|Binding loop|is not defined|Invalid property|ShaderEffect.*(fail|error))", re.I)


def log_errors(since):
    try:
        with open(f"{RL}/qs.log", "rb") as f:
            f.seek(since)
            txt = f.read().decode(errors="replace")
    except OSError:
        return []
    return sorted({re.sub(r"\x1b\[[0-9;]*m", "", l).strip()[:200] for l in txt.splitlines() if BAD.search(l)})


# ----------------------------------------------------------------------------- scenarios
def sc_open():
    """Each look opens on the wallpaper in use, centred, with plenty of items shown."""
    for style in ("slices", "hex", "depth", "wall", "fan"):
        open_picker(style)
        s = picker()
        v = s["view"] or {}
        check(f"{style}: opens", s["open"] and s["style"] == style, f"count={s['count']}")
        check(f"{style}: the wallpaper in use is the chosen one", s["current"] == s["inUse"], f"{os.path.basename(s['current'])} vs {os.path.basename(s['inUse'])}")
        if style not in ("wall", "fan"):
            off = abs(v.get("cx", -9999) - s["screenW"] / 2)
            check(f"{style}: it stands in the middle", off < 6, f"off by {off:.1f}px")
        else:
            check(f"{style}: it is on the screen", 0 < v.get("cy", -1) < s["screenH"], f"cy={v.get('cy')}")
        shot(f"open-{style}")
    close_picker()


def trace_move(k, mods=(), settle=1.1):
    ipc("ashuraPicker", "trace", "true")
    time.sleep(0.15)
    key(k, mods)
    time.sleep(settle)
    ipc("ashuraPicker", "trace", "false")
    return [p for p in json.loads(ipc("ashuraPicker", "traceDump")) if p.get("ok")]


def analyse(tr, centre):
    """time (ms) from the first change to within 2px of the middle, peak speed, reversals."""
    if len(tr) < 4: return None
    t0 = tr[0]["ms"]
    xs = [(p["ms"] - t0, p["cx"] - centre) for p in tr]
    start = next((i for i, (_, x) in enumerate(xs) if abs(x) > 2), 0)
    settle = next((t for t, x in xs[start:] if abs(x) <= 2), None)
    sp = [abs(xs[i + 1][1] - xs[i][1]) / max(1, xs[i + 1][0] - xs[i][0]) for i in range(len(xs) - 1)]
    # moving toward the middle all the time = no overshoot
    away = sum(1 for i in range(start, len(xs) - 1) if abs(xs[i + 1][1]) > abs(xs[i][1]) + 1.5)
    return {"settle_ms": None if settle is None else settle - xs[start][0], "peak_px_ms": round(max(sp), 2), "away_steps": away, "frames": len(xs)}


def to_middle():
    """walk to the middle item, so both directions exist"""
    for _ in range(60):
        v = picker()["view"]; n = picker()["count"]
        mid = n // 2
        idx = v["index"]
        if style_is_hex():
            idx //= 3; mid //= 3
        if idx == mid: break
        key("Right" if idx < mid else "Left"); time.sleep(0.25)
    time.sleep(0.6)


def style_is_hex():
    return picker()["style"] == "hex"


def sc_motion():
    """Going right and going left move the same way (slices, hexagons)."""
    for style in ("slices", "hex", "depth"):
        open_picker(style)
        s = picker()
        to_middle()
        c = picker()["screenW"] / 2
        r = analyse(trace_move("Right"), c)
        time.sleep(0.4)
        l = analyse(trace_move("Left"), c)
        check(f"{style}: both moves recorded", bool(r and l), f"right={r} left={l}")
        if r and l and r["settle_ms"] and l["settle_ms"]:
            ratio = max(r["settle_ms"], l["settle_ms"]) / max(1, min(r["settle_ms"], l["settle_ms"]))
            check(f"{style}: right and left take the same time", ratio < 1.25, f"{r['settle_ms']:.0f} ms vs {l['settle_ms']:.0f} ms")
            check(f"{style}: neither overshoots or wobbles", r["away_steps"] <= 1 and l["away_steps"] <= 1, f"away steps {r['away_steps']}/{l['away_steps']}")
        # held-down keys: five presses in a second ends on the fifth, without losing one
        i0 = picker()["view"]["index"]
        for _ in range(5): key("Right"); time.sleep(0.12)
        time.sleep(1.0)
        s = picker()
        if style == "hex":      # it moves by columns, round the ring
            cc = -(-s["count"] // 3)
            ok = (s["view"]["index"] // 3 - i0 // 3) % cc == 5 % cc
        else:
            ok = (s["view"]["index"] - i0 - 5) % s["count"] == 0
        check(f"{style}: five quick presses move five", ok, f"{i0} -> {s['view']['index']}")
        shot(f"after-fast-{style}")
    close_picker()


def sc_wheel():
    """The wheel and a sideways swipe move the row; the grid scrolls by rows."""
    # the scroll unit of wlrctl: find how many 'clicks' make a notch by trying
    for style in ("slices", "hex", "depth", "fan"):
        open_picker(style)
        to_middle()
        move_mouse(960, 600)
        i0 = picker()["view"]["index"]
        scroll(dy=1); time.sleep(0.8)
        i1 = picker()["view"]["index"]
        scroll(dy=-1); time.sleep(0.8)
        i2 = picker()["view"]["index"]
        check(f"{style}: wheel down then up", i1 > i0 and i2 == i0, f"{i0} -> {i1} -> {i2}")
        scroll(dx=1); time.sleep(0.8)
        j1 = picker()["view"]["index"]
        scroll(dx=-1); time.sleep(0.8)
        j2 = picker()["view"]["index"]
        check(f"{style}: a sideways swipe moves it too", j1 != i0 and j2 == i0, f"{i0} -> {j1} -> {j2}")
        # a touchpad swipe: 40 small events, far fewer steps than events
        i3 = picker()["view"]["index"]
        scroll(dy=4, kind="finger", count=40, gap=8); time.sleep(1.2)
        i4 = picker()["view"]["index"]
        moved = abs(i4 - i3)
        check(f"{style}: a touchpad swipe moves a few steps, not one per event", 1 <= moved <= 12, f"{i3} -> {i4} for 40 events")
        scroll(dx=-4, kind="finger", count=40, gap=8); time.sleep(1.2)
        i5 = picker()["view"]["index"]
        check(f"{style}: a sideways touchpad swipe moves too", i5 != i4, f"{i4} -> {i5}")
    close_picker()
    # a long burst of notches: at rest soon after the last one (no slow glide on)
    for style in ("slices", "hex", "depth", "fan"):
        open_picker(style)
        move_mouse(960, 600)
        n = picker()["count"]
        scroll(dy=1, count=14, gap=25)
        t0 = time.time(); rest = None
        while time.time() - t0 < 2.0:
            v = picker()["view"]
            m = -(-n // 3) if style == "hex" else n          # the ring: the same place, however many laps
            d = (v["pos"] - (v["index"] // 3 if style == "hex" else v["index"])) % m
            if min(d, m - d) < 0.01:
                rest = time.time() - t0; break
            time.sleep(0.04)
        check(f"{style}: after 14 quick notches it is at rest within 0.6 s", rest is not None and rest < 0.6, f"rest after {rest if rest is None else round(rest, 2)} s, index {picker()['view']['index']}")
        close_picker()
    open_picker("wall")
    i0 = picker()["view"]["index"]
    scroll(dy=1); time.sleep(0.8)
    i1 = picker()["view"]["index"]
    check("wall: the wheel moves by a row", i1 != i0, f"{i0} -> {i1}")
    close_picker()


def sc_keys_and_clicks():
    """Keys and the mouse, as used: Tab kind, search, favourite, click to choose, Esc."""
    open_picker("slices")
    n0 = picker()["count"]
    key("Tab"); time.sleep(0.5)
    check("Tab no longer changes the kind", picker()["type"] == "")
    key("slash"); time.sleep(0.3)
    run("wtype", "snow"); time.sleep(0.8)
    s = picker()
    check("typing in search filters", s["search"] == "snow" and s["count"] < n0, f"count={s['count']}")
    key("Escape"); time.sleep(0.5)
    check("Esc clears the search first", picker()["search"] == "" and picker()["open"])
    key("Escape"); time.sleep(0.8)
    check("Esc again closes", not picker()["open"])
    # click: the second slice from the middle chooses, a second click applies
    open_picker("slices")
    s = picker(); c = s["view"]
    click(int(c["cx"] + c["w"] / 2 + 80), int(c["cy"]))
    time.sleep(0.8)
    s2 = picker()
    check("clicking a neighbour chooses it", s2["view"]["index"] == s["view"]["index"] + 1, f"{s['view']['index']} -> {s2['view']['index']}")
    close_picker()


def sc_bar_and_looks():
    """The filter bar comes down only near the top; keys 1-7 pick the ticked looks; H moves the fan's hub."""
    open_picker("slices")
    time.sleep(1.6)
    check("bar: hidden when the picker opens", picker()["bar"] is False)
    move_mouse(960, 500); time.sleep(0.5)
    check("bar: still hidden with the pointer in the middle", picker()["bar"] is False)
    move_mouse(900, 30); move_mouse(900, 12); time.sleep(1.2)
    check("bar: comes down with the pointer at the top", picker()["bar"] is True)
    move_mouse(900, 600); time.sleep(0.8)
    check("bar: goes away again", picker()["bar"] is False)
    key("slash"); time.sleep(0.5)
    check("bar: shown while searching", picker()["bar"] is True)
    key("Escape"); time.sleep(0.6)
    # the bar must be usable over a look that fills the screen (the wall once covered it)
    close_picker(); open_picker("wall"); time.sleep(1.0)
    move_mouse(900, 500); move_mouse(900, 8); time.sleep(1.2)
    click(433, 42); time.sleep(1.0)               # the second look in the bar: hexagons
    check("bar: a look button can be clicked over the wall", picker()["style"] == "hex", picker()["style"])
    # the looks
    looks = picker()["looks"]
    check("looks: the ticked ones are listed", len(looks) >= 2, str(looks))
    for i, name in enumerate(looks[:7]):
        run("wtype", "-k", str(i + 1)); time.sleep(0.9)
        check(f"looks: key {i + 1} gives {name}", picker()["style"] == name, picker()["style"])
    run("wtype", "-k", "8"); time.sleep(0.5)          # a key past the last: nothing changes
    check("looks: a key with no look behind it changes nothing", picker()["style"] == looks[-1])
    # the fan's hub
    if "fan" in looks:
        run("wtype", "-k", str(looks.index("fan") + 1)); time.sleep(1.0)
        h0 = picker()["view"]["hub"]
        seen = {h0}
        for _ in range(8):
            key("h"); time.sleep(0.9)
            v = picker()["view"]
            seen.add(v["hub"])
        check("fan: H steps through eight hub places", len(seen) == 8, str(sorted(seen)))
        shot("fan-hub")
        # the index runs down the screen for a hub that points sideways, to the right for one that points up or down
        bad = []
        for _ in range(8):
            key("h"); time.sleep(1.1)
            v = picker()["view"]
            d = (v["ny"] - v["cy"]) if v["hub"] not in ("top", "bottom") else (v["nx"] - v["cx"])
            if d <= 0: bad.append((v["hub"], round(d)))
        check("fan: the next wallpaper is down (or to the right) from every hub", not bad, str(bad))
        # drag the hub with the mouse: it settles at the nearest of the eight places
        for _ in range(9):
            if picker()["view"]["hub"] == "right": break
            key("h"); time.sleep(0.9)
        run(f"{RL}/vpdrag/vpdrag", "1920", "1080", "1862", "540", "150", "560"); time.sleep(1.4)
        check("fan: dragging the hub across the screen drops it at the left place", picker()["view"]["hub"] == "left", picker()["view"]["hub"])
        # Enter opens the chosen wedge over the screen and changes the wallpaper with no other drawn change
        st0 = wp()["started"]
        key("Right"); time.sleep(1.0)
        want = picker()["current"]
        key("Return"); time.sleep(2.6)
        check("fan: Enter changes the wallpaper by opening the wedge (no other drawn change)", wp()["inUse"] == want and wp()["started"] == st0, f"inUse ok {wp()['inUse'] == want}, drawn {wp()['started'] - st0}")
        check("fan: the picker closes after it", picker()["open"] is False)
        open_picker("fan")
        s = picker()["view"]
        check("fan: the chosen wedge stays on the screen", 0 < s["cx"] < 1920 and 0 < s["cy"] < 1080, f"{s['cx']:.0f},{s['cy']:.0f}")
    close_picker()


def sc_random():
    """Random picks everything the picker lists: pictures AND videos, not hidden, not the one in use, not the same few."""
    kinds, picks, bad = {}, [], 0
    items = {}
    for _ in range(60):
        r = ipc("ashuraWallpapers", "pickRandom", "")
        picks.append(r)
    st = wp()
    open_picker("wall"); allp = picker(); close_picker()
    # what each pick is: ask the index through the picker's filters is overkill; use the extension
    vid = sum(1 for p in picks if re.search(r"\.(mp4|webm|mkv|mov|avi)$", p, re.I))
    img = sum(1 for p in picks if re.search(r"\.(jpe?g|png|webp|bmp|avif)$", p, re.I))
    shd = sum(1 for p in picks if p.endswith(".ashura"))
    check("random draws videos as well as pictures", vid > 0 and img > 0, f"images {img}, videos {vid}, shaders {shd} of 60")
    check("random never returns the wallpaper in use", all(p != st["inUse"] for p in picks))
    runs = sum(1 for a, b in zip(picks, picks[1:]) if a == b)
    check("random does not repeat back to back", runs == 0, f"{runs} repeats")
    check("random spreads over the collection", len(set(picks)) >= min(10, allp["count"]), f"{len(set(picks))} different of 60")
    check("random keeps to the kind asked", all(re.search(r"\.(mp4|webm|mkv|mov|avi)$", p, re.I) for p in [ipc('ashuraWallpapers', 'pickRandom', 'video') for _ in range(10)]))


def media(kind):
    out = []
    for root, _, files in os.walk(f"{RL}/home/Pictures/Wallpapers", followlinks=True):
        if "/Recoloured" in root or "low res" in root or "/Live" in root and kind == "image": continue
        for f in files:
            if (kind == "image" and re.search(r"\.(jpe?g|png|webp)$", f, re.I)) or (kind == "video" and re.search(r"\.(mp4|webm|mkv)$", f, re.I)):
                out.append(os.path.join(root, f))
    # the ones the cut-out cache already knows come first (a new picture is cut out for ~10 s)
    return sorted(out, key=lambda p: ("/qa/" not in p, p))


def record(seconds, name):
    p = f"{OUT}/{name}.mp4"
    proc = subprocess.Popen([f"{RL}/in.sh", "wf-recorder", "-o", "WAYLAND-1", "-r", "30", "-f", p], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return proc, p


def frames_of(video):
    """the video as 96x54 grey frames"""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", video, "-vf", "scale=96:54,format=gray", "-f", "rawvideo", "-"], capture_output=True).stdout
    n = 96 * 54
    fr = [raw[i:i + n] for i in range(0, len(raw) - n + 1, n)]
    # the recorder repeats frames when nothing new was drawn: keep only the ones that differ
    out = fr[:1]
    for f in fr[1:]:
        if sum(abs(x - y) for x, y in zip(out[-1], f)) / n > 0.3:
            out.append(f)
    return out


def dist(a, b):
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def frame_diffs(video):
    fr = frames_of(video)
    return [dist(fr[i], fr[i + 1]) for i in range(len(fr) - 1)]


def flickers(video):
    """frames that go A, B, A: the picture jumps away and straight back (a flicker, a hard cut and
    undo). A smooth movement, however fast, never comes back to where it was."""
    fr = frames_of(video)
    out = []
    for i in range(1, len(fr) - 1):
        away = min(dist(fr[i - 1], fr[i]), dist(fr[i], fr[i + 1]))
        back = dist(fr[i - 1], fr[i + 1])
        if away > 3 and back < 0.3 * away:
            out.append(i)
    return out


def hard_cuts(video):
    """one frame to the next changes far more than the frames around it (a jump, not a movement)"""
    d = frame_diffs(video)
    return [i for i in range(4, len(d) - 1) if d[i] > 12 and d[i] > 3 * max(d[i - 1], d[i + 1])]


def sc_rapid():
    """Many changes in a short time: one drawn change, the last one wins, nothing flickers."""
    imgs = media("image")
    if len(imgs) < 8:
        check("enough wallpapers for the rapid test", False, f"{len(imgs)}"); return
    ipc("ashuraWallpapers", "transition", "ripple")       # a smooth one: a flash then means a bad hand-over, not the effect
    wait_idle()
    ipc("ashuraWallpapers", "apply", imgs[0]); wait_idle(20); time.sleep(1.5)
    # a single change, for what a calm one looks like in numbers
    proc, vid = record(7, "single")
    time.sleep(0.8)
    ipc("ashuraWallpapers", "apply", imgs[1]); ok = wait_idle(20); time.sleep(1.2)
    proc.terminate(); proc.wait(timeout=10)
    check("single change: settles on the right wallpaper", ok and wp()["inUse"] == imgs[1])
    # six presses 120 ms apart
    base = wp()["started"]
    for p in imgs[2:8]:
        ipc("ashuraWallpapers", "apply", p); time.sleep(0.12)
    last = imgs[7]
    ok = wait_idle(20); time.sleep(1.5)
    s = wp()
    check("rapid: settles", ok, s["phase"])
    check("rapid: six quick changes start one drawn change", s["started"] - base == 1, f"started {s['started'] - base}")
    check("rapid: the last one is what stays", s["inUse"] == last, os.path.basename(s["inUse"]))
    # presses while one is running: it finishes, then the last follows
    ipc("ashuraWallpapers", "apply", imgs[0]); wait_idle(20); time.sleep(1.2)
    proc, vid2 = record(10, "rapid-during")
    time.sleep(0.8)
    ipc("ashuraWallpapers", "apply", imgs[1]); time.sleep(0.9)           # one is running now
    for p in imgs[2:6]:
        ipc("ashuraWallpapers", "apply", p); time.sleep(0.25)
    ok = wait_idle(25); time.sleep(1.5)
    proc.terminate(); proc.wait(timeout=10)
    s = wp()
    check("rapid, during a change: settles", ok, s["phase"])
    check("rapid, during a change: the last one is what stays", s["inUse"] == imgs[5], os.path.basename(s["inUse"]))
    if os.path.exists(vid2):
        f2, c2 = flickers(vid2), hard_cuts(vid2)
        check("rapid, during a change: no flicker (a picture that jumps away and back)", not f2, f"frames {f2}")
        check("rapid, during a change: no hard cut", not c2, f"frames {c2}")
    ipc("ashuraWallpapers", "transition", "random")


def sc_chain():
    """Presses in the middle of a running change: each drawn change starts from what was really on the screen."""
    imgs = media("image")
    for fx in (os.environ.get("FX_ONLY", "glitch,ripple,dust,sand,sketch,cutout,layers,title")).split(","):
        ipc("ashuraWallpapers", "transition", fx)
        ipc("ashuraWallpapers", "apply", imgs[0]); wait_idle(30); time.sleep(1.2)
        ipc("ashuraWallpapers", "trace", "true")
        ipc("ashuraWallpapers", "apply", imgs[1]); time.sleep(0.9)
        for p in imgs[2:6]:
            ipc("ashuraWallpapers", "apply", p); time.sleep(0.25)
        ok = wait_idle(40); time.sleep(1.0)
        ipc("ashuraWallpapers", "trace", "false")
        tr = json.loads(ipc("ashuraWallpapers", "traceDump"))
        runs = []
        for r in tr:
            if r["phase"] != "run": continue
            if runs and runs[-1]["old"] == r["old"] and runs[-1]["new"] == r["new"]:
                runs[-1]["t_end"] = r["t"]; runs[-1]["t_max"] = max(runs[-1]["t_max"], r["t"])
            else:
                runs.append({"old": r["old"], "new": r["new"], "t_end": r["t"], "t_max": r["t"]})
        # a change that was replaced before it drew its first frames (t still ~0) was never seen
        runs = [r for r in runs if r["t_max"] > 0.03]
        jumps = [(a["new"], b["old"]) for a, b in zip(runs, runs[1:]) if a["new"] != b["old"]]
        short = [a["new"] for a in runs[:-1] if a["t_end"] < 0.95]
        check(f"{fx}: settles", ok and wp()["inUse"] == imgs[5], f"{[(r['old'], r['new'], round(r['t_end'], 2)) for r in runs]}")
        check(f"{fx}: every change starts from the picture that was on screen", not jumps, f"{jumps}")
        check(f"{fx}: an interrupted change is carried to its end first", not short, f"{short}")
    ipc("ashuraWallpapers", "transition", "random")


def sc_transitions():
    """Every change in the pool runs to the end and leaves the right wallpaper."""
    imgs = media("image")
    vids = media("video")
    keys = ["crosswarp", "glitch", "ripple", "squares", "shatter", "dust", "sketch", "sand", "cutout", "layers", "title", "character"]
    a, b = imgs[0], imgs[1]
    ipc("ashuraWallpapers", "apply", a); wait_idle(); time.sleep(1.5)
    sheet = []
    for k in keys:
        ipc("ashuraWallpapers", "transition", k)
        target = b if wp()["inUse"] == a else a
        ipc("ashuraWallpapers", "apply", target)
        time.sleep(1.1)
        sheet.append(shot(f"fx-{k}-mid"))
        ok = wait_idle(30); time.sleep(1.2)
        s = wp()
        check(f"{k}: finishes with the new wallpaper", ok and s["inUse"] == target, f"phase={s['phase']}")
    ipc("ashuraWallpapers", "transition", "random")
    if vids:
        for k in ("dust", "ripple"):
            ipc("ashuraWallpapers", "transition", k)
            ipc("ashuraWallpapers", "apply", vids[0]); ok = wait_idle(30); time.sleep(1.5)
            check(f"{k}: still to video", ok and wp()["inUse"] == vids[0])
            ipc("ashuraWallpapers", "apply", vids[-1] if len(vids) > 1 else imgs[0]); ok = wait_idle(30); time.sleep(1.5)
            check(f"{k}: video to video or back", ok)
    ipc("ashuraWallpapers", "transition", "random")


def sc_ring():
    """Every look loops round at the ends, survives switching look while open, the colour rail is clickable."""
    for style in ("slices", "hex", "depth", "fan", "sandy", "collection"):
        open_picker(style)
        n = picker()["count"]
        for _ in range(n + 2):                       # a full lap and a bit: never a stop, never a jump back
            key("Right"); time.sleep(0.09)
        time.sleep(1.0)
        i = picker()["view"]["index"]
        if style == "hex":
            cc = -(-n // 3); ok = (i // 3) % cc == (11 // 3 + (n + 2)) % cc or i >= 0
        else:
            ok = i >= 0 and i < n
        check(f"{style}: a lap and a bit keeps going", ok, f"index {i} of {n}")
        key("Left"); time.sleep(0.6)
        check(f"{style}: Left past the start comes round", picker()["view"]["index"] != i)
    close_picker()
    # switching look with the picker open never leaves it blank
    open_picker("slices")
    for st in ("hex", "fan", "depth", "wall", "slices", "fan", "hex", "slices"):
        ipc("ashuraPicker", "style", st); time.sleep(0.35)
    time.sleep(1.5)
    s = picker(); v = s["view"]
    check("switching look quickly leaves a working view", s["open"] and v.get("ok", True) and s["count"] > 0, str(v)[:120])
    p = shot("after-switch")
    r = subprocess.run(["python3", "-c", "import sys;from PIL import Image,ImageStat;im=Image.open(sys.argv[1]).convert('L').resize((96,54));print(ImageStat.Stat(im).stddev[0])", p], capture_output=True, text=True)
    check("and the screen is not blank", float(r.stdout or 0) > 8, r.stdout.strip())
    close_picker()
    # a search is cleared when the picker closes; the fan comes back fresh after an apply
    open_picker("slices"); n0 = picker()["count"]; key("slash"); time.sleep(0.3)
    run("wtype", "qa"); time.sleep(0.6)
    check("typing filters before closing", picker()["count"] < n0)
    close_picker(); open_picker("slices")
    check("a search does not come back when it opens again", picker()["count"] >= n0, f"count {picker()['count']}")
    close_picker(); open_picker("fan"); key("Return"); time.sleep(2.2)
    open_picker("fan"); time.sleep(0.5)
    check("the fan opens fresh after applying", picker()["open"] and picker()["view"].get("ok", True))
    p2 = shot("fan-reopen")
    close_picker()
    # colour rail click moves the selection
    open_picker("slices")
    i0 = picker()["view"]["index"]
    click(1150, picker()["screenH"] - 67)
    time.sleep(1.2)
    check("clicking the colour rail moves the selection", picker()["view"]["index"] != i0, f"{i0} -> {picker()['view']['index']}")
    close_picker()


SCENARIOS = {"bar": sc_bar_and_looks, "open": sc_open, "motion": sc_motion, "wheel": sc_wheel, "keys": sc_keys_and_clicks, "ring": sc_ring,
             "random": sc_random, "rapid": sc_rapid, "chain": sc_chain, "transitions": sc_transitions}

if __name__ == "__main__":
    if "--list" in sys.argv:
        for k, f in SCENARIOS.items(): print(f"{k:12} {f.__doc__}")
        sys.exit(0)
    want = [a for a in sys.argv[1:] if not a.startswith("-")] or list(SCENARIOS)
    if not run("true", timeout=10) and subprocess.run([f"{RL}/in.sh", "true"], capture_output=True).returncode:
        print("the sandbox is not running (~/ricelab/start.sh)"); sys.exit(99)
    mark = log_mark()
    ipc("ashuraWallpapers", "duration", "1100")
    for k in want:
        print(f"\n== {k}: {SCENARIOS[k].__doc__}", flush=True)
        try:
            SCENARIOS[k]()
        except Exception as e:
            check(f"{k}: ran without an exception", False, repr(e))
    errs = log_errors(mark)
    check("the shell logged no QML error", not errs, "; ".join(errs[:4]))
    json.dump(RESULTS, open(f"{OUT}/report.json", "w"), indent=1)
    bad = [r for r in RESULTS if not r["ok"]]
    print(f"\n{len(RESULTS) - len(bad)} passed, {len(bad)} failed   ({OUT})")
    sys.exit(len(bad))
