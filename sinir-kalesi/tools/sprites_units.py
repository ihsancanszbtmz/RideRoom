"""Friendly unit sprites: soldiers, militia, hero (enemies: sprites_enemies.py). Realistic proportions, facing right.

Frames per unit: w0..w3 (walk cycle), a0, a1 (attack), dead.
"""
import math

UK = 1.32  # units are drawn 32% larger than their logical size (readability on phones)

from PIL import Image

from art_lib import Canvas, limb, rgb, shade, rgba, tex_poly, glow

SKIN = rgb("#e2a979")
STEEL = rgb("#b9c1c9")
DSTEEL = rgb("#5d6573")
LEATHER = rgb("#7d5332")
BOOT = rgb("#4a2f1e")

UNITS = {
    # friendly: blue and steel
    "soldier1": dict(tunic=rgb("#2f62b5"), legs=rgb("#6b4a2c"), body="cloth", helm="kettle", helm_col=STEEL,
                     shield=("round", rgb("#2b5cae"), rgb("#f0c75a")), weapon="spear"),
    "soldier2": dict(tunic=rgb("#2a5aab"), legs=rgb("#5a4a3c"), body="mail", body_col=STEEL, surcoat=rgb("#2d66c0"),
                     helm="nasal", helm_col=STEEL, shield=("kite", rgb("#2a5cb4"), rgb("#f0c75a")), weapon="sword"),
    "soldier3": dict(tunic=rgb("#2456a8"), legs=DSTEEL, body="plate", body_col=rgb("#cfd6dc"), surcoat=rgb("#2a62bd"),
                     helm="great", helm_col=rgb("#cfd6dc"), shield=("kite", rgb("#2356b0"), rgb("#f3cd60")),
                     weapon="sword", cape=rgb("#1f4c9c")),
    "guard": dict(tunic=rgb("#3d4856"), legs=DSTEEL, body="plate", body_col=rgb("#aab3bd"), surcoat=rgb("#4a5868"),
                  helm="great", helm_col=rgb("#b6bec7"), shield=("big", rgb("#4a5868"), rgb("#e6bd55")),
                  weapon="sword", scale=1.08),
    "blade": dict(tunic=rgb("#7c2019"), legs=rgb("#3a2a22"), body="mail", body_col=rgb("#9ea4aa"),
                  surcoat=rgb("#8e241c"), helm="spike", helm_col=rgb("#c8ccd0"), weapon="saber",
                  cape=rgb("#5a1712"), scale=1.04),
    # gold-bought mercenaries: blackened plate, gold-trimmed black surcoat, horned helm, longsword
    "merc": dict(tunic=rgb("#2a2420"), legs=rgb("#3a3430"), body="plate", body_col=rgb("#6e6a66"), surcoat=rgb("#1f1b19"),
                 helm="horned", helm_col=rgb("#7a7570"), shield=("big", rgb("#221d1a"), rgb("#d9a93c")),
                 weapon="longsword", cape=rgb("#5c1a14"), cape_trim=rgb("#d9a93c"), scale=1.12),
    # roadside hermit healer: grey-brown hooded robe, gnarled staff, slightly stooped and small
    "hermit": dict(tunic=rgb("#6b5f4c"), legs=rgb("#4b4236"), body="robe", body_col=rgb("#6b5f4c"),
                   helm="hood", helm_col=rgb("#574c3d"), weapon="staff", scale=0.9),
    "militia": dict(tunic=rgb("#b07a3e"), legs=rgb("#6b4a2c"), body="cloth", helm="cap", helm_col=rgb("#7d4e2c"),
                    weapon="pitchfork"),
    "hero": dict(tunic=rgb("#23509e"), legs=DSTEEL, body="plate", body_col=rgb("#dde2e6"), surcoat=rgb("#2559b0"),
                 helm="plume", helm_col=rgb("#dfe4e8"), plume=rgb("#d8392b"), weapon="longsword",
                 cape=rgb("#1d469a"), cape_trim=rgb("#efc252"), scale=1.18),
}


def frame_pose(frame):
    """Leg swing (rad), arm swing, bob, attack phase (-1 none, 0 windup, 1 strike)."""
    if frame.startswith("w"):
        ph = int(frame[1]) / 4.0
        s = math.sin(ph * 2 * math.pi)
        return s * 0.5, -s * 0.45, abs(math.cos(ph * 2 * math.pi)) * 0.8, -1
    if frame == "a0":
        return 0.15, 0.0, 0.0, 0
    if frame == "a1":
        return -0.2, 0.0, 0.3, 1
    return 0, 0, 0, -1


def leg(c, hip, ang, col, boot, L, thick=1.0):
    knee = (hip[0] + math.sin(ang) * L, hip[1] + math.cos(ang) * L)
    bend = max(0.0, -ang) * 0.9 + 0.08
    foot = (knee[0] + math.sin(ang - bend) * L, knee[1] + math.cos(ang - bend) * L)
    limb(c, hip, knee, 4.3 * L / 8.5 * thick, col)
    limb(c, knee, foot, 3.5 * L / 8.5 * thick, col)
    fx, fy = foot
    c.shaded_poly([(fx - 2.0, fy - 3.0), (fx + 1.2, fy - 3.2), (fx + 3.6, fy - 1.3), (fx + 3.8, fy + 0.4),
                   (fx - 2.2, fy + 0.4)], boot, dark=0.5, light=1.25)


def weapon(c, kind, hand, ang, S):
    """Draw a weapon in `hand` pointing at angle ang (0 = up, + = forward)."""
    hx, hy = hand
    dx, dy = math.sin(ang), -math.cos(ang)
    wood = rgb("#5b432d")
    if kind in ("spear", "pitchfork"):
        a = (hx - dx * 7 * S, hy - dy * 7 * S)
        b = (hx + dx * 17 * S, hy + dy * 17 * S)
        c.line([a, b], wood, 1.0 * S)
        if kind == "spear":
            tip = (b[0] + dx * 4.5 * S, b[1] + dy * 4.5 * S)
            nx, ny = -dy, dx
            c.shaded_poly([(b[0] + nx * 1.2 * S, b[1] + ny * 1.2 * S), tip, (b[0] - nx * 1.2 * S, b[1] - ny * 1.2 * S)],
                          STEEL, dark=0.5, light=1.3)
        else:
            nx, ny = -dy, dx
            for k in (-1.3, 0, 1.3):
                s0 = (b[0] + nx * k * S, b[1] + ny * k * S)
                c.line([s0, (s0[0] + dx * 4 * S, s0[1] + dy * 4 * S)], DSTEEL, 0.5 * S)
            c.line([(b[0] + nx * 1.4 * S, b[1] + ny * 1.4 * S), (b[0] - nx * 1.4 * S, b[1] - ny * 1.4 * S)], DSTEEL, 0.6 * S)
    elif kind in ("sword", "longsword", "dagger"):
        L = {"sword": 10, "longsword": 13, "dagger": 6}[kind] * S
        nx, ny = -dy, dx
        g0 = (hx + dx * 1.2 * S, hy + dy * 1.2 * S)
        c.line([(g0[0] + nx * 2.0 * S, g0[1] + ny * 2.0 * S), (g0[0] - nx * 2.0 * S, g0[1] - ny * 2.0 * S)],
               rgb("#6b5530"), 0.8 * S)
        tip = (g0[0] + dx * L, g0[1] + dy * L)
        w = 0.75 * S
        c.shaded_poly([(g0[0] + nx * w, g0[1] + ny * w), (tip[0] + nx * 0.2, tip[1] + ny * 0.2),
                       (tip[0] - nx * 0.2, tip[1] - ny * 0.2), (g0[0] - nx * w, g0[1] - ny * w)],
                      rgb("#b8bec4"), dark=0.55, light=1.3, ew=0.3)
        c.line([(hx - dx * 2 * S, hy - dy * 2 * S), (hx, hy)], LEATHER, 0.9 * S)
    elif kind == "saber":
        nx, ny = -dy, dx
        g0 = (hx + dx * 1.2 * S, hy + dy * 1.2 * S)
        c.line([(g0[0] + nx * 1.8 * S, g0[1] + ny * 1.8 * S), (g0[0] - nx * 1.8 * S, g0[1] - ny * 1.8 * S)],
               rgb("#c9a447"), 0.8 * S)
        pts = []
        for k in range(8):
            t = k / 7
            bend = t * t * 2.4 * S
            pts.append((g0[0] + dx * 12 * S * t + nx * bend, g0[1] + dy * 12 * S * t + ny * bend))
        c.line(pts, rgb("#d4d9de"), 1.1 * S)
        c.line(pts[2:], rgb("#f2f4f6"), 0.35 * S)
        c.line([(hx - dx * 2 * S, hy - dy * 2 * S), (hx, hy)], rgb("#3a2a1c"), 0.9 * S)
    elif kind in ("axe", "greataxe"):
        L = (14 if kind == "axe" else 20) * S
        a = (hx - dx * 4 * S, hy - dy * 4 * S)
        b = (hx + dx * L, hy + dy * L)
        c.line([a, b], rgb("#3d2e22"), 1.2 * S)
        nx, ny = -dy, dx
        hb = (b[0] - dx * 3 * S, b[1] - dy * 3 * S)
        bw = 5.5 * S if kind == "greataxe" else 3.5 * S
        c.shaded_poly([(b[0], b[1]), (hb[0] - dx * 3 * S, hb[1] - dy * 3 * S),
                       (hb[0] + nx * bw - dx * 4 * S, hb[1] + ny * bw - dy * 4 * S),
                       (b[0] + nx * bw + dx * 2 * S, b[1] + ny * bw + dy * 2 * S)], rgb("#8e949b"), dark=0.45, light=1.3)
        if kind == "greataxe":
            c.shaded_poly([(b[0], b[1]), (hb[0] - dx * 3 * S, hb[1] - dy * 3 * S),
                           (hb[0] - nx * bw * 0.7 - dx * 4 * S, hb[1] - ny * bw * 0.7 - dy * 4 * S),
                           (b[0] - nx * bw * 0.7 + dx * 1.5 * S, b[1] - ny * bw * 0.7 + dy * 1.5 * S)],
                          rgb("#7d838a"), dark=0.45, light=1.25)
    elif kind == "club":
        L = 13 * S
        b = (hx + dx * L, hy + dy * L)
        nx, ny = -dy, dx
        c.shaded_poly([(hx + nx * 0.9 * S, hy + ny * 0.9 * S), (b[0] + nx * 2.6 * S, b[1] + ny * 2.6 * S),
                       (b[0] + dx * 1.5 * S, b[1] + dy * 1.5 * S),
                       (b[0] - nx * 2.6 * S, b[1] - ny * 2.6 * S), (hx - nx * 0.9 * S, hy - ny * 0.9 * S)],
                      rgb("#4e3b2a"), dark=0.5)
        for k in (0.55, 0.75, 0.92):
            p = (hx + dx * L * k + nx * 1.8 * S, hy + dy * L * k + ny * 1.8 * S)
            c.ellipse(p[0], p[1], 0.55 * S, 0.55 * S, rgb("#9a9a9a"))
    elif kind == "staff":
        a = (hx - dx * 8 * S, hy - dy * 8 * S)
        b = (hx + dx * 12 * S, hy + dy * 12 * S)
        c.line([a, b], rgb("#4a3826"), 0.9 * S)
        # bound bones and a dim green stone
        c.line([(b[0] - 2 * S, b[1] + 1 * S), (b[0] + 2 * S, b[1] - 1 * S)], rgb("#cfc6ae"), 0.7 * S)
        c.line([(b[0] - 1.5 * S, b[1] - 1.5 * S), (b[0] + 1.5 * S, b[1] + 1.5 * S)], rgb("#cfc6ae"), 0.7 * S)
        glow(c, b[0], b[1] - 1.5 * S, 3.2 * S, (120, 200, 120), 150)
        c.ellipse(b[0], b[1] - 1.5 * S, 1.0 * S, 1.0 * S, rgb("#7fbf7a"))


def shield(c, spec, center, S, flip_front=True):
    kind, col, emb = spec
    cx, cy = center
    if kind == "round":
        r = 4.6 * S
        c.shaded_ellipse(cx, cy, r * 0.8, r, col, dark=0.5, light=1.25, ew=0.5)
        c.ellipse(cx, cy, r * 0.8, r, None, edge=rgb("#6c6253"), ew=0.7 * S)
        c.line([(cx, cy - r * 0.8), (cx, cy + r * 0.8)], emb, 0.8 * S)
        c.line([(cx - r * 0.6, cy), (cx + r * 0.6, cy)], emb, 0.8 * S)
        c.shaded_ellipse(cx, cy, 1.1 * S, 1.3 * S, STEEL, dark=0.4, light=1.4, ew=0.2)
    else:
        h = (7.0 if kind == "kite" else 9.5) * S
        w = (3.6 if kind == "kite" else 4.8) * S
        pts = [(cx - w, cy - h * 0.45), (cx + w, cy - h * 0.45), (cx + w * 0.95, cy + h * 0.05),
               (cx, cy + h * 0.6), (cx - w * 0.95, cy + h * 0.05)]
        c.shaded_poly(pts, col, dark=0.45, light=1.2, ew=0.6)
        if kind == "kite":
            c.line([(cx, cy - h * 0.38), (cx, cy + h * 0.45)], emb, 0.9 * S)
            c.line([(cx - w * 0.75, cy - h * 0.12), (cx + w * 0.75, cy - h * 0.12)], emb, 0.9 * S)
        else:
            for k in (-0.5, 0.0, 0.5):
                c.ellipse(cx + w * k * 0.9, cy - h * 0.3, 0.6 * S, 0.6 * S, rgb("#8a8378"))
            c.line([(cx - w * 0.85, cy - h * 0.05), (cx + w * 0.85, cy - h * 0.05)], emb, 1.0 * S)


def head(c, spec, hc, S, skin):
    hx, hy = hc
    r = 3.7 * S
    helm = spec["helm"]
    hcol = spec.get("helm_col", STEEL)
    if helm != "hood":
        c.shaded_ellipse(hx, hy, r * 0.92, r, skin, dark=0.6, ew=0.35)
        c.line([(hx + r * 0.45, hy - 0.1 * S), (hx + r * 0.85, hy - 0.1 * S)], rgba(rgb("#2a1d16"), 200), 0.45 * S)
    if helm == "kettle":
        c.shaded_ellipse(hx, hy - r * 0.35, r * 1.75, r * 0.55, hcol, dark=0.5, light=1.3)
        c.shaded_ellipse(hx, hy - r * 0.7, r * 1.0, r * 0.85, hcol, dark=0.5, light=1.3)
    elif helm == "nasal":
        c.shaded_poly([(hx - r * 1.02, hy - r * 0.15), (hx + r * 1.02, hy - r * 0.15), (hx + r * 0.6, hy - r * 1.2),
                       (hx, hy - r * 1.75), (hx - r * 0.6, hy - r * 1.2)], hcol, dark=0.45, light=1.35)
        c.line([(hx + r * 0.85, hy - r * 0.2), (hx + r * 0.85, hy + r * 0.45)], shade(hcol, 0.7), 0.6 * S)
        c.line([(hx - r * 1.0, hy - r * 0.15), (hx + r * 1.0, hy - r * 0.15)], shade(hcol, 0.6), 0.5 * S)
    elif helm in ("great", "plume", "horned"):
        c.shaded_poly([(hx - r * 1.05, hy + r * 0.85), (hx + r * 1.05, hy + r * 0.85), (hx + r * 1.08, hy - r * 0.9),
                       (hx + r * 0.6, hy - r * 1.3), (hx - r * 0.6, hy - r * 1.3), (hx - r * 1.08, hy - r * 0.9)],
                      hcol, dark=0.4, light=1.35)
        c.line([(hx + r * 0.1, hy - r * 0.15), (hx + r * 1.05, hy - r * 0.15)], rgb("#15151a"), 0.55 * S)
        c.line([(hx + r * 0.5, hy - r * 1.25), (hx + r * 0.5, hy + r * 0.8)], shade(hcol, 1.2), 0.35 * S)
        if helm == "plume":
            pc = spec.get("plume", rgb("#8e2a22"))
            c.shaded_poly([(hx - r * 0.2, hy - r * 1.25), (hx - r * 2.6, hy - r * 1.2), (hx - r * 3.0, hy - r * 0.2),
                           (hx - r * 1.4, hy - r * 0.9), (hx + r * 0.4, hy - r * 1.6)], pc, dark=0.5)
        if helm == "horned":
            for sx in (-1, 1):
                b = (hx + sx * r * 0.9, hy - r * 0.9)
                c.shaded_poly([b, (b[0] + sx * r * 1.4, b[1] - r * 0.6), (b[0] + sx * r * 1.9, b[1] - r * 1.9),
                               (b[0] + sx * r * 0.8, b[1] - r * 0.4)], rgb("#cbbf9f"), dark=0.5, ew=0.3)
    elif helm == "spike":
        c.shaded_poly([(hx - r * 1.02, hy - r * 0.1), (hx + r * 1.02, hy - r * 0.1), (hx + r * 0.75, hy - r * 1.0),
                       (hx + r * 0.1, hy - r * 2.3), (hx - r * 0.65, hy - r * 1.0)], hcol, dark=0.45, light=1.4)
        c.line([(hx - r * 1.0, hy - r * 0.12), (hx + r * 1.0, hy - r * 0.12)], rgb("#c9a447"), 0.55 * S)
        c.shaded_poly([(hx - r * 1.0, hy - r * 0.1), (hx - r * 0.6, hy + r * 1.1), (hx - r * 1.4, hy + r * 1.0)],
                      rgb("#5d6168"), dark=0.5, ew=0.25)
    elif helm == "hood":
        c.shaded_poly([(hx - r * 1.2, hy + r * 1.3), (hx - r * 1.3, hy - r * 0.4), (hx - r * 0.5, hy - r * 1.4),
                       (hx + r * 0.7, hy - r * 1.2), (hx + r * 1.15, hy - r * 0.1), (hx + r * 1.0, hy + r * 1.2)],
                      hcol, dark=0.45)
        c.shaded_ellipse(hx + r * 0.45, hy + r * 0.05, r * 0.5, r * 0.65, rgb("#1d1915"), edge=False)
        c.line([(hx + r * 0.2, hy + r * 0.35), (hx + r * 0.95, hy + r * 0.35)], rgb("#3a2f28"), 0.9 * S)
    elif helm == "cap":
        c.shaded_poly([(hx - r * 1.05, hy - r * 0.2), (hx + r * 1.1, hy - r * 0.35), (hx + r * 0.3, hy - r * 1.3),
                       (hx - r * 0.9, hy - r * 1.0)], hcol, dark=0.5)
    elif helm == "antler":
        c.shaded_poly([(hx - r * 1.2, hy + r * 0.2), (hx + r * 1.15, hy + r * 0.1), (hx + r * 0.8, hy - r * 1.2),
                       (hx - r * 0.9, hy - r * 1.2)], rgb("#5a4a3a"), dark=0.5)
        for sx in (-1, 1):
            b = (hx + sx * r * 0.5, hy - r * 1.1)
            pts = [b, (b[0] + sx * r * 0.9, b[1] - r * 1.6), (b[0] + sx * r * 2.0, b[1] - r * 2.4)]
            c.line(pts, rgb("#cdbf9c"), 0.55 * S)
            c.line([pts[1], (pts[1][0] - sx * r * 0.3, pts[1][1] - r * 1.4)], rgb("#cdbf9c"), 0.5 * S)
        c.ellipse(hx + r * 0.6, hy - r * 0.05, 0.5 * S, 0.5 * S, rgb("#d9d2c0"))
    elif helm == "hair":
        c.shaded_poly([(hx - r * 1.0, hy + r * 0.3), (hx - r * 1.05, hy - r * 0.5), (hx - r * 0.4, hy - r * 1.1),
                       (hx + r * 0.6, hy - r * 1.05), (hx + r * 0.95, hy - r * 0.45), (hx + r * 0.2, hy - r * 0.55),
                       (hx - r * 0.3, hy + r * 0.1)], hcol, dark=0.55)
    elif helm == "scarf":
        c.shaded_poly([(hx - r * 1.15, hy + r * 1.2), (hx - r * 1.2, hy - r * 0.4), (hx - r * 0.4, hy - r * 1.25),
                       (hx + r * 0.6, hy - r * 1.15), (hx + r * 1.0, hy - r * 0.5), (hx + r * 0.5, hy - r * 0.6),
                       (hx - r * 0.35, hy + r * 0.2), (hx - r * 0.6, hy + r * 1.3)], hcol, dark=0.5)
        c.line([(hx - r * 0.9, hy - r * 0.35), (hx + r * 0.8, hy - r * 0.75)], rgba(shade(hcol, 1.3), 200), 0.4 * S)
    elif helm == "none":
        c.line([(hx + r * 0.6, hy + r * 0.5), (hx + r * 0.75, hy + r * 0.0)], rgb("#e3dcc5"), 0.5 * S)  # tusk


def torso(c, spec, hip, sh, S, bob):
    body = spec.get("body", "cloth")
    tun = spec["tunic"]
    w_h, w_s = 4.2 * S, 5.6 * S
    if body == "brute":
        w_h, w_s = 4.6 * S, 6.2 * S
    pts = [(hip[0] - w_h, hip[1]), (hip[0] + w_h * 0.9, hip[1]), (sh[0] + w_s * 0.95, sh[1] + 0.5 * S),
           (sh[0] + w_s * 0.5, sh[1] - 0.8 * S), (sh[0] - w_s * 0.6, sh[1] - 0.8 * S), (sh[0] - w_s, sh[1] + 0.6 * S)]
    if body == "mail":
        tex_poly(c, pts, "mail", spec.get("body_col", STEEL), dark=0.5, light=1.2)
    elif body == "plate":
        c.shaded_poly(pts, spec.get("body_col", STEEL), dark=0.42, light=1.38)
        c.line([(sh[0] + w_s * 0.3, sh[1] + 1 * S), (hip[0] + w_h * 0.3, hip[1] - 1 * S)],
               shade(spec.get("body_col", STEEL), 1.35), 0.4 * S)
    elif body == "brute":
        c.shaded_poly(pts, spec.get("skin", SKIN), dark=0.48, light=1.15)
        c.line([(sh[0] - w_s * 0.2, sh[1] + 2 * S), (sh[0] + w_s * 0.6, sh[1] + 5 * S)], shade(spec["skin"], 0.7), 0.5 * S)
    elif body == "robe":
        tex_poly(c, pts, "cloth", tun, dark=0.5)
    else:
        tex_poly(c, pts, "cloth", tun, dark=0.55)
    # skirt / surcoat over hips
    sc = spec.get("surcoat", tun)
    if body == "brute":
        sc = spec["tunic"]
    long = 9.0 * S if body == "robe" else 5.5 * S
    skirt = [(hip[0] - w_h * 1.05, hip[1] - 2.5 * S), (hip[0] + w_h * 1.0, hip[1] - 2.5 * S),
             (hip[0] + w_h * 1.35, hip[1] + long), (hip[0] - w_h * 1.4, hip[1] + long)]
    tex_poly(c, skirt, "cloth", sc, dark=0.5, seed=3)
    if spec.get("surcoat") and body in ("mail", "plate"):
        front = [(sh[0] - w_s * 0.35, sh[1] + 1.2 * S), (sh[0] + w_s * 0.7, sh[1] + 1.2 * S),
                 (hip[0] + w_h * 0.8, hip[1] - 1 * S), (hip[0] - w_h * 0.5, hip[1] - 1 * S)]
        tex_poly(c, front, "cloth", spec["surcoat"], dark=0.5, seed=5)
    c.shaded_poly([(hip[0] - w_h, hip[1] - 2.8 * S), (hip[0] + w_h, hip[1] - 2.8 * S),
                   (hip[0] + w_h, hip[1] - 1.6 * S), (hip[0] - w_h, hip[1] - 1.6 * S)], LEATHER, ew=0.25)
    if spec.get("fur"):
        c.shaded_ellipse(sh[0], sh[1] + 0.5 * S, w_s * 1.25, 2.2 * S, rgb("#6e5c45"), dark=0.5)


def draw_humanoid(name, frame):
    spec = UNITS[name]
    S = spec.get("scale", 1.0)
    big = S > 1.3
    W_, H_ = (60 * S, 64 * S)
    c = Canvas(W_, H_, (W_ * 0.45, H_ * 0.86), out_scale=2 * UK, ss=4)
    legsw, armsw, bob, atk = frame_pose(frame)
    skin = spec.get("skin", SKIN)
    hunch = 2.2 * S if spec.get("body") == "brute" else 0.0
    L = 8.5 * S
    hip = (0, -17 * S - bob * S)
    sh = (0.6 * S + hunch * 0.6, -28.5 * S - bob * S + hunch * 0.5)
    hc = (1.2 * S + hunch * 1.4, -32.8 * S - bob * S + hunch * 1.2)
    if spec.get("body") == "brute":
        hc = (hc[0] + 1.5 * S, hc[1] + 2.0 * S)
    cape = spec.get("cape")
    if cape:
        fl = math.sin(legsw * 2) * 1.5 * S
        pts = [(sh[0] - 3.6 * S, sh[1]), (sh[0] + 1.0 * S, sh[1] - 0.5 * S), (hip[0] - 2.5 * S, hip[1] + 6 * S),
               (hip[0] - 7.5 * S - fl, hip[1] + 11 * S), (hip[0] - 9 * S - fl, hip[1] + 4 * S)]
        tex_poly(c, pts, "cloth", cape, dark=0.45, seed=9)
        if spec.get("cape_trim"):
            c.line([pts[2], pts[3]], spec["cape_trim"], 0.6 * S)
    legc = spec["legs"]
    boot = BOOT
    # back limbs (darker)
    thick = 1.5 if spec.get("body") == "brute" else 1.0
    leg(c, (hip[0] - 0.8 * S, hip[1]), -legsw, shade(legc, 0.75), shade(boot, 0.8), L, thick)
    shield_spec = spec.get("shield")
    wpn = spec.get("weapon")
    # back arm holds the weapon when the unit carries a shield
    arm_len = 6.8 * S
    if atk == 0:
        w_ang = -0.9
    elif atk == 1:
        w_ang = 1.9 if wpn not in ("spear", "pitchfork") else 1.45
    else:
        w_ang = 0.35 + armsw * 0.3
    if wpn in ("spear", "pitchfork") and atk == -1:
        w_ang = 0.1
    back_sh = (sh[0] - 1.0 * S, sh[1] + 0.8 * S)
    if shield_spec:
        ua = (-0.5 if atk == 0 else (1.2 if atk == 1 else 0.25 + armsw))
        elbow = (back_sh[0] + math.sin(ua) * arm_len, back_sh[1] + math.cos(ua) * arm_len * 0.9)
        if atk == 0:
            elbow = (back_sh[0] - 2 * S, back_sh[1] - 4.5 * S)
        hand = (elbow[0] + math.sin(w_ang) * 5.5 * S, elbow[1] - math.cos(w_ang) * 5.5 * S) if atk != -1 else \
            (elbow[0] + 2.5 * S, elbow[1] + 4.5 * S)
        limb(c, back_sh, elbow, 3.5 * S, shade(spec["tunic"], 0.7))
        limb(c, elbow, hand, 3.0 * S, shade(spec["tunic"], 0.7))
        weapon(c, wpn, hand, w_ang, S)
    else:
        limb(c, back_sh, (back_sh[0] - 1.5 * S - armsw * 4 * S, back_sh[1] + arm_len),
             3.5 * S, shade(spec["tunic"], 0.7))
    # front leg
    leg(c, (hip[0] + 0.8 * S, hip[1]), legsw, legc, boot, L, thick)
    torso(c, spec, hip, sh, S, bob)
    head(c, spec, hc, S, skin)
    # front arm
    front_sh = (sh[0] + 1.2 * S, sh[1] + 1.0 * S)
    if shield_spec:
        elbow = (front_sh[0] + 2.0 * S, front_sh[1] + 5.0 * S)
        hand = (elbow[0] + 3.2 * S, elbow[1] + 0.5 * S)
        limb(c, front_sh, elbow, 3.6 * S, spec["tunic"])
        limb(c, elbow, hand, 3.1 * S, spec["tunic"])
        sx = 4.5 * S + (1.2 * S if atk == 1 else 0)
        shield(c, shield_spec, (front_sh[0] + sx, front_sh[1] + 6.5 * S), S)
    else:
        if atk == 0:
            ua = -2.3
        elif atk == 1:
            ua = 1.2
        else:
            ua = 0.4 + armsw
        if wpn in ("staff",) and atk == -1:
            ua = 0.9
        elbow = (front_sh[0] + math.sin(ua) * arm_len * 0.55, front_sh[1] + math.cos(ua) * arm_len * 0.75)
        if atk == 0:
            elbow = (front_sh[0] - 1.5 * S, front_sh[1] - 5 * S)
        fa = ua + (0.6 if atk == -1 else 0.2)
        hand = (elbow[0] + math.sin(fa) * 5.5 * S, elbow[1] + math.cos(fa) * 5.5 * S)
        if atk == 0:
            hand = (elbow[0] - 2.5 * S, elbow[1] - 3.5 * S)
        if spec.get("body") == "brute":
            limb(c, front_sh, elbow, 4.2 * S, skin)
            limb(c, elbow, hand, 3.6 * S, skin)
        else:
            col = spec.get("body_col", spec["tunic"]) if spec.get("body") == "plate" else spec["tunic"]
            limb(c, front_sh, elbow, 3.6 * S, col)
            limb(c, elbow, hand, 3.1 * S, col)
        if wpn:
            if atk == 0:
                wa = -0.6
            elif atk == 1:
                wa = 2.1
            elif wpn in ("spear", "pitchfork", "staff"):
                wa = 0.15
            else:
                wa = 0.6 + armsw * 0.3
            weapon(c, wpn, hand, wa, S)
        c.shaded_ellipse(hand[0], hand[1], 1.5 * S, 1.5 * S, skin, ew=0.25)
    return c.result(), (W_ * 0.45 * 2 * UK, H_ * 0.86 * 2 * UK)


def dead_frame(img, anchor):
    """Lying body: rotate the standing frame onto its back, darkened."""
    w, h = img.size
    r = img.rotate(80, resample=Image.BICUBIC, expand=True)
    px = r.load()
    out = Image.new("RGBA", r.size)
    out.paste(r)
    import numpy as np
    a = np.asarray(out, np.float32)
    a[..., :3] *= 0.7
    out = Image.fromarray(a.astype("uint8"), "RGBA")
    bb = out.getbbox() or (0, 0, 1, 1)
    out = out.crop(bb)
    return out, (out.size[0] * 0.5, out.size[1] * 0.85)


def flat_dead(img):
    import numpy as np
    a = np.asarray(img, np.float32).copy()
    a[..., :3] *= 0.65
    im = Image.fromarray(a.astype("uint8"), "RGBA")
    bb = im.getbbox() or (0, 0, 1, 1)
    im = im.crop(bb).transpose(Image.FLIP_TOP_BOTTOM)
    im = im.resize((im.size[0], max(1, int(im.size[1] * 0.55))), Image.BICUBIC)
    return im, (im.size[0] * 0.5, im.size[1] * 0.8)


FRAMES = ["w0", "w1", "w2", "w3", "a0", "a1"]


VILLAGERS = {
    "vil_a": dict(tunic=rgb("#7a5a36"), legs=rgb("#4f3b28"), body="cloth", helm="hair", helm_col=rgb("#3b2a1c"), scale=0.92),
    "vil_b": dict(tunic=rgb("#8e3a2c"), legs=rgb("#5a3428"), body="cloth", helm="scarf", helm_col=rgb("#d9c79a"), scale=0.88),
    "vil_c": dict(tunic=rgb("#5d6a3e"), legs=rgb("#463a2c"), body="cloth", helm="cap", helm_col=rgb("#6b4c32"), scale=0.9),
    "vil_d": dict(tunic=rgb("#3f5874"), legs=rgb("#3e352c"), body="cloth", helm="scarf", helm_col=rgb("#b8473a"), scale=0.86),
}


def all_villagers():
    """Unarmed townsfolk for the village inside the walls: walk frames and a fallen pose."""
    out = {}
    for n, spec in VILLAGERS.items():
        UNITS[n] = spec
        for f in ["w0", "w1", "w2", "w3"]:
            out["%s_%s" % (n, f)] = draw_humanoid(n, f)
        out["%s_dead" % n] = dead_frame(*out["%s_w0" % n])
        del UNITS[n]
    return out


def all_units():
    """Returns {sprite_name: (image, anchor)}."""
    out = {}
    for n in UNITS:
        for f in FRAMES:
            out["%s_%s" % (n, f)] = draw_humanoid(n, f)
        out["%s_dead" % n] = dead_frame(*out["%s_w0" % n])
    return out
