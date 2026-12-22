"""Bakes the battle map backgrounds (assets/art/map_XX.jpg).

The map covers world x -160..1440, y 0..720 (wider than 16:9 so 20:9
phones see scenery, not black bars) at MS pixels per world pixel.
"""
import math
import json
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
import levelgeo as lg
from art_lib import (Canvas, rgb, shade, mix, rgba, value_noise, dist_field, smoothstep,
                     soft_shadow)

MS = 1.5
X0 = -160
W_WORLD, H_WORLD = 1600, 720
W, H = int(W_WORLD * MS), int(H_WORLD * MS)
OUT = os.path.join(lg.ROOT, "assets", "art")

TREE_K = 1.45

THEMES = {
    "meadow": dict(g=["#47702a", "#577f31", "#6a903a", "#7e9f46"], road="#d9b676", road_dark="#b38a51",
                   edge="#6a7a3a", tree="#2c5e2b", tree2="#447833", rock="#a39d93", line="#6e4f2c"),
    "river": dict(g=["#456e29", "#557d30", "#678d39", "#7a9c45"], road="#d4b072", road_dark="#ad854d",
                  edge="#66773a", tree="#285a2c", tree2="#3f7432", rock="#a09a90", line="#6e4f2c"),
    "marsh": dict(g=["#3c4527", "#48512d", "#555d35", "#646a3f"], road="#a08c62", road_dark="#6f5d3e",
                  edge="#4c5030", tree="#34482a", tree2="#4c5c32", rock="#7a7a6c", line="#4a3a26"),
    "snow": dict(g=["#c4d2e0", "#d8e3ec", "#e9f0f6", "#f8fbfd"], road="#b9a68a", road_dark="#8e7a60",
                 edge="#a9bccd", tree="#2b6150", tree2="#3a7562", rock="#8d93a0", line="#5e4b38"),
}


HOUSES = {}   # level -> roadside farmhouse positions (world units), for the hermit healer


def to_px(p):
    return ((p[0] - X0) * MS, p[1] * MS)


# ---------------------------------------------------------------- props

def make_tree(seed, theme):
    r = random.Random(seed)
    th = THEMES[theme]
    c = Canvas(90, 110, (45, 96), out_scale=MS * TREE_K, ss=3)
    if theme == "snow":
        # Fir: stacked tiers, snow on the lit side.
        h = r.uniform(58, 80)
        c.shaded_poly([(-3, 0), (3, 0), (2.5, -14), (-2.5, -14)], rgb("#6e4627"))
        tiers = 5
        for i in range(tiers):
            k = i / (tiers - 1)
            y = -10 - k * (h - 18)
            wdt = 22 - k * 16 + r.uniform(-2, 2)
            top = y - 20 + k * 4
            base = shade(rgb(th["tree"]), 0.9 + 0.2 * r.random())
            c.shaded_poly([(-wdt, y), (wdt, y + 2), (r.uniform(-2, 2), top)], base, dark=0.55, light=1.12)
            c.poly([(-wdt + 2, y - 1), (-wdt * 0.2, y - 4), (r.uniform(-2, 2) - 1, top + 3)],
                   rgba(rgb("#e9eef2"), 215))
        return c.result(), (45 * MS * TREE_K, 96 * MS * TREE_K)
    if theme == "marsh" and r.random() < 0.45:
        # Dead swamp tree: bare, twisted, grey-brown limbs.
        bark = shade(rgb("#5a4a3a"), r.uniform(0.85, 1.1))
        h = r.uniform(44, 62)
        lean = r.uniform(-6, 6)
        c.shaded_poly([(-4.5, 0), (4.5, 0), (2 + lean * 0.5, -h * 0.55), (lean, -h), (-2 + lean * 0.4, -h * 0.55)],
                      bark, dark=0.45, light=1.25)
        for k in range(r.randint(4, 6)):
            y0 = -h * r.uniform(0.4, 0.9)
            x0 = lean * (-y0 / h)
            sg = r.choice((-1, 1))
            L = r.uniform(10, 20)
            mx, my = x0 + sg * L * 0.6, y0 - L * 0.35
            ex, ey = x0 + sg * L, y0 - L * r.uniform(0.5, 0.9)
            c.line([(x0, y0), (mx, my), (ex, ey)], shade(bark, 0.85), r.uniform(1.4, 2.2))
            c.line([(mx, my), (mx + sg * 4, my - 6)], shade(bark, 0.8), 0.9)
        # hanging moss
        for k in range(6):
            x = lean * 0.6 + r.uniform(-14, 14)
            y = -h * r.uniform(0.55, 0.85)
            c.line([(x, y), (x + r.uniform(-1, 1), y + r.uniform(6, 12))], rgba(rgb("#6f7a4a"), 190), 1.1)
        return c.result(), (45 * MS * TREE_K, 96 * MS * TREE_K)
    # Broadleaf: trunk + clustered canopy, with per-tree size and hue variation.
    c.shaded_poly([(-3.5, 0), (3.5, 0), (2.5, -20), (-2.5, -20)], rgb("#6e4627"))
    c.line([(0, -14), (-6, -26)], rgb("#5e3c22"), 1.6)
    c.line([(0, -16), (5, -28)], rgb("#5e3c22"), 1.4)
    base = rgb(th["tree"]) if r.random() < 0.6 else rgb(th["tree2"])
    hue = r.choice([(1.0, 1.0, 1.0), (1.08, 1.02, 0.85), (0.92, 1.0, 1.05), (1.12, 0.98, 0.8)])
    base = tuple(int(min(255, v * k)) for v, k in zip(base, hue))
    cy = -36 - r.uniform(0, 8)
    blobs = []
    for i in range(r.randint(6, 8)):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(3, 12)
        blobs.append((math.cos(a) * d * 1.25, cy + math.sin(a) * d * 0.8, r.uniform(10, 15)))
    blobs.sort(key=lambda b: b[1])
    # dark mass first (shadowed interior), then lit clumps, then leaf texture
    for x, y, rr in blobs:
        c.ellipse(x + 2, y + 3, rr * 1.05, rr * 0.95, rgba(shade(base, 0.5), 255))
    for x, y, rr in blobs:
        col = shade(base, 0.92 + 0.16 * r.random())
        c.shaded_ellipse(x - 1, y - 1, rr * 0.92, rr * 0.8, col, edge=False, dark=0.58, light=1.3)
        c.ellipse(x + rr * 0.15, y + rr * 0.55, rr * 0.75, rr * 0.25, rgba(shade(col, 0.55), 110))
    for i in range(70):
        a = r.uniform(0, 2 * math.pi)
        d = r.uniform(0, 17)
        x, y = math.cos(a) * d * 1.2, cy + math.sin(a) * d * 0.85
        lit = (math.cos(a) * -0.6 + math.sin(a) * -0.8) > 0
        c.ellipse(x, y, 1.6, 1.0, rgba(shade(base, 1.25 if lit else 0.7), 150))
    # a few bright leaf highlights on the lit side
    for i in range(14):
        a = r.uniform(math.pi * 1.0, math.pi * 1.6)
        d = r.uniform(4, 16)
        x, y = math.cos(a) * d * 1.2, cy + math.sin(a) * d * 0.8
        c.ellipse(x, y, 2.0, 1.3, rgba(shade(base, 1.45), 200))
    return c.result(), (45 * MS * TREE_K, 96 * MS * TREE_K)


def make_rock(seed, theme):
    r = random.Random(seed)
    th = THEMES[theme]
    c = Canvas(60, 50, (30, 38), out_scale=MS, ss=3)
    n = r.randint(7, 10)
    rx, ry = r.uniform(9, 17), r.uniform(7, 11)
    pts = []
    for i in range(n):
        a = i * 2 * math.pi / n
        k = r.uniform(0.75, 1.1)
        pts.append((math.cos(a) * rx * k, -ry + math.sin(a) * ry * k))
    base = shade(rgb(th["rock"]), 0.9 + 0.2 * r.random())
    c.shaded_poly(pts, base, dark=0.38, light=1.15)
    for i in range(3):
        x = r.uniform(-rx * 0.5, rx * 0.5)
        c.line([(x, -ry - 3), (x + r.uniform(-3, 3), -ry + r.uniform(2, 6))], rgba(shade(base, 0.55), 160), 0.5)
    if theme == "snow":
        c.poly([(p[0] * 0.8, p[1] - 1.5) for p in pts if p[1] < -ry * 0.9] or [(0, 0), (1, 0), (0, 1)],
               rgba(rgb("#eef1f3"), 230))
    return c.result(), (30 * MS, 38 * MS)


def make_bush(seed, theme):
    r = random.Random(seed)
    th = THEMES[theme]
    c = Canvas(50, 40, (25, 32), out_scale=MS, ss=3)
    base = shade(rgb(th["tree2"]), 0.95)
    for i in range(r.randint(4, 7)):
        x, y, rr = r.uniform(-8, 8), -6 - r.uniform(0, 6), r.uniform(5, 8)
        c.shaded_ellipse(x, y, rr, rr * 0.8, shade(base, 0.85 + 0.3 * r.random()), dark=0.5, ew=0.3)
    if theme == "snow":
        c.ellipse(-2, -12, 7, 3, rgba(rgb("#eef1f3"), 220))
    return c.result(), (25 * MS, 32 * MS)


def make_stump(seed, theme):
    c = Canvas(30, 30, (15, 22), out_scale=MS, ss=3)
    c.shaded_poly([(-6, 0), (6, 0), (5, -8), (-5, -8)], rgb("#4b3828"))
    c.ellipse(0, -8, 5, 2.4, rgb("#8a7253"), edge=rgb("#4b3828"), ew=0.5)
    c.ellipse(0, -8, 2.5, 1.1, rgb("#6e5a40"))
    return c.result(), (15 * MS, 22 * MS)


def stone_texture(w, h, seed, base, block=(14, 8)):
    """Coursed stone blocks (image in px)."""
    r = random.Random(seed)
    im = Image.new("RGBA", (w, h), rgba(shade(base, 0.45)))
    d = ImageDraw.Draw(im)
    bw, bh = block
    y = 0
    row = 0
    while y < h:
        x = -r.uniform(0, bw) if row % 2 else -bw / 2
        while x < w:
            ww = bw * r.uniform(0.75, 1.3)
            col = shade(base, r.uniform(0.82, 1.12))
            d.rectangle([x + 1, y + 1, x + ww - 1, y + bh - 1], fill=rgba(col))
            d.line([x + 1, y + 1, x + ww - 2, y + 1], fill=rgba(shade(col, 1.15)))
            x += ww
        y += bh
        row += 1
    return im


def paste_masked(dst, tex, poly):
    mask = Image.new("L", dst.size, 0)
    ImageDraw.Draw(mask).polygon(poly, fill=255)
    layer = Image.new("RGBA", dst.size, (0, 0, 0, 0))
    tx, ty = tex.size
    for yy in range(0, dst.size[1], ty):
        for xx in range(0, dst.size[0], tx):
            layer.paste(tex, (xx, yy))
    dst.paste(layer, (0, 0), mask)


def make_house(seed, theme):
    r = random.Random(seed)
    c = Canvas(110, 100, (55, 80), out_scale=MS, ss=3)
    w2 = r.uniform(24, 32)
    wall_h = 16
    depth = 22
    wall = rgb("#e3d2ad") if theme != "snow" else rgb("#cfc3ad")
    # front (south) wall
    c.shaded_poly([(-w2, 0), (w2, 0), (w2, -wall_h), (-w2, -wall_h)], wall, dark=0.7)
    for i in range(int(w2 * 2 / 6)):
        x = -w2 + 3 + i * 6
        c.line([(x, -1), (x, -wall_h + 1)], rgba(shade(wall, 0.7), 120), 0.4)
    c.shaded_poly([(-4, 0), (4, 0), (4, -11), (-4, -11)], rgb("#3e2c1e"))
    c.shaded_poly([(w2 - 12, -7), (w2 - 5, -7), (w2 - 5, -12), (w2 - 12, -12)], rgb("#1f1a15"))
    # roof (seen from above-front)
    roof = rgb("#c0452f") if r.random() < 0.6 else rgb("#d7a94f")
    top = -wall_h - depth
    c.shaded_poly([(-w2 - 4, -wall_h + 1), (w2 + 4, -wall_h + 1), (w2 + 2, top), (-w2 - 2, top)], roof,
                  dark=0.6, light=1.1)
    for i in range(7):
        y = -wall_h - 2 - i * (depth / 7)
        c.line([(-w2 - 3, y), (w2 + 3, y)], rgba(shade(roof, 0.65), 140), 0.5)
    c.line([(-w2 - 2, top), (w2 + 2, top)], shade(roof, 0.5), 1.2)
    if theme == "snow":
        c.poly([(-w2 - 2, top), (w2 + 2, top), (w2 + 3, top + 12), (-w2 - 3, top + 14)],
               rgba(rgb("#e8edf0"), 235))
    # chimney
    c.shaded_poly([(w2 - 10, top + 4), (w2 - 4, top + 4), (w2 - 4, top - 6), (w2 - 10, top - 6)], rgb("#6f6458"))
    return c.result(), (55 * MS, 80 * MS)


def make_fence(length, theme):
    c = Canvas(length + 10, 26, (5, 20), out_scale=MS, ss=3)
    wood = rgb("#8a5a30") if theme != "snow" else rgb("#7a5634")
    for x in range(0, int(length) + 1, 14):
        c.shaded_poly([(x - 1.3, 0), (x + 1.3, 0), (x + 1.3, -13), (x - 1.3, -13)], wood)
    c.line([(0, -10), (length, -10)], shade(wood, 1.1), 1.4)
    c.line([(0, -5), (length, -5)], shade(wood, 0.9), 1.4)
    return c.result(), (5 * MS, 20 * MS)


# ---------------------------------------------------------------- ground

def ground(theme, seed):
    th = THEMES[theme]
    cols = [np.array(rgb(c), np.float32) for c in th["g"]]
    n1 = value_noise(W, H, 260, seed, 4)
    n2 = value_noise(W, H, 60, seed + 1, 3)
    n3 = value_noise(W, H, 8, seed + 2, 2)
    t = np.clip((n1 * 0.7 + n2 * 0.3 - 0.25) * 1.9, 0, 0.999) * (len(cols) - 1)
    i = np.floor(t).astype(int)
    f = (t - i)[..., None]
    stack = np.stack(cols)
    img = stack[i] * (1 - f) + stack[np.minimum(i + 1, len(cols) - 1)] * f
    img *= (0.9 + 0.2 * n3)[..., None]
    return img


def scatter_strokes(im, theme, seed, avoid):
    """Grass blades / snow sparkles: tiny strokes that give the ground grain."""
    r = random.Random(seed)
    d = ImageDraw.Draw(im, "RGBA")
    th = THEMES[theme]
    base = rgb(th["g"][1])
    n = 30000 if theme != "snow" else 9000
    for _ in range(n):
        x, y = r.uniform(0, W), r.uniform(0, H)
        if avoid[int(y) % H, int(x) % W] < 40 * MS:
            continue
        if theme == "snow":
            col = (255, 255, 255, r.randint(40, 110)) if r.random() < 0.6 else (140, 150, 165, 60)
            d.line([x, y, x + r.uniform(1, 3), y], fill=col, width=1)
        else:
            dark = r.random() < 0.55
            col = rgba(shade(base, 0.72 if dark else 1.3), r.randint(60, 120))
            L = r.uniform(3, 7)
            a = -math.pi / 2 + r.uniform(-0.6, 0.6)
            d.line([x, y, x + math.cos(a) * L, y + math.sin(a) * L], fill=col, width=1)


def build_map(n):
    lv = lg.load_level(n)
    theme = lv["theme"]
    th = THEMES[theme]
    seed = 1000 + n * 77
    r = random.Random(seed)
    paths_w = [lg.catmull(p) for p in lv["paths"]]
    paths_px = [[to_px(p) for p in poly] for poly in paths_w]

    # distance fields at half resolution, then upscaled
    hw, hh = W // 2, H // 2
    road_d = np.full((hh, hw), 1e9, np.float32)
    for poly in paths_px:
        road_d = np.minimum(road_d, dist_field(hw, hh, [(x / 2, y / 2) for x, y in poly]))
    road_d = np.asarray(Image.fromarray(road_d * 2).resize((W, H), Image.BILINEAR), np.float32)
    river_d = None
    if "river" in lv:
        rv = [to_px(p) for p in lg.catmull(lv["river"])]
        river_d = dist_field(hw, hh, [(x / 2, y / 2) for x, y in rv])
        river_d = np.asarray(Image.fromarray(river_d * 2).resize((W, H), Image.BILINEAR), np.float32)

    img = ground(theme, seed)
    edge_noise = (value_noise(W, H, 18, seed + 5, 3) - 0.5) * 14 * MS
    rough = value_noise(W, H, 6, seed + 6, 2)

    # worn verge around the road
    verge = 1 - smoothstep(26 * MS, 44 * MS, road_d + edge_noise)
    vcol = np.array(rgb(th["edge"]), np.float32)
    img = img * (1 - verge[..., None] * 0.35) + vcol * (verge[..., None] * 0.35)

    # river
    if river_d is not None:
        rn = river_d + edge_noise * 0.8
        bank = 1 - smoothstep(34 * MS, 46 * MS, rn)
        water = 1 - smoothstep(28 * MS, 32 * MS, rn)
        mud = np.array(rgb("#8a6a40"), np.float32)
        img = img * (1 - bank[..., None]) + mud * bank[..., None]
        deep = np.array(rgb("#2468b0"), np.float32)
        shallow = np.array(rgb("#4fa3dc"), np.float32)
        k = np.clip(rn / (30 * MS), 0, 1)[..., None]
        wcol = deep * (1 - k) + shallow * k
        flow = value_noise(W, H, 30, seed + 9, 3)
        wcol = wcol * (0.85 + 0.3 * flow[..., None])
        img = img * (1 - water[..., None]) + wcol * water[..., None]

    # bog pools
    pools_d = None
    if lv.get("pools"):
        ys_, xs_ = np.mgrid[0:H, 0:W].astype(np.float32)
        pools_d = np.full((H, W), 1e9, np.float32)
        for px, py, pr in lv["pools"]:
            cx_, cy_ = to_px((px, py))
            dd = np.hypot((xs_ - cx_) / 1.25, ys_ - cy_) - pr * MS
            pools_d = np.minimum(pools_d, dd)
        pn = pools_d + edge_noise * 1.4
        bank = 1 - smoothstep(4 * MS, 16 * MS, pn)
        water = 1 - smoothstep(-2 * MS, 2 * MS, pn)
        mud = np.array(rgb("#4a3f28"), np.float32)
        img = img * (1 - bank[..., None] * 0.8) + mud * bank[..., None] * 0.8
        deep = np.array(rgb("#1f3326"), np.float32)
        shallow = np.array(rgb("#4a5e3c"), np.float32)
        k = np.clip(-pn / (26 * MS), 0, 1)[..., None]
        wcol = shallow * (1 - k) + deep * k
        scum = value_noise(W, H, 14, seed + 19, 3)
        wcol = wcol * (0.85 + 0.3 * scum[..., None])
        img = img * (1 - water[..., None]) + wcol * water[..., None]

    # road
    rd = road_d + edge_noise
    road_a = 1 - smoothstep(24 * MS, 28 * MS, rd)
    rc = np.array(rgb(th["road"]), np.float32)
    rdk = np.array(rgb(th["road_dark"]), np.float32)
    rn2 = value_noise(W, H, 40, seed + 7, 4)
    edge_dark = smoothstep(10 * MS, 26 * MS, rd)[..., None]
    rcol = rc * (0.86 + 0.24 * rn2[..., None]) * (0.92 + 0.12 * rough[..., None])
    rcol = rcol * (1 - edge_dark * 0.35) + rdk * edge_dark * 0.35
    img = img * (1 - road_a[..., None]) + rcol * road_a[..., None]
    # bold road edge line (cartoon outline)
    edge_line = np.clip(1 - np.abs(rd - 26.5 * MS) / (1.6 * MS), 0, 1)
    lcol = np.array(rgb(th["line"]), np.float32)
    img = img * (1 - edge_line[..., None] * 0.32) + lcol * edge_line[..., None] * 0.32

    im = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # wheel ruts and puddles / snow ruts
    ov = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    for poly in paths_px:
        for off in (-9 * MS, 9 * MS):
            q = []
            for i in range(len(poly)):
                a = poly[max(0, i - 1)]
                b = poly[min(len(poly) - 1, i + 1)]
                dx, dy = b[0] - a[0], b[1] - a[1]
                L = math.hypot(dx, dy) or 1
                q.append((poly[i][0] - dy / L * off, poly[i][1] + dx / L * off))
            d.line(q, fill=rgba(rgb(th["road_dark"]), 120), width=int(3 * MS), joint="curve")
    ov = ov.filter(ImageFilter.GaussianBlur(1.6))
    im.alpha_composite(ov)
    # pebbles on the road
    d = ImageDraw.Draw(im, "RGBA")
    for _ in range(1400):
        x, y = r.uniform(0, W), r.uniform(0, H)
        if road_d[int(y), int(x)] < 22 * MS:
            s = r.uniform(0.8, 2.2) * MS
            col = shade(rgb(th["road"]), r.uniform(0.6, 1.3))
            d.ellipse([x - s, y - s * 0.7, x + s, y + s * 0.7], fill=rgba(col, 200))

    # meadow detail: soft earth patches and sparse wild flowers
    if theme in ("meadow", "river"):
        dd = ImageDraw.Draw(im, "RGBA")
        for _ in range(900):
            x, y = r.uniform(0, W), r.uniform(0, H)
            if road_d[int(y), int(x)] < 40 * MS:
                continue
            col = r.choice([(236, 232, 214), (232, 206, 96), (176, 140, 200), (214, 110, 80)])
            s_ = r.uniform(0.8, 1.6) * MS
            dd.ellipse([x - s_, y - s_ * 0.7, x + s_, y + s_ * 0.7], fill=rgba(col, 200))
    avoid = road_d.copy()
    if river_d is not None:
        avoid = np.minimum(avoid, river_d - 10 * MS)
    if pools_d is not None:
        avoid = np.minimum(avoid, pools_d + 30 * MS)
        # reeds and lily pads around the pools
        dd = ImageDraw.Draw(im, "RGBA")
        for _ in range(2600):
            x, y = r.uniform(0, W), r.uniform(0, H)
            pv = pools_d[int(y), int(x)]
            if road_d[int(y), int(x)] < 34 * MS:
                continue
            if -14 * MS < pv < 6 * MS and r.random() < 0.7:
                L = r.uniform(5, 12) * MS
                a = -math.pi / 2 + r.uniform(-0.35, 0.35)
                col = rgba(shade(rgb("#6b7a3a"), r.uniform(0.7, 1.2)), 230)
                dd.line([x, y, x + math.cos(a) * L, y + math.sin(a) * L], fill=col, width=max(1, int(0.9 * MS)))
                if r.random() < 0.15:
                    dd.ellipse([x - 1.2 * MS, y - L - 2 * MS, x + 1.2 * MS, y - L + 2 * MS], fill=(92, 62, 36, 255))
            elif pv < -12 * MS and r.random() < 0.08:
                s_ = r.uniform(2.5, 4.5) * MS
                dd.ellipse([x - s_, y - s_ * 0.6, x + s_, y + s_ * 0.6], fill=rgba(shade(rgb("#5c7a3a"), r.uniform(0.8, 1.2)), 235))
    scatter_strokes(im, theme, seed + 3, avoid)

    # bridge
    if river_d is not None:
        for poly in paths_px[:1]:
            best = None
            for i, p in enumerate(poly):
                xi, yi = int(p[0]), int(p[1])
                if 0 <= xi < W and 0 <= yi < H:
                    dv = river_d[yi, xi]
                    if best is None or dv < best[0]:
                        best = (dv, i)
            i = best[1]
            a, b = poly[max(0, i - 3)], poly[min(len(poly) - 1, i + 3)]
            ang = math.atan2(b[1] - a[1], b[0] - a[0])
            draw_bridge(im, poly[i], ang)

    # ---- props, placed by rejection sampling
    spots_px = [to_px(s) for s in lv["spots"]]
    gate_px = to_px(lv["gate"])
    taken = []

    def free(x, y, road_min, spot_min, own):
        xi, yi = int(x), int(y)
        if not (0 <= xi < W and 0 <= yi < H):
            return False
        if road_d[yi, xi] < road_min * MS:
            return False
        if river_d is not None and river_d[yi, xi] < 48 * MS:
            return False
        if pools_d is not None and pools_d[yi, xi] < 18 * MS:
            return False
        for s in spots_px:
            if math.hypot(x - s[0], y - s[1]) < spot_min * MS:
                return False
        if x > gate_px[0] - 80 * MS:
            return False
        for tx, ty, tr in taken:
            if math.hypot(x - tx, y - ty) < (tr + own) * MS:
                return False
        return True

    def canopy_clear(x, y):
        """A tree standing below the road must not cover it with its crown."""
        for k in (25, 50, 75, 100):
            yi = int(y - k * MS)
            if 0 <= yi < H and 0 <= int(x) < W and road_d[yi, int(x)] < 30 * MS:
                return False
        return True

    sprites = []
    trees = [make_tree(seed + i, theme) for i in range(18)]
    rocks = [make_rock(seed + 50 + i, theme) for i in range(8)]
    bushes = [make_bush(seed + 80 + i, theme) for i in range(6)]
    stumps = [make_stump(0, theme)]
    houses = [make_house(seed + 90 + i, theme) for i in range(3)]

    # a few houses (ruined farmsteads) away from the road
    for k in range(2 if theme != "snow" else 1):
        for _ in range(400):
            x, y = r.uniform(80 * MS, W - 200 * MS), r.uniform(110 * MS, H - 60 * MS)
            if free(x, y, 120, 110, 40):
                taken.append((x, y, 40))
                sprites.append((y, houses[k % len(houses)], x, y))
                HOUSES.setdefault(str(n), []).append([round(x / MS + X0, 1), round(y / MS, 1)])
                break
    # tree clusters: dense forest near the map edges, sparse inside
    tries = 0
    count = 0
    target = {"river": 160, "marsh": 150}.get(theme, 190)
    while count < target and tries < 30000:
        tries += 1
        x, y = r.uniform(0, W), r.uniform(-10 * MS, H + 60 * MS)
        edge = min(x, W - x, y, H - y) / MS
        if r.random() > (1.15 - edge / 160):
            continue
        if free(x, min(y, H - 1), 66, 64, 18) and canopy_clear(x, y):
            taken.append((x, y, 18))
            sprites.append((y, r.choice(trees), x, y))
            count += 1
    for _ in range(40):
        for _t in range(60):
            x, y = r.uniform(0, W), r.uniform(0, H)
            if free(x, y, 40, 50, 10):
                taken.append((x, y, 10))
                sprites.append((y, r.choice(rocks + bushes + bushes + stumps), x, y))
                break
    # fences along a few road stretches (not in snow)
    if theme == "meadow":
        fence = make_fence(70, theme)
        for _ in range(4):
            for _t in range(200):
                x, y = r.uniform(100 * MS, W - 260 * MS), r.uniform(100 * MS, H - 40 * MS)
                if 46 * MS < road_d[int(y), int(x)] < 56 * MS and free(x, y, 44, 60, 30):
                    taken.append((x + 35 * MS, y, 36))
                    sprites.append((y, fence, x, y))
                    break

    # cast shadows first, then the props in depth order
    shadow_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer)
    for y, (spr, anchor), x, _ in sprites:
        rx = spr.size[0] * 0.32
        sd.ellipse([x - rx + 10 * MS, y - rx * 0.32, x + rx + 14 * MS, y + rx * 0.32], fill=(8, 10, 6, 105))
    shadow_layer = shadow_layer.filter(ImageFilter.GaussianBlur(5 * MS))
    im.alpha_composite(shadow_layer)
    sprites.sort(key=lambda s: s[0])
    for y, (spr, anchor), x, _ in sprites:
        px, py = int(x - anchor[0]), int(y - anchor[1])
        im.alpha_composite(spr, (max(px, 0), max(py, 0)),
                           (max(0, -px), max(0, -py)))

    draw_gate(im, lv, theme, paths_px)

    if theme == "marsh":
        mist = value_noise(W, H, 300, seed + 41, 3)
        ml = Image.fromarray(np.clip((mist - 0.45) * 2.4, 0, 1).__mul__(80).astype(np.uint8), "L")
        mist_layer = Image.new("RGBA", (W, H), (196, 206, 190, 0))
        mist_layer.putalpha(ml.filter(ImageFilter.GaussianBlur(24)))
        im.alpha_composite(mist_layer)
    # drifting cloud shadows: large soft light/dark areas give the field depth
    cloud = value_noise(W, H, 420, seed + 31, 3)
    cl = Image.fromarray(np.clip((0.5 - cloud) * 2.2, 0, 1).__mul__(70).astype(np.uint8), "L")
    shade_layer = Image.new("RGBA", (W, H), (20, 26, 40, 0))
    shade_layer.putalpha(cl.filter(ImageFilter.GaussianBlur(30)))
    im.alpha_composite(shade_layer)
    # vignette and grade
    arr = np.asarray(im.convert("RGB"), np.float32)
    ys, xs = np.mgrid[0:H, 0:W].astype(np.float32)
    cx, cy = W / 2 - 40 * MS, H / 2
    vd = np.hypot((xs - cx) / (W * 0.62), (ys - cy) / (H * 0.75))
    vig = 1 - smoothstep(0.6, 1.2, vd) * 0.28
    arr *= vig[..., None]
    # cool shadows / warm lights grading
    lum = arr.mean(axis=2, keepdims=True) / 255
    grade = np.array([1.03, 1.0, 0.94], np.float32) * lum + np.array([0.93, 0.97, 1.04], np.float32) * (1 - lum)
    arr *= grade
    gray = arr.mean(axis=2, keepdims=True)
    arr = gray + (arr - gray) * 1.12
    out = Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGB")
    os.makedirs(OUT, exist_ok=True)
    out.save(os.path.join(OUT, "map_%02d.jpg" % n), quality=88, optimize=True)
    return out


def draw_bridge(im, c, ang):
    L, Wd = 110 * MS, 50 * MS
    br = Image.new("RGBA", (int(L + 40), int(Wd + 40)), (0, 0, 0, 0))
    d = ImageDraw.Draw(br)
    ox, oy = 20, 20
    wood = rgb("#a46a38")
    d.rectangle([ox, oy, ox + L, oy + Wd], fill=rgba(shade(wood, 0.6)))
    nplank = 22
    for i in range(nplank):
        x0 = ox + i * L / nplank
        col = shade(wood, random.uniform(0.85, 1.15))
        d.rectangle([x0 + 1, oy + 2, x0 + L / nplank - 1, oy + Wd - 2], fill=rgba(col))
    for y in (oy, oy + Wd - 4 * MS):
        d.rectangle([ox, y, ox + L, y + 4 * MS], fill=rgba(shade(wood, 0.75)))
    sh = Image.new("RGBA", br.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rectangle([ox + 6, oy + 10, ox + L + 6, oy + Wd + 10], fill=(0, 0, 0, 110))
    sh = sh.filter(ImageFilter.GaussianBlur(6))
    sh.alpha_composite(br)
    rot = sh.rotate(-math.degrees(ang), resample=Image.BICUBIC, expand=True)
    im.alpha_composite(rot, (int(c[0] - rot.size[0] / 2), int(c[1] - rot.size[1] / 2)))


def cobbles(w, h, seed, base, cell=13):
    """Rounded paving stones: a jittered-grid Voronoi, each stone domed and lit from the upper left."""
    r = np.random.default_rng(seed)
    gw, gh = w // cell + 3, h // cell + 3
    jx = (np.arange(gw)[None, :] + r.uniform(0.18, 0.82, (gh, gw)) - 1) * cell
    jy = (np.arange(gh)[:, None] + r.uniform(0.18, 0.82, (gh, gw)) - 1) * cell
    tone = r.uniform(0.80, 1.14, (gh, gw))
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    ci, cj = (xs // cell).astype(int) + 1, (ys // cell).astype(int) + 1
    d1 = np.full((h, w), 1e9, np.float32)
    d2 = d1.copy()
    ox, oy, tn = np.zeros((h, w), np.float32), np.zeros((h, w), np.float32), np.ones((h, w), np.float32)
    for dj in (-1, 0, 1):
        for di in (-1, 0, 1):
            a, b = np.clip(cj + dj, 0, gh - 1), np.clip(ci + di, 0, gw - 1)
            dx, dy = xs - jx[a, b], ys - jy[a, b]
            d = np.hypot(dx, dy)
            near = d < d1
            d2 = np.where(near, d1, np.minimum(d2, d))
            ox, oy, tn = np.where(near, dx, ox), np.where(near, dy, oy), np.where(near, tone[a, b], tn)
            d1 = np.where(near, d, d1)
    gap = smoothstep(0.6, 3.2, d2 - d1)
    lit = 1.0 - (ox * 0.6 + oy * 0.8) / cell * 0.55
    col = np.asarray(base, np.float32)[None, None, :3] * (tn * lit * (0.42 + 0.58 * gap))[..., None]
    return Image.fromarray(np.dstack([np.clip(col, 0, 255), np.full((h, w), 255)]).astype(np.uint8), "RGBA")


def soft_mask(size, polys, blur, wobble=0.0, seed=0):
    """Feathered mask of some polygons; wobble gives it a ragged, trodden edge."""
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    for pg in polys:
        d.polygon(pg, fill=255)
    m = np.asarray(m.filter(ImageFilter.GaussianBlur(blur)), np.float32) / 255
    if wobble > 0:
        m = m + (value_noise(size[0], size[1], 18, seed) - 0.5) * wobble * (m > 0.02) * (m < 0.98)
    return Image.fromarray((smoothstep(0.35, 0.65, m) * 255).astype(np.uint8), "L")


def drop_shadow(im, box, dx, dy, blur, a=130):
    sh = Image.new("RGBA", im.size, (0, 0, 0, 0))
    ImageDraw.Draw(sh).rectangle([box[0] + dx, box[1] + dy, box[2] + dx, box[3] + dy], fill=(8, 6, 14, a))
    im.alpha_composite(sh.filter(ImageFilter.GaussianBlur(blur)))


def merlon(d, x, y, w, h, stone, drop):
    """One battlement tooth seen from above: lit top, shaded face below it."""
    d.rectangle([x, y + h, x + w, y + h + drop], fill=rgba(shade(stone, 0.52)))
    d.rectangle([x, y, x + w, y + h], fill=rgba(shade(stone, 1.12)), outline=rgba(shade(stone, 0.45)))
    d.line([x + 1, y + 1, x + w - 1, y + 1], fill=rgba(shade(stone, 1.32)))


def draw_gate(im, lv, theme, paths_px):
    """Fortress wall across the right edge with a gatehouse on the road and
    the castle courtyard (earth, paved lanes, grass at the foot of the wall) inside."""
    gx, gy = to_px(lv["gate"])
    snow = theme == "snow"
    stone = rgb("#aba291") if not snow else rgb("#a3a3a6")
    wall_x = gx - 24 * MS
    wall_w = 34 * MS
    x1 = wall_x + wall_w
    seed = 100 + int(lv.get("id", 1))
    # ---- courtyard: trodden earth with worn grass, paved street and lane
    yw, yh = int(W - x1) + 2, H
    n1, n2 = value_noise(yw, yh, 60, seed), value_noise(yw, yh, 9, seed + 1)
    earth = np.asarray(rgb("#a58a62") if not snow else rgb("#c3c4c6"), np.float32)
    green = np.asarray(rgb("#66803a") if not snow else rgb("#e3e8ee"), np.float32)
    k = smoothstep(0.50, 0.72, n1 * 0.8 + n2 * 0.25)[..., None]
    col = (earth[:3] * (1 - k) + green[:3] * k) * (0.84 + 0.30 * n2)[..., None]
    yard = Image.fromarray(np.dstack([np.clip(col, 0, 255), np.full((yh, yw), 255)]).astype(np.uint8), "RGBA")
    d = ImageDraw.Draw(yard, "RGBA")
    r = random.Random(seed)
    for _ in range(1500):       # grass blades and grit
        x, y = r.uniform(0, yw - 1), r.uniform(0, yh - 1)
        if k[int(y), int(x), 0] > 0.45:
            c_ = shade(tuple(int(v) for v in green[:3]), r.uniform(0.7, 1.3))
            d.line([x, y, x + r.uniform(-2, 2), y - r.uniform(3, 7)], fill=rgba(c_, 170), width=1)
        elif r.random() < 0.35:
            d.ellipse([x, y, x + r.uniform(1, 3), y + r.uniform(1, 2)], fill=rgba(shade(tuple(int(v) for v in earth[:3]), r.uniform(0.65, 1.2)), 200))
    lane = to_px((1358, 0))[0] - x1     # village.gd walks its people along this lane
    sy = gy
    st = 24 * MS
    polys = [[(-4, sy - st), (yw, sy - st), (yw, sy + st), (-4, sy + st)],
             [(lane - 13 * MS, 0), (lane + 13 * MS, 0), (lane + 13 * MS, yh), (lane - 13 * MS, yh)]]
    pave = rgb("#9a917f") if not snow else rgb("#b0b3b8")
    cob = cobbles(yw, yh, seed + 4, pave, int(9 * MS))
    edge = soft_mask((yw, yh), polys, 9, 0.9, seed + 2)
    dark = Image.new("RGBA", (yw, yh), rgba(shade(tuple(int(v) for v in earth[:3]), 0.62)))
    yard.paste(dark, (0, 0), soft_mask((yw, yh), polys, 14, 1.0, seed + 3))
    yard.paste(cob, (0, 0), edge)
    im.alpha_composite(yard, (int(x1), 0))
    # ---- the wall: paved walk between two parapets
    drop_shadow(im, [wall_x, 0, x1, H], 10 * MS, 6 * MS, 7 * MS, 130)
    drop_shadow(im, [wall_x, 0, x1, H], -3 * MS, 2 * MS, 4 * MS, 90)
    walk = stone_texture(int(wall_w) + 1, H, 3, shade(stone, 0.86), (int(11 * MS), int(8 * MS)))
    im.alpha_composite(walk, (int(wall_x), 0))
    g = np.zeros((H, int(wall_w) + 1, 4), np.uint8)             # the outer parapet shades the walk
    g[..., 3] = (np.clip(1 - np.linspace(0, 2.0, int(wall_w) + 1), 0, 1) * 110)[None, :]
    im.alpha_composite(Image.fromarray(g, "RGBA"), (int(wall_x), 0))
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([wall_x - 3 * MS, 0, wall_x + 5 * MS, H], fill=rgba(shade(stone, 0.8)), outline=rgba(shade(stone, 0.4)))
    d.rectangle([x1 - 4 * MS, 0, x1 + 1 * MS, H], fill=rgba(shade(stone, 0.74)), outline=rgba(shade(stone, 0.4)))
    y = 2
    while y < H:
        merlon(d, wall_x - 4 * MS, y, 9 * MS, 7 * MS, stone, 3 * MS)
        y += 15 * MS
    # ---- gatehouse roof over the road, between the towers
    half = 24 * MS
    rx0, rx1 = wall_x - 7 * MS, x1 + 7 * MS
    ap = Image.new("RGBA", im.size, (0, 0, 0, 0))               # paved apron in front of the gate
    apron = [(rx0 - 34 * MS, gy - 14 * MS), (rx0 + 4, gy - 19 * MS), (rx0 + 4, gy + 19 * MS), (rx0 - 34 * MS, gy + 14 * MS)]
    aw = int(46 * MS)
    ah = int(60 * MS)
    ax, ay = int(rx0 - 38 * MS), int(gy - ah / 2)
    am = soft_mask((aw, ah), [[(px - ax, py - ay) for px, py in apron]], 6, 0.9, seed + 6)
    ap.paste(cobbles(aw, ah, seed + 5, shade(pave, 0.95), int(9 * MS)), (ax, ay), am)
    im.alpha_composite(ap)
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([rx0, gy - half, rx1, gy + half], fill=(20, 15, 14, 255))
    for side in (0, 1):                                          # shade falling out of the archway
        w_ = int(26 * MS)
        a = np.linspace(200, 0, w_)
        gr = np.zeros((int(2 * 19 * MS), w_, 4), np.uint8)
        gr[..., 3] = (a[::-1] if side == 0 else a)[None, :]
        im.alpha_composite(Image.fromarray(gr, "RGBA"), (int(rx0 - w_) if side == 0 else int(rx1), int(gy - 19 * MS)))
    slate = rgb("#7d3a2c") if not snow else rgb("#5d6874")
    rw, rh = int(rx1 - rx0 - 6 * MS), int(2 * half)
    roof = Image.new("RGBA", (rw, rh), rgba(slate))
    rd = ImageDraw.Draw(roof, "RGBA")
    rr = random.Random(seed + 8)
    cw, ch = 5 * MS, 6 * MS
    ncol = int(rw / cw) + 1
    for ci in range(ncol):                                      # tiles run down both slopes from the ridge
        x = ci * cw
        t = abs((x + cw / 2) - rw * 0.5) / (rw * 0.5)
        lit = (1.22 - 0.30 * t) if x + cw / 2 < rw * 0.5 else (0.74 - 0.18 * t)
        yy = -(ch / 2 if ci % 2 else 0)
        while yy < rh:
            c_ = shade(slate, lit * rr.uniform(0.86, 1.12))
            rd.rectangle([x, yy, x + cw, yy + ch], fill=rgba(c_), outline=rgba(shade(slate, 0.42 * lit + 0.1)))
            rd.line([x + 1, yy + 1, x + cw - 1, yy + 1], fill=rgba(shade(c_, 1.18)))
            yy += ch
    rd.rectangle([rw * 0.5 - 2.2 * MS, 0, rw * 0.5 + 1.6 * MS, rh], fill=rgba(shade(slate, 0.62)))
    rd.line([rw * 0.5 - 1.6 * MS, 0, rw * 0.5 - 1.6 * MS, rh], fill=rgba(shade(slate, 1.55)), width=2)
    if snow:
        sn = value_noise(rw, rh, 16, seed + 9)
        lay = np.zeros((rh, rw, 4), np.uint8)
        lay[..., :3] = (236, 242, 248)
        lay[..., 3] = (smoothstep(0.42, 0.6, sn) * 235).astype(np.uint8)
        roof.alpha_composite(Image.fromarray(lay, "RGBA"))
    drop_shadow(im, [rx0 + 3 * MS, gy - half, rx1 - 3 * MS, gy + half], 7 * MS, 5 * MS, 5 * MS, 120)
    im.alpha_composite(roof, (int(rx0 + 3 * MS), int(gy - half)))
    d = ImageDraw.Draw(im, "RGBA")
    d.rectangle([rx0, gy - half, rx0 + 3 * MS, gy + half], fill=rgba(rgb("#4a3320")), outline=(26, 17, 10, 255))   # eaves beam
    n = 8
    for q in range(n):                                          # raised portcullis: iron spikes under the eaves
        yy = gy - 17 * MS + q * 34 * MS / (n - 1)
        d.polygon([(rx0 + 1, yy - 1.3 * MS), (rx0 - 6 * MS, yy), (rx0 + 1, yy + 1.3 * MS)], fill=(66, 68, 74, 255), outline=(20, 18, 20, 255))
    # ---- two towers with open, planked tops where the wall archers stand
    for dy in (-50, 50):
        tx, ty = wall_x + wall_w / 2, gy + dy * MS
        s = 31 * MS
        drop_shadow(im, [tx - s, ty - s, tx + s, ty + s], 11 * MS, 9 * MS, 7 * MS, 150)
        fh = int(22 * MS)
        face = stone_texture(int(2 * s), fh, 7 + dy, shade(stone, 0.78), (int(9 * MS), int(5.5 * MS)))
        g = np.zeros((fh, int(2 * s), 4), np.uint8)
        g[..., 3] = (np.linspace(120, 10, fh)[:, None] * 0.7 + np.linspace(0, 90, int(2 * s))[None, :] * 0.6).astype(np.uint8)
        face.alpha_composite(Image.fromarray(g, "RGBA"))
        im.alpha_composite(face, (int(tx - s), int(ty + s - fh)))
        top_h = int(2 * s - fh)
        rim = stone_texture(int(2 * s), top_h, 11 + dy, shade(stone, 0.98), (int(9 * MS), int(6 * MS)))
        im.alpha_composite(rim, (int(tx - s), int(ty - s)))
        # planks, darker under the parapet
        ix0, iy0, ix1, iy1 = tx - s + 7 * MS, ty - s + 6 * MS, tx + s - 7 * MS, ty - s + top_h - 5 * MS
        pw, ph = int(ix1 - ix0), int(iy1 - iy0)
        fl = Image.new("RGBA", (pw, ph), rgba(rgb("#6e5236")))
        fd = ImageDraw.Draw(fl, "RGBA")
        pr = random.Random(31 + dy)
        yy = 0
        while yy < ph:
            c_ = shade(rgb("#7a5a3a"), pr.uniform(0.78, 1.12))
            fd.rectangle([0, yy, pw, yy + 5 * MS], fill=rgba(c_), outline=(40, 26, 16, 230))
            for _ in range(5):
                gxx = pr.uniform(0, pw)
                fd.line([gxx, yy + pr.uniform(2, 6), gxx + pr.uniform(8, 22), yy + pr.uniform(2, 6)], fill=rgba(shade(c_, 0.75), 130))
            yy += 5 * MS
        gxs, gys = np.meshgrid(np.linspace(0, 1, pw), np.linspace(0, 1, ph))
        a = np.clip(1 - gxs * 3.2, 0, 1) * 130 + np.clip(1 - gys * 2.2, 0, 1) * 130
        g = np.zeros((ph, pw, 4), np.uint8)
        g[..., 3] = np.clip(a, 0, 190).astype(np.uint8)
        fl.alpha_composite(Image.fromarray(g, "RGBA"))
        im.alpha_composite(fl, (int(ix0), int(iy0)))
        d = ImageDraw.Draw(im, "RGBA")
        d.rectangle([ix0, iy0, ix1, iy1], outline=rgba(shade(stone, 0.35)), width=2)
        d.rectangle([tx - s, ty - s, tx + s, ty + s], outline=(24, 20, 24, 255), width=2)
        for q in range(5):                                      # battlements on every side
            mx = tx - s - 1 + q * (2 * s - 8 * MS + 2) / 4
            merlon(d, mx, ty - s - 3 * MS, 8 * MS, 6 * MS, stone, 2.5 * MS)
            merlon(d, mx, ty - s + top_h - 5 * MS, 8 * MS, 5 * MS, shade(stone, 1.04), 4 * MS)
        for q in (1, 2):
            my = ty - s - 3 * MS + q * (top_h - 2 * MS) / 3
            merlon(d, tx - s - 1, my, 6 * MS, 6 * MS, stone, 2.5 * MS)
            merlon(d, tx + s - 6 * MS + 1, my, 6 * MS, 6 * MS, stone, 2.5 * MS)
        # banner with a gold device
        bx, by = tx - 5 * MS, ty + s - fh + 5 * MS
        d.polygon([(bx, by), (bx + 10 * MS, by), (bx + 10 * MS, by + 14 * MS), (bx + 5 * MS, by + 18 * MS), (bx, by + 14 * MS)],
                  fill=rgba(rgb("#7c1f1a")), outline=(30, 10, 10, 255))
        d.rectangle([bx + 7 * MS, by, bx + 10 * MS, by + 14 * MS], fill=(0, 0, 0, 50))
        d.rectangle([bx - 1 * MS, by - 1.5 * MS, bx + 11 * MS, by], fill=rgba(rgb("#c9a447")))
        cx_, cy_ = bx + 5 * MS, by + 7.5 * MS
        d.polygon([(cx_ - 3 * MS, cy_ + 3 * MS), (cx_ - 3 * MS, cy_ - 2.6 * MS), (cx_ - 1.6 * MS, cy_ - 2.6 * MS), (cx_ - 1.6 * MS, cy_ - 1 * MS),
                   (cx_ - .7 * MS, cy_ - 1 * MS), (cx_ - .7 * MS, cy_ - 2.6 * MS), (cx_ + .7 * MS, cy_ - 2.6 * MS), (cx_ + .7 * MS, cy_ - 1 * MS),
                   (cx_ + 1.6 * MS, cy_ - 1 * MS), (cx_ + 1.6 * MS, cy_ - 2.6 * MS), (cx_ + 3 * MS, cy_ - 2.6 * MS), (cx_ + 3 * MS, cy_ + 3 * MS)],
                  fill=rgba(rgb("#e0b850")))


if __name__ == "__main__":
    which = [int(a) for a in sys.argv[1:]] or list(range(1, 13))
    for n in which:
        build_map(n)
        print("map", n, "ok")
    hp = os.path.join(lg.ROOT, "data", "houses.json")
    old = json.load(open(hp)) if os.path.exists(hp) else {}
    old.update(HOUSES)
    json.dump(old, open(hp, "w"), indent=1, sort_keys=True)
