#!/usr/bin/env python3
"""
Times what a live wallpaper really does on the screen, in a ricelab sandbox.

  stutter_qa.py                  every scenario
  stutter_qa.py come go          only these
  stutter_qa.py --list
  stutter_qa.py --make-videos    (re)build the test videos
  stutter_qa.py --film FILE.mp4 FROM TO OUT.png    a contact sheet of a recording

Each test video carries its own frame number as a row of black and white blocks, so
a recording of the screen says which frame was up and for how long: a stalled
picture, skipped frames, and a jump where a still hands over to a moving picture
are all read straight off the recording. The shell's own frame times come from its
trace probes (a stalled GUI thread shows there).

Needs the sandbox up. RICELAB names it (default ~/ricelab); STUTTER_A and STUTTER_B
name the videos the test videos are cut from (default: ffmpeg's test pattern).
Refuses to measure while a game is running: the numbers would be the game's.
"""
import json, os, subprocess, sys, time

HOME = os.path.expanduser("~")
RL = os.environ.get("RICELAB", f"{HOME}/ricelab")
SHOME = f"{RL}/home"
LIVE = f"{SHOME}/Pictures/Wallpapers/Live"
STILL = f"{SHOME}/Pictures/Wallpapers"
OUT = f"{RL}/qa/stutter-{time.strftime('%H%M%S')}"
FPS = 60                    # of the test videos
FRAMES = 1200               # 20 s
# where the blocks land on a 1920x1080 screen (see make_video)
BOX_X, BOX_W, BOX_Y = 640, 40, 884
CODE = (BOX_X - 20, BOX_Y - 40, 16 * BOX_W, 80)      # crop: x, y, w, h


# ------------------------------------------------------------------ sandbox

def run(*a, timeout=30):
    return subprocess.run([f"{RL}/in.sh", *a], capture_output=True, text=True, timeout=timeout).stdout


def ipc(target, fn, *args):
    return run("qs", "-c", "ashura", "ipc", "call", target, fn, *map(str, args)).strip()


def wp():
    return json.loads(ipc("ashuraWallpapers", "state"))


def key(k):
    run("wtype", "-k", k)


def game_running():
    """A game from Steam, or any Windows game started through Proton."""
    ps = subprocess.run(["ps", "-eo", "args"], capture_output=True, text=True).stdout
    return any("SteamLaunch AppId=" in line or "proton waitforexitandrun" in line for line in ps.splitlines())


def hidden_fps(n):
    """A hidden window gets frames at this rate; the sandbox is one."""
    subprocess.run(["hyprctl", "eval", f"hl.config({{ misc = {{ render_unfocused_fps = {n} }} }})"],
                   capture_output=True)


def idle(limit=25):
    t = time.time()
    while time.time() - t < limit:
        s = wp()
        if s["phase"] == "idle" and not s["busy"] and not s["queued"]:
            return True
        time.sleep(0.25)
    return False


def settle_on(path, limit=25):
    """Put `path` up and wait until it is the wallpaper, moving if it is a video."""
    ipc("ashuraWallpapers", "apply", path)
    time.sleep(0.6)
    idle(limit)
    time.sleep(3.0)


class Recording:
    """The sandbox's screen, encoded on the GPU so recording costs little."""

    def __init__(self, name):
        self.path = f"{OUT}/{name}.mp4"

    def __enter__(self):
        self.p = subprocess.Popen(
            [f"{RL}/in.sh", "wf-recorder", "-o", "WAYLAND-1", "-c", "h264_nvenc", "-p", "preset=p1", "-p", "cq=23",
             "-f", self.path], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, stdin=subprocess.DEVNULL)
        time.sleep(1.0)
        return self

    def __exit__(self, *e):
        self.p.send_signal(2)
        try:
            self.p.wait(15)
        except subprocess.TimeoutExpired:
            self.p.kill()


# ------------------------------------------------------------------ reading recordings

def timestamps(path):
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries", "packet=pts_time",
                          "-of", "csv=p=0", path], capture_output=True, text=True, check=True).stdout
    return sorted(float(x.split(",")[0]) for x in out.split() if x[0].isdigit())


def decode(path, box=(BOX_X, BOX_Y, BOX_W), size=None):
    """[(seconds, code)] for every recorded frame; code is (video, frame) or None
    when the blocks cannot be read (another picture, or a transition over them).
    box = (x of the first block, y of the blocks' middle, block width) on screen."""
    x0, ym, bw = box
    cx, cy, cw, ch = int(x0 - bw / 2), int(ym - bw / 2), int(16 * bw), int(bw)
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"format=gray,crop={cw}:{ch}:{cx}:{cy}",
                          "-fps_mode", "passthrough", "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    ts = timestamps(path)
    w, h = cw, ch
    n = len(raw) // (w * h)
    out = []
    for i in range(n):
        f = raw[i * w * h:(i + 1) * w * h]

        def level(k):
            px = int(x0 + (k + 0.5) * bw) - cx
            py = h // 2
            r = max(1, int(bw / 8))
            vals = [f[y * w + x] for y in range(py - r, py + r) for x in range(px - r, px + r)]
            return sum(vals) / len(vals)

        white, black = (level(0) + level(14)) / 2, level(1)
        code = None
        if white > black * 1.8 + 30 and abs(level(0) - level(14)) < (white - black) * 0.35:
            mid, slack = (white + black) / 2, (white - black) * 0.22
            bits = [level(k) for k in range(2, 14)]
            if all(abs(b - mid) > slack for b in bits):
                num = 0
                for b in bits[1:]:
                    num = num * 2 + (b > mid)
                if num < FRAMES:
                    code = (int(bits[0] > mid), num)
        out.append((ts[i] if i < len(ts) else out[-1][0], code))
    return out


def runs(seq):
    """Collapse to [(start, end, code)] of equal codes."""
    out = []
    for i, (t, c) in enumerate(seq):
        end = seq[i + 1][0] if i + 1 < len(seq) else t
        if out and out[-1][2] == c:
            out[-1][1] = end
        else:
            out.append([t, end, c])
    return out


def readable(seq):
    """The runs whose blocks could be read. A single recorded frame with nothing
    readable on either side is left out: a transition bending the blocks can look
    like a number."""
    r = runs(seq)
    return [x for i, x in enumerate(r) if x[2] is not None and not (
        x[1] - x[0] < 0.02 and 0 < i < len(r) - 1 and r[i - 1][2] is None and r[i + 1][2] is None)]


def step(a, b):
    """Frames from a to b in the looping video (negative = backwards)."""
    d = (b - a) % FRAMES
    return d - FRAMES if d > FRAMES / 2 else d


def playback(seq, start, length=4.0):
    """How video plays from `start` s on: frames skipped, the longest a frame stayed."""
    part = [r for r in runs(seq) if r[1] > start and r[0] < start + length]
    held, skipped, back, shown = 0.0, 0, 0, 0
    for a, b in zip(part, part[1:]):
        if a[2] is None or b[2] is None or a[2][0] != b[2][0]:
            continue
        d = step(a[2][1], b[2][1])
        held = max(held, a[1] - a[0])
        shown += 1
        if d > 1:
            skipped += d - 1
        elif d < 0:
            back += -d
    return {"held_ms": round(held * 1000), "skipped": skipped, "back": back, "changes": shown}


def first_moving(seq, video, after=0.0):
    """When `video` first moves (two different frames in a row), and the frame it starts on."""
    r = readable(seq)
    for a, b in zip(r, r[1:]):
        if a[0] >= after and a[2][0] == video and b[2][0] == video and 0 < step(a[2][1], b[2][1]) < 30 \
                and a[1] - a[0] < 0.2:
            return a[0], a[2][1]
    return None, None


def jumps(seq, limit=3):
    """Every place the picture's frame number jumps more than `limit` frames, within one video."""
    r = readable(seq)
    out = []
    for a, b in zip(r, r[1:]):
        if a[2][0] == b[2][0]:
            d = step(a[2][1], b[2][1])
            if abs(d) > limit:
                out.append({"at": round(b[0], 3), "from": a[2][1], "to": b[2][1], "frames": d})
    return out


def film(path, a, b, out, cols=6, step_s=None):
    n = 24
    every = step_s or (b - a) / n
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-ss", str(a), "-t", str(b - a), "-i", path, "-vf",
                    f"fps=1/{every},scale=480:-1,drawtext=text='%{{pts\\:hms\\:{a}}}':x=8:y=8:fontsize=20:"
                    f"fontcolor=white:box=1:boxcolor=black,tile={cols}x{-(-int(round((b - a) / every)) // cols)}",
                    "-frames:v", "1", out], check=True)


# ------------------------------------------------------------------ the shell's frames

class Trace:
    """The shell's own per-frame record: gaps in it are a stalled GUI thread."""

    def __init__(self, target="ashuraWallpapers"):
        self.target = target

    def __enter__(self):
        ipc(self.target, "trace", "true")
        return self

    def __exit__(self, *e):
        ipc(self.target, "trace", "false")
        d = json.loads(ipc(self.target, "traceGaps"))
        self.worst = d["worst"]
        self.late = d["late"]               # [ms since the start, gap, phase]


# ------------------------------------------------------------------ scenarios

def picker():
    return json.loads(ipc("ashuraPicker", "state"))


def a_video(n):
    return f"{LIVE}/test-{n}.mp4"


def a_still():
    return f"{STILL}/Alpha.jpg"


def change(name, start, to, wait=9.0, fx="ripple", transitions=True):
    """From `start` to `to`, recorded."""
    ipc("ashuraWallpapers", "transition", fx)
    settle_on(start)
    with Recording(name) as rec, Trace() as tr:
        time.sleep(0.8)
        ipc("ashuraWallpapers", "apply" if transitions else "applyPlain", to)
        time.sleep(wait)
    return rec.path, tr


def report_change(name, rec, tr, new=None, old=None):
    seq = decode(rec)
    res = {"recording": rec, "shell_worst_frame_ms": tr.worst, "shell_late": tr.late,
           "jumps": jumps(seq), "blinks": blinks(rec)}
    if new is not None:
        t, frame = first_moving(seq, new, 1.0)
        res["new_moves_at_s"] = None if t is None else round(t, 2)
        res["new_starts_on_frame"] = frame
        if t is not None:
            res["new_playback"] = playback(seq, t)
    if old is not None:
        res["old_playback"] = playback(seq, 0.2, 0.9)
    return res


def s_come():
    """a still, then a video arrives with a transition"""
    rec, tr = change("come", a_still(), a_video("a"))
    return report_change("come", rec, tr, new=0)


def s_go():
    """a video leaves for a still with a transition"""
    rec, tr = change("go", a_video("a"), a_still())
    return report_change("go", rec, tr, old=0)


def s_swap():
    """one video to another"""
    rec, tr = change("swap", a_video("a"), a_video("b"))
    return report_change("swap", rec, tr, new=1, old=0)


def s_long():
    """a video arrives with a long transition (it has its own maps)"""
    rec, tr = change("long", a_still(), a_video("a"), wait=12.0, fx="title")
    return report_change("long", rec, tr, new=0)


def s_plain():
    """a video arrives with no drawn transition (the fan, or transitions off)"""
    rec, tr = change("plain", a_still(), a_video("a"), wait=6.0, transitions=False)
    res = report_change("plain", rec, tr, new=0)
    # what was on screen while the video loaded: black frames are a flash
    res["blank_ms"] = blank_ms(rec)
    return res


def blank_ms(path, area=(1920, 1000, 0, 80)):
    """How long `area` (w, h, x, y: by default the screen under the bar) was one flat
    colour, black or the theme's dark: nothing where a picture should be."""
    w, h, x, y = area
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", f"crop={w}:{h}:{x}:{y},scale=64:36,format=gray",
                          "-fps_mode", "passthrough", "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    ts = timestamps(path)
    size, total = 64 * 36, 0.0
    for i in range(min(len(raw) // size, len(ts)) - 1):
        f = raw[i * size:(i + 1) * size]
        mid = sorted(f)[size // 2]
        if sum(1 for v in f if abs(v - mid) <= 8) > size * 0.93:      # (the desktop clock is the rest)
            total += ts[i + 1] - ts[i]
    return round(total * 1000)


def blinks(path, limit=10.0):
    """When one recorded frame is unlike both its neighbours, which are like each
    other: something vanished or flashed for a frame."""
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-vf", "scale=96:54,format=gray",
                          "-fps_mode", "passthrough", "-f", "rawvideo", "-"], capture_output=True, check=True).stdout
    ts = timestamps(path)
    size = 96 * 54
    f = [raw[i * size:(i + 1) * size] for i in range(min(len(raw) // size, len(ts)))]
    diff = [sum(abs(x - y) for x, y in zip(a, b)) / size for a, b in zip(f, f[1:])]
    out = []
    for i in range(1, len(f) - 1):
        d = min(diff[i - 1], diff[i])
        if d > limit and sum(abs(x - y) for x, y in zip(f[i - 1], f[i + 1])) / size < d / 2:
            out.append(round(ts[i], 3))
    return out


def picker_preview(name, look):
    """Browse onto a video in the picker and let its preview start."""
    ipc("ashuraWallpapers", "transition", "ripple")
    settle_on(a_still())
    ipc("ashuraPicker", "hide")
    ipc("ashuraPicker", "style", look)
    ipc("ashuraPicker", "toggle")           # (`show` is a word of qs ipc's own)
    time.sleep(2.0)
    for _ in range(40):                     # arrow along to one short of the video
        if picker()["current"] == a_video("a"):
            break
        key("Right")
        time.sleep(0.25)
    key("Left")
    time.sleep(1.5)
    with Recording(name) as rec, Trace("ashuraPicker") as tr:
        time.sleep(0.3)
        key("Right")
        time.sleep(4.5)
        key("Right")                        # and arrow on, away from the playing preview
        time.sleep(1.2)
    ipc("ashuraPicker", "hide")
    return rec.path, tr


# the blocks inside each look's preview: (x of the first block, y of their middle,
# block width), with the picker centred on a 1920x1080 screen
PREVIEW_BOX = {"slices": (805.3, 718.2, 19.33), "sandy": (800, 616, 20)}


def report_preview(look, rec, tr):
    seq = decode(rec, PREVIEW_BOX[look])
    res = {"recording": rec, "shell_worst_frame_ms": tr.worst, "shell_late": tr.late, "jumps": jumps(seq),
           "blinks": blinks(rec)}
    # the still under the preview is the video's frame at 1 s (wallindex), so that is the hand-over
    t, frame = first_moving(seq, 0, 0.3)
    res.update(moves_at_s=None if t is None else round(t, 2), starts_on_frame=frame)
    if t is not None:
        res["playback"] = playback(seq, t, 2.5)
    res["blank_ms"] = blank_ms(rec, PREVIEW_AREA[look])
    res["stall_arriving_ms"] = max((g for at, g, _ in tr.late if at < 4000), default=0)
    res["stall_leaving_ms"] = max((g for at, g, _ in tr.late if at >= 4000), default=0)
    return res


PREVIEW_AREA = {"slices": (880, 440, 520, 332), "sandy": (880, 440, 520, 234)}     # w, h, x, y


def s_slices():
    """the slices picker's preview of a video"""
    return report_preview("slices", *picker_preview("slices", "slices"))


def s_sandy():
    """the sandy picker's preview of a video"""
    return report_preview("sandy", *picker_preview("sandy", "sandy"))


def s_pick():
    """Enter on another video in the picker while one is playing"""
    ipc("ashuraWallpapers", "transition", "ripple")
    settle_on(a_video("a"))
    ipc("ashuraPicker", "style", "slices")
    with Recording("pick") as rec, Trace() as tr:
        time.sleep(0.8)
        ipc("ashuraPicker", "toggle")
        time.sleep(1.5)
        for _ in range(40):
            if picker()["current"] == a_video("b"):
                break
            key("Right")
            time.sleep(0.2)
        time.sleep(0.4)
        key("Return")
        time.sleep(7.0)
    return report_change("pick", rec.path, tr, new=1, old=0)


def unbroken(name, do, wait=5.0):
    """A video is playing, `do` happens, and it must just keep playing."""
    settle_on(a_video("a"))
    with Recording(name) as rec, Trace() as tr:
        time.sleep(1.0)
        do()
        time.sleep(wait)
    seq = decode(rec.path)
    return {"recording": rec.path, "shell_worst_frame_ms": tr.worst, "jumps": jumps(seq, 8),
            "playback": playback(seq, 0.3, wait + 0.4), "blank_ms": blank_ms(rec.path), "blinks": blinks(rec.path)}


def s_same():
    """choosing the video that is already playing"""
    return unbroken("same", lambda: ipc("ashuraWallpapers", "apply", a_video("a")))


def s_mode():
    """dark mode toggled while a video plays (colours only)"""
    script = f"{SHOME}/.config/quickshell/ashura/scripts/colors/switchwall.sh"
    res = unbroken("mode", lambda: run(script, "--mode", "light", "--noswitch", timeout=60))
    run(script, "--mode", "dark", "--noswitch", timeout=60)
    return res


def s_chain():
    """three changes faster than a transition"""
    ipc("ashuraWallpapers", "transition", "ripple")
    settle_on(a_still())
    with Recording("chain") as rec, Trace() as tr:
        time.sleep(0.8)
        for path in (a_video("a"), a_still(), a_video("b")):
            ipc("ashuraWallpapers", "apply", path)
            time.sleep(0.9)
        time.sleep(9.0)
    res = report_change("chain", rec.path, tr, new=1)
    res["state"] = wp()
    return res


def s_shader():
    """video to shader wallpaper and back"""
    shader = f"{LIVE}/drift.ashura"
    open(shader, "a").close()
    settle_on(a_video("a"))
    with Recording("shader") as rec:
        time.sleep(0.8)
        ipc("ashuraWallpapers", "apply", shader)
        time.sleep(3.0)
        ipc("ashuraWallpapers", "apply", a_video("b"))
        time.sleep(5.0)
    seq = decode(rec.path)
    t, frame = first_moving(seq, 1, 1.0)
    return {"recording": rec.path, "blank_ms": blank_ms(rec.path), "blinks": blinks(rec.path),
            "new_moves_at_s": t and round(t, 2), "new_starts_on_frame": frame}


def setting(key, value):
    """One picker setting; the shell watches the file."""
    path = f"{SHOME}/.config/ashura/wallpapers.json"
    with open(path) as fh:
        d = json.load(fh)
    d[key] = value
    with open(path, "w") as fh:
        json.dump(d, fh, indent=4)
    time.sleep(1.0)


def browse_to(path, look):
    ipc("ashuraPicker", "style", look)
    ipc("ashuraPicker", "toggle")
    time.sleep(1.5)
    for _ in range(40):
        if picker()["current"] == path:
            return
        key("Right")
        time.sleep(0.25)


def s_off():
    """a video arrives with transitions switched off"""
    setting("transitions", False)
    try:
        rec, tr = change("off", a_still(), a_video("a"), wait=6.0)
    finally:
        setting("transitions", True)
    res = report_change("off", rec, tr, new=0)
    res["blank_ms"] = blank_ms(rec)
    return res


def s_fan():
    """a video chosen in the fan"""
    ipc("ashuraWallpapers", "transition", "ripple")
    settle_on(a_still())
    ipc("ashuraPicker", "hide")
    browse_to(a_video("a"), "fan")
    time.sleep(1.0)
    with Recording("fan") as rec, Trace() as tr:
        time.sleep(0.8)
        key("Return")
        time.sleep(7.0)
    ipc("ashuraPicker", "style", "slices")
    res = report_change("fan", rec.path, tr, new=0)
    res["blank_ms"] = blank_ms(rec.path)
    return res


def s_pause():
    """the picker opened over a playing video, then closed with Escape"""
    ipc("ashuraPicker", "hide")
    ipc("ashuraPicker", "style", "slices")

    def open_and_close():
        ipc("ashuraPicker", "toggle")
        time.sleep(2.5)
        key("Escape")

    res = unbroken("pause", open_and_close, wait=3.0)
    res["paused_ms"] = round(max(b - a for a, b, c in runs(decode(res["recording"])) if c is not None) * 1000)
    return res


SCENARIOS = {"come": s_come, "go": s_go, "swap": s_swap, "long": s_long, "plain": s_plain,
             "pick": s_pick, "same": s_same, "mode": s_mode, "chain": s_chain, "shader": s_shader,
             "off": s_off, "fan": s_fan, "pause": s_pause, "slices": s_slices, "sandy": s_sandy}


# ------------------------------------------------------------------ test videos

def make_video(source, out, ident, W=3840, H=2160):
    bw, y, x0 = W // 48, H * 80 // 100, W // 3

    def box(i, colour, when=None):
        e = f":enable='{when}'" if when else ""
        return f"drawbox=x={x0 + i * bw}:y={y}:w={bw}:h={bw}:color={colour}:t=fill{e}"

    f = [f"scale={W}:{H}:force_original_aspect_ratio=increase", f"crop={W}:{H}", f"fps={FPS}",
         f"drawbox=x={x0 - bw // 2}:y={y - bw // 2}:w={16 * bw}:h={2 * bw}:color=black:t=fill",
         box(0, "white"), box(2, "white", "1" if ident else "0")]
    f += [box(3 + 10 - k, "white", f"gte(mod(n,{1 << (k + 1)}),{1 << k})") for k in range(10, -1, -1)]
    f += [box(14, "white")]
    inp = ["-stream_loop", "-1", "-i", source] if source else \
          ["-f", "lavfi", "-i", f"testsrc2=size={W}x{H}:rate={FPS}"]
    subprocess.run(["ffmpeg", "-nostdin", "-v", "error", "-y", *inp, "-t", str(FRAMES // FPS), "-vf", ",".join(f),
                    "-c:v", "libx264", "-preset", "veryfast", "-b:v", "30M", "-maxrate", "40M", "-bufsize", "60M",
                    "-pix_fmt", "yuv420p", "-an", out], check=True)


def make_videos(force=False):
    os.makedirs(LIVE, exist_ok=True)
    for name, ident, env in (("a", 0, "STUTTER_A"), ("b", 1, "STUTTER_B")):
        if force or not os.path.exists(a_video(name)):
            print("making", a_video(name))
            make_video(os.environ.get(env), a_video(name), ident)


def main():
    args = sys.argv[1:]
    if args[:1] == ["--list"]:
        for n, f in SCENARIOS.items():
            print(f"{n:8} {f.__doc__}")
        return 0
    if args[:1] == ["--film"]:
        film(args[1], float(args[2]), float(args[3]), args[4])
        return 0
    make_videos(args[:1] == ["--make-videos"])
    if args[:1] == ["--make-videos"]:
        return 0
    if game_running():
        print("a game is running: not measuring", file=sys.stderr)
        return 2
    os.makedirs(OUT, exist_ok=True)
    results = {}
    before = json.loads(subprocess.run(["hyprctl", "getoption", "misc:render_unfocused_fps", "-j"],
                                       capture_output=True, text=True).stdout)["int"]
    hidden_fps(120)
    try:
        for name in args or list(SCENARIOS):
            results[name] = SCENARIOS[name]()
            print(name, json.dumps(results[name]))
            if game_running():
                results[name]["game_started"] = True
                print("a game started: stopping", file=sys.stderr)
                break
    finally:
        hidden_fps(before)
        ipc("ashuraWallpapers", "transition", "random")
    with open(f"{OUT}/report.json", "w") as fh:
        json.dump(results, fh, indent=1)
    print(OUT)
    return 0


if __name__ == "__main__":
    sys.exit(main())
