"""Towers: 4 kinds x 3 levels plus 2 evolutions each, archers, scaffold.

Art direction (Sınır Kalesi): late-afternoon light from the upper left,
weathered masonry and timber, every tower standing on its own trodden-earth
patch and stone plinth so it sits *in* the ground instead of on top of it.
Coordinates are display px with the anchor (tower foot) at (0, 0).
Each tower returns (image, anchor, meta); meta["top"] is the platform height
for archers and meta["emit"] lists ambient effect points [x, y, kind].
"""
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from art_lib import Canvas, rgb, shade, rgba, tex_poly, glow, limb, mix

TK = 1.4
STONE = rgb("#b8ad9b")
STONE_D = rgb("#8a8072")
SOOT = rgb("#6f625a")
FROST_ST = rgb("#b4c3d0")
BASALT = rgb("#5e5a78")
STORM_ST = rgb("#4f5868")
WOOD = rgb("#9a6334")
DWOOD = rgb("#5e3a20")
IRON = rgb("#4a4e56")
COPPER = rgb("#c27a43")
VERD = rgb("#5f9b7d")
ROOF_RED = rgb("#a8402b")
ROOF_BLUE = rgb("#35568f")
ROOF_BROWN = rgb("#7b5132")
BANNER = rgb("#23488f")
RED_CLOTH = rgb("#9c2a22")
GOLD = rgb("#e6bd55")
MAGIC = (170, 120, 255)
WIN_GLOW = (255, 186, 92)
ANCHOR = (65, 152)


def tcanvas():
    return Canvas(130, 180, ANCHOR, out_scale=2 * TK, ss=4)


def done(c, top=0.0, emit=()):
    return c.result(), (ANCHOR[0] * 2 * TK, ANCHOR[1] * 2 * TK), {
        "top": round(top * TK, 1), "emit": [[round(x * TK, 1), round(y * TK, 1), k] for x, y, k in emit]}


# ---------------------------------------------------------------- building blocks

def _under(c):
    if getattr(c, "under", None) is None:
        c.under = Image.new("RGBA", c.img.size, (0, 0, 0, 0))
    return c.under


def ground_patch(c, rx, ry, col=(112, 88, 58), seed=1):
    """Cast shadow plus a soft trodden-earth patch with pebbles (no outline)."""
    r = random.Random(seed)
    size = c.img.size
    sh = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(sh)
    d.ellipse([c.P(-rx * 0.7 + 8, -ry * 0.8 + 3), c.P(rx * 0.95 + 16, ry * 0.9 + 7)], fill=(12, 14, 8, 120))
    sh = sh.filter(ImageFilter.GaussianBlur(4 * c.k))
    e = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(e)
    for _ in range(30):
        a = r.uniform(0, 2 * math.pi)
        k = r.uniform(0.2, 0.75)
        cx, cy = math.cos(a) * rx * k, math.sin(a) * ry * k
        rr = r.uniform(0.3, 0.5)
        d.ellipse([c.P(cx - rx * rr, cy - ry * rr), c.P(cx + rx * rr, cy + ry * rr)],
                  fill=rgba(shade(col, r.uniform(0.82, 1.12))))
    e = e.filter(ImageFilter.GaussianBlur(1.8 * c.k))
    d = ImageDraw.Draw(e)
    for _ in range(34):
        a = r.uniform(0, 2 * math.pi)
        k = r.uniform(0.55, 1.0)
        x, y = math.cos(a) * rx * k, math.sin(a) * ry * k
        s = r.uniform(0.5, 1.4)
        pc = shade((152, 142, 126), r.uniform(0.7, 1.15))
        d.ellipse([c.P(x - s, y - s * 0.7), c.P(x + s, y + s * 0.7)], fill=rgba(pc, 235))
        d.ellipse([c.P(x - s * 0.6, y - s * 0.6), c.P(x + s * 0.2, y - s * 0.1)], fill=rgba(shade(pc, 1.25), 200))
    sh.alpha_composite(e)
    sh.alpha_composite(_under(c))
    c.under = sh


def drum(c, cx, y, rx, h, kind, col, seed=1, top_kind=None, top_col=None, ry=None, dark=0.42, light=1.15):
    """Upright elliptic cylinder (round tower body, plinth) with a top face."""
    ry = rx * 0.4 if ry is None else ry
    n = 20
    pts = [(cx + math.cos(a) * rx, y - h + math.sin(a) * ry) for a in np.linspace(0, math.pi, n)]
    pts += [(cx + math.cos(a) * rx, y + math.sin(a) * ry) for a in np.linspace(math.pi, 0, n)]
    tex_poly(c, pts, kind, col, seed, dark=dark, light=light)
    cyl_shade(c, pts, cx, rx)
    if top_kind is not None:
        tp = [(cx + math.cos(a) * rx, y - h + math.sin(a) * ry) for a in np.linspace(0, 2 * math.pi, 28, endpoint=False)]
        tex_poly(c, tp, top_kind, top_col or shade(col, 1.08), seed + 1, dark=0.75, light=1.2, ew=0.35)


def cyl_shade(c, pts, cx, rx):
    """Smooth round-body shading: lit left flank, shadowed right flank."""
    q = c.pts(pts)
    xs = [p[0] for p in q]
    ys = [p[1] for p in q]
    x0, y0, x1, y1 = int(min(xs)), int(min(ys)), int(max(xs)) + 1, int(max(ys)) + 1
    w, h = max(1, x1 - x0), max(1, y1 - y0)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).polygon([(x - x0, y - y0) for x, y in q], fill=255)
    pcx = c.P(cx, 0)[0] - x0
    u = (np.arange(w, dtype=np.float32) - pcx) / (rx * c.k)
    dark = np.clip((u - 0.15) / 0.85, 0, 1) ** 1.4 * 120
    lite = np.clip(1 - np.abs(u + 0.55) / 0.3, 0, 1) * 60
    m = np.asarray(mask, np.float32) / 255.0
    arr = np.zeros((h, w, 4), np.float32)
    a_d = (dark[None, :] * m)
    a_l = (lite[None, :] * m)
    arr[..., 0] = np.where(a_l > a_d, 255, 18)
    arr[..., 1] = np.where(a_l > a_d, 236, 16)
    arr[..., 2] = np.where(a_l > a_d, 200, 34)
    arr[..., 3] = np.maximum(a_d, a_l)
    c.img.alpha_composite(Image.fromarray(arr.astype(np.uint8), "RGBA"), (x0, y0))


def cube(c, x0, x1, y, h, depth, kind, col, seed=1, top_kind=None, top_col=None):
    """Front face plus a receding top face (3/4 view)."""
    tex_poly(c, [(x0, y), (x1, y), (x1, y - h), (x0, y - h)], kind, col, seed, dark=0.55, light=1.08)
    c.poly([(x1 - (x1 - x0) * 0.22, y), (x1, y), (x1, y - h), (x1 - (x1 - x0) * 0.22, y - h)], rgba((20, 18, 30), 40))
    if depth > 0:
        tex_poly(c, [(x0, y - h), (x1, y - h), (x1 - 2, y - h - depth), (x0 + 2, y - h - depth)],
                 top_kind or kind, top_col or shade(col, 1.12), seed + 1, dark=0.8, light=1.25, ew=0.35)


def plinth(c, rx, h=6, col=STONE_D, seed=2):
    drum(c, 0, 0, rx, h, "stone", col, seed, "stone", shade(col, 1.1), dark=0.5, light=1.05)


def crenels(c, cx, y, rx, col, n=7, h=5.0, ry=None):
    ry = rx * 0.4 if ry is None else ry
    for i in range(n):
        a = math.pi - (i + 0.5) * math.pi / n
        x = cx + math.cos(a) * rx * 0.97
        yy = y + math.sin(a) * ry
        w = rx * 1.9 / n * 0.62
        tex_poly(c, [(x - w / 2, yy), (x + w / 2, yy), (x + w / 2, yy - h), (x - w / 2, yy - h)], "stone", col,
                 i + 3, dark=0.55, light=1.2, ew=0.3)


def back_crenels(c, cx, y, rx, col, n=6, h=5.0):
    ry = rx * 0.4
    for i in range(n):
        a = -(i + 0.5) * math.pi / n
        x = cx + math.cos(a) * rx * 0.95
        yy = y + math.sin(a) * ry
        w = rx * 1.9 / n * 0.55
        c.shaded_poly([(x - w / 2, yy), (x + w / 2, yy), (x + w / 2, yy - h), (x - w / 2, yy - h)], shade(col, 0.8),
                      dark=0.6, light=1.0, ew=0.3)


def window(c, x, y, w, h, lit=True, frame=None, col=WIN_GLOW):
    """Arched window: stone frame, dark interior, warm light inside."""
    fr = frame or shade(STONE, 1.08)
    pts = [(x - w / 2, y), (x + w / 2, y), (x + w / 2, y - h * 0.65)] + \
          [(x + math.cos(a) * w / 2, y - h * 0.65 - math.sin(a) * w / 2) for a in np.linspace(0, math.pi, 7)] + \
          [(x - w / 2, y - h * 0.65)]
    big = [(px + (px - x) * 0.45, py + (0.6 if py >= y - 0.01 else -0.5)) for px, py in pts]
    c.shaded_poly(big, fr, dark=0.6, light=1.2, ew=0.3)
    c.shaded_poly(pts, rgb("#1c1612"), edge=False, dark=0.9, light=1.1)
    if lit:
        inner = [(px * 0.6 + x * 0.4, py * 0.7 + (y - h * 0.3) * 0.3) for px, py in pts]
        c.poly(inner, rgba(col, 210))
        glow(c, x, y - h * 0.4, w * 1.4, col, 70)


def slit(c, x, y, h=7):
    c.shaded_poly([(x - 0.9, y), (x + 0.9, y), (x + 0.9, y - h), (x - 0.9, y - h)], rgb("#18130f"), edge=False)


def cone_roof(c, cx, y, r, h, col, seed=4, ry=None, finial=True):
    ry = r * 0.36 if ry is None else ry
    pts = [(cx, y - h)] + [(cx + math.cos(a) * r, y + math.sin(a) * ry) for a in np.linspace(0, math.pi, 16)]
    # eave shadow on the wall below
    c.poly([(cx + math.cos(a) * r * 0.92, y + math.sin(a) * ry + 2.5) for a in np.linspace(0, math.pi, 12)] +
           [(cx - r * 0.92, y)], rgba((10, 8, 6), 70))
    tex_poly(c, pts, "slate", col, seed, dark=0.45, light=1.25)
    c.line([(cx, y - h), (cx - r * 0.42, y + ry * 0.9)], rgba(shade(col, 1.45), 150), 0.5)
    c.line([(cx + math.cos(a) * r, y + math.sin(a) * ry) for a in np.linspace(0, math.pi, 16)], shade(col, 0.55), 0.9)
    if finial:
        c.line([(cx, y - h + 1), (cx, y - h - 7)], IRON, 0.8)
        c.shaded_ellipse(cx, y - h - 1, 1.3, 1.3, GOLD, dark=0.5, light=1.4, ew=0.25)


def hip_roof(c, x0, x1, y, h, col, seed=5, kind="slate", overhang=4):
    pts = [(x0 - overhang, y), (x1 + overhang, y), (x1 - (x1 - x0) * 0.22, y - h), (x0 + (x1 - x0) * 0.22, y - h)]
    c.poly([(x0, y), (x1, y), (x1, y + 3), (x0, y + 3)], rgba((10, 8, 6), 70))
    tex_poly(c, pts, kind, col, seed, dark=0.5, light=1.22)
    c.line([pts[3], pts[2]], shade(col, 1.3), 1.0)
    c.line([pts[0], pts[1]], shade(col, 0.5), 0.9)


def banner(c, x, y, w, h, col, emblem="tower"):
    c.line([(x - w / 2 - 1.2, y), (x + w / 2 + 1.2, y)], DWOOD, 1.1)
    pts = [(x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h), (x, y + h * 0.8), (x - w / 2, y + h)]
    tex_poly(c, pts, "cloth", col, 3, dark=0.45, light=1.15)
    c.line([(x - w / 2 + 0.8, y + 1), (x - w / 2 + 0.8, y + h - 1)], rgba(GOLD, 200), 0.45)
    c.line([(x + w / 2 - 0.8, y + 1), (x + w / 2 - 0.8, y + h - 1)], rgba(GOLD, 200), 0.45)
    emb(c, x, y + h * 0.42, w * 0.36, emblem)


def emb(c, x, y, s, kind):
    """Heraldic emblems (original): tower, flame, frost star, shield, sabers, bolt, flask, stone."""
    g = GOLD
    if kind == "tower":
        c.poly([(x - s * 0.55, y + s * 0.8), (x + s * 0.55, y + s * 0.8), (x + s * 0.45, y - s * 0.4),
                (x - s * 0.45, y - s * 0.4)], g)
        for k in (-0.45, 0.0, 0.45):
            c.poly([(x + s * k - 0.14 * s, y - s * 0.4), (x + s * k + 0.14 * s, y - s * 0.4),
                    (x + s * k + 0.14 * s, y - s * 0.75), (x + s * k - 0.14 * s, y - s * 0.75)], g)
    elif kind == "flame":
        c.poly([(x, y - s), (x + s * 0.55, y + s * 0.1), (x + s * 0.3, y + s * 0.75), (x - s * 0.3, y + s * 0.75),
                (x - s * 0.55, y + s * 0.1), (x - s * 0.1, y - s * 0.2)], rgb("#f2a541"))
        c.poly([(x, y - s * 0.3), (x + s * 0.25, y + s * 0.35), (x, y + s * 0.65), (x - s * 0.25, y + s * 0.35)],
               rgb("#ffe29a"))
    elif kind == "frost":
        for a in range(3):
            ang = a * math.pi / 3
            dx, dy = math.cos(ang) * s, math.sin(ang) * s
            c.line([(x - dx, y - dy), (x + dx, y + dy)], rgb("#dff3ff"), 0.6)
        c.ellipse(x, y, s * 0.22, s * 0.22, rgb("#dff3ff"))
    elif kind == "shield":
        c.poly([(x - s * 0.6, y - s * 0.7), (x + s * 0.6, y - s * 0.7), (x + s * 0.55, y + s * 0.1), (x, y + s * 0.85),
                (x - s * 0.55, y + s * 0.1)], g)
        c.line([(x, y - s * 0.55), (x, y + s * 0.55)], rgb("#6d6a70"), 0.5)
    elif kind == "sabers":
        for sg in (-1, 1):
            pts = [(x + sg * s * 0.7 * math.cos(t), y + s * 0.8 - t * s * 1.0) for t in np.linspace(0.2, 1.5, 6)]
            pts = [(x - sg * s * 0.6 + sg * i * s * 0.26, y + s * 0.7 - i * s * 0.32 - (i * i) * 0.02 * s)
                   for i in range(6)]
            c.line(pts, rgb("#e8e6e0"), 0.55)
    elif kind == "bolt":
        c.poly([(x + s * 0.2, y - s), (x - s * 0.45, y + s * 0.1), (x - s * 0.02, y + s * 0.1), (x - s * 0.25, y + s),
                (x + s * 0.5, y - s * 0.15), (x + s * 0.05, y - s * 0.15)], rgb("#d7ecff"))
    elif kind == "flask":
        c.poly([(x - s * 0.12, y - s * 0.9), (x + s * 0.12, y - s * 0.9), (x + s * 0.12, y - s * 0.35),
                (x + s * 0.55, y + s * 0.6), (x - s * 0.55, y + s * 0.6), (x - s * 0.12, y - s * 0.35)], rgb("#a6e27b"))
    elif kind == "stone":
        c.ellipse(x, y, s * 0.6, s * 0.55, rgb("#cfc8b8"))


def pennant(c, x, y, h, col):
    c.line([(x, y), (x, y - h)], DWOOD, 0.9)
    tex_poly(c, [(x + 0.4, y - h), (x + 9, y - h + 2.6), (x + 0.4, y - h + 5.2)], "cloth", col, 2, dark=0.5)


def rail(c, x0, x1, y, h, col=DWOOD):
    c.line([(x0, y - h), (x1, y - h)], shade(col, 1.15), 1.2)
    for x in np.linspace(x0, x1, 7):
        c.line([(x, y), (x, y - h)], col, 1.0)


def posts(c, xs, y0, y1, col=WOOD, w=3.2, seed=3):
    for i, x in enumerate(xs):
        tex_poly(c, [(x - w / 2, y0), (x + w / 2, y0), (x + w / 2 * 0.85, y1), (x - w / 2 * 0.85, y1)], "wood", col,
                 seed + i, dark=0.5, light=1.1, ew=0.35)


def brazier(c, x, y):
    c.line([(x, y + 12), (x, y)], IRON, 1.2)
    c.line([(x - 3, y + 12), (x, y + 6), (x + 3, y + 12)], IRON, 0.8)
    c.shaded_poly([(x - 4.2, y - 1), (x + 4.2, y - 1), (x + 2.8, y + 2.6), (x - 2.8, y + 2.6)], IRON, dark=0.4, light=1.4,
                  ew=0.3)
    glow(c, x, y - 3, 7, (255, 140, 50), 120)
    c.ellipse(x, y - 1.2, 3.2, 1.1, rgb("#ffcf6b"))


def ice_cluster(c, x, y, s, seed=1):
    r = random.Random(seed)
    for k in range(4):
        dx = r.uniform(-1.6, 1.6) * s
        hh = r.uniform(5, 10) * s
        ww = r.uniform(1.4, 2.4) * s
        lean = r.uniform(-0.35, 0.35)
        pts = [(x + dx - ww, y), (x + dx + ww, y), (x + dx + ww * 0.5 + lean * hh, y - hh * 0.8),
               (x + dx + lean * hh, y - hh), (x + dx - ww * 0.4 + lean * hh, y - hh * 0.7)]
        c.shaded_poly(pts, rgb("#a9dcf2"), dark=0.55, light=1.7, ew=0.35)
        c.line([(x + dx - ww * 0.3, y - 0.5), (x + dx + lean * hh, y - hh + 1)], rgba((255, 255, 255), 180), 0.35)
    glow(c, x, y - 5 * s, 9 * s, (150, 220, 255), 90)


def weathering(c, x0, x1, y0, y1, seed=1, col=(30, 26, 20), n=6):
    """Rain streaks and moss under ledges."""
    r = random.Random(seed)
    for _ in range(n):
        x = r.uniform(x0, x1)
        L = r.uniform(4, 12)
        c.line([(x, y0), (x + r.uniform(-0.5, 0.5), y0 + L)], rgba(col, 50), r.uniform(0.6, 1.4))
    for _ in range(n // 2):
        x = r.uniform(x0, x1)
        c.ellipse(x, y1 - 1, r.uniform(1.5, 3), 1.0, rgba((88, 110, 52), 110))


# ---------------------------------------------------------------- archer towers

def archer_tower(lv):
    c = tcanvas()
    ground_patch(c, 34, 14, seed=11 + lv)
    if lv == 0:
        plinth(c, 22, 5)
        posts(c, (-12, 12), -4, -50, shade(WOOD, 0.7), 3.0, 4)  # back posts
        c.line([(-15, -10), (15, -40)], shade(DWOOD, 0.8), 1.6)
        c.line([(15, -10), (-15, -40)], shade(DWOOD, 0.8), 1.6)
        posts(c, (-17, 17), -2, -48, WOOD, 3.6, 7)
        c.line([(-17, -24), (17, -24)], DWOOD, 1.4)
        cube(c, -24, 24, -44, 6, 10, "plank", WOOD, 5)
        rail(c, -24, 24, -50, 7)
        for x in (-22, 22):
            c.line([(x, -50), (x, -57)], DWOOD, 1.4)
        pennant(c, 22, -57, 10, BANNER)
        return done(c, -52)
    if lv == 1:
        plinth(c, 24, 6)
        drum(c, 0, -5, 19, 30, "stone", STONE, 4, "plank", WOOD)
        slit(c, -6, -14, 7)
        slit(c, 8, -16, 7)
        weathering(c, -16, 16, -34, -6, 2)
        posts(c, (-18, 18), -34, -88, WOOD, 3.0, 5)
        cube(c, -25, 25, -50, 6, 11, "plank", WOOD, 7)
        rail(c, -25, 25, -56, 6)
        hip_roof(c, -22, 22, -84, 16, ROOF_RED, 8)
        pennant(c, 0, -100, 11, BANNER)
        return done(c, -58)
    # lv 2: stone tower with machicolated parapet
    plinth(c, 28, 7)
    drum(c, 0, -6, 21, 54, "stone", STONE, 8)
    for x, y in ((-8, -20), (9, -38)):
        slit(c, x, y, 8)
    window(c, 0, -46, 6, 9)
    weathering(c, -18, 18, -58, -10, 3, n=8)
    for i in range(9):  # corbels
        x = -21 + i * 5.25
        c.shaded_poly([(x, -60), (x + 3, -60), (x + 2.4, -56), (x + 0.6, -56)], STONE_D, ew=0.25)
    drum(c, 0, -60, 25, 6, "stone", shade(STONE, 1.03), 9, "plank", WOOD)
    back_crenels(c, 0, -66, 25, STONE)
    crenels(c, 0, -66, 25, STONE, 7, 6)
    banner(c, 0, -54, 12, 22, BANNER)
    return done(c, -68)


def archer_evolved(branch):
    c = tcanvas()
    if branch == "fire":
        st, trim = SOOT, rgb("#7b3a26")
        ground_patch(c, 36, 15, (96, 70, 48), 21)
        plinth(c, 30, 8, rgb("#5f544c"))
        drum(c, 0, -7, 22, 58, "stone", st, 13)
        for i, y in enumerate((-20, -36, -52)):
            c.line([(-22, y), (22, y)], rgba(trim, 160), 1.2)
        window(c, -7, -26, 6, 9, col=(255, 140, 60))
        window(c, 8, -44, 6, 9, col=(255, 140, 60))
        weathering(c, -18, 18, -60, -10, 5, (20, 14, 10), 10)
        for i in range(9):
            x = -22 + i * 5.5
            c.shaded_poly([(x, -65), (x + 3.2, -65), (x + 2.6, -60), (x + 0.6, -60)], rgb("#4f453e"), ew=0.25)
        drum(c, 0, -65, 27, 7, "stone", shade(st, 1.05), 14, "plank", rgb("#6b4a33"))
        back_crenels(c, 0, -72, 27, st)
        crenels(c, 0, -72, 27, shade(st, 1.08), 7, 7)
        banner(c, 0, -58, 13, 24, RED_CLOTH, "flame")
        brazier(c, -31, -86)
        brazier(c, 31, -86)
        return done(c, -74, [(-31, -89, "flame"), (31, -89, "flame"), (-7, -30, "ember")])
    # frost
    st = FROST_ST
    ground_patch(c, 36, 15, (140, 150, 160), 23)
    plinth(c, 30, 8, rgb("#8e9aa8"))
    drum(c, 0, -7, 22, 58, "stone", st, 15)
    for y in (-24, -46):
        c.line([(-22, y), (22, y)], rgba(rgb("#7fb9de"), 150), 1.0)
    window(c, 0, -34, 7, 10, col=(140, 210, 255))
    for i in range(9):
        x = -22 + i * 5.5
        c.shaded_poly([(x, -65), (x + 3.2, -65), (x + 2.6, -60), (x + 0.6, -60)], rgb("#8796a5"), ew=0.25)
    drum(c, 0, -65, 27, 7, "stone", shade(st, 1.05), 16, "plank", rgb("#7d8ea0"))
    back_crenels(c, 0, -72, 27, st)
    crenels(c, 0, -72, 27, shade(st, 1.06), 7, 7)
    # icicles under the parapet
    for i in range(10):
        x = -24 + i * 5.3
        L = 3 + (i * 7 % 5)
        c.poly([(x - 1, -58), (x + 1, -58), (x, -58 + L)], rgba(rgb("#d9f2ff"), 230))
    banner(c, 0, -56, 13, 22, rgb("#2f6fa8"), "frost")
    ice_cluster(c, -27, -2, 1.3, 3)
    ice_cluster(c, 25, 0, 1.0, 5)
    ice_cluster(c, -22, -76, 0.7, 7)
    ice_cluster(c, 22, -76, 0.7, 9)
    return done(c, -74, [(-27, -10, "frost"), (25, -8, "frost"), (-22, -82, "frost"), (22, -82, "frost")])


def archer_figure(state, kind="base"):
    """Archer on a parapet, facing right. state: idle | nock | draw | loose."""
    c = Canvas(40, 40, (16, 33), out_scale=2 * 1.3, ss=4)
    c.soft = True
    tun = {"base": rgb("#3d5a3a"), "fire": rgb("#7a2a1f"), "frost": rgb("#2f5f8f")}[kind]
    hood = {"base": rgb("#4a3a2a"), "fire": rgb("#2c2420"), "frost": rgb("#d9e4ec")}[kind]
    skin = rgb("#d9a273")
    c.shaded_poly([(-4, 0), (4, 0), (3.8, -11), (-4.2, -11)], tun, dark=0.5)
    c.shaded_poly([(-4.4, -2), (4.4, -2), (4.4, -0.5), (-4.4, -0.5)], rgb("#5a3e26"), ew=0.2)
    # quiver
    c.shaded_poly([(-6.5, -4), (-3.8, -4.5), (-2.5, -13), (-5.2, -12.8)], rgb("#6b4a2b"), dark=0.5, ew=0.3)
    for k in range(3):
        c.line([(-4.6 + k * 0.8, -12.5), (-5.0 + k * 0.9, -15.5)], rgb("#e4dccb"), 0.35)
    from sprites_enemies import face
    face(c, (1.0, -14.9), 1.0, 2.9, skin, ear=False)
    c.shaded_poly([(-1.4, -11.4), (-1.0, -14.4), (-0.4, -16.4), (3.6, -16.6), (2.4, -18.4), (-0.6, -19.2), (-3.2, -17.4),
                   (-3.6, -14.0), (-3.4, -11.2)], hood, dark=0.42, light=1.35, ew=0.3)
    pull = {"idle": 0.0, "nock": 0.45, "draw": 1.0, "loose": 0.15}[state]
    if state == "idle":
        bow_c = (6.0, -6.5)
        ang = 0.5
    else:
        bow_c = (8.5, -10.0)
        ang = 0.0
    pts = [(bow_c[0] + 2.6 * math.cos(a + ang) - 0, bow_c[1] + 9.0 * math.sin(a) ) for a in np.linspace(-1.3, 1.3, 9)]
    if state == "idle":
        pts = [(bow_c[0] + 2.0 * math.cos(a) + 3.5 * math.sin(a) * 0.8, bow_c[1] + 8.0 * math.sin(a)) for a in
               np.linspace(-1.3, 1.3, 9)]
    c.line(pts, rgb("#5c3f26"), 1.0)
    sx = bow_c[0] - 1.0 - 6.0 * pull
    c.line([pts[0], (sx, bow_c[1]), pts[-1]], rgb("#e6dfcc"), 0.3)
    if state != "idle":
        limb(c, (1.6, -9.0), (bow_c[0] + 1.6, bow_c[1]), 2.0, shade(tun, 1.05))
        limb(c, (0.4, -8.6), (sx + 0.3, bow_c[1] + 0.2), 2.0, shade(tun, 0.85))
        c.shaded_ellipse(bow_c[0] + 1.6, bow_c[1], 1.0, 1.0, skin, ew=0.2)
    else:
        limb(c, (1.4, -9.0), (4.6, -4.0), 2.0, shade(tun, 1.0))
        c.shaded_ellipse(5.0, -3.6, 1.0, 1.0, skin, ew=0.2)
    if state in ("nock", "draw"):
        tip = (bow_c[0] + (7.5 if state == "draw" else 9.5), bow_c[1])
        c.line([(sx, bow_c[1]), tip], rgb("#b9ab8b"), 0.45)
        head = {"base": rgb("#9aa0a6"), "fire": rgb("#ffb347"), "frost": rgb("#bfe8ff")}[kind]
        c.poly([(tip[0] - 1.6, tip[1] - 1.0), (tip[0] + 1.2, tip[1]), (tip[0] - 1.6, tip[1] + 1.0)], head)
        if kind == "fire":
            glow(c, tip[0], tip[1] - 1, 4.5, (255, 140, 50), 200)
        elif kind == "frost":
            glow(c, tip[0], tip[1], 4.0, (150, 220, 255), 190)
    return c.result(), (16 * 2 * 1.3, 33 * 2 * 1.3)


# ---------------------------------------------------------------- barracks

def palisade(c, x0, x1, y, h, col, seed=1, step=5.6):
    r = random.Random(seed)
    x = x0
    i = 0
    while x <= x1:
        hh = h + r.uniform(-2, 2)
        tex_poly(c, [(x - 2.6, y), (x + 2.6, y), (x + 2.6, y - hh), (x, y - hh - 3), (x - 2.6, y - hh)], "wood",
                 shade(col, r.uniform(0.85, 1.05)), seed + i, dark=0.5, ew=0.35)
        x += step
        i += 1


def barracks_tower(lv):
    c = tcanvas()
    ground_patch(c, 42, 16, seed=31 + lv)
    if lv == 0:
        palisade(c, -34, 34, -8, 22, shade(WOOD, 0.85), 3)
        tex_poly(c, [(-22, 3), (22, 3), (7, -32), (-7, -32)], "cloth", rgb("#d8c9a2"), 4, dark=0.45, light=1.12)
        c.line([(0, -32), (-14, 3)], rgba(shade(rgb("#d8c9a2"), 0.6), 160), 0.6)
        c.shaded_poly([(-4.5, 3), (4.5, 3), (0, -19)], rgb("#2a211a"), edge=False)
        c.line([(0, -32), (0, -44)], DWOOD, 1.0)
        pennant(c, 0, -32, 13, BANNER)
        # weapon rack
        c.line([(18, 2), (30, 2)], DWOOD, 1.2)
        for k in range(3):
            c.line([(20 + k * 4, 2), (21 + k * 4, -16)], rgb("#6b5236"), 0.6)
            c.poly([(20.4 + k * 4, -16), (21.6 + k * 4, -16), (21 + k * 4, -19.5)], rgb("#b8bec4"))
        return done(c, 0)
    if lv == 1:
        palisade(c, -38, 38, -12, 24, shade(WOOD, 0.8), 5)
        cube(c, -28, 28, 2, 20, 0, "plank", WOOD, 3)
        c.line([(-28, -8), (28, -8)], DWOOD, 1.2)
        hip_roof(c, -28, 28, -17, 26, ROOF_BROWN, 4, "slate", 5)
        c.shaded_poly([(-5, 2), (5, 2), (5, -12), (0, -15), (-5, -12)], rgb("#2b2118"), edge=False)
        window(c, -16, -4, 5, 7)
        window(c, 16, -4, 5, 7)
        banner(c, 0, -14, 9, 13, BANNER)
        return done(c, 0)
    cube(c, -32, 24, 2, 26, 0, "stone", STONE, 5)
    hip_roof(c, -32, 24, -23, 26, ROOF_RED, 6, "slate", 5)
    drum(c, 26, 2, 11, 50, "stone", shade(STONE, 0.95), 7)
    cone_roof(c, 26, -48, 14, 24, ROOF_BLUE, 9)
    c.shaded_poly([(-14, 2), (-2, 2), (-2, -15), (-8, -20), (-14, -15)], rgb("#2b2118"), edge=False)
    c.line([(-14, -15), (-8, -20), (-2, -15)], shade(STONE, 1.2), 1.0)
    window(c, -24, -8, 5, 8)
    window(c, 10, -8, 5, 8)
    window(c, 26, -28, 5, 8)
    banner(c, -8, -24, 9, 15, BANNER)
    weathering(c, -30, 22, -22, -2, 7)
    return done(c, 0)


def barracks_evolved(branch):
    c = tcanvas()
    ground_patch(c, 46, 17, seed=41)
    if branch == "guard":
        st = rgb("#a39d95")
        for x in (-26, 26):
            cube(c, x - 12, x + 12, 2, 46, 8, "stone", st, 9 + x)
            for k in range(3):
                xx = x - 10 + k * 8
                c.shaded_poly([(xx, -52), (xx + 4.5, -52), (xx + 4.5, -58), (xx, -58)], shade(st, 1.06), ew=0.3)
            slit(c, x, -22, 9)
        cube(c, -14, 14, 2, 34, 6, "stone", shade(st, 0.95), 11)
        for k in range(4):
            xx = -13 + k * 7.5
            c.shaded_poly([(xx, -38), (xx + 4, -38), (xx + 4, -44), (xx, -44)], shade(st, 1.05), ew=0.3)
        # iron-bound gate
        c.shaded_poly([(-8, 2), (8, 2), (8, -16), (0, -22), (-8, -16)], rgb("#3a2a1c"), dark=0.6, light=1.1)
        for y in (-3, -9, -15):
            c.line([(-8, y), (8, y)], IRON, 0.9)
        for x in (-4, 4):
            c.line([(x, 2), (x, -18)], rgba(IRON, 200), 0.6)
        c.line([(-8, -16), (0, -22), (8, -16)], shade(st, 1.25), 1.2)
        banner(c, -26, -42, 10, 18, rgb("#4a5868"), "shield")
        banner(c, 26, -42, 10, 18, rgb("#4a5868"), "shield")
        for x in (-38, 38):  # shields hung on the walls
            c.shaded_ellipse(x * 0.92, -14, 3.2, 3.8, rgb("#6b7684"), dark=0.4, light=1.4, ew=0.35)
            c.ellipse(x * 0.92, -14, 1.0, 1.1, GOLD)
        pennant(c, 0, -44, 14, rgb("#4a5868"))
        return done(c, 0)
    # blade: training hall
    cube(c, -34, 20, 2, 18, 0, "stone", STONE, 21)
    cube(c, -34, 20, -16, 14, 0, "plank", shade(WOOD, 0.9), 22)
    for x in (-34, -16, 2, 20):
        c.line([(x, -16), (x, -30)], DWOOD, 1.3)
    hip_roof(c, -34, 20, -30, 24, rgb("#6e2a22"), 23, "slate", 5)
    c.shaded_poly([(-20, 2), (-8, 2), (-8, -12), (-14, -16), (-20, -12)], rgb("#2b2118"), edge=False)
    window(c, 6, -6, 5, 7)
    banner(c, -28, -28, 9, 16, RED_CLOTH, "sabers")
    banner(c, 12, -28, 9, 16, RED_CLOTH, "sabers")
    # sabre rack and straw dummy
    c.line([(24, 2), (40, 2)], DWOOD, 1.3)
    c.line([(24, -10), (40, -10)], DWOOD, 1.0)
    for k in range(4):
        x = 26 + k * 4
        c.line([(x, 1), (x + 1.2, -16), (x + 2.8, -20)], rgb("#d8dade"), 0.6)
        c.line([(x - 0.8, -2), (x + 0.8, -2)], GOLD, 0.6)
    c.line([(-42, 2), (-42, -22)], DWOOD, 1.2)
    c.line([(-48, -14), (-36, -14)], DWOOD, 1.0)
    c.shaded_ellipse(-42, -12, 4.0, 6.5, rgb("#c9a75a"), dark=0.5, ew=0.35)
    c.shaded_ellipse(-42, -21, 2.8, 2.8, rgb("#c9a75a"), dark=0.5, ew=0.3)
    return done(c, 0)


# ---------------------------------------------------------------- mage towers

def mage_tower(lv):
    c = tcanvas()
    ground_patch(c, 32, 13, (98, 86, 92), 51 + lv)
    plinth(c, 24, 6, rgb("#6c6878"))
    if lv == 0:
        drum(c, 0, -5, 17, 36, "stone", BASALT, 3)
        window(c, 0, -18, 5, 8, col=(190, 150, 255))
        back_crenels(c, 0, -41, 17, BASALT, 5)
        crenels(c, 0, -41, 17, shade(BASALT, 1.15), 6, 5)
        c.shaded_poly([(-3, -42), (3, -42), (2, -46), (-2, -46)], IRON, ew=0.3)
        return done(c, -46, [(0, -50, "orb")])
    if lv == 1:
        drum(c, 0, -5, 18, 50, "stone", BASALT, 3)
        for y in (-18, -38):
            c.line([(-18, y), (18, y)], rgba((180, 140, 255), 120), 0.8)
        window(c, -6, -24, 5, 8, col=(190, 150, 255))
        window(c, 7, -40, 5, 8, col=(190, 150, 255))
        cone_roof(c, 0, -54, 23, 36, rgb("#4e3a86"), 4)
        return done(c, -62, [(0, -46, "orb_small")])
    drum(c, 0, -5, 19, 62, "stone", BASALT, 3)
    for y in (-20, -44):
        c.line([(-19, y), (19, y)], rgba((180, 140, 255), 140), 0.9)
    window(c, 0, -30, 6, 10, col=(190, 150, 255))
    for i in range(9):
        x = -19 + i * 4.75
        c.shaded_poly([(x, -67), (x + 2.8, -67), (x + 2.2, -63), (x + 0.6, -63)], rgb("#4a465e"), ew=0.25)
    drum(c, 0, -67, 22, 5, "stone", shade(BASALT, 1.1), 5, "stone", rgb("#6d6788"))
    for x in (-15, 15):
        c.shaded_poly([(x - 2.2, -70), (x + 2.2, -70), (x + 1.5, -82), (x - 1.5, -82)], shade(BASALT, 1.2), ew=0.3)
    return done(c, -76, [(0, -84, "crystal")])


def mage_evolved(branch):
    c = tcanvas()
    if branch == "storm":
        ground_patch(c, 34, 14, (92, 90, 98), 61)
        plinth(c, 26, 7, rgb("#5d6370"))
        drum(c, 0, -6, 20, 64, "stone", STORM_ST, 31)
        for y in (-16, -34, -52):
            c.line([(-20, y), (20, y)], COPPER, 1.2)
            for x in (-14, 0, 14):
                c.ellipse(x, y, 0.7, 0.7, shade(COPPER, 1.4))
        window(c, -6, -24, 5, 9, col=(150, 205, 255))
        window(c, 7, -44, 5, 9, col=(150, 205, 255))
        drum(c, 0, -70, 23, 5, "stone", shade(STORM_ST, 1.15), 32, "stone", rgb("#596273"))
        tips = []
        for x, h in ((-14, 26), (0, 36), (14, 26)):
            c.line([(x, -72), (x, -72 - h)], shade(COPPER, 0.9), 1.5)
            for k in range(3):
                yy = -76 - k * h / 4
                c.line([(x - 2.2, yy), (x + 2.2, yy)], COPPER, 0.8)
            c.shaded_ellipse(x, -72 - h, 2.2, 2.2, rgb("#d9e8f2"), dark=0.5, light=1.5, ew=0.3)
            glow(c, x, -72 - h, 6, (160, 210, 255), 140)
            tips.append((x, -72 - h, "arc"))
        return done(c, -80, tips)
    ground_patch(c, 36, 15, (88, 92, 70), 63)
    plinth(c, 28, 7, rgb("#6a6a5a"))
    drum(c, 0, -6, 24, 40, "stone", rgb("#7d7768"), 33)
    window(c, -9, -20, 6, 9, col=(150, 240, 120))
    window(c, 10, -22, 6, 9, col=(150, 240, 120))
    # dome roof of weathered copper
    pts = [(math.cos(a) * 26, -46 + math.sin(a) * 9) for a in np.linspace(0, math.pi, 12)]
    pts = [(-26, -46)] + [(math.cos(a) * 26, -46 - math.sin(a) * 18) for a in np.linspace(math.pi, 0, 16)] + [(26, -46)] + \
        [(math.cos(a) * 26, -46 + math.sin(a) * 8) for a in np.linspace(0, math.pi, 12)]
    tex_poly(c, pts, "slate", VERD, 34, dark=0.45, light=1.25)
    for k in range(5):
        a = math.pi * (k + 1) / 6
        c.line([(math.cos(a) * 26, -46 + math.sin(a) * 8), (math.cos(a) * 6, -62)], rgba(shade(VERD, 0.6), 150), 0.6)
    # cauldron on top
    c.line([(-10, -62), (-7, -72)], IRON, 1.0)
    c.line([(10, -62), (7, -72)], IRON, 1.0)
    c.shaded_ellipse(0, -72, 11, 7, rgb("#33322f"), dark=0.4, light=1.5, ew=0.5)
    c.ellipse(0, -76, 9.5, 2.6, rgb("#7fd04f"))
    c.ellipse(-2, -76.5, 5, 1.2, rgb("#c6f28f"))
    glow(c, 0, -78, 14, (140, 230, 90), 130)
    # vials on the parapet
    for x, col in ((-22, (120, 220, 90)), (20, (200, 120, 240)), (24, (120, 220, 90))):
        c.shaded_poly([(x - 1.6, -44), (x + 1.6, -44), (x + 1.2, -50), (x - 1.2, -50)], rgb("#d9e8d0"), ew=0.3)
        c.poly([(x - 1.4, -44.4), (x + 1.4, -44.4), (x + 1.2, -47), (x - 1.2, -47)], rgba(col, 230))
    return done(c, -76, [(0, -78, "bubble"), (-5, -80, "gas")])


# ---------------------------------------------------------------- catapults

def _sling_engine(c, base_y, s, fired, arm_col, load):
    tex_poly(c, [(-25 * s, base_y), (23 * s, base_y), (23 * s, base_y - 5), (-25 * s, base_y - 5)], "wood", WOOD, 2)
    for x in (-21 * s, 19 * s):
        c.shaded_ellipse(x, base_y + 1, 4.8 * s, 4.8 * s, DWOOD, dark=0.5)
        c.ellipse(x, base_y + 1, 1.4, 1.4, IRON)
        c.ellipse(x, base_y + 1, 4.8 * s, 4.8 * s, None, edge=IRON, ew=0.6)
    tex_poly(c, [(2 * s, base_y - 5), (7 * s, base_y - 5), (6 * s, base_y - 27 * s), (3 * s, base_y - 27 * s)],
             "wood", WOOD, 4)
    tex_poly(c, [(-6 * s, base_y - 5), (-2 * s, base_y - 5), (3 * s, base_y - 25 * s), (1 * s, base_y - 25 * s)],
             "wood", shade(WOOD, 0.8), 5)
    c.line([(-2 * s, base_y - 27 * s), (10 * s, base_y - 27 * s)], DWOOD, 2.6 * s)
    pivot = (8 * s, base_y - 6)
    tip = (pivot[0] + 6 * s, pivot[1] - 38 * s) if fired else (pivot[0] - 34 * s, pivot[1] - 6 * s)
    c.line([pivot, tip], arm_col, 2.6 * s)
    c.shaded_ellipse(tip[0], tip[1], 4.4 * s, 2.7 * s, DWOOD, dark=0.5)
    if not fired:
        load(tip[0], tip[1] - 2.5 * s)
    c.line([(-3 * s, base_y - 4), (4 * s, base_y - 22 * s)], rgb("#9b8a66"), 0.6)


def _load_stone(x, y, c, r=3.4, col=rgb("#8a857c")):
    c.shaded_ellipse(x, y, r, r * 0.92, col, dark=0.4, light=1.3)


def _cluster(draw_one, x, y, n, r):
    """n projectiles heaped in one sling/bucket: what is loaded is what flies."""
    offs = {1: [(0, 0)], 2: [(-0.75, 0.1), (0.75, 0.1)],
            3: [(-0.85, 0.25), (0.85, 0.25), (0, -0.75)]}[n]
    for ox, oy in offs:
        draw_one(x + ox * r, y + oy * r)


def _trebuchet(c, fired, wood, counter, sling_load, base_col=STONE_D, iron=False):
    cube(c, -36, 36, 2, 10, 12, "stone", base_col, 3, "stone", shade(STONE, 0.95))
    base_y = -18
    tex_poly(c, [(-30, base_y), (30, base_y), (30, base_y - 5), (-30, base_y - 5)], "wood", wood, 2)
    for x0, x1 in ((-15, -2), (15, 2)):
        tex_poly(c, [(x0 - 2.2, base_y - 4), (x0 + 2.2, base_y - 4), (x1 + 1.6, base_y - 50), (x1 - 1.6, base_y - 50)],
                 "wood", wood if x0 > 0 else shade(wood, 0.8), 4)
        if iron:
            for k in (0.3, 0.6):
                yy = base_y - 4 - 46 * k
                xx = x0 + (x1 - x0) * k
                c.line([(xx - 2.5, yy), (xx + 2.5, yy)], IRON, 0.9)
    pv = (0, base_y - 49)
    if fired:
        long_end, short_end = (pv[0] + 24, pv[1] - 36), (pv[0] - 10, pv[1] + 14)
    else:
        long_end, short_end = (pv[0] - 36, pv[1] + 32), (pv[0] + 13, pv[1] - 11)
    c.line([short_end, long_end], shade(wood, 1.12), 3.4)
    if iron:
        c.line([(pv[0] + (long_end[0] - pv[0]) * 0.3, pv[1] + (long_end[1] - pv[1]) * 0.3),
                (pv[0] + (long_end[0] - pv[0]) * 0.36, pv[1] + (long_end[1] - pv[1]) * 0.36)], IRON, 3.8)
    counter(short_end)
    c.ellipse(pv[0], pv[1], 2.2, 2.2, IRON)
    if not fired:
        c.line([long_end, (long_end[0] + 9, base_y - 2)], rgb("#9b8a66"), 0.6)
        sling_load(long_end[0] + 9, base_y - 5)
    else:
        c.line([long_end, (long_end[0] + 7, long_end[1] - 7)], rgb("#9b8a66"), 0.6)


SHOTS = [1, 2, 3]   # must match data/defs.json towers.catapult.shots


def catapult_tower(lv, fired):
    c = tcanvas()
    ground_patch(c, 42, 16, seed=71 + lv)
    if lv < 2:
        if lv == 0:
            base_y, s = -4, 1.0
        else:
            cube(c, -34, 34, 2, 8, 11, "stone", STONE_D, 3, "plank", WOOD)
            base_y, s = -17, 1.15
        n = SHOTS[lv]
        rr = 3.4 if n == 1 else 2.9
        _sling_engine(c, base_y, s, fired, shade(WOOD, 1.1),
                      lambda x, y: _cluster(lambda a, b: _load_stone(a, b, c, rr), x, y - (rr * 0.4 if n > 1 else 0), n, rr))
        if lv == 1:
            for k in range(3):
                _load_stone(26 + k * 4.5 - (k == 2) * 2.2, -5 - (k == 2) * 4, c, 2.8)
        return done(c, 0)

    def counter(p):
        tex_poly(c, [(p[0] - 7, p[1] + 1), (p[0] + 7, p[1] + 1), (p[0] + 6, p[1] + 13), (p[0] - 6, p[1] + 13)],
                 "plank", DWOOD, 6)
    _trebuchet(c, fired, WOOD, counter,
               lambda x, y: _cluster(lambda a, b: _load_stone(a, b, c, 3.0), x, y - 1.2, SHOTS[2], 3.0))
    return done(c, 0)


def catapult_evolved(branch, fired):
    c = tcanvas()
    ground_patch(c, 46, 17, (100, 78, 52) if branch == "naphtha" else (112, 92, 66), 81)
    if branch == "naphtha":
        def counter(p):
            tex_poly(c, [(p[0] - 7.5, p[1] + 1), (p[0] + 7.5, p[1] + 1), (p[0] + 6.5, p[1] + 13), (p[0] - 6.5, p[1] + 13)],
                     "plank", rgb("#3e2a1c"), 6)
            c.line([(p[0] - 7, p[1] + 6), (p[0] + 7, p[1] + 6)], IRON, 1.0)

        def one_pot(x, y):
            c.shaded_ellipse(x, y, 3.3, 3.1, rgb("#2b2522"), dark=0.4, light=1.6, ew=0.35)
            c.ellipse(x, y - 2.8, 1.7, 0.7, rgb("#ffb347"))

        def pot(x, y):
            glow(c, x, y - 4, 9, (255, 140, 50), 160)
            _cluster(one_pot, x, y - 1.5, SHOTS[2], 3.3)
        _trebuchet(c, fired, rgb("#6e4a2c"), counter, pot, rgb("#6f6458"), iron=True)
        for k, (x, y) in enumerate(((-40, 0), (-33, 3), (36, 2))):
            c.shaded_ellipse(x, y - 5, 4.0, 5.5, rgb("#5b3a22"), dark=0.45, ew=0.35)
            c.line([(x - 4, y - 7), (x + 4, y - 7)], IRON, 0.7)
            c.line([(x - 4, y - 3), (x + 4, y - 3)], IRON, 0.7)
            c.ellipse(x, y - 10.4, 3.2, 1.0, rgb("#1a1410"))
        return done(c, 0, [(-40, -13, "smoke"), (36, -11, "flame_small")])

    def counter(p):
        tex_poly(c, [(p[0] - 9, p[1] + 1), (p[0] + 9, p[1] + 1), (p[0] + 8, p[1] + 16), (p[0] - 8, p[1] + 16)],
                 "plank", rgb("#4a3424"), 6)
        for k in range(4):
            c.shaded_ellipse(p[0] - 5 + k * 3.5, p[1] + 2, 2.2, 1.8, rgb("#8a857c"), dark=0.4, ew=0.25)
        for y in (4, 10):
            c.line([(p[0] - 9, p[1] + y), (p[0] + 9, p[1] + y)], IRON, 1.0)
    _trebuchet(c, fired, rgb("#7a5634"), counter,
               lambda x, y: _cluster(lambda a, b: _load_stone(a, b, c, 4.2, rgb("#77726a")), x, y - 3.0, SHOTS[2], 4.2),
               rgb("#7d7468"), iron=True)
    for k in range(4):
        _load_stone(-42 + k * 5 - (k == 3) * 7.5, -2 - (k == 3) * 6, c, 4.4, rgb("#7d786f"))
    return done(c, 0)


def scaffold():
    """Construction frame shown while a tower is being built or upgraded."""
    c = tcanvas()
    ground_patch(c, 34, 14, seed=91)
    plinth(c, 24, 5)
    for x in (-20, 20):
        c.line([(x, 0), (x, -58)], shade(WOOD, 0.85), 2.0)
    for x in (-8, 8):
        c.line([(x, -2), (x, -62)], WOOD, 2.0)
    for y in (-16, -34, -52):
        cube(c, -24, 24, y, 2.5, 4, "plank", WOOD, int(-y))
    c.line([(-20, -4), (20, -32)], DWOOD, 1.2)
    c.line([(20, -20), (-20, -48)], DWOOD, 1.2)
    c.line([(12, -62), (12, -72), (24, -72)], DWOOD, 1.2)   # hoist
    c.line([(24, -72), (24, -56)], rgb("#c9b98f"), 0.5)
    c.shaded_poly([(21, -56), (27, -56), (27, -51), (21, -51)], STONE, ew=0.3)
    return done(c, 0)


def all_towers():
    out = {}
    for lv in range(3):
        out["t_archer_%d" % lv] = archer_tower(lv)
        out["t_barracks_%d" % lv] = barracks_tower(lv)
        out["t_mage_%d" % lv] = mage_tower(lv)
        for f in (0, 1):
            out["t_catapult_%d_%d" % (lv, f)] = catapult_tower(lv, f == 1)
    for b in ("fire", "frost"):
        out["t_archer_" + b] = archer_evolved(b)
    for b in ("guard", "blade"):
        out["t_barracks_" + b] = barracks_evolved(b)
    for b in ("storm", "venom"):
        out["t_mage_" + b] = mage_evolved(b)
    for b in ("naphtha", "crusher"):
        for f in (0, 1):
            out["t_catapult_%s_%d" % (b, f)] = catapult_evolved(b, f == 1)
    for kind in ("base", "fire", "frost"):
        for st in ("idle", "nock", "draw", "loose"):
            out["archer_%s_%s" % (kind, st)] = archer_figure(st, kind)
    out["scaffold"] = scaffold()
    return out


if __name__ == "__main__":
    import sys
    names = sys.argv[1:]
    items = all_towers()
    keys = [k for k in items if not names or any(n in k for n in names)]
    ims = [items[k][0] for k in keys]
    W = sum(i.size[0] for i in ims) + 10 * len(ims)
    H = max(i.size[1] for i in ims)
    sheet = Image.new("RGBA", (W, H), (96, 128, 70, 255))
    x = 0
    for im in ims:
        sheet.alpha_composite(im, (x, H - im.size[1]))
        x += im.size[0] + 10
    sheet.save("/tmp/claude-0/s/741343705038/scratchpad/towers.png")
    print(keys)
