"""App icons: a stone keep with a blue banner on a sky/forest backdrop."""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
import levelgeo as lg
import sprites_world as sw

ROOT = lg.ROOT


def background(size):
    ys = np.linspace(0, 1, size)[:, None]
    top = np.array([74, 128, 196], np.float32)
    bot = np.array([150, 196, 92], np.float32)
    k = np.clip((ys - 0.45) * 3, 0, 1)[..., None]
    arr = top * (1 - k) + bot * k
    arr = np.repeat(arr, size, axis=1)
    im = Image.fromarray(arr.astype(np.uint8), "RGB").convert("RGBA")
    d = ImageDraw.Draw(im)
    # distant hills
    d.ellipse([-size * 0.2, size * 0.58, size * 0.7, size * 1.1], fill=(78, 140, 60, 255))
    d.ellipse([size * 0.35, size * 0.62, size * 1.3, size * 1.2], fill=(66, 124, 52, 255))
    return im


def foreground(size, safe=0.62):
    im, (ax, ay), _top = sw.archer_tower(2)
    bb = im.getbbox()
    im = im.crop(bb)
    ax, ay = ax - bb[0], ay - bb[1]
    s = size * safe / max(im.size)
    im = im.resize((int(im.size[0] * s), int(im.size[1] * s)), Image.LANCZOS)
    out = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    out.alpha_composite(im, ((size - im.size[0]) // 2, int(size * 0.5 + size * safe / 2 - im.size[1])))
    return out


def main():
    bg = background(432)
    bg.save(os.path.join(ROOT, "icon_bg_432.png"))
    fg = foreground(432, 0.6)
    fg.save(os.path.join(ROOT, "icon_fg_432.png"))
    for size, name in ((512, "icon.png"), (192, "icon_192.png")):
        b = background(size)
        f = foreground(size, 0.8)
        b.alpha_composite(f)
        mask = Image.new("L", (size, size), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=size // 6, fill=255)
        b.putalpha(mask)
        b.save(os.path.join(ROOT, name))
    print("icons ok")


if __name__ == "__main__":
    main()
