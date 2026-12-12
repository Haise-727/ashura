#!/usr/bin/env python3
"""Average colour of the wallpaper under the top bar, in three parts.

Usage: bar_luma.py IMAGE SCREEN_WIDTH SCREEN_HEIGHT BAR_HEIGHT [bottom]

Prints {"l": [r, g, b], "c": [r, g, b], "r": [r, g, b]}: the left 40 percent,
the middle 20 percent and the right 40 percent of the bar's strip. The image is
scaled to cover the screen and centred, the way the wallpaper is drawn. The
frosted glass bar uses it to decide how strong its tint must be so the text
stays readable on any picture (services/BarGlass.qml).
"""
import json
import sys

from PIL import Image


def main():
    path, sw, sh, bh = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4])
    at_bottom = len(sys.argv) > 5 and sys.argv[5] == "bottom"
    img = Image.open(path).convert("RGB")
    scale = max(sw / img.width, sh / img.height)
    # Work on a small copy: only the strip's average matters.
    small = img.resize((max(1, round(img.width * scale / 4)), max(1, round(img.height * scale / 4))))
    x0 = (small.width - sw // 4) // 2
    y0 = (small.height - sh // 4) // 2
    y_strip = y0 + (sh // 4 - max(1, bh // 4) if at_bottom else 0)
    strip = small.crop((x0, y_strip, x0 + sw // 4, y_strip + max(1, bh // 4)))
    out = {}
    for name, (a, b) in {"l": (0, .4), "c": (.4, .6), "r": (.6, 1)}.items():
        part = strip.crop((int(a * strip.width), 0, max(int(a * strip.width) + 1, int(b * strip.width)), strip.height))
        out[name] = list(part.resize((1, 1)).getpixel((0, 0)))
    print(json.dumps(out))


if __name__ == "__main__":
    try:
        main()
    except Exception:
        print("{}")
