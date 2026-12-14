"""Towers, build spot, projectiles, effects and UI icons."""
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from art_lib import Canvas, rgb, shade, rgba, tex_poly, glow, limb, mix
import sprites_units as su

STONE = rgb("#bdb4a4")
DSTONE = rgb("#8e8577")
BASALT = rgb("#6b6390")
WOOD = rgb("#a46a38")
DWOOD = rgb("#6e4425")
THATCH = rgb("#d7a94f")
SLATE = rgb("#3f66b0")
CLOTH = rgb("#eadbb4")
BANNER = rgb("#2a5cb4")
GOLD = rgb("#efc252")
MAGIC = (170, 120, 255)
RED_ROOF = rgb("#c0452f")
TK = 1.22   # towers drawn 22% larger


def tower_canvas():
    return Canvas(110, 140, (55, 118), out_scale=2 * TK, ss=4)


def contact_shadow(c, rx=34, ry=11):
    size = (int(rx * 2.6 * c.k), int(ry * 3.2 * c.k))
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    ImageDraw.Draw(im).ellipse([size[0] * 0.12, size[1] * 0.2, size[0] * 0.88, size[1] * 0.8], fill=(0, 0, 0, 120))
    im = im.filter(ImageFilter.GaussianBlur(3 * c.k))
    px, py = c.P(3, 2)
    if getattr(c, "under", None) is None:
        c.under = Image.new("RGBA", c.img.size, (0, 0, 0, 0))
    c.under.alpha_composite(im, (int(px - size[0] / 2), int(py - size[1] / 2)))
    base_plot(c, rx * 0.95, ry * 1.1)


def base_plot(c, rx, ry):
    """Round cobbled foundation every tower stands on."""
    n = 30
    pts = [(math.cos(a) * rx, 1 + math.sin(a) * ry) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
    tex_poly(c, pts, "stone", rgb("#a59a88"), 11, dark=0.7, light=1.15, ew=0.5)
    inner = [(math.cos(a) * rx * 0.78, math.sin(a) * ry * 0.7) for a in np.linspace(0, 2 * math.pi, n, endpoint=False)]
    c.shaded_poly(inner, rgb("#b0916a"), edge=False, dark=0.8, light=1.1)


def box(c, x0, x1, y_base, h, depth, front_kind, top_kind, front_col, top_col, seed=1):
    """Frontal 3/4 box: front face and top face."""
    tex_poly(c, [(x0, y_base), (x1, y_base), (x1, y_base - h), (x0, y_base - h)], front_kind, front_col, seed,
             dark=0.55, light=1.05)
    if depth > 0:
        tex_poly(c, [(x0, y_base - h), (x1, y_base - h), (x1, y_base - h - depth), (x0, y_base - h - depth)],
                 top_kind, top_col, seed + 1, dark=0.75, light=1.25)


def cylinder(c, cx, y_base, r, h, kind, col, seed=1, top=True, top_col=None):
    ry = r * 0.42
    pts = [(cx - r, y_base - h)]
    n = 16
    for i in range(n + 1):
        a = math.pi - i * math.pi / n
        pts.append((cx + math.cos(a) * r, y_base + math.sin(a) * ry))
    pts.append((cx + r, y_base - h))
    # vertical light: stronger left-right falloff for roundness
    tex_poly(c, pts, kind, col, seed, dark=0.42, light=1.15)
    if top:
        c.shaded_ellipse(cx, y_base - h, r, ry, top_col or shade(col, 1.08), dark=0.7, light=1.2)


def crenels(c, cx, y, r, col, n=7, h=4.5):
    ry = r * 0.42
    for i in range(n):
        a = math.pi - (i + 0.5) * math.pi / n
        x = cx + math.cos(a) * r * 0.98
        yy = y + math.sin(a) * ry
        w = r * 0.24
        c.shaded_poly([(x - w / 2, yy), (x + w / 2, yy), (x + w / 2, yy - h), (x - w / 2, yy - h)], col,
                      dark=0.5, light=1.2, ew=0.3)


def plank_rail(c, x0, x1, y, h, col):
    c.line([(x0, y - h), (x1, y - h)], shade(col, 1.1), 1.4)
    for x in np.linspace(x0, x1, 6):
        c.line([(x, y), (x, y - h)], col, 1.3)


def banner(c, x, y, w, h, col, emblem=GOLD):
    c.line([(x - w / 2 - 1, y), (x + w / 2 + 1, y)], DWOOD, 1.2)
    pts = [(x - w / 2, y), (x + w / 2, y), (x + w / 2, y + h), (x, y + h * 0.82), (x - w / 2, y + h)]
    tex_poly(c, pts, "cloth", col, 3, dark=0.5)
    c.ellipse(x, y + h * 0.38, w * 0.22, w * 0.22, emblem)
    c.line([(x, y + h * 0.15), (x, y + h * 0.62)], emblem, 0.8)


# ---------------------------------------------------------------- towers

def archer_tower(lv):
    c = tower_canvas()
    contact_shadow(c)
    if lv == 0:
        # timber watchtower
        for x in (-13, 13):
            c.line([(x, -6), (x * 0.85, -44)], shade(DWOOD, 0.7), 3.0)
        tex_poly(c, [(-24, 0), (24, 0), (22, -6), (-22, -6)], "stone", DSTONE, 2)
        for x in (-17, 17):
            tex_poly(c, [(x - 2, -2), (x + 2, -2), (x * 0.9 + 1.6, -44), (x * 0.9 - 1.6, -44)], "wood", WOOD, 3)
        c.line([(-16, -8), (15, -36)], DWOOD, 1.6)
        c.line([(16, -8), (-15, -36)], DWOOD, 1.6)
        box(c, -22, 22, -40, 6, 11, "plank", "plank", WOOD, shade(WOOD, 1.1), 5)
        plank_rail(c, -22, 22, -46, 7, DWOOD)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), -51
    if lv == 1:
        tex_poly(c, [(-24, 0), (24, 0), (22, -6), (-22, -6)], "stone", DSTONE, 2)
        cylinder(c, 0, -4, 19, 46, "stone", STONE, 4, top_col=shade(STONE, 0.9))
        for y in (-16, -32):
            c.shaded_poly([(-2, y), (2, y), (2, y - 6), (-2, y - 6)], rgb("#1b1815"), edge=False)
        box(c, -23, 23, -48, 6, 10, "plank", "plank", WOOD, shade(WOOD, 1.1), 7)
        plank_rail(c, -23, 23, -54, 6, DWOOD)
        for x in (-21, 21):
            c.line([(x, -54), (x, -66)], DWOOD, 1.6)
        tex_poly(c, [(-27, -64), (27, -64), (16, -76), (-16, -76)], "slate", RED_ROOF, 8, dark=0.55, light=1.2)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), -58
    # lv 2: tall square keep with crenels and banner
    tex_poly(c, [(-27, 0), (27, 0), (25, -6), (-25, -6)], "stone", DSTONE, 2)
    box(c, -21, 21, -4, 58, 0, "stone", "stone", STONE, STONE, 8)
    box(c, -24, 24, -60, 5, 12, "stone", "stone", shade(STONE, 1.05), shade(STONE, 0.8), 9)
    for i in range(5):
        x = -24 + i * 11
        c.shaded_poly([(x, -65), (x + 5.5, -65), (x + 5.5, -71), (x, -71)], shade(STONE, 1.05), ew=0.3)
    banner(c, 0, -52, 13, 26, BANNER)
    for y in (-18,):
        for x in (-11, 11):
            c.shaded_poly([(x - 1.5, y), (x + 1.5, y), (x + 1.5, y - 7), (x - 1.5, y - 7)], rgb("#1b1815"), edge=False)
    return c.result(), (55 * 2 * TK, 118 * 2 * TK), -70


def barracks_tower(lv):
    c = tower_canvas()
    contact_shadow(c, 38, 13)
    if lv == 0:
        # palisade behind, tent in front
        for i in range(11):
            x = -30 + i * 6
            h = 22 + (i % 2) * 2
            tex_poly(c, [(x - 2.6, -6), (x + 2.6, -6), (x + 2.6, -6 - h), (x, -9 - h), (x - 2.6, -6 - h)], "wood",
                     shade(WOOD, 0.9), i)
        c.shaded_poly([(-20, 2), (20, 2), (6, -30), (-6, -30)], CLOTH, dark=0.5, light=1.1)
        c.shaded_poly([(-4, 2), (4, 2), (0, -20)], rgb("#2a221b"), edge=False)
        c.line([(-6, -30), (6, -30)], DWOOD, 1.5)
        c.line([(0, -30), (0, -40)], DWOOD, 1.0)
        c.poly([(0, -40), (9, -37), (0, -34)], BANNER)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), 0
    if lv == 1:
        for i in range(12):
            x = -34 + i * 6.2
            tex_poly(c, [(x - 2.6, -4), (x + 2.6, -4), (x + 2.6, -28), (x, -31), (x - 2.6, -28)], "wood",
                     shade(WOOD, 0.85), i)
        box(c, -26, 26, 0, 20, 0, "plank", "plank", WOOD, WOOD, 3)
        tex_poly(c, [(-30, -18), (30, -18), (24, -46), (-24, -46)], "thatch", THATCH, 4, dark=0.55, light=1.15)
        c.line([(-24, -46), (24, -46)], shade(THATCH, 0.6), 1.5)
        c.shaded_poly([(-5, 0), (5, 0), (5, -13), (-5, -13)], rgb("#2b2118"), edge=False)
        banner(c, 18, -16, 8, 14, BANNER)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), 0
    box(c, -30, 26, 0, 24, 0, "stone", "stone", STONE, STONE, 5)
    tex_poly(c, [(-33, -22), (29, -22), (23, -48), (-27, -48)], "slate", RED_ROOF, 6, dark=0.55, light=1.2)
    c.line([(-27, -48), (23, -48)], shade(RED_ROOF, 0.6), 1.5)
    cylinder(c, 26, 0, 10, 46, "stone", shade(STONE, 0.95), 7, top_col=shade(STONE, 0.85))
    crenels(c, 26, -46, 10, shade(STONE, 1.05), 5, 4)
    c.line([(26, -50), (26, -66)], DWOOD, 1.0)
    c.poly([(26, -66), (38, -62), (26, -58)], BANNER)
    c.shaded_poly([(-12, 0), (-2, 0), (-2, -16), (-7, -19), (-12, -16)], rgb("#2b2118"), edge=False)
    banner(c, -22, -20, 9, 16, BANNER)
    return c.result(), (55 * 2 * TK, 118 * 2 * TK), 0


def mage_tower(lv):
    c = tower_canvas()
    contact_shadow(c, 30, 11)
    tex_poly(c, [(-24, 0), (24, 0), (22, -6), (-22, -6)], "stone", DSTONE, 2)
    if lv == 0:
        cylinder(c, 0, -4, 17, 34, "stone", BASALT, 3, top_col=shade(BASALT, 0.8))
        crenels(c, 0, -38, 17, shade(BASALT, 1.15), 6, 5)
        glow(c, 0, -40, 14, MAGIC, 170)
        c.ellipse(0, -40, 7, 2.8, None, edge=(200, 190, 255, 230), ew=0.8)
        for x in (-8, 8):
            c.shaded_poly([(x - 1.2, -14), (x + 1.2, -14), (x + 1.2, -22), (x - 1.2, -22)], rgb("#7b6cd0"),
                          edge=False)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), -40
    if lv == 1:
        cylinder(c, 0, -4, 17, 48, "stone", BASALT, 3, top_col=shade(BASALT, 0.8))
        tex_poly(c, [(-21, -50), (21, -50), (0, -84)], "slate", rgb("#5a3f9a"), 4, dark=0.5, light=1.2)
        glow(c, 0, -30, 10, MAGIC, 150)
        c.shaded_poly([(-3, -26), (3, -26), (3, -36), (0, -39), (-3, -36)], rgb("#c9c0ff"), edge=False)
        for x in (-10, 10):
            c.shaded_poly([(x - 1, -12), (x + 1, -12), (x + 1, -18), (x - 1, -18)], rgb("#7b6cd0"), edge=False)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), -60
    cylinder(c, 0, -4, 18, 60, "stone", BASALT, 3, top_col=shade(BASALT, 0.75))
    for x in (-15, -5, 5, 15):
        y0 = -64 + abs(x) * 0.15
        c.shaded_poly([(x - 2.2, y0 + 3), (x + 2.2, y0 + 3), (x + 1.6, y0 - 9), (x - 1.6, y0 - 9)],
                      shade(BASALT, 1.15), ew=0.3)
    glow(c, 0, -36, 10, MAGIC, 150)
    c.shaded_poly([(-3, -32), (3, -32), (3, -42), (0, -45), (-3, -42)], rgb("#c9c0ff"), edge=False)
    for y in (-16,):
        for x in (-10, 10):
            c.shaded_poly([(x - 1, y), (x + 1, y), (x + 1, y - 6), (x - 1, y - 6)], rgb("#7b6cd0"), edge=False)
    return c.result(), (55 * 2 * TK, 118 * 2 * TK), -84


def crystal():
    c = Canvas(30, 40, (15, 30), out_scale=2, ss=4)
    glow(c, 0, -12, 13, MAGIC, 160)
    c.shaded_poly([(0, -26), (5, -14), (0, 0), (-5, -14)], rgb("#a99cff"), dark=0.45, light=1.6, ew=0.3)
    c.line([(0, -26), (0, 0)], rgb("#ebe6ff"), 0.4)
    return c.result(), (15 * 2, 30 * 2)


def catapult_tower(lv, fired):
    c = tower_canvas()
    contact_shadow(c, 36, 12)
    if lv < 2:
        if lv == 0:
            c.shaded_ellipse(0, -2, 32, 9, rgb("#5a4a35"), dark=0.6, light=1.1)
            base_y = -6
        else:
            box(c, -32, 32, 0, 8, 10, "stone", "plank", DSTONE, WOOD, 3)
            base_y = -12
        s = 1.0 if lv == 0 else 1.15
        # frame
        tex_poly(c, [(-24 * s, base_y), (22 * s, base_y), (22 * s, base_y - 5), (-24 * s, base_y - 5)], "wood", WOOD, 2)
        for x in (-20 * s, 18 * s):
            c.shaded_ellipse(x, base_y + 1, 4.5 * s, 4.5 * s, DWOOD, dark=0.5)
            c.ellipse(x, base_y + 1, 1.3, 1.3, rgb("#3a3a3a"))
        tex_poly(c, [(2 * s, base_y - 5), (7 * s, base_y - 5), (6 * s, base_y - 26 * s), (3 * s, base_y - 26 * s)],
                 "wood", WOOD, 4)
        tex_poly(c, [(-6 * s, base_y - 5), (-2 * s, base_y - 5), (3 * s, base_y - 24 * s), (1 * s, base_y - 24 * s)],
                 "wood", shade(WOOD, 0.8), 5)
        c.line([(-2 * s, base_y - 26 * s), (10 * s, base_y - 26 * s)], DWOOD, 2.6 * s)
        pivot = (-14 * s, base_y - 6)
        if fired:
            tip = (pivot[0] + 28 * s, pivot[1] - 30 * s)
        else:
            tip = (pivot[0] - 2 * s, pivot[1] - 4 * s)
            pivot, tip = (pivot[0] + 22 * s, pivot[1]), tip
            tip = (pivot[0] - 34 * s, pivot[1] - 6 * s)
        c.line([pivot, tip], shade(WOOD, 1.1), 2.4 * s)
        c.shaded_ellipse(tip[0], tip[1], 4.2 * s, 2.6 * s, DWOOD, dark=0.5)
        if not fired:
            c.shaded_ellipse(tip[0], tip[1] - 2 * s, 3.2 * s, 3.0 * s, rgb("#8a857c"), dark=0.4)
        c.line([(-2 * s, base_y - 4), (4 * s, base_y - 22 * s)], rgb("#9b8a66"), 0.6)
        return c.result(), (55 * 2 * TK, 118 * 2 * TK), 0
    # trebuchet
    box(c, -34, 34, 0, 9, 12, "stone", "stone", DSTONE, shade(STONE, 0.9), 3)
    base_y = -14
    tex_poly(c, [(-28, base_y), (28, base_y), (28, base_y - 5), (-28, base_y - 5)], "wood", WOOD, 2)
    for x0, x1 in ((-14, -2), (14, 2)):
        tex_poly(c, [(x0 - 2, base_y - 4), (x0 + 2, base_y - 4), (x1 + 1.5, base_y - 46), (x1 - 1.5, base_y - 46)],
                 "wood", WOOD if x0 > 0 else shade(WOOD, 0.8), 4)
    pv = (0, base_y - 45)
    if fired:
        long_end = (pv[0] + 22, pv[1] - 34)
        short_end = (pv[0] - 9, pv[1] + 13)
    else:
        long_end = (pv[0] - 34, pv[1] + 30)
        short_end = (pv[0] + 12, pv[1] - 10)
    c.line([short_end, long_end], shade(WOOD, 1.1), 3.0)
    cw = short_end
    tex_poly(c, [(cw[0] - 7, cw[1] + 1), (cw[0] + 7, cw[1] + 1), (cw[0] + 6, cw[1] + 12), (cw[0] - 6, cw[1] + 12)],
             "plank", DWOOD, 6)
    c.ellipse(pv[0], pv[1], 2.0, 2.0, rgb("#3a3a3a"))
    if not fired:
        c.line([long_end, (long_end[0] + 8, base_y - 2)], rgb("#9b8a66"), 0.6)
        c.shaded_ellipse(long_end[0] + 8, base_y - 4, 3.6, 3.4, rgb("#8a857c"), dark=0.4)
    else:
        c.line([long_end, (long_end[0] + 6, long_end[1] - 6)], rgb("#9b8a66"), 0.6)
    return c.result(), (55 * 2 * TK, 118 * 2 * TK), 0


def tower_archer_figure(shoot):
    """Upper body of an archer on a tower platform, facing right."""
    c = Canvas(36, 36, (16, 30), out_scale=2, ss=4)
    tun = rgb("#3f4a36")
    c.shaded_poly([(-3.5, 0), (3.5, 0), (3.6, -10), (-3.8, -10)], tun)
    c.shaded_ellipse(0.8, -13.5, 2.8, 3.0, su.SKIN, ew=0.3)
    c.shaded_poly([(-2.6, -14), (-2.9, -16.4), (0.8, -17.6), (3.6, -15.4), (3.4, -14.2)], rgb("#4b3f30"))
    draw_x = 6.5 if not shoot else 5.0
    bow_c = (draw_x + 2.5, -9)
    pts = [(bow_c[0] + 2.8 * math.cos(a), bow_c[1] + 8.5 * math.sin(a)) for a in np.linspace(-1.35, 1.35, 9)]
    c.line(pts, rgb("#5c432b"), 0.9)
    string_x = bow_c[0] - (3.5 if not shoot else 0.4)
    c.line([pts[0], (string_x, bow_c[1]), pts[-1]], rgb("#d8d2c0"), 0.25)
    limb(c, (1.5, -8.5), (draw_x + 2.0, -9), 1.9, tun)
    limb(c, (0.5, -8.0), (string_x, -9.2), 1.9, shade(tun, 0.85))
    if not shoot:
        c.line([(string_x, bow_c[1]), (bow_c[0] + 6.5, bow_c[1])], rgb("#b8ad90"), 0.4)
    return c.result(), (16 * 2, 30 * 2)


# ---------------------------------------------------------------- misc world

def build_spot():
    c = Canvas(80, 50, (40, 30), out_scale=2 * TK, ss=4)
    base_plot(c, 30, 12)
    for i in range(18):
        r = random.Random(i)
        x, y = r.uniform(-17, 17), r.uniform(-6, 6)
        c.ellipse(x, y, 0.9, 0.6, rgba(shade(rgb("#b0916a"), r.uniform(0.7, 1.2)), 220))
    c.line([(20, 3), (20, -20)], DWOOD, 1.8)
    c.shaded_poly([(13, -24), (27, -24), (27, -16), (13, -16)], WOOD, ew=0.4)
    c.line([(16, -20), (24, -20)], rgb("#5a3a20"), 0.8)
    return c.result(), (40 * 2 * TK, 30 * 2 * TK)


def rally_flag(cloth=BANNER):
    c = Canvas(30, 40, (8, 34), out_scale=2, ss=4)
    c.line([(0, 0), (0, -28)], DWOOD, 1.4)
    c.ellipse(0, -28.6, 1.3, 1.3, GOLD)
    tex_poly(c, [(0.6, -28), (16, -24), (13, -20.5), (16, -17), (0.6, -18)], "cloth", cloth, 2, dark=0.5)
    c.ellipse(6, -23, 1.6, 1.6, GOLD)
    return c.result(), (8 * 2, 34 * 2)


def ring(size=256, width=5):
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    s = size
    d.ellipse([2, 2, s - 3, s - 3], fill=(255, 255, 255, 34))
    d.ellipse([2, 2, s - 3, s - 3], outline=(255, 255, 255, 220), width=width)
    return im, (s / 2, s / 2)


def sel_ring():
    im = Image.new("RGBA", (96, 40), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([3, 3, 92, 36], outline=(226, 196, 110, 255), width=4)
    d.ellipse([10, 8, 85, 31], outline=(226, 196, 110, 90), width=2)
    return im, (48, 20)


def shadow():
    im = Image.new("RGBA", (64, 28), (0, 0, 0, 0))
    ImageDraw.Draw(im).ellipse([6, 4, 58, 24], fill=(0, 0, 0, 140))
    return im.filter(ImageFilter.GaussianBlur(3)), (32, 14)


def white():
    return Image.new("RGBA", (8, 8), (255, 255, 255, 255)), (4, 4)


def soft_glow():
    size = 64
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.hypot(xs - size / 2 + 0.5, ys - size / 2 + 0.5) / (size / 2)
    a = (np.clip(1 - d, 0, 1) ** 2 * 255).astype(np.uint8)
    arr = np.dstack([np.full((size, size), 255, np.uint8)] * 3 + [a])
    return Image.fromarray(arr, "RGBA"), (32, 32)


def arrow():
    c = Canvas(22, 6, (11, 3), out_scale=2, ss=4)
    c.line([(-9, 0), (7, 0)], rgb("#6b5236"), 0.7)
    c.poly([(7, -1.2), (10.5, 0), (7, 1.2)], rgb("#9aa0a6"))
    c.poly([(-9, 0), (-6, -1.6), (-4.5, -1.6), (-7, 0)], rgb("#d8d1c0"))
    c.poly([(-9, 0), (-6, 1.6), (-4.5, 1.6), (-7, 0)], rgb("#bfb6a4"))
    return c.result(), (11 * 2, 3 * 2)


def bolt():
    c = Canvas(22, 22, (11, 11), out_scale=2, ss=4)
    glow(c, 0, 0, 10, MAGIC, 220)
    c.ellipse(0, 0, 2.6, 2.6, rgb("#f1eeff"))
    return c.result(), (11 * 2, 11 * 2)


def boulder():
    c = Canvas(16, 16, (8, 8), out_scale=2, ss=4)
    r = random.Random(3)
    pts = [(math.cos(a) * 4.5 * r.uniform(0.85, 1.1), math.sin(a) * 4.2 * r.uniform(0.85, 1.1))
           for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
    c.shaded_poly(pts, rgb("#7d786f"), dark=0.4, light=1.25)
    return c.result(), (8 * 2, 8 * 2)


def stuck_arrow():
    c = Canvas(14, 14, (7, 10), out_scale=2, ss=4)
    c.line([(0, 0), (-4, -7)], rgb("#6b5236"), 0.7)
    c.poly([(-4, -7), (-6.2, -8.0), (-5.2, -9.8), (-3.6, -8)], rgb("#d8d1c0"))
    return c.result(), (7 * 2, 10 * 2)


def coin():
    c = Canvas(16, 16, (8, 8), out_scale=2, ss=4)
    c.shaded_ellipse(0, 0, 5.5, 5.5, rgb("#c9a447"), dark=0.45, light=1.35, ew=0.5)
    c.ellipse(0, 0, 3.6, 3.6, None, edge=rgb("#8d7131"), ew=0.5)
    c.line([(-1.2, -1.6), (1.2, 1.6)], rgb("#efdca0"), 0.5)
    return c.result(), (8 * 2, 8 * 2)


# ---------------------------------------------------------------- effects

def _puff(c, r, seed, col, alpha, n=9, spread=1.0):
    rr = random.Random(seed)
    for _ in range(n):
        a = rr.uniform(0, 2 * math.pi)
        d = rr.uniform(0, r * 0.6) * spread
        x, y = math.cos(a) * d * 1.2, math.sin(a) * d * 0.7 - r * 0.3
        s = r * rr.uniform(0.35, 0.6)
        c.ellipse(x, y, s, s * 0.85, rgba(shade(col, rr.uniform(0.8, 1.15)), alpha))


def blast_frames():
    out = []
    for i in range(6):
        c = Canvas(80, 80, (40, 55), out_scale=2, ss=2)
        t = i / 5
        if i < 3:
            glow(c, 0, -10, 26 + 10 * t, (255, 170, 80), int(230 - 60 * t))
            _puff(c, 14 + 12 * t, i, rgb("#e0892f"), 220, 8, 1.0)
            _puff(c, 9 + 8 * t, i + 10, rgb("#ffd27a"), 220, 6, 0.6)
        _puff(c, 12 + 16 * t, i + 20, rgb("#4a4440"), int(200 * (1 - t * 0.7)), 10, 1.0 + t)
        for k in range(8):
            rr = random.Random(k * 7 + i)
            a = rr.uniform(math.pi, 2 * math.pi)
            d = 10 + 26 * t
            c.ellipse(math.cos(a) * d, -6 + math.sin(a) * d * 0.7 + 30 * t * t, 1.3, 1.3,
                      rgba(rgb("#5a4a38"), int(255 * (1 - t))))
        out.append((c.result(), (40 * 2, 55 * 2)))
    return out


def dust_frames():
    out = []
    for i in range(5):
        t = i / 4
        c = Canvas(50, 40, (25, 30), out_scale=2, ss=2)
        _puff(c, 8 + 12 * t, i + 40, rgb("#8a7d66"), int(190 * (1 - t * 0.85)), 9, 1 + t)
        out.append((c.result(), (25 * 2, 30 * 2)))
    return out


def spark_frames():
    out = []
    for i in range(4):
        t = i / 3
        c = Canvas(40, 40, (20, 20), out_scale=2, ss=2)
        glow(c, 0, 0, 9 + 10 * t, MAGIC, int(230 * (1 - t * 0.7)))
        for k in range(7):
            a = k * 2 * math.pi / 7 + i * 0.3
            d = 4 + 11 * t
            c.line([(math.cos(a) * d, math.sin(a) * d), (math.cos(a) * (d + 4), math.sin(a) * (d + 4))],
                   (220, 210, 255, int(255 * (1 - t))), 0.8)
        out.append((c.result(), (20 * 2, 20 * 2)))
    return out


def heal_frames():
    out = []
    for i in range(4):
        t = i / 3
        c = Canvas(50, 50, (25, 40), out_scale=2, ss=2)
        glow(c, 0, -14, 20, (110, 200, 110), int(150 * (1 - t)))
        rr = random.Random(5)
        for k in range(8):
            x = rr.uniform(-12, 12)
            y = -6 - rr.uniform(0, 10) - 20 * t
            c.ellipse(x, y, 1.0, 1.0, (180, 240, 170, int(230 * (1 - t))))
        out.append((c.result(), (25 * 2, 40 * 2)))
    return out


# ---------------------------------------------------------------- UI icons

ICON_FG = rgb("#f1d488")


def icon_canvas():
    return Canvas(56, 56, (28, 28), out_scale=2, ss=4)


def _ico(fn):
    c = icon_canvas()
    fn(c)
    return c.result(), (56, 56)


def ic_archer(c):
    pts = [(-6 + 13 * math.cos(a), 15 * math.sin(a)) for a in np.linspace(-1.25, 1.25, 12)]
    c.line(pts, ICON_FG, 2.6)
    c.line([pts[0], (-8, 0), pts[-1]], shade(ICON_FG, 1.2), 0.8)
    c.line([(-8, 0), (16, 0)], ICON_FG, 1.6)
    c.poly([(14, -3.5), (20, 0), (14, 3.5)], ICON_FG)
    c.poly([(-11, 0), (-7, -3.5), (-5, -3.5), (-8, 0), (-5, 3.5), (-7, 3.5)], ICON_FG)


def ic_barracks(c):
    c.shaded_poly([(-12, -12), (12, -12), (12, 2), (0, 15), (-12, 2)], ICON_FG, dark=0.6, light=1.2, ew=0.6)
    c.line([(-17, 16), (15, -16)], rgb("#e8e2d0"), 2.4)
    c.line([(-12, 7), (-6, 13)], rgb("#a68b4e"), 2.4)
    c.line([(0, -9), (0, 9)], rgb("#5d4a2a"), 1.6)
    c.line([(-8, -3), (8, -3)], rgb("#5d4a2a"), 1.6)


def ic_mage(c):
    c.line([(-10, 16), (6, -8)], ICON_FG, 2.4)
    glow(c, 8, -11, 11, MAGIC, 200)
    c.shaded_poly([(8, -20), (12, -11), (8, -3), (4, -11)], rgb("#b9adff"), dark=0.5, light=1.5, ew=0.4)


def ic_catapult(c):
    c.line([(-16, 12), (16, 12)], ICON_FG, 3)
    c.line([(-2, 12), (4, -6)], ICON_FG, 2.4)
    c.line([(10, 12), (4, -6)], ICON_FG, 2.4)
    c.line([(-14, 6), (12, -14)], ICON_FG, 2.4)
    c.shaded_ellipse(13, -16, 4.5, 4.2, rgb("#9a958c"), dark=0.4, light=1.3)


def ic_upgrade(c):
    for y in (6, -4):
        c.line([(-11, y + 6), (0, y - 5), (11, y + 6)], ICON_FG, 3.4)


def ic_sell(c):
    c.shaded_ellipse(0, 3, 12, 11, rgb("#8a6b3d"), dark=0.5, light=1.2, ew=0.6)
    c.shaded_poly([(-6, -8), (6, -8), (4, -14), (-4, -14)], rgb("#8a6b3d"), ew=0.6)
    c.line([(-7, -8), (7, -8)], rgb("#4a3824"), 1.4)
    c.shaded_ellipse(0, 4, 5, 5, ICON_FG, dark=0.5, light=1.3, ew=0.4)


def ic_rally(c):
    c.line([(-8, 16), (-8, -16)], ICON_FG, 2.2)
    c.poly([(-7, -16), (14, -11), (9, -6), (14, -1), (-7, -1)], ICON_FG)


def ic_lock(c):
    c.line([(-6, -2), (-6, -9), (0, -14), (6, -9), (6, -2)], ICON_FG, 2.6)
    c.shaded_poly([(-10, -3), (10, -3), (10, 13), (-10, 13)], ICON_FG, dark=0.6, light=1.2, ew=0.5)


def ic_lives(c):
    c.shaded_poly([(-13, -13), (13, -13), (13, 1), (0, 16), (-13, 1)], rgb("#8e2a22"), dark=0.5, light=1.25, ew=0.8)
    c.line([(-13, -13), (13, -13), (13, 1), (0, 16), (-13, 1), (-13, -13)], ICON_FG, 1.6)
    c.shaded_poly([(-6, -1), (-2, -7), (0, -3), (2, -7), (6, -1), (0, 7)], ICON_FG, ew=0.3)


def ic_gold(c):
    for i, (x, y) in enumerate([(-5, 6), (6, 5), (0, -2), (-6, -7)]):
        c.shaded_ellipse(x, y, 8, 5.5, rgb("#c9a447"), dark=0.45, light=1.35, ew=0.6)
        c.ellipse(x, y, 4.5, 3, None, edge=rgb("#8d7131"), ew=0.5)


def ic_wave(c):
    for s in (-1, 1):
        c.line([(-13 * s, 13), (12 * s, -12)], rgb("#c6cbd0"), 2.6)
        c.line([(-9 * s, 5), (-5 * s, 9)], ICON_FG, 2.4)
        c.line([(-15 * s, 15), (-12 * s, 12)], rgb("#5d4a2a"), 2.4)


def ic_star(c, filled=True):
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        r = 16 if i % 2 == 0 else 7
        pts.append((math.cos(a) * r, math.sin(a) * r + 1))
    if filled:
        c.shaded_poly(pts, rgb("#d9b24c"), dark=0.5, light=1.4, ew=0.8)
    else:
        c.poly(pts, rgba(rgb("#2a241c"), 200), edge=rgb("#6c5d3e"), ew=1.0)


def ic_rain(c):
    for x, y in ((-10, -10), (2, -14), (12, -6), (-4, 2), (8, 6)):
        c.line([(x - 4, y - 9), (x + 3, y + 7)], ICON_FG, 1.6)
        c.poly([(x + 1.5, y + 5), (x + 5, y + 11), (x + 5.5, y + 4)], rgb("#c6cbd0"))


def ic_reinforce(c):
    c.shaded_poly([(-11, 4), (11, 4), (10, -4), (6, -11), (0, -14), (-6, -11), (-10, -4)], rgb("#a7adb3"),
                  dark=0.45, light=1.35, ew=0.6)
    c.line([(-11, 4), (11, 4)], ICON_FG, 2)
    c.line([(0, -14), (0, 4)], shade(rgb("#a7adb3"), 1.3), 0.8)
    c.line([(-13, 14), (13, 14)], ICON_FG, 2.2)
    c.line([(-9, 9), (-9, 14)], ICON_FG, 1.5)
    c.line([(9, 9), (9, 14)], ICON_FG, 1.5)


def ic_hero(c):
    c.shaded_poly([(-11, 14), (11, 14), (12, -4), (7, -12), (-7, -12), (-12, -4)], rgb("#b0b4b8"), dark=0.4, light=1.4,
                  ew=0.7)
    c.line([(-1, -1), (11, -1)], rgb("#15151a"), 2.2)
    c.line([(3, -12), (3, 13)], rgb("#d8dde0"), 0.8)
    c.shaded_poly([(-3, -12), (-16, -10), (-18, 0), (-10, -6), (3, -16)], rgb("#8e2a22"), dark=0.5)


def ic_pause(c):
    for x in (-6, 6):
        c.shaded_poly([(x - 3, -12), (x + 3, -12), (x + 3, 12), (x - 3, 12)], ICON_FG, ew=0.4)


def ic_speed(c, fast=False):
    xs = (-8, 4) if fast else (-4,)
    for x in xs:
        c.shaded_poly([(x - 6, -11), (x + 8, 0), (x - 6, 11)], ICON_FG, ew=0.4)


def ic_horn(c):
    pts = [(-14, -6), (-2, -10), (10, -6), (15, 2)]
    c.line(pts, ICON_FG, 3.0)
    c.shaded_poly([(10, -9), (18, -4), (16, 8), (10, -1)], ICON_FG, ew=0.4)
    c.line([(-15, -9), (-14, -2)], ICON_FG, 2.0)
    c.line([(-6, -8), (-5, -2)], rgb("#5d4a2a"), 1.2)
    c.line([(3, -7), (4, -1)], rgb("#5d4a2a"), 1.2)


def ic_check(c):
    c.line([(-11, 1), (-3, 9), (12, -9)], rgb("#9fca7c"), 4.0)


def ic_cross(c):
    red = rgb("#e0553f")
    c.line([(-10, -10), (10, 10)], rgb("#3a120c"), 6.5)
    c.line([(10, -10), (-10, 10)], rgb("#3a120c"), 6.5)
    c.line([(-10, -10), (10, 10)], red, 4.2)
    c.line([(10, -10), (-10, 10)], red, 4.2)


def ic_heal(c):
    g = rgb("#7fd36a")
    c.shaded_poly([(-4, -13), (4, -13), (4, -4), (13, -4), (13, 4), (4, 4), (4, 13), (-4, 13), (-4, 4), (-13, 4),
                   (-13, -4), (-4, -4)], g, dark=0.5, light=1.3, ew=0.7)


def ic_revive(c):
    gold = rgb("#ffe08a")
    for a in np.linspace(math.pi * 1.1, math.pi * 1.9, 5):
        c.line([(math.cos(a) * 7, 4 + math.sin(a) * 7), (math.cos(a) * 15, 4 + math.sin(a) * 15)], gold, 1.8)
    c.shaded_poly([(-3, 14), (3, 14), (3, 0), (8, 0), (0, -9), (-8, 0), (-3, 0)], gold, dark=0.55, light=1.25, ew=0.5)


def ic_pierce(c):
    c.line([(-15, 11), (9, -7)], rgb("#ffe7a8"), 2.6)
    c.poly([(14, -11), (4, -9), (9, -2)], rgb("#fff4d0"))
    c.line([(-15, 11), (-11, 4)], rgb("#9fca7c"), 1.8)
    c.line([(-15, 11), (-8, 10)], rgb("#9fca7c"), 1.8)
    for k in (-6, 0, 6):
        c.line([(k - 6, k + 3), (k - 10, k + 9)], rgb("#ffd36a"), 1.0)


def ic_play(c):
    c.shaded_poly([(-8, -13), (13, 0), (-8, 13)], ICON_FG, ew=0.4)


def ic_retry(c):
    pts = [(math.cos(a) * 11, math.sin(a) * 11) for a in np.linspace(-0.6, 4.4, 18)]
    c.line(pts, ICON_FG, 3.0)
    e = pts[0]
    c.poly([(e[0] + 5, e[1] - 6), (e[0] + 5, e[1] + 4), (e[0] - 4, e[1] - 2)], ICON_FG)


def ic_back(c):
    c.line([(12, 0), (-8, 0)], ICON_FG, 3.6)
    c.poly([(-15, 0), (-4, -10), (-4, 10)], ICON_FG)


def ic_map(c):
    c.shaded_poly([(-14, -10), (-5, -13), (5, -10), (14, -13), (14, 11), (5, 14), (-5, 11), (-14, 14)],
                  rgb("#c8b58a"), dark=0.55, light=1.15, ew=0.6)
    c.line([(-5, -13), (-5, 11)], rgb("#7d6a48"), 0.8)
    c.line([(5, -10), (5, 14)], rgb("#7d6a48"), 0.8)
    c.line([(-10, 6), (-2, -2), (8, 2)], rgb("#8e2a22"), 1.0)


def ic_gear(c):
    pts = []
    for i in range(16):
        a = i * 2 * math.pi / 16
        r = 14 if i % 2 == 0 else 10.5
        pts.append((math.cos(a) * r, math.sin(a) * r))
    c.shaded_poly(pts, ICON_FG, dark=0.55, light=1.25, ew=0.5)
    c.ellipse(0, 0, 4.5, 4.5, rgb("#2a241c"))


def ic_ad(c):
    c.shaded_poly([(-14, -10), (14, -10), (14, 10), (-14, 10)], rgb("#3c5a3a"), dark=0.6, light=1.2, ew=0.6)
    c.shaded_poly([(-4, -6), (7, 0), (-4, 6)], ICON_FG, ew=0.3)


def medallion(dim=False):
    c = Canvas(76, 76, (38, 38), out_scale=2, ss=4)
    ring_col = rgb("#8d7442") if not dim else rgb("#4f4a42")
    c.shaded_ellipse(0, 0, 34, 34, ring_col, dark=0.45, light=1.4, ew=0.8)
    c.shaded_ellipse(0, 0, 28, 28, rgb("#2b241d") if not dim else rgb("#24211e"), dark=1.25, light=0.8, ew=0.6)
    for i in range(12):
        a = i * math.pi / 6
        c.ellipse(math.cos(a) * 31, math.sin(a) * 31, 1.1, 1.1, shade(ring_col, 1.3))
    return c.result(), (76, 76)


ICONS = {
    "ic_archer": ic_archer, "ic_barracks": ic_barracks, "ic_mage": ic_mage, "ic_catapult": ic_catapult,
    "ic_upgrade": ic_upgrade, "ic_sell": ic_sell, "ic_rally": ic_rally, "ic_lock": ic_lock, "ic_lives": ic_lives,
    "ic_gold": ic_gold, "ic_wave": ic_wave, "ic_star": ic_star, "ic_star_empty": lambda c: ic_star(c, False),
    "ic_rain": ic_rain, "ic_reinforce": ic_reinforce, "ic_hero": ic_hero, "ic_pause": ic_pause,
    "ic_speed1": ic_speed, "ic_speed2": lambda c: ic_speed(c, True), "ic_horn": ic_horn, "ic_check": ic_check,
    "ic_cross": ic_cross, "ic_heal": ic_heal, "ic_revive": ic_revive, "ic_pierce": ic_pierce,
    "ic_play": ic_play, "ic_back": ic_back, "ic_retry": ic_retry, "ic_map": ic_map, "ic_gear": ic_gear, "ic_ad": ic_ad,
}


# ---------------------------------------------------------------- village inside the walls

HOUSE_ROOFS = [rgb("#b8432e"), rgb("#c99a46"), rgb("#7f5a3a")]


def village_house(v, burnt=False):
    """A cottage of the castle village (v = 0..2), whole or burnt out."""
    r = random.Random(40 + v)
    c = Canvas(90, 84, (45, 70), out_scale=2, ss=4)
    w2 = [20, 23, 17][v]
    wall_h = [15, 17, 14][v]
    depth = [19, 21, 17][v]
    wall = rgb("#e1cfa8") if v != 2 else rgb("#cbb48c")
    if burnt:
        wall = shade(wall, 0.38)
    c.ellipse(2, 1, w2 + 8, 6, (0, 0, 0, 70))
    c.shaded_poly([(-w2, 0), (w2, 0), (w2, -wall_h), (-w2, -wall_h)], wall, dark=0.7)
    # timber frame
    beam = rgb("#5b3b22") if not burnt else rgb("#1c1410")
    for x in (-w2 + 1, w2 - 1, 0):
        c.line([(x, 0), (x, -wall_h)], beam, 1.1)
    c.line([(-w2, -wall_h * 0.55), (w2, -wall_h * 0.55)], beam, 0.9)
    door = rgb("#3e2c1e") if not burnt else rgb("#0e0a08")
    c.shaded_poly([(-w2 * 0.5 - 3, 0), (-w2 * 0.5 + 3, 0), (-w2 * 0.5 + 3, -10), (-w2 * 0.5 - 3, -10)], door)
    win = rgb("#ffd98a") if not burnt else rgb("#120c08")
    c.shaded_poly([(w2 * 0.45 - 3, -6), (w2 * 0.45 + 3, -6), (w2 * 0.45 + 3, -11), (w2 * 0.45 - 3, -11)], win, dark=0.85)
    top = -wall_h - depth
    roof = HOUSE_ROOFS[v]
    if not burnt:
        c.shaded_poly([(-w2 - 4, -wall_h + 1), (w2 + 4, -wall_h + 1), (w2 + 2, top), (-w2 - 2, top)], roof,
                      dark=0.6, light=1.1)
        for i in range(6):
            y = -wall_h - 2 - i * (depth / 6)
            c.line([(-w2 - 3, y), (w2 + 3, y)], rgba(shade(roof, 0.62), 150), 0.5)
        c.line([(-w2 - 2, top), (w2 + 2, top)], shade(roof, 0.5), 1.2)
        c.shaded_poly([(w2 - 9, top + 4), (w2 - 4, top + 4), (w2 - 4, top - 5), (w2 - 9, top - 5)], rgb("#6f6458"))
    else:
        # roof gone: charred rafters over a black hole, ash on the edges
        c.shaded_poly([(-w2 - 2, -wall_h + 1), (w2 + 2, -wall_h + 1), (w2, top + 4), (-w2, top + 4)], rgb("#1a1310"),
                      dark=0.8, light=1.05)
        for i in range(5):
            x = -w2 + 4 + i * (2 * w2 - 8) / 4 + r.uniform(-2, 2)
            c.line([(x, -wall_h + 1), (x + r.uniform(-4, 4), top + 4 + r.uniform(0, 6))], rgb("#2c1e16"), 1.4)
        c.line([(-w2, top + 6), (w2 * 0.3, top + 9)], rgb("#33241a"), 1.6)
        for i in range(10):
            c.ellipse(r.uniform(-w2, w2), r.uniform(top + 6, -wall_h), r.uniform(1, 2.5), r.uniform(0.6, 1.4),
                      rgba(rgb("#ff7a2a"), r.randint(60, 150)))
        for i in range(6):
            c.ellipse(r.uniform(-w2 - 4, w2 + 4), r.uniform(-3, 2), r.uniform(2, 4), r.uniform(0.8, 1.6),
                      rgba(rgb("#4a443e"), 200))
    return c.result(), (45 * 2, 70 * 2)


def village_well():
    c = Canvas(50, 50, (25, 38), out_scale=2, ss=4)
    c.ellipse(1, 1, 13, 5, (0, 0, 0, 70))
    c.shaded_ellipse(0, -3, 11, 5, rgb("#a9a091"), dark=0.6)
    c.shaded_poly([(-11, -3), (11, -3), (11, -10), (-11, -10)], rgb("#9b9284"), dark=0.65)
    c.ellipse(0, -10, 9, 3.6, rgb("#1f2a33"))
    for x in (-9, 9):
        c.line([(x, -10), (x, -26)], DWOOD, 1.4)
    c.shaded_poly([(-13, -25), (13, -25), (10, -31), (-10, -31)], rgb("#7f5a3a"), dark=0.6)
    c.line([(0, -25), (0, -15)], rgb("#c9b48c"), 0.5)
    c.shaded_poly([(-2, -15), (2, -15), (2, -12), (-2, -12)], WOOD)
    return c.result(), (25 * 2, 38 * 2)


def village_hay():
    c = Canvas(40, 34, (20, 26), out_scale=2, ss=4)
    c.ellipse(1, 1, 12, 4, (0, 0, 0, 70))
    c.shaded_ellipse(0, -7, 11, 8, THATCH, dark=0.55, light=1.2)
    for i in range(9):
        a = -2.6 + i * 0.32
        c.line([(math.cos(a) * 5, -7 + math.sin(a) * 4), (math.cos(a) * 10, -7 + math.sin(a) * 7)], shade(THATCH, 0.7), 0.4)
    return c.result(), (20 * 2, 26 * 2)


def all_world():
    import sprites_towers
    import sprites_fx
    out = {}
    out.update(sprites_towers.all_towers())
    out.update(sprites_fx.all_fx())
    out["crystal"] = crystal()
    out["flag"] = rally_flag()
    out["flag_hero"] = rally_flag(rgb("#7a2fa8"))
    out["ring"] = ring()
    out["sel"] = sel_ring()
    out["shadow"] = shadow()
    out["white"] = white()
    out["glow"] = soft_glow()
    out["bolt"] = bolt()
    out["stuck"] = stuck_arrow()
    out["coin"] = coin()
    for v in range(3):
        out["vhouse_%d" % v] = village_house(v)
        out["vhouse_%d_burnt" % v] = village_house(v, True)
    out["vwell"] = village_well()
    out["vhay"] = village_hay()
    out.update(su.all_villagers())
    for k, fn in ICONS.items():
        out[k] = _ico(fn)
    out["medal"] = medallion(False)
    out["medal_dim"] = medallion(True)
    return out
