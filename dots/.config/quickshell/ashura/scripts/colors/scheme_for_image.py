#!/usr/bin/env python3
import sys
import numpy as np
from PIL import Image
# Ashura: Pillow instead of OpenCV. The colour venv (install.sh) has Pillow and
# NumPy but no cv2, so with cv2 this script failed on every wallpaper, quietly,
# and switchwall.sh fell back to scheme-tonal-spot every time.

# Allowed scheme types
SCHEMES = [
    "scheme-content",
    "scheme-expressive",
    "scheme-fidelity",
    "scheme-fruit-salad",
    "scheme-monochrome",
    "scheme-neutral",
    "scheme-rainbow",
    "scheme-tonal-spot"
]

def image_colorfulness(image):
    # Based on Hasler and Süsstrunk's colorfulness metric
    B, G, R = (image[..., i].astype("float") for i in range(3))
    rg = np.absolute(R - G)
    yb = np.absolute(0.5 * (R + G) - B)
    std_rg = np.std(rg)
    std_yb = np.std(yb)
    mean_rg = np.mean(rg)
    mean_yb = np.mean(yb)
    colorfulness = np.sqrt(std_rg ** 2 + std_yb ** 2) + (0.3 * np.sqrt(mean_rg ** 2 + mean_yb ** 2))
    return colorfulness

# Ashura: scheme-content keeps the picture's own colours (tonal-spot and
# neutral, which end-4 picked between, both come out a similar muted tone
# whatever the wallpaper). Neutral only for (nearly) black-and-white art.
def pick_scheme(colorfulness):
    if colorfulness < 9:
        return "scheme-neutral"
    else:
        return "scheme-content"

def load_and_resize_image(img_path, max_dim=128):
    """The picture as a small BGR array (the channel order the metric expects)."""
    try:
        im = Image.open(img_path)
        im.draft("RGB", (max_dim * 2, max_dim * 2))
        im = im.convert("RGB")
    except OSError:
        return None
    im.thumbnail((max_dim, max_dim), Image.BOX)
    return np.asarray(im)[..., ::-1]

def main():
    colorfulness_mode = False
    args = sys.argv[1:]
    if '--colorfulness' in args:
        colorfulness_mode = True
        args.remove('--colorfulness')
    if len(args) < 1:
        print("scheme-tonal-spot")
        sys.exit(1)
    img_path = args[0]
    img = load_and_resize_image(img_path)
    if img is None:
        print("scheme-tonal-spot")
        sys.exit(1)
    colorfulness = image_colorfulness(img)
    if colorfulness_mode:
        print(f"{colorfulness}")
    else:
        scheme = pick_scheme(colorfulness)
        print(scheme)

if __name__ == "__main__":
    main()
