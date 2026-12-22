#!/usr/bin/env python3
"""Paints brush-x.png: three takes of a dry-brush X, side by side, white on black.

The layered outline change cycles them over the eyes, so the mark wobbles like hand-drawn
animation. Needs pillow. Run it here to repaint; the seeds are fixed, so it gives the same file.
"""
import math
import os
import random

from PIL import Image, ImageDraw

FRAME = 384                    # one take, px
BIG = 4                        # painted this much larger, then scaled down for smooth edges
UNIT = FRAME * BIG / 200       # the drawing below is on a 200 x 200 board
REACH = 66                     # half the width of the X on that board


def stroke_points(a, b, bend, rng, n, jitter=0.0):
    (ax, ay), (bx, by) = a, b
    dx, dy = bx - ax, by - ay
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    out = []
    for i in range(n):
        t = i / (n - 1)
        o = bend * math.sin(math.pi * t) + rng.uniform(-jitter, jitter)
        out.append((ax + dx * t + nx * o, ay + dy * t + ny * o, nx, ny, t))
    return out


def scaled(points):
    return [(x * UNIT, y * UNIT) for x, y in points]


def core(draw, a, b, width, rng, rough=0.4):
    """the loaded middle of the stroke: torn edges, fat at the start"""
    length = math.dist(a, b)
    up, down = [], []
    for x, y, nx, ny, t in stroke_points(a, b, length * 0.04 * rng.uniform(-1, 1), rng, 26):
        half = width / 2 * (0.9 - 0.55 * t ** 1.6) * (0.55 + 0.45 * min(1, t * 9))
        u, d = half * (1 + rng.uniform(-rough, rough)), half * (1 + rng.uniform(-rough, rough))
        up.append((x + nx * u, y + ny * u))
        down.append((x - nx * d, y - ny * d))
    draw.polygon(scaled(up + down[::-1]), fill=255)


def hairs(draw, a, b, width, rng, n=18, skipping=0.75):
    """separate hairs of a dry brush: uneven starts and ends, some leaving gaps"""
    bend = math.dist(a, b) * 0.05 * rng.uniform(-1, 1)
    for i in range(n):
        u = (i / (n - 1) - 0.5) + rng.uniform(-0.03, 0.03)
        start = rng.uniform(0, 0.10) + abs(u) * 0.10
        end = 1 - rng.uniform(0, 0.30) * (0.4 + abs(u))
        line = [(x + nx * u * width * (1 - 0.35 * t), y + ny * u * width * (1 - 0.35 * t))
                for x, y, nx, ny, t in stroke_points(a, b, bend, rng, 60, width * 0.012)
                if start <= t <= end]
        if len(line) < 2:
            continue
        thick = max(1, round(width / n * rng.uniform(0.9, 2.1) * UNIT))
        if rng.random() < skipping:                        # this hair lifts off now and then
            run, gap, k = rng.randint(14, 36), rng.randint(2, 5), 0
            while k < len(line) - 1:
                draw.line(scaled(line[k:k + run]), fill=255, width=thick, joint="curve")
                k += run + gap
        else:
            draw.line(scaled(line), fill=255, width=thick, joint="curve")


def take(seed):
    rng = random.Random(seed)
    img = Image.new("L", (FRAME * BIG, FRAME * BIG), 0)
    draw = ImageDraw.Draw(img)
    r = REACH

    def q():
        return rng.uniform(-r * 0.045, r * 0.045)

    arms = (((100 - r * 0.85 + q(), 100 - r * 0.80 + q()), (100 + r * 0.88 + q(), 100 + r * 0.82 + q())),
            ((100 + r * 0.86 + q(), 100 - r * 0.82 + q()), (100 - r * 0.84 + q(), 100 + r * 0.80 + q())))
    for a, b in arms:
        core(draw, a, b, r * 0.09, rng)
        hairs(draw, a, b, r * 0.46, rng)
    return img.resize((FRAME, FRAME), Image.LANCZOS)


sheet = Image.new("L", (FRAME * 3, FRAME), 0)
for i in range(3):
    sheet.paste(take(100 * i + 7), (FRAME * i, 0))
sheet.save(os.path.join(os.path.dirname(os.path.abspath(__file__)), "brush-x.png"), optimize=True)
