"""Particles, decals, projectiles, effect frames and evolution icons.

Particles are mostly white/grey so the game can tint them per use (blood,
poison, smoke, dust...) and they are drawn without outlines.
"""
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from art_lib import Canvas, rgb, shade, rgba, glow, tex_poly

S2 = 2   # atlas scale (2x display)


def _soft(size, fn):
    """Image from a numpy function of (dx, dy, d) in -1..1 space."""
    ys, xs = np.mgrid[0:size[1], 0:size[0]].astype(np.float32)
    dx = (xs - size[0] / 2 + 0.5) / (size[0] / 2)
    dy = (ys - size[1] / 2 + 0.5) / (size[1] / 2)
    return fn(dx, dy, np.hypot(dx, dy))


def _rgba(r, g, b, a):
    arr = np.dstack([np.broadcast_to(np.asarray(v, np.float32), a.shape) for v in (r, g, b)] + [a])
    return Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA")


def p_dot():
    a = _soft((16, 16), lambda x, y, d: np.clip(1 - d, 0, 1) ** 1.6 * 255)
    return _rgba(255, 255, 255, a), (8, 8)


def p_spark():
    a = _soft((24, 6), lambda x, y, d: np.clip(1 - np.abs(y), 0, 1) ** 2 * np.clip(1 - np.abs(x), 0, 1) ** 0.7 * 255)
    return _rgba(255, 255, 255, a), (12, 3)


def p_puff(seed=0):
    """A billow of smoke: lumpy edge, lit from the upper left."""
    n = 56
    f = _fbm(n, n, 13, seed * 5 + 2)
    ys, xs = np.mgrid[0:n, 0:n].astype(np.float32)
    dx, dy = (xs - n / 2) / (n / 2), (ys - n / 2) / (n / 2)
    h = np.clip(1.10 - np.hypot(dx, dy) * 1.16 + (f - 0.5) * 0.75, 0, 1)
    a = _ss(0.12, 0.62, h)
    gy, gx = np.gradient(_blur(h, 2.0))
    lum = np.clip(196 - (gx * -0.55 + gy * -0.83) * -900, 118, 255)
    return _rgba(lum, lum, lum, a * 225), (n / 2, n / 2)


def p_glint():
    def f(x, y, d):
        star = np.clip(1 - np.abs(x) * 6, 0, 1) * np.clip(1 - np.abs(y), 0, 1) + \
            np.clip(1 - np.abs(y) * 6, 0, 1) * np.clip(1 - np.abs(x), 0, 1)
        return np.clip(star + np.clip(1 - d * 2.5, 0, 1), 0, 1) * 255
    return _rgba(255, 255, 255, _soft((20, 20), f)), (10, 10)


def p_drop():
    c = Canvas(8, 8, (4, 4), out_scale=S2, ss=4)
    c.poly([(-1.6, 0.6), (0, -2.6), (1.6, 0.6), (0, 2.2)], (235, 235, 235))
    c.ellipse(-0.4, -0.2, 0.6, 0.6, (255, 255, 255))
    return c.result(outline=0), (8, 8)


def p_shard():
    c = Canvas(10, 10, (5, 5), out_scale=S2, ss=4)
    c.shaded_poly([(-1.2, 3.5), (1.4, 2.6), (0.6, -3.8)], rgb("#cfefff"), dark=0.55, light=1.6, ew=0.2)
    return c.result(outline=0.4), (10, 10)


def p_chunk():
    c = Canvas(10, 10, (5, 5), out_scale=S2, ss=4)
    c.shaded_poly([(-2.6, 0.8), (-1.2, -2.2), (1.8, -2.0), (2.6, 0.6), (0.6, 2.4)], rgb("#a8a29a"), dark=0.4, light=1.3,
                  ew=0.25)
    return c.result(outline=0.4), (10, 10)


def p_feather():
    c = Canvas(12, 8, (6, 4), out_scale=S2, ss=4)
    c.shaded_poly([(-5, 0), (-1, -1.8), (5, -0.4), (-1, 1.6)], rgb("#2e3244"), dark=0.6, light=1.6, ew=0.2)
    c.line([(-5, 0), (5, -0.4)], rgb("#5a6070"), 0.25)
    return c.result(outline=0), (12, 8)


def p_bubble():
    def f(x, y, d):
        ring = np.clip(1 - np.abs(d - 0.75) * 6, 0, 1)
        hl = np.clip(1 - np.hypot(x + 0.35, y + 0.35) * 4, 0, 1)
        return np.clip(ring * 0.9 + hl + 0.15 * (d < 0.8), 0, 1) * 255
    return _rgba(255, 255, 255, _soft((14, 14), f)), (7, 7)


def _blur(a, r):
    return np.asarray(Image.fromarray((np.clip(a, 0, 1) * 255).astype(np.uint8), "L").filter(ImageFilter.GaussianBlur(r)),
                      np.float32) / 255.0


def _ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _fbm(w, h, cell, seed, octaves=4):
    """Smooth layered noise, normalised to about 0..1."""
    rnd = np.random.default_rng(seed)
    out, amp = np.zeros((h, w), np.float32), 1.0
    for _ in range(octaves):
        g = (rnd.random((max(2, int(h / cell) + 3), max(2, int(w / cell) + 3))) * 255).astype(np.uint8)
        big = Image.fromarray(g, "L").resize((int(g.shape[1] * cell), int(g.shape[0] * cell)), Image.BICUBIC)
        out += np.asarray(big, np.float32)[:h, :w] / 255.0 * amp
        amp *= 0.55
        cell = max(2.0, cell / 2)
    lo, hi = np.percentile(out, 1), np.percentile(out, 99)
    return np.clip((out - lo) / (hi - lo), 0, 1)


FIRE_RAMP = [(0.0, (58, 48, 46)), (0.16, (92, 52, 36)), (0.34, (196, 58, 18)), (0.55, (255, 132, 24)), (0.76, (255, 208, 84)),
             (1.0, (255, 250, 222))]


def _ramp(t, stops):
    t = np.clip(t, 0, 1)
    xs = [k for k, _ in stops]
    return [np.interp(t, xs, [c[i] for _, c in stops]) for i in range(3)]


def _fireball(n, w, h, foot, seed, rise=0.35, smoke=1.0, ramp=FIRE_RAMP, cell=22):
    """Frames of a burning cloud: a white-hot flash that swells, breaks into
    tongues, cools to red and leaves torn smoke. w x h px, ground line at foot."""
    f0, f1 = _fbm(w, h * 2, cell, seed), _fbm(w, h * 2, cell * 0.55, seed + 9)
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    out = []
    for i in range(n):
        t = i / (n - 1)
        R = w * (0.16 + 0.25 * (1 - (1 - t) ** 2.6))
        cy = foot - R * 0.62 - h * rise * 0.5 * t
        dx, dy = (xs - w / 2) / R, (ys - cy) / (R * (0.86 if t < 0.4 else 0.92))
        d = np.hypot(dx, dy)
        roll = int(h * 0.55 * t)
        nz = f0[roll:roll + h] * 0.62 + f1[h - roll:2 * h - roll] * 0.38
        body = 1.0 - d + (nz - 0.5) * (0.55 + 1.35 * t)
        body *= _ss(foot + 5, foot - 7, ys)                          # cut off at the ground
        hole = max(0.0, t - 0.42) * 1.25                             # burns out from inside
        a = _ss(0.02 + hole * 0.55, 0.30 + hole * 0.75, body) * (1 - _ss(0.62, 1.0, t) * 0.92)
        heat = np.clip(body * 1.25 + 0.62 - t * 1.75 + (nz - 0.5) * 0.7, 0, 1)
        r_, g_, b_ = _ramp(heat, ramp)
        gy, gx = np.gradient(_blur(np.clip(body, 0, 1), 3))
        lit = np.clip(1.0 - (gx * -0.55 + gy * -0.83) * -5.0 * (1 - heat), 0.62, 1.45)   # smoke has volume, fire glows evenly
        a = a * (heat + (1 - heat) * smoke)
        out.append((_rgba(r_ * lit, g_ * lit, b_ * lit, a * 250), (w / 2, foot)))
    return out


def flame_frames():
    """A licking flame that loops: noise scrolls up through a teardrop."""
    w, h, foot = 40, 60, 52
    f = _fbm(w, h * 3, 13, 5)
    f = np.vstack([f[:h * 2], f[:h]])                                 # wraps over two heights
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    out = []
    for i in range(6):
        roll = int(h * 2 * i / 6)
        nz = f[roll:roll + h]
        v = np.clip((foot - ys) / 46.0, -0.2, 1.2)
        half = np.where(v < 0.22, 0.34 + v * 0.55, 0.47 * np.clip(1.02 - v, 0, 1) ** 0.72) * w * 0.86
        sway = (nz - 0.5) * 13 * np.clip(v, 0, 1)
        e = 1.0 - np.abs(xs - w / 2 + sway) / np.maximum(half, 0.6)
        body = e + (nz - 0.55) * 0.9 * np.clip(v + 0.1, 0, 1)
        a = _ss(0.0, 0.32, body) * _ss(-0.10, 0.03, v)
        heat = np.clip(0.34 + body * 0.62 - v * 0.34, 0, 1)
        r_, g_, b_ = _ramp(heat, FIRE_RAMP[2:])
        out.append((_rgba(r_, g_, b_, a * 245), (w / 2, foot)))
    return out


def fburst_frames():
    return _fireball(8, 132, 156, 118, 21, rise=0.34, smoke=0.75, cell=28)


GAS_RAMP = [(0.0, (46, 62, 30)), (0.3, (66, 104, 34)), (0.6, (120, 190, 52)), (0.85, (186, 240, 104)), (1.0, (236, 255, 190))]


def splash_frames():
    return _fireball(7, 144, 140, 108, 33, rise=0.2, smoke=0.8, ramp=GAS_RAMP, cell=24)


def blast_frames():
    return _fireball(11, 232, 236, 188, 11, rise=0.36, smoke=1.0, cell=40)


def dust_frames():
    """A low ring of kicked-up earth that rolls outward and thins away."""
    w, h, foot = 132, 76, 58
    f = _fbm(w, h * 2, 22, 41)
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    out = []
    for i in range(7):
        t = i / 6
        R = w * (0.16 + 0.27 * (1 - (1 - t) ** 2.2))
        dx, dy = (xs - w / 2) / R, (ys - (foot - 9 - 8 * t)) / (R * 0.46)
        nz = f[int(h * 0.5 * t):int(h * 0.5 * t) + h]
        d = np.hypot(dx, dy)
        body = 1.12 - np.abs(d - 0.45 * t) * (1.0 + 0.3 * t) + (nz - 0.5) * (0.6 + 0.6 * t)
        a = _ss(0.10, 0.6, body) * (1 - t) ** 0.6 * _ss(foot + 7, foot - 3, ys)
        gy, gx = np.gradient(_blur(np.clip(body, 0, 1), 2.5))
        lit = np.clip(1.0 - (gx * -0.55 + gy * -0.83) * -4.0, 0.7, 1.3)
        out.append((_rgba(172 * lit, 150 * lit, 116 * lit, a * 215), (w / 2, foot)))
    return out


def shock_ring():
    """Ground shockwave: a crisp bright front with a soft trailing skirt."""
    def f(x, y, d):
        front = np.exp(-((d - 0.88) / 0.035) ** 2)
        skirt = np.clip((d - 0.35) / 0.53, 0, 1) ** 2.4 * (d < 0.9) * 0.5
        return np.clip(front + skirt, 0, 1) * 255
    a = _soft((256, 142), f)
    return _rgba(255, 255, 255, a), (128, 71)


def flare():
    """Hot star-shaped flash for the first instant of an impact."""
    def f(x, y, d):
        ang = np.arctan2(y, x)
        rays = 0.5 + 0.5 * np.cos(ang * 7 + 0.6) * np.cos(ang * 3 - 1.1)
        return np.clip(np.clip(1 - d * (1.35 + 1.5 * (1 - rays)), 0, 1) ** 1.3 * 1.5, 0, 1) * 255
    return _rgba(255, 255, 255, _soft((112, 112), f)), (56, 56)


def spark_frames():
    """Arcane impact: a violet-white star that shatters into streaks."""
    out = []
    for i in range(6):
        t = i / 5
        c = Canvas(52, 52, (26, 26), out_scale=S2, ss=2)
        r = random.Random(17)
        glow(c, 0, 0, 9 + 13 * t, (150, 100, 255), int(235 * (1 - t) ** 0.8))
        for k in range(13):
            a = k * 2 * math.pi / 13 + r.uniform(-0.2, 0.2)
            v = r.uniform(0.55, 1.0)
            d0, d1 = (2 + 19 * t) * v, (8 + 17 * t ** 0.6) * v
            x0, y0, x1, y1 = math.cos(a) * d0, math.sin(a) * d0, math.cos(a) * d1, math.sin(a) * d1
            c.line([(x0, y0), (x1, y1)], (188, 150, 255, int(230 * (1 - t))), 1.5 * v)
            c.line([(x0, y0), (x1, y1)], (250, 244, 255, int(255 * (1 - t))), 0.65 * v)
        out.append((c.result(outline=0), (26 * S2, 26 * S2)))
    return out


def heal_frames():
    out = []
    for i in range(4):
        t = i / 3
        c = Canvas(50, 50, (25, 40), out_scale=S2, ss=2)
        glow(c, 0, -14, 20, (110, 200, 110), int(150 * (1 - t)))
        rr = random.Random(5)
        for k in range(8):
            c.ellipse(rr.uniform(-12, 12), -6 - rr.uniform(0, 10) - 20 * t, 1.0, 1.0, (180, 240, 170, int(230 * (1 - t))))
        out.append((c.result(outline=0), (25 * S2, 40 * S2)))
    return out


# ---------------------------------------------------------------- decals

def splat(seed):
    c = Canvas(26, 14, (13, 7), out_scale=S2, ss=4)
    r = random.Random(seed)
    col = rgb("#6e1712")
    c.ellipse(0, 0, 4.5, 2.2, rgba(col, 220))
    for k in range(9):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(3, 9)
        s = r.uniform(0.5, 1.6)
        c.ellipse(math.cos(a) * d, math.sin(a) * d * 0.45, s, s * 0.6, rgba(shade(col, r.uniform(0.8, 1.2)), 210))
    return c.result(outline=0), (13 * S2, 7 * S2)


def scorch(crack=False):
    c = Canvas(70, 34, (35, 17), out_scale=S2, ss=2)
    r = random.Random(9)
    for k in range(14):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(0, 14)
        s = r.uniform(7, 13)
        c.ellipse(math.cos(a) * d, math.sin(a) * d * 0.4, s, s * 0.45, rgba((24, 18, 14), 46))
    if crack:
        for k in range(7):
            a = k * 2 * math.pi / 7 + r.uniform(-0.3, 0.3)
            pts = [(0, 0)]
            for j in range(4):
                L = (j + 1) * r.uniform(5, 7)
                pts.append((math.cos(a + r.uniform(-0.25, 0.25)) * L, math.sin(a + r.uniform(-0.25, 0.25)) * L * 0.45))
            c.line(pts, rgba((30, 22, 16), 210), 1.1)
        for k in range(6):
            a = r.uniform(0, 2 * math.pi)
            c.shaded_ellipse(math.cos(a) * 16, math.sin(a) * 6, 2.0, 1.4, rgb("#8a8378"), dark=0.4, ew=0.25)
    im = c.img.filter(ImageFilter.GaussianBlur(1.2)) if not crack else c.img
    c.img = im
    return c.result(outline=0), (35 * S2, 17 * S2)


def frost_patch():
    c = Canvas(44, 20, (22, 10), out_scale=S2, ss=2)
    r = random.Random(4)
    c.ellipse(0, 0, 18, 7, rgba((200, 235, 255), 120))
    for k in range(10):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(4, 16)
        x, y = math.cos(a) * d, math.sin(a) * d * 0.4
        c.poly([(x - 1.2, y), (x, y - r.uniform(3, 6)), (x + 1.2, y)], rgba((225, 248, 255), 220))
    return c.result(outline=0), (22 * S2, 10 * S2)


def goo_patch():
    c = Canvas(50, 22, (25, 11), out_scale=S2, ss=2)
    r = random.Random(6)
    for k in range(8):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(0, 10)
        c.ellipse(math.cos(a) * d, math.sin(a) * d * 0.4, r.uniform(5, 10), r.uniform(2.5, 4), rgba((80, 140, 50), 120))
    return c.result(outline=0), (25 * S2, 11 * S2)


# ---------------------------------------------------------------- projectiles

def _shaft(c, head_col, fletch=rgb("#d8d1c0")):
    c.line([(-10, 0), (7, 0)], rgb("#6b5236"), 0.75)
    c.poly([(7, -1.3), (11, 0), (7, 1.3)], head_col)
    c.poly([(-10, 0), (-6.5, -1.8), (-4.8, -1.8), (-7.5, 0)], fletch)
    c.poly([(-10, 0), (-6.5, 1.8), (-4.8, 1.8), (-7.5, 0)], shade(fletch, 0.85))


def arrow(kind="base"):
    c = Canvas(26, 10, (13, 5), out_scale=S2, ss=4)
    if kind == "fire":
        glow(c, 9, 0, 6, (255, 130, 40), 220)
        _shaft(c, rgb("#ffcc66"), rgb("#8e2a22"))
        c.ellipse(9, 0, 2.2, 1.6, rgb("#fff0b0"))
    elif kind == "ice":
        glow(c, 9, 0, 5, (140, 215, 255), 200)
        _shaft(c, rgb("#d6f3ff"), rgb("#bcd6ea"))
    else:
        _shaft(c, rgb("#a3a9b0"))
    return c.result(outline=0.5 if kind == "base" else 0.4), (13 * S2, 5 * S2)


def flask():
    c = Canvas(14, 16, (7, 9), out_scale=S2, ss=4)
    c.shaded_poly([(-1.2, -6), (1.2, -6), (1.2, -3), (4.2, 1.5), (3.2, 4.5), (-3.2, 4.5), (-4.2, 1.5), (-1.2, -3)],
                  rgb("#9fd06f"), dark=0.5, light=1.5, ew=0.35)
    c.poly([(-3.6, 1.5), (3.6, 1.5), (3.0, 4.0), (-3.0, 4.0)], rgba((70, 160, 50), 220))
    c.shaded_poly([(-1.4, -6.5), (1.4, -6.5), (1.4, -8), (-1.4, -8)], rgb("#7a5a3a"), ew=0.25)
    glow(c, 0, 1, 7, (140, 230, 90), 110)
    return c.result(outline=0.5), (7 * S2, 9 * S2)


def firepot():
    c = Canvas(18, 18, (9, 10), out_scale=S2, ss=4)
    glow(c, 0, -2, 9, (255, 130, 40), 180)
    c.shaded_ellipse(0, 0, 4.6, 4.3, rgb("#2b2522"), dark=0.4, light=1.6, ew=0.35)
    c.shaded_poly([(-1.6, -4), (1.6, -4), (1.4, -5.6), (-1.4, -5.6)], rgb("#3a302a"), ew=0.25)
    c.ellipse(0, -5.8, 1.6, 0.8, rgb("#ffd27a"))
    return c.result(outline=0.5), (9 * S2, 10 * S2)


def boulder(r_=4.6, seed=3, col=rgb("#7d786f")):
    sz = int(r_ * 3.6)
    c = Canvas(sz, sz, (sz / 2, sz / 2), out_scale=S2, ss=4)
    r = random.Random(seed)
    pts = [(math.cos(a) * r_ * r.uniform(0.85, 1.1), math.sin(a) * r_ * 0.95 * r.uniform(0.85, 1.1))
           for a in np.linspace(0, 2 * math.pi, 11, endpoint=False)]
    tex_poly(c, pts, "stone", col, seed, dark=0.45, light=1.25)
    return c.result(), (sz / 2 * S2, sz / 2 * S2)


def beam():
    def f(x, y, d):
        core = np.clip(1 - np.abs(y) * 4.0, 0, 1)
        halo = np.clip(1 - np.abs(y), 0, 1) ** 2 * 0.55
        ends = np.clip((1 - np.abs(x)) * 6, 0, 1)
        return np.clip(core + halo, 0, 1) * ends * 255
    a = _soft((48, 14), f)
    lum = _soft((48, 14), lambda x, y, d: 200 + 55 * np.clip(1 - np.abs(y) * 3, 0, 1))
    return _rgba(lum, lum, 255, a), (0, 7)


def pillar():
    def f(x, y, d):
        return np.clip(1 - np.abs(x), 0, 1) ** 1.8 * np.clip((y + 1) / 2, 0, 1) ** 0.6 * 255
    return _rgba(255, 255, 255, _soft((32, 128), f)), (16, 128)


def build_spot():
    """Cleared earth plot with a few marker stones: reads as 'build here' without a signpost."""
    c = Canvas(84, 44, (42, 22), out_scale=2 * 1.25, ss=4)
    r = random.Random(5)
    size = c.img.size
    e = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(e)
    for _ in range(26):
        a = r.uniform(0, 2 * math.pi)
        k = r.uniform(0.1, 0.6)
        cx, cy = math.cos(a) * 30 * k, math.sin(a) * 11 * k
        rr = r.uniform(0.35, 0.5)
        d.ellipse([c.P(cx - 30 * rr, cy - 11 * rr), c.P(cx + 30 * rr, cy + 11 * rr)],
                  fill=rgba(shade((126, 100, 68), r.uniform(0.85, 1.1)), 235))
    c.img = e.filter(ImageFilter.GaussianBlur(2.2 * c.k))
    c.d = ImageDraw.Draw(c.img)
    for k in range(11):
        a = k * 2 * math.pi / 11 + r.uniform(-0.12, 0.12)
        x, y = math.cos(a) * 29, math.sin(a) * 11
        s = r.uniform(2.0, 3.0)
        c.shaded_poly([(x - s, y + s * 0.4), (x - s * 0.6, y - s * 0.7), (x + s * 0.7, y - s * 0.6),
                       (x + s, y + s * 0.4), (x, y + s * 0.8)], shade(rgb("#a49b8c"), r.uniform(0.85, 1.1)),
                      dark=0.5, light=1.3, ew=0.3)
    for k in range(20):
        x, y = r.uniform(-18, 18), r.uniform(-6, 6)
        c.ellipse(x, y, 0.7, 0.45, rgba((150, 132, 104), 220))
    return c.result(outline=0), (42 * 2 * 1.25, 22 * 2 * 1.25)


# ---------------------------------------------------------------- evolution icons

ICON_FG = rgb("#f1d488")


def _ico(fn):
    c = Canvas(56, 56, (28, 28), out_scale=2, ss=4)
    fn(c)
    return c.result(), (56, 56)


def ic_fire(c):
    glow(c, 0, 2, 16, (255, 120, 40), 150)
    c.poly([(0, -16), (9, 0), (7, 11), (0, 15), (-7, 11), (-9, 0), (-3, -4)], rgb("#e2531f"))
    c.poly([(0, -6), (5, 4), (3, 11), (-3, 11), (-5, 4)], rgb("#ffb347"))
    c.poly([(0, 2), (2.4, 7), (0, 11), (-2.4, 7)], rgb("#fff0b0"))


def ic_frost(c):
    glow(c, 0, 0, 16, (140, 210, 255), 120)
    for a in range(3):
        ang = a * math.pi / 3 + math.pi / 2
        dx, dy = math.cos(ang) * 15, math.sin(ang) * 15
        c.line([(-dx, -dy), (dx, dy)], rgb("#e6f7ff"), 2.4)
        for sg in (-1, 1):
            bx, by = dx * 0.6 * sg, dy * 0.6 * sg
            px, py = -dy * 0.25, dx * 0.25
            c.line([(bx + px, by + py), (bx * 1.25, by * 1.25), (bx - px, by - py)], rgb("#bfe8ff"), 1.4)


def ic_guard(c):
    c.shaded_poly([(-13, -14), (13, -14), (12, 3), (0, 16), (-12, 3)], rgb("#8995a3"), dark=0.4, light=1.4, ew=0.8)
    c.line([(-13, -14), (13, -14), (12, 3), (0, 16), (-12, 3), (-13, -14)], ICON_FG, 1.6)
    c.shaded_poly([(-5, -8), (5, -8), (4, 6), (-4, 6)], rgb("#4a5868"), ew=0.4)
    for k in (-3, 0, 3):
        c.poly([(k - 1.2, -8), (k + 1.2, -8), (k + 1.2, -11), (k - 1.2, -11)], rgb("#4a5868"))


def ic_blade(c):
    for sg in (-1, 1):
        pts = [(sg * (-13 + i * 4.6), 13 - i * 5.2 - i * i * 0.18) for i in range(7)]
        c.line(pts, rgb("#e4e7ea"), 2.4)
        c.line([(sg * -16, 9), (sg * -9, 15)], rgb("#c9a447"), 2.0)
    c.ellipse(0, 4, 2.2, 2.2, rgb("#9c2a22"))


def ic_storm(c):
    glow(c, 0, 0, 16, (150, 200, 255), 140)
    c.poly([(4, -17), (-8, 1), (-1, 1), (-5, 17), (9, -3), (2, -3), (7, -17)], rgb("#e6f2ff"))
    c.line([(4, -17), (-8, 1), (-1, 1), (-5, 17)], rgb("#8fb7e8"), 0.6)


def ic_venom(c):
    glow(c, 0, 4, 15, (140, 230, 90), 120)
    c.shaded_poly([(-2.5, -14), (2.5, -14), (2.5, -6), (10, 7), (8, 13), (-8, 13), (-10, 7), (-2.5, -6)],
                  rgb("#9fd06f"), dark=0.45, light=1.5, ew=0.6)
    c.poly([(-9, 7), (9, 7), (7.5, 12), (-7.5, 12)], rgb("#4f9a35"))
    c.ellipse(-2, 9, 1.6, 1.6, rgb("#d8f5b8"))
    c.ellipse(3, 6, 1.1, 1.1, rgb("#d8f5b8"))


def ic_naphtha(c):
    glow(c, 0, -6, 13, (255, 130, 40), 160)
    c.shaded_ellipse(0, 5, 11, 10, rgb("#3a302a"), dark=0.4, light=1.6, ew=0.6)
    c.poly([(-4, -5), (4, -5), (3, -9), (-3, -9)], rgb("#3a302a"))
    c.poly([(0, -20), (5, -11), (2, -7), (-2, -7), (-5, -11)], rgb("#ffb347"))
    c.poly([(0, -14), (2, -9), (-2, -9)], rgb("#fff0b0"))


def ic_crusher(c):
    r = random.Random(4)
    pts = [(math.cos(a) * 14 * r.uniform(0.85, 1.05), 2 + math.sin(a) * 13 * r.uniform(0.85, 1.05))
           for a in np.linspace(0, 2 * math.pi, 11, endpoint=False)]
    tex_poly(c, pts, "stone", rgb("#9a958c"), 3, dark=0.4, light=1.3)
    for k in range(3):
        c.line([(-18 + k * 3, -12 - k * 3), (-10 + k * 3, -6 - k * 3)], ICON_FG, 1.4)


# ---------------------------------------------------------------- skill icons

def _arrow_ico(c, x0, y0, x1, y1, head, shaft=rgb("#d9c7a0"), w=1.6):
    c.line([(x0, y0), (x1, y1)], shaft, w)
    ang = math.atan2(y1 - y0, x1 - x0)
    hx, hy = math.cos(ang), math.sin(ang)
    c.poly([(x1 + hx * 5, y1 + hy * 5), (x1 - hy * 3, y1 + hx * 3), (x1 + hy * 3, y1 - hx * 3)], head)
    for k in (-1, 1):
        c.line([(x0, y0), (x0 - hx * 4 - hy * 3 * k, y0 - hy * 4 + hx * 3 * k)], rgb("#c9473a"), 1.2)


def ic_embers(c):
    glow(c, 0, 4, 15, (255, 110, 30), 160)
    for x, y, r_ in ((-7, 8, 5), (4, 10, 6), (8, 2, 4), (-2, 1, 4.5)):
        c.shaded_ellipse(x, y, r_, r_ * 0.8, rgb("#e2531f"), dark=0.5, light=1.6, ew=0.3)
        c.ellipse(x - r_ * 0.2, y - r_ * 0.2, r_ * 0.45, r_ * 0.35, rgb("#ffd27a"))
    for k in range(6):
        c.ellipse(-10 + k * 4, -8 - (k % 3) * 4, 1.0, 1.0, rgb("#ffcf6a"))


def ic_fire_volley(c):
    glow(c, 0, 0, 16, (255, 120, 40), 120)
    for k in range(3):
        y = -9 + k * 9
        _arrow_ico(c, -15, y + 4, 9, y - 4, rgb("#ffb347"))
        c.line([(-15, y + 4), (-21, y + 6)], rgba(rgb("#ff8a2a"), 200), 2.2)


def ic_biting_cold(c):
    glow(c, 0, 0, 15, (140, 210, 255), 110)
    c.shaded_poly([(-14, 8), (-6, -14), (0, 2), (6, -12), (14, 8)], rgb("#bfe8ff"), dark=0.5, light=1.4, ew=0.6)
    for x in (-8, 0, 8):
        c.poly([(x - 2, 8), (x + 2, 8), (x, 16)], rgb("#e6f7ff"))


def ic_ice_lock(c):
    c.shaded_poly([(-12, -14), (12, -14), (14, 14), (-14, 14)], rgb("#9fd4f2"), dark=0.55, light=1.5, ew=0.7)
    c.line([(-8, -8), (6, 10)], rgba(rgb("#ffffff"), 180), 1.2)
    c.ellipse(0, 0, 5, 6, rgb("#3a4a5c"))
    c.line([(-12, -14), (12, -14), (14, 14), (-14, 14), (-12, -14)], ICON_FG, 1.4)


def ic_steel_wall(c):
    for k, x in enumerate((-9, 0, 9)):
        c.shaded_poly([(x - 6, -12), (x + 6, -12), (x + 5, 6), (x, 14), (x - 5, 6)], rgb("#8995a3"), dark=0.4, light=1.4, ew=0.6)
        c.line([(x, -10), (x, 10)], ICON_FG, 1.0)


def ic_thorns(c):
    c.shaded_poly([(-12, -13), (12, -13), (11, 3), (0, 15), (-11, 3)], rgb("#6e7b88"), dark=0.4, light=1.4, ew=0.8)
    for a in range(10):
        ang = a * math.pi / 5
        x, y = math.cos(ang) * 13, math.sin(ang) * 13
        c.poly([(x * 0.8, y * 0.8), (x * 1.35, y * 1.35), (x * 0.8 - y * 0.15, y * 0.8 + x * 0.15)], rgb("#e4e7ea"))


def ic_whirlwind(c):
    for k in range(3):
        r_ = 15 - k * 4.5
        pts = [(math.cos(a) * r_, math.sin(a) * r_ * 0.75) for a in np.linspace(0.3 + k, 0.3 + k + 4.6, 14)]
        c.line(pts, [rgb("#e4e7ea"), rgb("#c9cfd6"), rgb("#9ea7b2")][k], 2.2 - k * 0.4)
    c.line([(10, -10), (15, -15)], rgb("#c9a447"), 2.0)


def ic_deep_cut(c):
    for k in range(3):
        c.line([(-12 + k * 6, -14), (-4 + k * 6, 14)], rgb("#b22a22"), 2.4)
    for k in range(5):
        c.ellipse(-8 + k * 4, 8 + (k % 2) * 5, 1.4, 2.0, rgb("#7a1410"))


def ic_fork(c):
    glow(c, 0, 0, 15, (150, 200, 255), 130)
    c.line([(-14, -14), (-2, -2), (-8, 4), (4, 15)], rgb("#e6f2ff"), 2.0)
    c.line([(-2, -2), (12, -10)], rgb("#e6f2ff"), 1.6)
    c.line([(-8, 4), (13, 6)], rgb("#e6f2ff"), 1.4)


def ic_static(c):
    glow(c, 0, 0, 16, (150, 200, 255), 150)
    c.ellipse(0, 0, 14, 14, rgba(rgb("#8fb7e8"), 90), edge=rgb("#e6f2ff"), ew=1.2)
    for a in range(6):
        ang = a * math.pi / 3
        x, y = math.cos(ang), math.sin(ang)
        c.line([(x * 4, y * 4), (x * 9 + y * 3, y * 9 - x * 3), (x * 14, y * 14)], rgb("#e6f2ff"), 1.3)


def ic_corrode(c):
    c.shaded_poly([(-12, -13), (12, -13), (11, 3), (0, 15), (-11, 3)], rgb("#7d8a6a"), dark=0.4, light=1.3, ew=0.6)
    for x, y, r_ in ((-4, -4, 4), (5, 2, 3), (-1, 8, 2.5)):
        c.ellipse(x, y, r_, r_ * 0.8, rgb("#9fd06f"), edge=rgb("#3f6a25"), ew=0.5)
    for k in range(3):
        c.ellipse(-6 + k * 6, 14 + k * 1.5, 1.2, 2.0, rgb("#9fd06f"))


def ic_miasma(c):
    glow(c, 0, 2, 16, (140, 230, 90), 120)
    for x, y, r_ in ((-7, 4, 8), (6, 2, 9), (0, -6, 8), (2, 9, 7)):
        c.ellipse(x, y, r_, r_ * 0.75, rgba(rgb("#8fbf5a"), 170))
    c.ellipse(-2, -1, 2.2, 1.6, rgb("#1e2a14"))
    c.ellipse(4, -1, 2.2, 1.6, rgb("#1e2a14"))


def ic_sticky(c):
    glow(c, 0, 6, 15, (255, 120, 40), 140)
    c.shaded_ellipse(0, 8, 15, 6, rgb("#2a2420"), dark=0.6, light=1.8, ew=0.4)
    for x in (-8, -1, 6):
        c.poly([(x - 3, 6), (x + 3, 6), (x + 1, -6), (x - 0.5, -12)], rgb("#ff9a3a"))
        c.poly([(x - 1.2, 5), (x + 1.2, 5), (x, -2)], rgb("#fff0b0"))


def ic_hellrain(c):
    glow(c, 0, 0, 16, (255, 120, 40), 120)
    for x, y in ((-9, -8), (2, -12), (10, -2), (-3, 4)):
        c.shaded_ellipse(x, y, 4.2, 4.0, rgb("#3a302a"), dark=0.4, light=1.6, ew=0.4)
        c.line([(x - 3, y - 4), (x - 8, y - 10)], rgb("#ffb347"), 2.0)
    c.ellipse(0, 14, 13, 3, rgba(rgb("#ff7a2a"), 200))


def ic_quake(c):
    c.shaded_poly([(-15, 4), (15, 4), (15, 12), (-15, 12)], rgb("#8b7b62"), dark=0.4, light=1.3, ew=0.6)
    c.line([(-12, 4), (-6, 10), (0, 5), (5, 11), (12, 4)], rgb("#2a2018"), 1.5)
    for k in range(3):
        c.line([(-10 + k * 8, -4), (-8 + k * 8, -10), (-6 + k * 8, -4)], ICON_FG, 1.4)


def ic_rockfall(c):
    r = random.Random(9)
    for x, y, r_ in ((-8, -6, 5.5), (6, -10, 4.5), (2, 4, 6.5), (-6, 10, 3.5)):
        pts = [(x + math.cos(a) * r_ * r.uniform(0.8, 1.05), y + math.sin(a) * r_ * r.uniform(0.8, 1.05))
               for a in np.linspace(0, 2 * math.pi, 8, endpoint=False)]
        tex_poly(c, pts, "stone", rgb("#9a958c"), 3, dark=0.4, light=1.3)
    for k in range(3):
        c.line([(-16 + k * 5, -16), (-12 + k * 5, -10)], ICON_FG, 1.2)


def _arc_pts(cx, cy, r, a0, a1, n=12):
    return [(cx + math.cos(a) * r, cy + math.sin(a) * r) for a in np.linspace(a0, a1, n)]


def ic_bolt(c):
    """Storm: a heavy layered thundercloud and a forked, glowing bolt."""
    glow(c, 2, 8, 18, (120, 180, 255), 170)
    # bolt (behind the cloud's lower edge so it seems to fall out of it)
    main = [(3, -4), (-5, 6), (1, 6), (-6, 19), (10, 1), (3, 1), (9, -4)]
    c.poly([(x + 0.8, y + 0.8) for x, y in main], rgba(rgb("#1d3a66"), 200))
    c.poly(main, rgb("#cfe6ff"))
    c.poly([(4, -3), (-2, 5), (2, 5), (-3, 13), (6, 2), (2, 2), (6, -3)], rgb("#ffffff"))
    c.line([(-5, 6), (-11, 12), (-13, 17)], rgb("#bcdcff"), 1.1)
    c.line([(1, 9), (7, 13)], rgb("#bcdcff"), 0.9)
    # cloud: dark underside, lit tops
    for x, y, r_ in ((-10, -8, 7.5), (9, -8, 7.5), (-2, -13, 9), (2, -6, 9.5), (-8, -4, 6.5), (10, -3, 6)):
        c.shaded_ellipse(x, y, r_, r_ * 0.78, rgb("#4f5b6e"), dark=0.45, light=1.55, ew=0.5)
    c.ellipse(-3, -15, 4.5, 2.0, rgba(rgb("#c9d3e2"), 170))
    c.ellipse(7, -11, 3.5, 1.5, rgba(rgb("#c9d3e2"), 140))


def ic_meteor(c):
    """Fireball: a cracked boulder with molten seams and a long burning tail."""
    glow(c, 5, 5, 17, (255, 110, 30), 190)
    # tail from the upper left, three tapering layers
    for w_, col, a in ((11, "#a8231a", 210), (7.5, "#f0641e", 230), (4, "#ffc04a", 240)):
        tail = [(-19, -15), (-15, -18), (5 - w_ * 0.35, -3 - w_), (5 + w_, 5 + w_ * 0.35)]
        c.poly([(-17, -19), (-20, -14), (5 - w_ * 0.8, 5 + w_ * 0.5), (5 + w_ * 0.5, 5 - w_ * 0.8)], rgba(rgb(col), a))
    for x, y in ((-12, -7), (-7, -15), (-15, -12)):
        c.ellipse(x, y, 1.2, 1.2, rgb("#ffd27a"))
    # boulder
    rnd = random.Random(4)
    pts = [(6 + math.cos(a) * 9.5 * rnd.uniform(0.86, 1.06), 6 + math.sin(a) * 9 * rnd.uniform(0.86, 1.06))
           for a in np.linspace(0, 2 * math.pi, 11, endpoint=False)]
    tex_poly(c, pts, "stone", rgb("#4b3b32"), 7, dark=0.35, light=1.25)
    for seg in (((1, 3), (5, 6), (4, 11)), ((8, 0), (9, 5), (13, 8)), ((5, 6), (9, 5))):
        c.line(list(seg), rgb("#ff8a1e"), 1.5)
        c.line(list(seg), rgb("#ffe08a"), 0.6)
    c.ellipse(2, 2, 3, 2.2, rgba(rgb("#ffb050"), 120))


def ic_blizzard(c):
    """Ice storm: a cluster of sharp ice crystals with a cold halo and snow."""
    glow(c, 0, 2, 18, (150, 215, 255), 170)
    for ang, ln, wd in ((-90, 17, 4.2), (-35, 13, 3.4), (-145, 13, 3.4), (15, 10, 3.0), (165, 10, 3.0)):
        a = math.radians(ang)
        tip = (math.cos(a) * ln, 4 + math.sin(a) * ln)
        nx, ny = -math.sin(a) * wd, math.cos(a) * wd
        base = (math.cos(a) * 2, 4 + math.sin(a) * 2)
        mid = (base[0] + math.cos(a) * ln * 0.55, base[1] + math.sin(a) * ln * 0.55)
        pts = [(base[0] + nx * 0.6, base[1] + ny * 0.6), (mid[0] + nx, mid[1] + ny), tip,
               (mid[0] - nx, mid[1] - ny), (base[0] - nx * 0.6, base[1] - ny * 0.6)]
        c.shaded_poly(pts, rgb("#9fd6f5"), dark=0.55, light=1.45, ew=0.5)
        c.line([base, tip], rgba(rgb("#ffffff"), 200), 0.7)
    c.shaded_poly([(-6, 10), (6, 10), (9, 16), (-9, 16)], rgb("#7fb6d8"), dark=0.5, light=1.3, ew=0.5)
    for x, y in ((-14, -10), (13, -12), (-16, 4), (16, 2), (-6, -16), (8, -17)):
        c.ellipse(x, y, 1.3, 1.3, rgb("#ffffff"))


def ic_merc(c):
    """Sellswords: a gold-trimmed great helm over two crossed longswords."""
    for sg in (-1, 1):
        c.line([(sg * -15, 16), (sg * 14, -15)], rgb("#2a2a2e"), 3.6)
        c.line([(sg * -15, 16), (sg * 14, -15)], rgb("#dfe3e8"), 2.4)
        c.line([(sg * -15, 16), (sg * 2, -2)], rgb("#9aa2ab"), 1.0)
        c.line([(sg * -13, 8), (sg * -6, 15)], rgb("#c9a447"), 2.6)
        c.ellipse(sg * -16, 17, 1.8, 1.8, rgb("#c9a447"))
    helm = [(-9, -9), (-6, -14), (6, -14), (9, -9), (9.5, 7), (5, 11), (-5, 11), (-9.5, 7)]
    c.shaded_poly(helm, rgb("#8d96a1"), dark=0.4, light=1.5, ew=0.7)
    c.poly([(-8, -3), (8, -3), (8, -0.5), (-8, -0.5)], rgb("#16181c"))           # eye slit
    c.poly([(-1, 0.5), (1, 0.5), (1, 9), (-1, 9)], rgb("#16181c"))              # breath line
    c.shaded_poly([(-1.6, -14), (1.6, -14), (1.6, -3), (-1.6, -3)], rgb("#d9a93c"), dark=0.5, light=1.5, ew=0.4)
    c.line([(-9.5, 7), (-5, 11), (5, 11), (9.5, 7)], rgb("#d9a93c"), 1.3)


def ic_horn(c):
    """War horn: a curved ivory horn with gold bands and a leather strap,
    and the call rolling out of its bell."""
    glow(c, 8, -2, 16, (255, 200, 110), 120)
    # centre line of the horn: from the mouthpiece (lower left) curling up to the bell
    path = [(-15, 12), (-11, 9), (-6, 5), (-1, 1), (4, -3), (8, -7), (11, -11)]
    top, bot = [], []
    for i, (x, y) in enumerate(path):
        w_ = 1.2 + i * 1.05
        if i < len(path) - 1:
            dx, dy = path[i + 1][0] - x, path[i + 1][1] - y
        else:
            dx, dy = x - path[i - 1][0], y - path[i - 1][1]
        ln = math.hypot(dx, dy)
        nx, ny = -dy / ln, dx / ln
        top.append((x + nx * w_, y + ny * w_))
        bot.append((x - nx * w_, y - ny * w_))
    c.line([(-12, 10), (-6, 15), (3, 13), (8, 4)], rgb("#5a3520"), 1.8)   # strap
    c.shaded_poly(top + bot[::-1], rgb("#e6d7b2"), dark=0.5, light=1.3, ew=0.6)
    c.shaded_ellipse(11, -11, 4.0, 6.6, rgb("#d9a93c"), dark=0.45, light=1.5, ew=0.5)   # bell rim
    c.ellipse(11.6, -11.4, 2.2, 4.4, rgb("#3a2614"))
    for i in (2, 4):
        (x1, y1), (x2, y2) = top[i], bot[i]
        c.line([(x1, y1), (x2, y2)], rgb("#c9a447"), 1.8)
    c.ellipse(-15.5, 12.5, 1.7, 1.7, rgb("#c9a447"))
    for k, r_ in enumerate((6, 10)):
        c.line(_arc_pts(13, -13, r_, -1.25, 0.35, 9), rgba(ICON_FG, 230 - k * 60), 1.4)


def ic_exit(c):
    """Leave the battle: an open oak door in a stone arch, the way out lit,
    a gold arrow stepping through it."""
    arch = [(-12, 15), (-12, -6), (-9, -12), (-4, -15), (4, -15), (9, -12), (12, -6), (12, 15)]
    c.shaded_poly(arch, rgb("#8f8a80"), dark=0.45, light=1.35, ew=0.8)
    inner = [(-8, 15), (-8, -5), (-5, -10), (0, -11.5), (5, -10), (8, -5), (8, 15)]
    c.poly(inner, rgb("#ffe3a0"))
    glow(c, 0, 2, 10, (255, 220, 140), 150)
    # the door swung open towards us, hinged on the left
    door = [(-8, 15), (-8, -5), (-14, -8), (-14, 17)]
    c.shaded_poly(door, rgb("#7a4a26"), dark=0.5, light=1.3, ew=0.6)
    for y in (-1, 6, 12):
        c.line([(-13.5, y - 1.5), (-8.5, y)], rgb("#3e2412"), 1.0)
    c.ellipse(-12.5, 5, 0.9, 0.9, rgb("#d9a93c"))
    # the way out
    c.line([(-3, 4), (9, 4)], rgb("#3a2614"), 4.6)
    c.poly([(16, 4), (7, -4), (7, 12)], rgb("#3a2614"))
    c.line([(-3, 4), (9, 4)], rgb("#d9a93c"), 2.6)
    c.poly([(14.5, 4), (8, -2), (8, 10)], rgb("#f1c45a"))


def meteor_rock():
    c = Canvas(40, 40, (20, 20), out_scale=2, ss=4)
    glow(c, 0, 0, 18, (255, 130, 40), 190)
    c.shaded_ellipse(0, 0, 9, 8.5, rgb("#3d302a"), dark=0.4, light=1.5, ew=0.6)
    for x, y in ((-3, -2), (3, 2), (1, -4)):
        c.ellipse(x, y, 2.2, 1.6, rgb("#ff8a2a"))
    return c.result(), (40, 40)


SKILL_ICONS = {"ic_embers": ic_embers, "ic_fire_volley": ic_fire_volley, "ic_biting_cold": ic_biting_cold,
               "ic_ice_lock": ic_ice_lock, "ic_steel_wall": ic_steel_wall, "ic_thorns": ic_thorns,
               "ic_whirlwind": ic_whirlwind, "ic_deep_cut": ic_deep_cut, "ic_fork": ic_fork, "ic_static": ic_static,
               "ic_corrode": ic_corrode, "ic_miasma": ic_miasma, "ic_sticky": ic_sticky, "ic_hellrain": ic_hellrain,
               "ic_quake": ic_quake, "ic_rockfall": ic_rockfall,
               "ic_bolt": ic_bolt, "ic_meteor": ic_meteor, "ic_blizzard": ic_blizzard, "ic_merc": ic_merc,
               "ic_horn": ic_horn, "ic_exit": ic_exit}


def ice_spike():
    """A clump of ice shards bursting out of the ground (frost spell)."""
    c = Canvas(40, 44, (20, 38), out_scale=2, ss=4)
    glow(c, 0, -10, 16, (150, 210, 255), 110)
    c.ellipse(0, 1, 13, 3.5, rgba(rgb("#bfe6ff"), 140))
    for (x, h, w, lean, col) in ((-8, 18, 3.6, -4, "#9fd3f5"), (7, 20, 3.8, 4, "#a8daf8"),
                                 (-3, 30, 4.6, -1, "#c9ecff"), (3, 25, 4.2, 2, "#b6e2fb"), (0, 14, 3.0, 0, "#e2f6ff")):
        tip = (x + lean, -h)
        c.shaded_poly([(x - w, 1), (x - w * 0.3, -h * 0.55), tip, (x + w * 0.4, -h * 0.5), (x + w, 1)],
                      rgb(col), dark=0.55, light=1.7, ew=0.35)
        c.line([(x - w * 0.15, -1), tip], rgba(rgb("#ffffff"), 200), 0.5)
    return c.result(outline=0.6), (40, 44)


EVO_ICONS = {"ic_fire": ic_fire, "ic_frost": ic_frost, "ic_guard": ic_guard, "ic_blade": ic_blade,
             "ic_storm": ic_storm, "ic_venom": ic_venom, "ic_naphtha": ic_naphtha, "ic_crusher": ic_crusher}


def all_fx():
    out = {
        "p_dot": p_dot(), "p_spark": p_spark(), "p_glint": p_glint(), "p_drop": p_drop(), "p_shard": p_shard(),
        "p_chunk": p_chunk(), "p_feather": p_feather(), "p_bubble": p_bubble(),
        "p_puff0": p_puff(1), "p_puff1": p_puff(2), "p_puff2": p_puff(3),
        "d_scorch": scorch(False), "d_crack": scorch(True), "d_frost": frost_patch(), "d_goo": goo_patch(),
        "arrow": arrow(), "fire_arrow": arrow("fire"), "ice_arrow": arrow("ice"), "flask": flask(),
        "firepot": firepot(), "stone": boulder(), "boulder": boulder(6.4, 5, rgb("#77726a")), "beam": beam(), "shock": shock_ring(), "flare": flare(),
        "pillar": pillar(), "spot": build_spot(), "meteor": meteor_rock(), "ice_spike": ice_spike(),
    }
    for i in range(3):
        out["d_splat%d" % i] = splat(i + 1)
    for name, fn in (("flame", flame_frames), ("fburst", fburst_frames), ("splash", splash_frames),
                     ("blast", blast_frames), ("dust", dust_frames), ("spark", spark_frames), ("heal", heal_frames)):
        for i, f in enumerate(fn()):
            out["%s_%d" % (name, i)] = f
    for k, fn in EVO_ICONS.items():
        out[k] = _ico(fn)
    for k, fn in SKILL_ICONS.items():
        out[k] = _ico(fn)
    return out
