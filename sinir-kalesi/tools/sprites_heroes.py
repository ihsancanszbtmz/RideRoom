"""Hero sprites (the selectable commanders) and their large portraits.

Alp keeps his knight sprite from sprites_units ("hero_*"); the archer, mage and
healer use the detailed humanoid rig from sprites_enemies2 in friendly colours.
Frames: w0..w3, a0 (wind-up / draw), a1 (release / strike), plus a lying body.
Portraits are separate PNGs (assets/art/portrait_<id>.png) for the heroes screen.
"""
import math
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import sprites_enemies
import sprites_enemies2 as e2
import sprites_units
from art_lib import rgb, shade, mix, glow
from sprites_units import dead_frame

LEATHER = rgb("#6b4a2e")


def _bow_front(c, S, P, hand, fsh, o):
    """Recurve bow in the front hand; string to the drawing hand on a0."""
    hx, hy = hand
    if P["atk"] >= 0:
        top, bot = (hx - 1.0 * S, hy - 9.5 * S), (hx - 1.0 * S, hy + 9.5 * S)
        belly = (hx + 3.2 * S, hy)
    else:
        top, bot = (hx + 4.5 * S, hy - 8.0 * S), (hx - 4.0 * S, hy + 8.5 * S)
        belly = (hx + 3.0 * S, hy + 1.5 * S)
    pts = []
    for k in range(9):
        t = k / 8
        q = 4 * t * (1 - t)
        x = top[0] + (bot[0] - top[0]) * t + (belly[0] - (top[0] + bot[0]) / 2) * q
        y = top[1] + (bot[1] - top[1]) * t + (belly[1] - (top[1] + bot[1]) / 2) * q
        pts.append((x, y))
    c.line(pts, rgb("#2a1c12"), 1.6 * S)
    c.line(pts, rgb("#7a5230"), 1.0 * S)
    for tip in (top, bot):
        c.ellipse(tip[0], tip[1], 0.6 * S, 0.6 * S, rgb("#d9b75a"))
    bh = o.get("_bhand", hand)
    if P["atk"] == 0:
        c.line([top, bh, bot], rgb("#e8e0cc"), 0.3 * S)
        # nocked arrow from the string to past the bow
        tip = (hx + 6.0 * S, hy)
        c.line([bh, tip], rgb("#8a6a44"), 0.6 * S)
        c.shaded_poly([(tip[0], tip[1] - 0.9 * S), (tip[0] + 2.4 * S, tip[1]), (tip[0], tip[1] + 0.9 * S)],
                      rgb("#c8ced3"), dark=0.5, ew=0.2)
        c.shaded_poly([(bh[0] - 0.5 * S, bh[1]), (bh[0] - 2.5 * S, bh[1] - 1.2 * S), (bh[0] - 2.0 * S, bh[1])],
                      rgb("#d84a2a"), edge=False)
    else:
        c.line([top, bot], rgb("#e8e0cc"), 0.3 * S)


def _quiver(c, S, P, hip, sh, lean):
    q0 = e2.rot((hip[0] - 3.5 * S, hip[1] - 13.0 * S), hip, lean)
    q1 = e2.rot((hip[0] - 5.5 * S, hip[1] - 3.0 * S), hip, lean)
    c.line([q0, q1], rgb("#3a2618"), 3.2 * S)
    c.line([q0, q1], LEATHER, 2.4 * S)
    for k in range(4):
        c.line([(q0[0] + (k - 1.5) * 0.8 * S, q0[1]), (q0[0] + (k - 1.5) * 1.0 * S + 0.5 * S, q0[1] - 3.0 * S)],
               rgb("#e9e2d0"), 0.4 * S)
        c.ellipse(q0[0] + (k - 1.5) * 1.0 * S + 0.5 * S, q0[1] - 3.2 * S, 0.5 * S, 0.5 * S,
                  [rgb("#d84a2a"), rgb("#f2f2f2")][k % 2])
    e2.strap(c, e2.rot((hip[0] - 4.0 * S, hip[1] - 12.5 * S), hip, lean),
             e2.rot((hip[0] + 4.0 * S, hip[1] - 2.0 * S), hip, lean), S)


def _star_trim(c, S, P, hip, sh, lean):
    for k in range(4):
        p = e2.rot((hip[0] - 3.0 * S + k * 2.2 * S, hip[1] + 8.5 * S), hip, lean * 0.3)
        c.ellipse(p[0], p[1], 0.45 * S, 0.45 * S, rgb("#e8e0a8"))
    c.line([e2.rot((hip[0] + 0.5 * S, hip[1] - 13 * S), hip, lean), e2.rot((hip[0] + 0.8 * S, hip[1] + 9 * S), hip, lean)],
           rgb("#c9d0d8"), 0.6 * S)


def _sash(c, S, P, hip, sh, lean):
    e2.strap(c, e2.rot((hip[0] - 4.0 * S, hip[1] - 12.5 * S), hip, lean),
             e2.rot((hip[0] + 4.0 * S, hip[1] - 1.5 * S), hip, lean), S, w=1.4)
    c.line([e2.rot((hip[0] + 0.5 * S, hip[1] - 1.0 * S), hip, lean * 0.3),
            e2.rot((hip[0] + 0.8 * S, hip[1] + 10 * S), hip, lean * 0.3)], rgb("#d9b75a"), 0.9 * S)
    p = e2.rot((hip[0] + 0.6 * S, hip[1] - 9.5 * S), hip, lean)
    c.line([(p[0] - 1.4 * S, p[1]), (p[0] + 1.4 * S, p[1])], rgb("#d9b75a"), 0.6 * S)
    c.line([(p[0], p[1] - 1.4 * S), (p[0], p[1] + 1.4 * S)], rgb("#d9b75a"), 0.6 * S)


def _bow_arms(P):
    if P["atk"] == 0:
        return 1.5, 1.55, 0.0
    if P["atk"] == 1:
        return 1.55, 1.6, 0.0
    return 0.35 + P["arms"] * 0.5, 0.7 + P["arms"] * 0.4, 0.0


def _draw_arms(P):
    if P["atk"] == 0:        # string hand pulled back to the cheek
        return 1.75, -0.2, 0.0
    if P["atk"] == 1:        # released, hand flies back
        return 1.9, 0.6, 0.0
    return 0.3 - P["arms"] * 0.8, 0.8 - P["arms"] * 0.6, 0.0


SPECS = {
    "sena": dict(S=1.08, head="ranger", hood=rgb("#3d5a2e"), skin=rgb("#e6b48a"), sleeve=rgb("#4a6a34"),
                 fore=rgb("#e6b48a"), trou=rgb("#5a4632"), torso=("cloth", rgb("#4f6e36")), details=_quiver,
                 fw="", bw="", fw_angles=_bow_arms, bw_angles=_draw_arms, bracer=LEATHER, cuff=rgb("#3d5a2e"),
                 cape=rgb("#2f4a24"), cape_len=12, seed=41, buckle=rgb("#d9b75a")),
    "kerem": dict(S=1.1, head="sage", hat=rgb("#22356e"), skin=rgb("#d8a882"), sleeve=rgb("#2a3f80"),
                  trou=rgb("#22356e"), torso=("cloth", rgb("#2a3f80")), skirt=rgb("#22356e"), skirt_len=10.0,
                  details=_star_trim, fw="orbstaff", bw="", cape=rgb("#1a2858"), cape_len=17, stride=0.7,
                  seed=43, buckle=rgb("#c9d0d8")),
    "ayla": dict(S=1.06, head="healer", hair=rgb("#3a2418"), skin=rgb("#e8b890"), sleeve=rgb("#ece4d0"),
                 trou=rgb("#ddd3bc"), torso=("cloth", rgb("#ece4d0")), skirt=rgb("#e6dcc4"), skirt_len=10.5,
                 details=_sash, fw="sunstaff", bw="", cape=rgb("#c9a44a"), cape_len=15, stride=0.7, chest=5.6,
                 waist=3.9, seed=47, belt=False),
}
FRAMES = ["w0", "w1", "w2", "w3", "a0", "a1"]


def draw(name, frame):
    o = dict(SPECS[name])
    if name == "sena":
        o["front"] = lambda c, S, P, hand, fsh: _bow_front(c, S, P, hand, fsh, o)
    return e2.hum(frame, o)


def all_heroes():
    out = {}
    for n in SPECS:
        for f in FRAMES:
            out["hero_%s_%s" % (n, f)] = draw(n, f)
        out["hero_%s_dead" % n] = dead_frame(*out["hero_%s_w0" % n])
    return out


# ---------------------------------------------------------------- portraits
PORTRAIT_COL = {"alp": (90, 140, 255), "sena": (120, 220, 110), "kerem": (120, 150, 255), "ayla": (255, 215, 120)}


def _big(name, frame, k):
    """Render a hero frame at k times the usual resolution."""
    old_u, old_e = sprites_units.UK, sprites_enemies.UK
    sprites_units.UK = old_u * k
    sprites_enemies.UK = old_e * k
    try:
        if name == "alp":
            img, anc = sprites_units.draw_humanoid("hero", frame)
        else:
            img, anc = draw(name, frame)
    finally:
        sprites_units.UK, sprites_enemies.UK = old_u, old_e
    return img, anc


def portrait(name, W=360, H=440):
    """Hero on a lit stone pedestal against a soft glow: a stage-like, three-dimensional look."""
    col = PORTRAIT_COL[name]
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    # back glow
    g = Image.new("L", (W, H), 0)
    ImageDraw.Draw(g).ellipse([W * 0.08, H * 0.05, W * 0.92, H * 0.85], fill=200)
    g = g.filter(ImageFilter.GaussianBlur(W * 0.12))
    back = Image.new("RGBA", (W, H), col + (0,))
    back.putalpha(g.point(lambda v: int(v * 0.55)))
    out.alpha_composite(back)
    # pedestal: two stacked stone discs, lit from the upper left
    cx, py = W / 2, H * 0.86
    for (rx, ry, dy, base) in ((W * 0.40, H * 0.07, 12, (70, 64, 58)), (W * 0.36, H * 0.06, 0, (118, 110, 100))):
        disc = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        d = ImageDraw.Draw(disc)
        d.rectangle([cx - rx, py + dy - 10, cx + rx, py + dy + 8], fill=tuple(int(v * 0.6) for v in base) + (255,))
        d.ellipse([cx - rx, py + dy + 8 - ry, cx + rx, py + dy + 8 + ry], fill=tuple(int(v * 0.6) for v in base) + (255,))
        d.ellipse([cx - rx, py + dy - 10 - ry, cx + rx, py + dy - 10 + ry], fill=base + (255,))
        hl = Image.new("L", (W, H), 0)
        ImageDraw.Draw(hl).ellipse([cx - rx * 0.9, py + dy - 10 - ry * 0.85, cx + rx * 0.2, py + dy - 10 + ry * 0.2], fill=90)
        hl = hl.filter(ImageFilter.GaussianBlur(8))
        light = Image.new("RGBA", (W, H), (255, 240, 210, 0))
        light.putalpha(hl)
        disc.alpha_composite(light)
        out.alpha_composite(disc)
    # contact shadow
    sh = Image.new("L", (W, H), 0)
    ImageDraw.Draw(sh).ellipse([cx - W * 0.2, py - 20, cx + W * 0.2, py + 2], fill=160)
    sh = sh.filter(ImageFilter.GaussianBlur(6))
    shadow = Image.new("RGBA", (W, H), (10, 8, 6, 0))
    shadow.putalpha(sh)
    out.alpha_composite(shadow)
    # the hero, scaled to the stage
    img, anc = _big(name, "w0" if name == "alp" else "a0", 3.2)
    bb = img.getbbox()
    fig_h = bb[3] - bb[1]
    k = (H * 0.74) / fig_h
    img = img.resize((int(img.size[0] * k), int(img.size[1] * k)), Image.LANCZOS)
    ax, ay = anc[0] * k, bb[3] * k
    fig = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    fig.paste(img, (int(cx - ax), int(py - 12 - ay)), img)
    # coloured rim light from behind (right side)
    a = np.asarray(fig.getchannel("A"), np.float32) / 255.0
    sx = np.zeros_like(a)
    sx[:, :-6] = a[:, 6:]
    rim = np.clip(a - sx, 0, 1)
    rim = np.asarray(Image.fromarray((rim * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(2.5)),
                     np.float32) / 255.0 * a
    arr = np.asarray(fig, np.float32).copy()
    kk = (rim * 0.65)[..., None]
    arr[..., :3] = arr[..., :3] * (1 - kk) + np.array(mix(col, (255, 255, 255), 0.4), np.float32) * kk
    out.alpha_composite(Image.fromarray(arr.astype(np.uint8), "RGBA"))
    return out


def write_portraits(art_dir):
    for n in ("alp", "sena", "kerem", "ayla"):
        portrait(n).save(os.path.join(art_dir, "portrait_%s.png" % n))


if __name__ == "__main__":
    import sys
    sc = "/tmp/claude-0/s/741343705038/scratchpad/"
    rows = [[draw(n, f)[0] for f in FRAMES] for n in SPECS]
    cw = max(i.size[0] for r in rows for i in r)
    ch = max(i.size[1] for r in rows for i in r)
    sheet = Image.new("RGBA", (cw * len(FRAMES), ch * len(rows)), (112, 128, 74, 255))
    for y, r in enumerate(rows):
        for x, im in enumerate(r):
            sheet.alpha_composite(im, (x * cw, y * ch + ch - im.size[1]))
    sheet.save(sc + "heroes.png")
    strip = Image.new("RGBA", (360 * 4, 440), (30, 24, 20, 255))
    for i, n in enumerate(("alp", "sena", "kerem", "ayla")):
        strip.alpha_composite(portrait(n), (i * 360, 0))
    strip.save(sc + "portraits.png")
    print("ok", sheet.size)
