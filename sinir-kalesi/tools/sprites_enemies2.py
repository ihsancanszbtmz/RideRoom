"""Second wave of enemies (campaign regions II-IV) and the three new bosses.

Same rig, materials and frame set as sprites_enemies: facing right, feet on
y = 0; frames w0..w3 (walk), a0 (wind-up), a1 (strike), h (flinch), plus a
lying body for the death animation. Humanoids share one configurable body
(hum) and differ in build, armour, head and weapons; creatures (beetle,
wyvern, the siege ram) have their own drawers.
"""
import math
import random

import numpy as np

from art_lib import Canvas, limb, rgb, shade, mix, tex_poly, glow, rgba
from sprites_units import UK, dead_frame, flat_dead
from sprites_enemies import (pose, key, rot, at, mass, leg, arm, torso_shape, belt, strap, eyes, face, cape, _dir, w_dagger,
                             w_spear, w_club, w_greataxe, humanoid_canvas, rig, IRON, DIRON, BRASS, LEATHER,
                             DLEATHER, BONE, WOOD, SKIN)


# ---------------------------------------------------------------- weapons
def w_axe(c, hand, a, S, L=9.0):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    b = (hx + dx * L * S, hy + dy * L * S)
    c.line([(hx - dx * 2 * S, hy - dy * 2 * S), b], rgb("#2c2119"), 1.6 * S)
    c.line([(hx - dx * 2 * S, hy - dy * 2 * S), b], rgb("#5a4030"), 1.0 * S)
    head = [(b[0] - dx * 3.4 * S, b[1] - dy * 3.4 * S), (b[0] + nx * 3.8 * S - dx * 4.2 * S, b[1] + ny * 3.8 * S - dy * 4.2 * S),
            (b[0] + nx * 4.6 * S + dx * 0.8 * S, b[1] + ny * 4.6 * S + dy * 0.8 * S), (b[0] + dx * 0.6 * S, b[1] + dy * 0.6 * S)]
    c.shaded_poly(head, rgb("#7d838b"), dark=0.4, light=1.4, ew=0.35)
    c.line([head[1], head[2]], rgb("#dfe3e6"), 0.55 * S)


def w_pike(c, hand, a, S):
    w_spear(c, hand, a, S, back=10.0, front=26.0)


def w_sling(c, hand, a, S, whirl=0.0):
    dx, dy = _dir(a)
    hx, hy = hand
    end = (hx + dx * 7 * S, hy + dy * 7 * S)
    mid = (hx + dx * 3.5 * S - dy * whirl * S, hy + dy * 3.5 * S + dx * whirl * S)
    c.line([hand, mid, end], rgb("#5b4330"), 0.55 * S)
    c.shaded_ellipse(end[0], end[1], 1.4 * S, 1.2 * S, rgb("#6a5440"), dark=0.5, ew=0.25)
    c.shaded_ellipse(end[0] + 0.3 * S, end[1] - 0.2 * S, 0.8 * S, 0.8 * S, rgb("#8d867a"), edge=False)


def w_pick(c, hand, a, S):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    b = (hx + dx * 11 * S, hy + dy * 11 * S)
    c.line([(hx - dx * 3 * S, hy - dy * 3 * S), b], rgb("#2c2119"), 1.7 * S)
    c.line([(hx - dx * 3 * S, hy - dy * 3 * S), b], rgb("#6b4e34"), 1.1 * S)
    c.shaded_poly([(b[0] - nx * 6.5 * S - dx * 2.0 * S, b[1] - ny * 6.5 * S - dy * 2.0 * S),
                   (b[0] - nx * 1.0 * S + dx * 1.2 * S, b[1] - ny * 1.0 * S + dy * 1.2 * S),
                   (b[0] + nx * 6.0 * S + dx * 0.4 * S, b[1] + ny * 6.0 * S + dy * 0.4 * S),
                   (b[0] + nx * 1.0 * S - dx * 1.2 * S, b[1] + ny * 1.0 * S - dy * 1.2 * S)], rgb("#80868e"),
                  dark=0.4, light=1.45, ew=0.35)


def w_sabre(c, hand, a, S, L=13.0):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    g = (hx + dx * 1.4 * S, hy + dy * 1.4 * S)
    c.line([(g[0] + nx * 2.4 * S, g[1] + ny * 2.4 * S), (g[0] - nx * 2.4 * S, g[1] - ny * 2.4 * S)], BRASS, 1.0 * S)
    pts_out, pts_in = [], []
    for k in range(7):
        t = k / 6
        bend = (t ** 2) * 3.2 * S
        base = (g[0] + dx * L * S * t + nx * bend, g[1] + dy * L * S * t + ny * bend)
        wdt = (1.5 - t * 1.1) * S
        pts_out.append((base[0] + nx * wdt, base[1] + ny * wdt))
        pts_in.append((base[0] - nx * wdt * 0.4, base[1] - ny * wdt * 0.4))
    c.shaded_poly(pts_out + pts_in[::-1], rgb("#c8ced3"), dark=0.45, light=1.45, ew=0.3)
    c.line([(hx - dx * 2 * S, hy - dy * 2 * S), (hx, hy)], DLEATHER, 1.3 * S)


def w_bone_staff(c, hand, a, S, orb=(190, 110, 255)):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    a0 = (hx - dx * 9 * S, hy - dy * 9 * S)
    b = (hx + dx * 13 * S, hy + dy * 13 * S)
    c.line([a0, b], shade(BONE, 0.55), 1.7 * S)
    c.line([a0, b], shade(BONE, 0.85), 1.1 * S)
    for k in (0.2, 0.45, 0.7):
        p = (a0[0] + (b[0] - a0[0]) * k, a0[1] + (b[1] - a0[1]) * k)
        c.ellipse(p[0], p[1], 1.0 * S, 1.0 * S, shade(BONE, 0.9))
    sk = (b[0] + dx * 1.5 * S, b[1] + dy * 1.5 * S)
    glow(c, sk[0], sk[1], 6 * S, orb, 160)
    c.shaded_ellipse(sk[0], sk[1], 2.3 * S, 2.1 * S, BONE, dark=0.5, ew=0.3)
    for side in (-0.6, 0.5):
        c.ellipse(sk[0] + side * S, sk[1] - 0.2 * S, 0.55 * S, 0.55 * S, mix(orb, (255, 255, 255), 0.4))


def w_lantern_staff(c, hand, a, S):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    a0 = (hx - dx * 10 * S, hy - dy * 10 * S)
    b = (hx + dx * 14 * S, hy + dy * 14 * S)
    pts = [a0, (hx + nx * 0.6 * S, hy + ny * 0.6 * S), (b[0] - nx * 0.8 * S, b[1] - ny * 0.8 * S)]
    c.line(pts, rgb("#1f1812"), 1.8 * S)
    c.line(pts, rgb("#3e2f22"), 1.2 * S)
    hook = (b[0] + dx * 2.5 * S + nx * 3.0 * S, b[1] + dy * 2.5 * S + ny * 3.0 * S)
    c.line([b, (b[0] + dx * 3.5 * S, b[1] + dy * 3.5 * S), hook], rgb("#3e2f22"), 0.9 * S)
    lt = (hook[0], hook[1] + 3.2 * S)
    c.line([hook, lt], rgb("#2a2420"), 0.35 * S)
    glow(c, lt[0], lt[1], 6.5 * S, (120, 255, 120), 190)
    c.shaded_poly([(lt[0] - 1.6 * S, lt[1] - 1.6 * S), (lt[0] + 1.6 * S, lt[1] - 1.6 * S), (lt[0] + 1.3 * S, lt[1] + 2.0 * S),
                   (lt[0] - 1.3 * S, lt[1] + 2.0 * S)], rgb("#a4f59a"), dark=0.6, light=1.3, ew=0.3)


def w_hero_staff(c, hand, a, S, kind, charged=False):
    dx, dy = _dir(a)
    hx, hy = hand
    a0 = (hx - dx * 9 * S, hy - dy * 9 * S)
    b = (hx + dx * 13 * S, hy + dy * 13 * S)
    wood = rgb("#3b2a1e") if kind == "orbstaff" else rgb("#e8d9b0")
    c.line([a0, b], shade(wood, 0.6), 1.9 * S)
    c.line([a0, b], wood, 1.25 * S)
    for k in (0.35, 0.62):
        p = (a0[0] + (b[0] - a0[0]) * k, a0[1] + (b[1] - a0[1]) * k)
        c.line([(p[0] - dx * 0.6 * S, p[1] - dy * 0.6 * S), (p[0] + dx * 0.6 * S, p[1] + dy * 0.6 * S)],
               rgb("#d9b75a"), 2.2 * S)
    top = (b[0] + dx * 2.6 * S, b[1] + dy * 2.6 * S)
    if kind == "orbstaff":
        col = (110, 170, 255)
        glow(c, top[0], top[1], (9 if charged else 6) * S, col, 210 if charged else 150)
        for sgn in (-1, 1):   # silver claws around the orb
            nx, ny = -dy * sgn, dx * sgn
            c.line([b, (b[0] + nx * 2.6 * S + dx * 1.5 * S, b[1] + ny * 2.6 * S + dy * 1.5 * S),
                    (top[0] + nx * 1.6 * S + dx * 1.6 * S, top[1] + ny * 1.6 * S + dy * 1.6 * S)], rgb("#c9d0d8"), 0.6 * S)
        c.shaded_ellipse(top[0], top[1], 2.4 * S, 2.4 * S, rgb("#7fb4ff"), dark=0.5, light=1.7, ew=0.3)
        c.ellipse(top[0] - 0.7 * S, top[1] - 0.7 * S, 0.8 * S, 0.8 * S, rgb("#eef6ff"))
    else:
        col = (255, 220, 120)
        glow(c, top[0], top[1], (10 if charged else 7) * S, col, 220 if charged else 160)
        for k in range(8):   # sun rays
            ang = k * math.pi / 4
            c.line([(top[0] + math.cos(ang) * 2.2 * S, top[1] + math.sin(ang) * 2.2 * S),
                    (top[0] + math.cos(ang) * 3.8 * S, top[1] + math.sin(ang) * 3.8 * S)], rgb("#f0c75a"), 0.6 * S)
        c.shaded_ellipse(top[0], top[1], 2.2 * S, 2.2 * S, rgb("#f6d36a"), dark=0.55, light=1.5, ew=0.3)
        c.ellipse(top[0], top[1], 1.0 * S, 1.0 * S, rgb("#fff6d8"))


def w_sword(c, hand, a, S, L=11.5, gold=False):
    """Straight arming sword: fullered blade, cross guard, wrapped grip, pommel."""
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    trim = rgb("#e0b54e") if gold else rgb("#9a7a42")
    g = (hx + dx * 1.5 * S, hy + dy * 1.5 * S)

    def B(t, w):
        return (g[0] + dx * L * t * S + nx * w * S, g[1] + dy * L * t * S + ny * w * S)
    c.shaded_poly([B(0, 1.15), B(0.80, 0.95), B(1.0, 0.0), B(0.80, -0.95), B(0, -1.15)], rgb("#ced5da"), dark=0.5, light=1.5, ew=0.28)
    c.line([B(0.04, 0.0), B(0.72, 0.0)], rgb("#8b949c"), 0.45 * S)
    c.line([B(0.04, -0.7), B(0.82, -0.6)], rgb("#ffffff"), 0.28 * S)
    c.line([(hx - dx * 2.0 * S, hy - dy * 2.0 * S), g], rgb("#3a2416"), 1.4 * S)
    c.line([(g[0] + nx * 2.7 * S, g[1] + ny * 2.7 * S), (g[0] - nx * 2.7 * S, g[1] - ny * 2.7 * S)], shade(trim, 0.5), 1.35 * S)
    c.line([(g[0] + nx * 2.6 * S, g[1] + ny * 2.6 * S), (g[0] - nx * 2.6 * S, g[1] - ny * 2.6 * S)], trim, 0.85 * S)
    c.shaded_ellipse(hx - dx * 2.6 * S, hy - dy * 2.6 * S, 0.95 * S, 0.95 * S, trim, dark=0.5, light=1.5, ew=0.2)


def w_fork(c, hand, a, S):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    a0, b = (hx - dx * 9 * S, hy - dy * 9 * S), (hx + dx * 13 * S, hy + dy * 13 * S)
    c.line([a0, b], shade(WOOD, 0.6), 1.8 * S)
    c.line([a0, b], rgb("#7a5a38"), 1.2 * S)
    c.line([(b[0] + nx * 2.4 * S, b[1] + ny * 2.4 * S), (b[0] - nx * 2.4 * S, b[1] - ny * 2.4 * S)], DIRON, 1.0 * S)
    for k in (-2.3, 0.0, 2.3):
        p = (b[0] + nx * k * S, b[1] + ny * k * S)
        c.line([p, (p[0] + dx * 5.5 * S, p[1] + dy * 5.5 * S)], DIRON, 0.95 * S)
        c.line([p, (p[0] + dx * 5.3 * S, p[1] + dy * 5.3 * S)], rgb("#a9b0b6"), 0.4 * S)


def w_gnarled(c, hand, a, S):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    pts = [(hx - dx * 11 * S, hy - dy * 11 * S), (hx + nx * 0.5 * S, hy + ny * 0.5 * S),
           (hx + dx * 9 * S - nx * 0.7 * S, hy + dy * 9 * S - ny * 0.7 * S), (hx + dx * 14 * S + nx * 1.2 * S, hy + dy * 14 * S + ny * 1.2 * S),
           (hx + dx * 15.5 * S + nx * 3.6 * S, hy + dy * 15.5 * S + ny * 3.6 * S), (hx + dx * 13.0 * S + nx * 4.6 * S, hy + dy * 13.0 * S + ny * 4.6 * S)]
    c.line(pts, rgb("#2a1e14"), 2.0 * S)
    c.line(pts, rgb("#6e5236"), 1.3 * S)
    g = (hx + dx * 12.6 * S + nx * 2.6 * S, hy + dy * 12.6 * S + ny * 2.6 * S)
    glow(c, g[0], g[1], 5.0 * S, (150, 240, 130), 170)
    c.shaded_ellipse(g[0], g[1], 1.4 * S, 1.6 * S, rgb("#a8f08a"), dark=0.6, light=1.5, ew=0.25)


def unit_shield(c, spec, center, S):
    """Shields of the garrison: painted field, metal rim, boss and charge."""
    kind, col, emb = spec
    cx, cy = center
    if kind == "round":
        c.shaded_ellipse(cx, cy, 5.0 * S, 6.1 * S, rgb("#8a7a5c"), dark=0.45, light=1.4, ew=0.4)
        c.shaded_ellipse(cx, cy, 4.2 * S, 5.2 * S, col, dark=0.45, light=1.25, ew=0.25)
        c.line([(cx, cy - 5.0 * S), (cx, cy + 5.0 * S)], emb, 1.1 * S)
        c.line([(cx - 4.0 * S, cy), (cx + 4.0 * S, cy)], emb, 1.1 * S)
        c.shaded_ellipse(cx, cy, 1.6 * S, 1.8 * S, IRON, dark=0.35, light=1.6, ew=0.25)
        return
    w, h = (4.6, 6.4) if kind == "kite" else (5.6, 8.0)

    def Q(x, y, k=1.0):
        return (cx + x * w * k * S, cy + y * h * k * S)
    rim = [Q(-0.95, -0.95), Q(0.0, -1.08), Q(0.95, -0.95), Q(0.98, 0.0), Q(0.55, 0.75), Q(0.0, 1.25), Q(-0.55, 0.75), Q(-0.98, 0.0)]
    c.shaded_poly(rim, shade(emb, 0.8) if kind == "big" else rgb("#a7afb6"), dark=0.42, light=1.45, ew=0.4)
    inner = [Q(-0.95, -0.95, 0.80), Q(0.0, -1.08, 0.80), Q(0.95, -0.95, 0.80), Q(0.98, 0.0, 0.80), Q(0.55, 0.75, 0.80),
             Q(0.0, 1.25, 0.82), Q(-0.55, 0.75, 0.80), Q(-0.98, 0.0, 0.80)]
    c.shaded_poly(inner, col, dark=0.42, light=1.25, ew=0.22)
    if kind == "kite":
        c.line([Q(0, -0.78), Q(0, 0.88)], emb, 1.15 * S)
        c.line([Q(-0.70, -0.22), Q(0.70, -0.22)], emb, 1.15 * S)
    else:                         # tower shield: a keep in gold
        c.shaded_poly([Q(-0.34, 0.36), Q(0.34, 0.36), Q(0.34, -0.34), Q(-0.34, -0.34)], emb, dark=0.6, light=1.3, ew=0.2)
        for k in (-0.30, 0.0, 0.30):
            c.shaded_poly([Q(k - 0.10, -0.30), Q(k + 0.10, -0.30), Q(k + 0.10, -0.52), Q(k - 0.10, -0.52)], emb, dark=0.6, light=1.3, ew=0.15)
        c.poly([Q(-0.10, 0.36), Q(0.10, 0.36), Q(0.10, 0.08), Q(-0.10, 0.08)], shade(col, 0.6))


# ---------------------------------------------------------------- heads
def head(c, kind, hc, S, r, o):
    hx, hy = hc
    sk = o.get("skin", SKIN)
    if kind == "topknot":      # shaved head, war paint, a tail of hair
        face(c, hc, S, r, sk, beard=rgb("#2a1c14"))
        c.line([(hx - r * 0.3, hy - r * 0.9), (hx - r * 1.4, hy - r * 1.3), (hx - r * 2.0, hy - r * 0.4)],
               rgb("#1e1612"), 1.2 * S)
        for k in (0.0, 0.26):      # two slashes of war paint across the cheek
            c.line([(hx + r * (0.12 + k), hy + r * 0.08), (hx + r * (0.30 + k), hy + r * 0.42)], rgba(rgb("#9a1d18"), 220), 0.16 * r)
    elif kind == "greathelm":  # closed steel helm, cross slit
        c.shaded_poly([(hx - r * 1.05, hy + r * 1.1), (hx + r * 1.15, hy + r * 1.1), (hx + r * 1.2, hy - r * 0.7),
                       (hx + r * 0.6, hy - r * 1.25), (hx - r * 0.7, hy - r * 1.25), (hx - r * 1.1, hy - r * 0.7)],
                      o.get("helm", IRON), dark=0.35, light=1.55)
        c.shaded_poly([(hx + r * 0.1, hy - r * 0.3), (hx + r * 1.2, hy - r * 0.3), (hx + r * 1.2, hy - r * 0.05),
                       (hx + r * 0.1, hy - r * 0.05)], rgb("#120e0c"), edge=False)
        c.line([(hx + r * 0.75, hy - r * 0.3), (hx + r * 0.75, hy + r * 0.6)], rgb("#120e0c"), 0.45 * S)
        c.line([(hx - r * 0.2, hy - r * 1.25), (hx - r * 0.2, hy + r * 1.1)], shade(o.get("helm", IRON), 1.35), 0.4 * S)
        if o.get("plume"):
            c.shaded_poly([(hx - r * 0.3, hy - r * 1.2), (hx - r * 1.8, hy - r * 2.0), (hx - r * 2.6, hy - r * 0.8),
                           (hx - r * 0.9, hy - r * 0.9)], o["plume"], dark=0.45, ew=0.3)
    elif kind == "hood":
        col = o.get("hood", rgb("#3b2f4a"))
        c.shaded_poly([(hx - r * 1.3, hy + r * 1.2), (hx - r * 1.4, hy - r * 0.3), (hx - r * 0.6, hy - r * 1.5),
                       (hx + r * 0.6, hy - r * 1.4), (hx + r * 1.25, hy - r * 0.3), (hx + r * 1.2, hy + r * 1.0),
                       (hx + r * 0.2, hy + r * 1.5)], col, dark=0.4, light=1.2)
        c.shaded_ellipse(hx + r * 0.45, hy + r * 0.15, r * 0.62, r * 0.8, rgb("#130f12"), edge=False)
        eyes(c, (hx, hy - r * 0.05), S, r, col=o.get("eye", (140, 200, 255)), glow_a=170, two=True)
    elif kind == "wrap":       # cloth head-wrap and face scarf (slinger)
        face(c, hc, S, r, sk)
        c.shaded_poly([(hx - r * 1.15, hy - r * 0.1), (hx - r * 1.0, hy - r * 1.0), (hx + r * 0.3, hy - r * 1.35),
                       (hx + r * 1.10, hy - r * 0.7), (hx + r * 1.05, hy - r * 0.38)], o.get("wrap", rgb("#8c7a54")),
                      dark=0.45, light=1.2)
        c.shaded_poly([(hx + r * 0.0, hy + r * 0.3), (hx + r * 1.15, hy + r * 0.2), (hx + r * 1.0, hy + r * 1.0),
                       (hx - r * 0.2, hy + r * 1.2)], o.get("wrap", rgb("#8c7a54")), dark=0.45, ew=0.3)
    elif kind == "minercap":
        face(c, hc, S, r, sk, beard=rgb("#4a3222"))
        c.shaded_poly([(hx - r * 1.15, hy - r * 0.1), (hx - r * 0.9, hy - r * 1.05), (hx + r * 0.6, hy - r * 1.15),
                       (hx + r * 1.25, hy - r * 0.4), (hx + r * 1.9, hy - r * 0.2), (hx + r * 1.15, hy + r * 0.05)],
                      rgb("#5a4a3a"), dark=0.45, light=1.25)
        glow(c, hx + r * 0.6, hy - r * 1.3, 3 * S, (255, 200, 90), 150)
        c.shaded_poly([(hx + r * 0.45, hy - r * 1.05), (hx + r * 0.75, hy - r * 1.05), (hx + r * 0.6, hy - r * 1.7)],
                      rgb("#ffd27a"), edge=False)
        c.shaded_ellipse(hx + r * 0.55, hy + r * 0.05, r * 0.45, r * 0.35, rgb("#3a3836"), dark=0.4, light=1.6, ew=0.3)
    elif kind == "skullmask":  # necromancer: skull mask in a deep cowl
        col = o.get("hood", rgb("#241d2a"))
        c.shaded_poly([(hx - r * 1.4, hy + r * 1.3), (hx - r * 1.5, hy - r * 0.4), (hx - r * 0.5, hy - r * 1.7),
                       (hx + r * 0.7, hy - r * 1.5), (hx + r * 1.3, hy - r * 0.4), (hx + r * 1.2, hy + r * 1.1)],
                      col, dark=0.4, light=1.2)
        c.shaded_ellipse(hx + r * 0.45, hy + r * 0.1, r * 0.72, r * 0.9, BONE, dark=0.5, ew=0.3)
        for ex in (0.15, 0.8):
            c.ellipse(hx + r * ex, hy - r * 0.05, r * 0.2, r * 0.22, rgb("#120c14"))
            glow(c, hx + r * ex, hy - r * 0.05, 1.6 * S, (200, 120, 255), 200)
        for k in range(4):
            c.line([(hx + r * (0.1 + k * 0.22), hy + r * 0.6), (hx + r * (0.1 + k * 0.22), hy + r * 0.85)],
                   rgb("#2a2024"), 0.3 * S)
    elif kind == "bonehead":   # skeleton skull with a rusted cap
        c.shaded_ellipse(hx, hy, r * 0.95, r * 1.0, BONE, dark=0.5)
        c.shaded_poly([(hx + r * 0.1, hy + r * 0.5), (hx + r * 1.0, hy + r * 0.45), (hx + r * 0.85, hy + r * 1.1),
                       (hx + r * 0.1, hy + r * 1.05)], shade(BONE, 0.9), dark=0.5, ew=0.3)
        for ex in (0.1, 0.65):
            c.ellipse(hx + r * ex, hy - r * 0.05, r * 0.22, r * 0.26, rgb("#100c0a"))
        glow(c, hx + r * 0.4, hy - r * 0.05, 2 * S, (140, 230, 255), 130)
        c.shaded_poly([(hx - r * 1.0, hy - r * 0.2), (hx - r * 0.6, hy - r * 1.05), (hx + r * 0.7, hy - r * 1.1),
                       (hx + r * 1.05, hy - r * 0.3)], rgb("#6e5a44"), dark=0.4, light=1.3, ew=0.3)
    elif kind == "horned":     # berserker: open horned helm, beard, red paint
        face(c, hc, S, r, sk)
        c.shaded_poly([(hx - r * 0.2, hy + r * 0.4), (hx + r * 1.0, hy + r * 0.35), (hx + r * 0.9, hy + r * 1.5),
                       (hx + r * 0.1, hy + r * 1.7), (hx - r * 0.5, hy + r * 1.0)], rgb("#9c5a2a"), dark=0.45, ew=0.3)
        c.poly([(hx + r * 0.10, hy - r * 0.30), (hx + r * 0.95, hy - r * 0.28), (hx + r * 0.92, hy + r * 0.10),
                (hx + r * 0.10, hy + r * 0.12)], rgba(rgb("#a01c14"), 150))
        c.shaded_poly([(hx - r * 1.1, hy - r * 0.15), (hx - r * 0.9, hy - r * 0.95), (hx + r * 0.4, hy - r * 1.25),
                       (hx + r * 1.15, hy - r * 0.55), (hx + r * 1.1, hy - r * 0.3)], IRON, dark=0.38, light=1.5)
        for sx in (-1, 1):
            b = (hx + sx * r * 0.75, hy - r * 0.9)
            c.shaded_poly([b, (b[0] + sx * r * 0.9, b[1] - r * 0.1), (b[0] + sx * r * 1.4, b[1] - r * 1.2),
                           (b[0] + sx * r * 0.5, b[1] - r * 0.5)], rgb("#d6c9a4") if sx > 0 else shade(rgb("#d6c9a4"), 0.75),
                          dark=0.45, ew=0.3)
        eyes(c, (hx, hy - r * 0.2), S, r, col=(255, 120, 80), glow_a=150)
    elif kind == "chief":      # bandit lord: fur hat, eye patch, moustache
        face(c, hc, S, r, sk, beard=rgb("#2a1a12"))
        c.shaded_poly([(hx - r * 1.2, hy - r * 0.2), (hx - r * 1.1, hy - r * 1.4), (hx + r * 0.2, hy - r * 1.7),
                       (hx + r * 1.2, hy - r * 1.2), (hx + r * 1.25, hy - r * 0.25)], rgb("#3c2c20"), dark=0.45, light=1.3)
        c.shaded_poly([(hx - r * 1.3, hy - r * 0.1), (hx + r * 1.3, hy - r * 0.2), (hx + r * 1.2, hy - r * 0.55),
                       (hx - r * 1.2, hy - r * 0.5)], rgb("#6b5238"), dark=0.45, ew=0.3)
        c.line([(hx - r * 0.6, hy - r * 0.6), (hx + r * 1.0, hy + r * 0.1)], rgb("#1a1410"), 0.4 * S)
        c.shaded_ellipse(hx + r * 0.55, hy - r * 0.05, r * 0.3, r * 0.25, rgb("#1a1410"), edge=False)
    elif kind == "giant":
        c.shaded_poly([(hx - r * 1.0, hy - r * 0.6), (hx + r * 0.3, hy - r * 1.1), (hx + r * 1.2, hy - r * 0.5),
                       (hx + r * 1.4, hy + r * 0.6), (hx + r * 0.9, hy + r * 1.2), (hx - r * 0.5, hy + r * 1.15),
                       (hx - r * 1.1, hy + r * 0.3)], sk, dark=0.5, light=1.2)
        c.shaded_poly([(hx - r * 0.2, hy - r * 0.6), (hx + r * 1.3, hy - r * 0.5), (hx + r * 1.25, hy - r * 0.15),
                       (hx - r * 0.1, hy - r * 0.2)], shade(sk, 0.7), edge=False)
        eyes(c, (hx + r * 0.2, hy - r * 0.05), S, r, col=(255, 210, 90), glow_a=170)
        c.shaded_poly([(hx + r * 0.3, hy + r * 0.55), (hx + r * 1.3, hy + r * 0.45), (hx + r * 1.1, hy + r * 1.0),
                       (hx + r * 0.3, hy + r * 1.05)], rgb("#2a201a"), edge=False)
        for k in range(3):
            c.line([(hx - r * 0.9 + k * 0.5 * r, hy - r * 1.05), (hx - r * 0.7 + k * 0.5 * r, hy - r * 1.45)],
                   rgb("#2c2622"), 0.6 * S)
    elif kind == "ranger":     # hood up, dark braid, sharp eyes
        hood = o.get("hood", rgb("#3d5a2e"))
        c.shaded_poly([(hx - r * 1.35, hy + r * 1.5), (hx - r * 1.42, hy - r * 0.3), (hx - r * 0.7, hy - r * 1.35),
                       (hx + r * 0.4, hy - r * 1.42), (hx + r * 0.9, hy - r * 0.7), (hx + r * 0.3, hy + r * 1.6)],
                      shade(hood, 0.6), dark=0.42, light=1.2)
        face(c, (hx + r * 0.12, hy + r * 0.05), S, r * 0.94, sk, stern=False, ear=False, lip=rgb("#9a4a40"), eye=rgb("#2e5a34"))
        c.shaded_poly([(hx - r * 0.45, hy + r * 0.0), (hx + r * 0.32, hy - r * 0.62), (hx + r * 0.92, hy - r * 0.52),
                       (hx + r * 0.5, hy - r * 0.92), (hx - r * 0.5, hy - r * 0.95)], rgb("#4a2a18"), dark=0.45, ew=0.25)
        c.shaded_poly([(hx - r * 0.25, hy + r * 1.45), (hx - r * 0.42, hy + r * 0.3), (hx - r * 0.28, hy - r * 0.45),
                       (hx + r * 0.25, hy - r * 0.86), (hx + r * 1.02, hy - r * 0.72), (hx + r * 0.62, hy - r * 1.35),
                       (hx - r * 0.45, hy - r * 1.55), (hx - r * 1.3, hy - r * 0.75), (hx - r * 1.5, hy + r * 0.4),
                       (hx - r * 1.35, hy + r * 1.5)], hood, dark=0.40, light=1.32)
        c.line([(hx - r * 0.25, hy + r * 1.4), (hx - r * 0.40, hy + r * 0.3), (hx - r * 0.26, hy - r * 0.42),
                (hx + r * 0.25, hy - r * 0.82), (hx + r * 0.95, hy - r * 0.70)], rgb("#c9a452"), 0.13 * r)
        bx, by = hx + r * 0.02, hy + r * 1.05      # braid over the shoulder
        for k in range(5):
            c.shaded_ellipse(bx - k * r * 0.05, by + k * r * 0.46, r * (0.27 - k * 0.025), r * 0.29, rgb("#5a3218"), dark=0.45, light=1.35, ew=0.22)
        c.ellipse(bx - r * 0.22, by + r * 2.18, r * 0.16, r * 0.13, rgb("#d9b75a"))
    elif kind == "sage":       # wide-brimmed pointed hat, long white beard
        hat = o.get("hat", rgb("#22356e"))
        white = rgb("#e9e5dc")
        c.shaded_poly([(hx - r * 0.95, hy - r * 0.4), (hx + r * 0.1, hy - r * 0.5), (hx - r * 0.2, hy + r * 1.3),
                       (hx - r * 1.35, hy + r * 1.5)], shade(white, 0.85), dark=0.6, ew=0.3)
        face(c, (hx + r * 0.05, hy + r * 0.02), S, r * 0.95, sk, brow=rgb("#f0ece2"), ear=False, eye=rgb("#2a4a9a"))
        c.shaded_poly([(hx - r * 0.35, hy + r * 0.10), (hx + r * 0.10, hy + r * 0.42), (hx + r * 0.62, hy + r * 0.40),
                       (hx + r * 1.02, hy + r * 0.52), (hx + r * 1.12, hy + r * 1.35), (hx + r * 0.82, hy + r * 2.45),
                       (hx + r * 0.40, hy + r * 3.35), (hx + r * 0.0, hy + r * 2.3), (hx - r * 0.42, hy + r * 1.2)],
                      white, dark=0.58, light=1.2, ew=0.3)
        for k in range(3):
            c.line([(hx + r * (0.05 + k * 0.28), hy + r * 0.9), (hx + r * (0.18 + k * 0.16), hy + r * (2.3 + 0.35 * (k == 1)))],
                   rgba(shade(white, 0.6), 150), 0.09 * r)
        c.shaded_poly([(hx + r * 0.40, hy + r * 0.38), (hx + r * 0.98, hy + r * 0.36), (hx + r * 1.28, hy + r * 0.72),
                       (hx + r * 0.72, hy + r * 0.62)], white, dark=0.6, ew=0.2)
        c.shaded_ellipse(hx + r * 0.08, hy - r * 0.62, r * 1.85, r * 0.40, shade(hat, 0.8), dark=0.45, light=1.3)
        c.shaded_poly([(hx - r * 0.98, hy - r * 0.70), (hx + r * 1.08, hy - r * 0.76), (hx + r * 0.55, hy - r * 1.9),
                       (hx - r * 0.25, hy - r * 2.95), (hx - r * 1.55, hy - r * 3.45), (hx - r * 0.95, hy - r * 2.5),
                       (hx - r * 0.80, hy - r * 1.6)], hat, dark=0.38, light=1.4)
        c.shaded_poly([(hx - r * 1.0, hy - r * 0.62), (hx + r * 1.1, hy - r * 0.68), (hx + r * 1.02, hy - r * 0.98),
                       (hx - r * 0.95, hy - r * 0.92)], rgb("#c9a452"), dark=0.5, light=1.5, ew=0.2)
        c.shaded_ellipse(hx + r * 0.62, hy - r * 0.82, r * 0.2, r * 0.2, rgb("#6fb4ff"), dark=0.5, light=1.7, ew=0.2)
    elif kind == "healer":     # long dark hair, golden circlet, calm face
        hair = o.get("hair", rgb("#3a2418"))
        sw = 0.0
        c.shaded_poly([(hx - r * 0.95, hy - r * 0.75), (hx + r * 0.1, hy - r * 1.18), (hx + r * 0.25, hy + r * 0.6),
                       (hx - r * 0.25, hy + r * 1.9), (hx - r * 0.75, hy + r * 3.5), (hx - r * 1.85, hy + r * 3.1),
                       (hx - r * 1.65, hy + r * 1.4), (hx - r * 1.35, hy + r * 0.1)], hair, dark=0.42, light=1.35)
        for k in range(3):
            c.line([(hx - r * (0.9 - k * 0.28), hy + r * 0.3), (hx - r * (1.45 - k * 0.32), hy + r * 3.0)],
                   rgba(shade(hair, 1.5), 120), 0.08 * r)
        face(c, (hx + r * 0.12, hy + r * 0.05), S, r * 0.94, sk, stern=False, ear=False, lip=rgb("#b0504a"), eye=rgb("#4a3420"))
        c.shaded_poly([(hx - r * 0.45, hy + r * 0.75), (hx - r * 0.45, hy - r * 0.05), (hx + r * 0.30, hy - r * 0.60),
                       (hx + r * 0.92, hy - r * 0.50), (hx + r * 0.70, hy - r * 1.02), (hx + r * 0.0, hy - r * 1.28),
                       (hx - r * 0.85, hy - r * 0.95), (hx - r * 1.05, hy + r * 0.2)], hair, dark=0.42, light=1.45, ew=0.3)
        c.line([(hx - r * 0.95, hy - r * 0.40), (hx - r * 0.1, hy - r * 0.62), (hx + r * 0.92, hy - r * 0.62)], rgb("#e8c25a"), 0.17 * r)
        c.shaded_ellipse(hx + r * 0.72, hy - r * 0.64, r * 0.17, r * 0.19, rgb("#7fd0ff"), dark=0.5, light=1.6, ew=0.18)
    elif kind in ("kettle", "nasal", "spike"):    # open-faced helmets of the garrison
        hm = o.get("helm", IRON)
        if kind != "kettle":     # mail coif
            tex_poly(c, [(hx - r * 1.12, hy - r * 0.5), (hx + r * 0.1, hy - r * 0.6), (hx + r * 0.45, hy + r * 1.25),
                         (hx + r * 0.65, hy + r * 1.95), (hx - r * 1.25, hy + r * 1.9)], "mail", rgb("#8b9299"), dark=0.42, light=1.2)
        face(c, (hx + r * 0.05, hy + r * 0.05), S, r * 0.96, sk, beard=o.get("beard"), ear=kind == "kettle")
        if kind == "kettle":
            c.shaded_poly([(hx - r * 0.95, hy - r * 0.45), (hx - r * 0.75, hy - r * 1.15), (hx + r * 0.05, hy - r * 1.52),
                           (hx + r * 0.80, hy - r * 1.12), (hx + r * 1.0, hy - r * 0.45)], hm, dark=0.38, light=1.5)
            c.shaded_ellipse(hx + r * 0.04, hy - r * 0.46, r * 1.62, r * 0.36, hm, dark=0.42, light=1.5, ew=0.35)
            c.line([(hx - r * 0.9, hy - r * 0.68), (hx + r * 0.96, hy - r * 0.68)], shade(hm, 0.6), 0.13 * r)
        elif kind == "nasal":
            c.shaded_poly([(hx - r * 1.08, hy - r * 0.20), (hx - r * 0.92, hy - r * 0.95), (hx - r * 0.25, hy - r * 1.62),
                           (hx + r * 0.05, hy - r * 1.90), (hx + r * 0.45, hy - r * 1.52), (hx + r * 0.98, hy - r * 0.85),
                           (hx + r * 1.05, hy - r * 0.32)], hm, dark=0.36, light=1.55)
            c.line([(hx - r * 1.05, hy - r * 0.28), (hx + r * 1.04, hy - r * 0.40)], BRASS, 0.20 * r)
            c.line([(hx + r * 0.92, hy - r * 0.42), (hx + r * 1.06, hy + r * 0.30)], shade(hm, 0.8), 0.20 * r)
        else:
            c.shaded_poly([(hx - r * 1.08, hy - r * 0.18), (hx - r * 0.90, hy - r * 0.92), (hx - r * 0.18, hy - r * 1.55),
                           (hx + r * 0.05, hy - r * 2.75), (hx + r * 0.26, hy - r * 1.55), (hx + r * 0.94, hy - r * 0.88),
                           (hx + r * 1.05, hy - r * 0.30)], hm, dark=0.36, light=1.6)
            c.shaded_poly([(hx - r * 1.12, hy - r * 0.12), (hx + r * 1.10, hy - r * 0.28), (hx + r * 1.04, hy - r * 0.62),
                           (hx - r * 1.04, hy - r * 0.50)], rgb("#7c2019"), dark=0.5, light=1.3, ew=0.22)
            c.line([(hx - r * 1.05, hy - r * 0.52), (hx + r * 1.04, hy - r * 0.64)], BRASS, 0.13 * r)
    elif kind == "knight":     # visored helm; the commander keeps his raised, with a red plume
        hm = o.get("helm", rgb("#cfd6dc"))
        if o.get("plume"):
            c.shaded_poly([(hx + r * 0.35, hy - r * 1.35), (hx - r * 0.35, hy - r * 2.05), (hx - r * 1.45, hy - r * 2.10),
                           (hx - r * 2.35, hy - r * 1.25), (hx - r * 2.55, hy + r * 0.35), (hx - r * 1.95, hy - r * 0.35),
                           (hx - r * 1.25, hy - r * 0.95), (hx - r * 0.3, hy - r * 1.15)], o["plume"], dark=0.42, light=1.35, ew=0.3)
            for k in range(3):
                c.line([(hx - r * (0.2 + k * 0.4), hy - r * (1.65 - k * 0.05)), (hx - r * (1.5 + k * 0.35), hy - r * (1.35 - k * 0.5))],
                       rgba(shade(o["plume"], 0.55), 150), 0.09 * r)
        tex_poly(c, [(hx - r * 1.0, hy + r * 0.2), (hx + r * 0.6, hy + r * 0.4), (hx + r * 0.75, hy + r * 1.75),
                     (hx - r * 1.15, hy + r * 1.75)], "mail", rgb("#8b9299"), dark=0.42)
        if o.get("open"):
            face(c, (hx + r * 0.10, hy + r * 0.05), S, r * 0.95, sk, beard=o.get("beard"), ear=False)
            c.shaded_poly([(hx - r * 1.08, hy + r * 0.95), (hx - r * 1.12, hy - r * 0.45), (hx - r * 0.72, hy - r * 1.15),
                           (hx + r * 0.10, hy - r * 1.42), (hx + r * 0.80, hy - r * 1.10), (hx + r * 1.06, hy - r * 0.52),
                           (hx + r * 0.20, hy - r * 0.50), (hx - r * 0.12, hy - r * 0.05), (hx - r * 0.08, hy + r * 0.85)],
                          hm, dark=0.36, light=1.55)
            c.shaded_poly([(hx + r * 0.02, hy - r * 0.62), (hx + r * 1.12, hy - r * 0.55), (hx + r * 1.38, hy - r * 1.02),
                           (hx + r * 0.72, hy - r * 1.48), (hx - r * 0.05, hy - r * 1.22)], shade(hm, 1.08), dark=0.42, light=1.5, ew=0.3)
            c.line([(hx + r * 0.25, hy - r * 0.88), (hx + r * 1.12, hy - r * 0.86)], shade(hm, 0.45), 0.10 * r)
            c.line([(hx - r * 1.08, hy + r * 0.90), (hx - r * 0.10, hy + r * 0.80)], rgb("#e0b54e"), 0.16 * r)
            c.shaded_ellipse(hx - r * 0.18, hy - r * 0.62, r * 0.18, r * 0.18, rgb("#e0b54e"), dark=0.5, light=1.5, ew=0.18)
        else:
            c.shaded_poly([(hx - r * 1.02, hy + r * 0.95), (hx - r * 1.10, hy - r * 0.45), (hx - r * 0.70, hy - r * 1.18),
                           (hx + r * 0.10, hy - r * 1.45), (hx + r * 0.78, hy - r * 1.12), (hx + r * 1.02, hy - r * 0.45),
                           (hx + r * 0.72, hy + r * 1.05)], hm, dark=0.36, light=1.55)
            c.shaded_poly([(hx - r * 0.02, hy - r * 0.52), (hx + r * 0.98, hy - r * 0.55), (hx + r * 1.42, hy + r * 0.02),
                           (hx + r * 1.02, hy + r * 0.82), (hx + r * 0.10, hy + r * 0.72)], shade(hm, 1.06), dark=0.4, light=1.5, ew=0.3)
            c.poly([(hx + r * 0.28, hy - r * 0.24), (hx + r * 1.16, hy - r * 0.26), (hx + r * 1.20, hy - r * 0.08), (hx + r * 0.28, hy - r * 0.06)],
                   rgb("#100d10"))
            for k in range(3):
                c.ellipse(hx + r * (0.62 + k * 0.20), hy + r * (0.36 - k * 0.02), r * 0.055, r * 0.055, rgb("#1a1618"))
            c.shaded_ellipse(hx - r * 0.08, hy - r * 0.28, r * 0.17, r * 0.17, o.get("rivet", rgb("#e0b54e")), dark=0.5, light=1.5, ew=0.18)
        if o.get("horns"):
            for sx in (-1, 1):
                b = (hx + sx * r * 0.62 - r * 0.05, hy - r * 1.02)
                c.shaded_poly([(b[0] - r * 0.25, b[1] + r * 0.2), (b[0] + sx * r * 0.75, b[1] - r * 0.10), (b[0] + sx * r * 1.35, b[1] - r * 1.55),
                               (b[0] + sx * r * 0.62, b[1] - r * 0.62), (b[0] + r * 0.1 * sx, b[1] - r * 0.30)],
                              rgb("#d6c9a4") if sx > 0 else shade(rgb("#d6c9a4"), 0.72), dark=0.42, light=1.3, ew=0.28)
    elif kind in ("cap", "hair", "scarf", "bald"):       # townsfolk
        hc_ = o.get("hat", rgb("#3b2a1c"))
        if kind == "scarf":
            c.shaded_poly([(hx - r * 1.05, hy - r * 0.55), (hx + r * 0.1, hy - r * 0.4), (hx + r * 0.35, hy + r * 1.35),
                           (hx - r * 0.35, hy + r * 1.75), (hx - r * 1.35, hy + r * 1.35)], shade(hc_, 0.8), dark=0.45, light=1.2)
        face(c, hc, S, r, sk, beard=o.get("beard"), stern=False, ear=kind != "scarf")
        if kind == "cap":
            c.shaded_poly([(hx - r * 1.05, hy - r * 0.30), (hx - r * 1.05, hy - r * 0.95), (hx - r * 0.30, hy - r * 1.42),
                           (hx + r * 0.65, hy - r * 1.18), (hx + r * 0.92, hy - r * 0.62), (hx + r * 1.32, hy - r * 0.46),
                           (hx + r * 1.0, hy - r * 0.36)], hc_, dark=0.42, light=1.3)
        elif kind == "hair":
            c.shaded_poly([(hx - r * 0.75, hy + r * 0.45), (hx - r * 1.08, hy - r * 0.25), (hx - r * 0.80, hy - r * 1.05),
                           (hx - r * 0.05, hy - r * 1.32), (hx + r * 0.72, hy - r * 1.05), (hx + r * 0.90, hy - r * 0.48),
                           (hx + r * 0.20, hy - r * 0.62), (hx - r * 0.42, hy - r * 0.35)], hc_, dark=0.42, light=1.4)
        elif kind == "scarf":
            c.shaded_poly([(hx - r * 0.35, hy + r * 1.05), (hx - r * 0.42, hy + r * 0.1), (hx - r * 0.12, hy - r * 0.45),
                           (hx + r * 0.86, hy - r * 0.50), (hx + r * 0.62, hy - r * 1.05), (hx - r * 0.15, hy - r * 1.28),
                           (hx - r * 0.95, hy - r * 0.85), (hx - r * 1.15, hy + r * 0.2), (hx - r * 0.95, hy + r * 1.15)],
                          hc_, dark=0.42, light=1.3)
    elif kind == "hermit":     # frayed cowl, long grey beard, bright eyes in the shade
        col = o.get("hood", rgb("#574c3d"))
        c.shaded_poly([(hx - r * 1.3, hy + r * 1.4), (hx - r * 1.4, hy - r * 0.3), (hx - r * 0.6, hy - r * 1.4),
                       (hx + r * 0.6, hy - r * 1.3), (hx + r * 0.6, hy + r * 1.4)], shade(col, 0.55), dark=0.45)
        face(c, (hx + r * 0.10, hy + r * 0.05), S, r * 0.92, shade(sk, 0.86), beard=rgb("#c9c4b8"), brow=rgb("#d8d4c8"), ear=False)
        c.shaded_poly([(hx + r * 0.02, hy + r * 0.75), (hx + r * 0.95, hy + r * 0.62), (hx + r * 0.80, hy + r * 1.9),
                       (hx + r * 0.35, hy + r * 2.7), (hx - r * 0.05, hy + r * 1.7)], rgb("#c9c4b8"), dark=0.5, ew=0.25)
        c.shaded_poly([(hx - r * 0.25, hy + r * 1.55), (hx - r * 0.35, hy + r * 0.2), (hx - r * 0.05, hy - r * 0.55),
                       (hx + r * 1.05, hy - r * 0.55), (hx + r * 0.75, hy - r * 1.25), (hx - r * 0.3, hy - r * 1.62),
                       (hx - r * 1.25, hy - r * 0.8), (hx - r * 1.45, hy + r * 0.4), (hx - r * 1.35, hy + r * 1.6)], col, dark=0.42, light=1.25)
    elif kind == "hag":
        c.shaded_poly([(hx - r * 0.9, hy + r * 0.6), (hx - r * 0.8, hy - r * 0.8), (hx + r * 0.4, hy - r * 1.1),
                       (hx + r * 1.1, hy - r * 0.4), (hx + r * 1.7, hy + r * 0.5), (hx + r * 0.9, hy + r * 0.8),
                       (hx + r * 0.6, hy + r * 1.4), (hx - r * 0.1, hy + r * 1.2)], o.get("skin", SKIN), dark=0.45, light=1.2)
        eyes(c, (hx, hy - r * 0.2), S, r, col=(140, 255, 120), glow_a=220)
        for side, col in ((-1, shade(rgb("#3a3026"), 0.8)), (1, rgb("#4a3c2e"))):   # antler crown
            b = (hx + side * r * 0.4, hy - r * 1.0)
            pts = [b, (b[0] + side * r * 0.9, b[1] - r * 1.2), (b[0] + side * r * 1.6, b[1] - r * 1.5),
                   (b[0] + side * r * 1.1, b[1] - r * 2.4)]
            c.line(pts, col, 0.9 * S)
            c.line([pts[1], (pts[1][0] - side * r * 0.2, pts[1][1] - r * 1.1)], col, 0.7 * S)
        for k in range(5):   # stringy hair
            x = hx - r * 0.9 + k * r * 0.35
            c.line([(x, hy - r * 0.8), (x - r * 0.5, hy + r * 1.6 + (k % 2) * r * 0.5)], rgb("#8c8e84"), 0.45 * S)


# ---------------------------------------------------------------- generic humanoid
def _arm_angles(P, kind):
    """(upper, fore, weapon) angles for the weapon arm by frame."""
    A = P["arms"]
    if kind in ("axe", "sabre", "club", "sword", "longsword", "saber"):
        return key(P, (2.75, 3.3, -0.75), (1.35, 1.5, 1.95), (2.3, 2.7, -0.3), (0.25 + A * 0.8, 1.15 + A * 0.5, 0.75 + A * 0.25),
                   (0.75, 1.1, 2.55))
    if kind in ("pike", "spear", "pitchfork"):
        return key(P, (-0.5, 1.75, 1.5), (1.5, 1.55, 1.57), (1.9, 2.3, 0.6), (0.35 - A * 0.25, 1.7, 0.22 + A * 0.05),
                   (0.9, 1.7, 1.52))
    if kind == "greataxe":
        return key(P, (2.9, 3.2, -0.7), (1.4, 1.3, 2.25), (2.3, 2.6, -0.3), (0.5 + A * 0.3, 1.3, 0.75), (0.9, 1.0, 2.7))
    if kind == "sling":
        return key(P, (2.9, 3.1, -0.3), (1.6, 1.7, 1.9), (2.2, 2.6, 0.0), (0.3 + A * 0.7, 0.7 + A * 0.5, 0.2))
    if kind == "pick":
        return key(P, (2.8, 3.2, -0.3), (1.5, 1.4, 2.4), (2.2, 2.6, -0.4), (0.5 + A * 0.5, 1.2, 0.55), (1.0, 1.1, 2.8))
    if kind in ("staff", "bonestaff", "lantern", "orbstaff", "sunstaff", "gnarled"):
        return key(P, (2.5, 2.6, 0.2), (1.8, 1.6, 1.0), (2.1, 2.5, -0.4), (0.6 - A * 0.2, 1.6, 0.12 + A * 0.05))
    # empty hand / claw
    return key(P, (2.6, 3.0, 0), (1.5, 1.5, 0), (2.2, 2.7, 0), (0.3 + A * 0.7, 0.8 + A * 0.5, 0))


def _weapon(c, kind, hand, a, S, P):
    if kind == "axe":
        w_axe(c, hand, a, S)
    elif kind == "sabre":
        w_sabre(c, hand, a, S)
    elif kind == "club":
        w_club(c, hand, a, S, L=17.0)
    elif kind == "pike":
        w_pike(c, hand, a, S)
    elif kind == "greataxe":
        w_greataxe(c, hand, a, S)
    elif kind == "sling":
        w_sling(c, hand, a, S, whirl=(2.5 if P["atk"] == 0 else 0.0))
    elif kind == "pick":
        w_pick(c, hand, a, S)
    elif kind == "bonestaff":
        w_bone_staff(c, hand, a, S)
    elif kind == "lantern":
        w_lantern_staff(c, hand, a, S)
    elif kind == "dagger":
        w_dagger(c, hand, a, S, curved=True)
    elif kind in ("sword", "longsword"):
        w_sword(c, hand, a, S, L=11.5 if kind == "sword" else 14.5, gold=kind == "longsword")
    elif kind == "saber":
        w_sabre(c, hand, a, S, L=12.5)
    elif kind == "spear":
        w_spear(c, hand, a, S, back=9.0, front=14.0)
    elif kind == "pitchfork":
        w_fork(c, hand, a, S)
    elif kind == "gnarled":
        w_gnarled(c, hand, a, S)
    elif kind in ("orbstaff", "sunstaff"):
        w_hero_staff(c, hand, a, S, kind, charged=P["atk"] >= 0)


def hum(frame, o):
    S = o.get("S", 1.0)
    P = pose(frame)
    P["lean"] = P["lean"] * o.get("lean_k", 1.0) + o.get("lean_add", 0.0)
    c, anchor = humanoid_canvas(S, w=o.get("w", 64), h=o.get("h", 68), ay=o.get("ay", 0.86))
    hip, sh, neck, lean = rig(S, P, hunch=o.get("hunch", 0.0), hip_h=o.get("hip_h", 15.0), torso_h=o.get("torso_h", 13.5))
    skin = o.get("skin", SKIN)
    sleeve = o.get("sleeve", skin)
    trou = o.get("trou", rgb("#4b4038"))
    boot = o.get("boot", DLEATHER)
    tor = o.get("torso", ("cloth", rgb("#5a4632")))
    lw = o.get("limb_w", 1.0)
    if o.get("cape"):
        cape(c, (sh[0] - 4.5 * S, sh[1] + 0.5 * S), (sh[0] + 2 * S, sh[1] - 0.5 * S), hip, S, o["cape"], P["arms"],
             length=o.get("cape_len", 14), trim=o.get("cape_trim"), seed=o.get("seed", 3))
    # back arm
    bk = o.get("bw", "")
    bsh = (sh[0] - 2.2 * S, sh[1] + 1.1 * S)
    if o.get("bw_angles"):
        ua, fa, wa = o["bw_angles"](P)
    elif bk:
        ua, fa, wa = _arm_angles(P, bk)
        if bk == "axe" and P["atk"] >= 0:   # dual wielders alternate
            ua, fa, wa = [(1.2, 1.5, 1.6), (2.7, 3.2, -0.6), (1.4, 1.5, 2.0)][P["atk"]]
    elif o.get("shield"):   # shield arm: held up in front, braced when striking
        ua, fa, wa = key(P, (0.9, 1.75, 0), (0.75, 1.7, 0), (1.2, 2.1, 0), (0.75 - P["arms"] * 0.15, 1.7, 0))
    else:
        ua, fa, wa = key(P, (0.9, 1.6, 0), (-0.5, 0.2, 0), (2.2, 2.7, 0), (0.15 - P["arms"] * 0.9, 0.55 - P["arms"] * 0.7, 0))
    _, hand = arm(c, bsh, ua, fa, S, shade(sleeve, 0.7), shade(o.get("fore", sleeve), 0.7), shade(skin, 0.7),
                  w=3.8 * lw, bracer=shade(o["bracer"], 0.7) if o.get("bracer") else None,
                  pauldron=shade(o["pauldron"], 0.7) if o.get("pauldron") else None)
    o["_bhand"] = hand
    if o.get("shield"):
        unit_shield(c, o["shield"], (hand[0] + 1.2 * S, hand[1] - 1.0 * S), S)
    if bk:
        _weapon(c, bk, hand, wa, S, P)
    kc = o.get("knee")
    leg(c, (hip[0] - 1.2 * S, hip[1]), -P["legs"] * o.get("stride", 1.0), S, shade(trou, 0.72),
        shade(o.get("shin", trou), 0.72), shade(boot, 0.75), cuff=shade(o["cuff"], 0.7) if o.get("cuff") else None,
        w=4.3 * lw, big=o.get("big", False), knee_cap=shade(kc, 0.75) if kc else None)
    leg(c, (hip[0] + 1.0 * S, hip[1]), P["legs"] * o.get("stride", 1.0), S, trou, o.get("shin", trou), boot,
        cuff=o.get("cuff"), w=4.3 * lw, big=o.get("big", False), knee_cap=kc)
    th = o.get("torso_h", 13.5)
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - th * S), S, chest=o.get("chest", 6.0),
                                                     waist=o.get("waist", 4.4), belly=o.get("belly", 0.0))]
    if tor[0] == "plain":
        c.shaded_poly(pts, tor[1], dark=0.4, light=1.4)
    else:
        tex_poly(c, pts, tor[0], tor[1], dark=0.45, light=1.2, seed=o.get("seed", 3))
    if o.get("skirt"):
        skirt = [(hip[0] - 4.8 * S, hip[1] - 2.0 * S), (hip[0] + 4.6 * S, hip[1] - 2.0 * S),
                 (hip[0] + 5.4 * S, hip[1] + o.get("skirt_len", 4.5) * S), (hip[0] + 1.5 * S, hip[1] + (o.get("skirt_len", 4.5) - 1) * S),
                 (hip[0] - 1.0 * S, hip[1] + (o.get("skirt_len", 4.5) + 0.5) * S), (hip[0] - 5.4 * S, hip[1] + (o.get("skirt_len", 4.5) - 0.5) * S)]
        tex_poly(c, skirt, "cloth", o["skirt"], dark=0.45, seed=o.get("seed", 3) + 3)
    if o.get("details"):
        o["details"](c, S, P, hip, sh, lean)
    if o.get("belt", True):
        belt(c, hip, S, o.get("waist", 4.4) + 0.3, buckle=o.get("buckle", BRASS))
    r = o.get("head_r", 3.6) * S
    hc = rot((hip[0] + 1.2 * S, hip[1] - (th + 3.7) * S), hip, lean + (-0.25 if P["hurt"] else 0.0))
    head(c, o.get("head", "topknot"), hc, S, r / S * S, o)
    # front arm
    fk = o.get("fw", "")
    fsh = (sh[0] + 1.8 * S, sh[1] + 1.0 * S)
    ua, fa, wa = o["fw_angles"](P) if o.get("fw_angles") else _arm_angles(P, fk)
    _, hand = arm(c, fsh, ua, fa, S, sleeve, o.get("fore", sleeve), skin, w=3.8 * lw,
                  bracer=o.get("bracer"), pauldron=o.get("pauldron"))
    if fk:
        _weapon(c, fk, hand, wa, S, P)
    if o.get("front"):
        o["front"](c, S, P, hand, fsh)
    return c.result(), anchor


# ---------------------------------------------------------------- specs
def _fur_vest(c, S, P, hip, sh, lean):
    pts = [rot(p, hip, lean) for p in [(hip[0] - 5.0 * S, hip[1] - 12.8 * S), (hip[0] + 4.8 * S, hip[1] - 12.8 * S),
                                         (hip[0] + 4.5 * S, hip[1] - 3.0 * S), (hip[0] + 2.0 * S, hip[1] - 4.5 * S),
                                         (hip[0] - 1.0 * S, hip[1] - 9.0 * S), (hip[0] - 4.6 * S, hip[1] - 3.0 * S)]]
    mass(c, [("poly", pts)], rgb("#5a4632"), fur=1.4, fur_dir=(0.0, 1.0), seed=21, ew=0.4)


def _plate_details(c, S, P, hip, sh, lean):
    for k in range(3):
        p0 = rot((hip[0] - 4.2 * S, hip[1] - 4.5 * S - k * 3.0 * S), hip, lean)
        p1 = rot((hip[0] + 4.6 * S, hip[1] - 4.5 * S - k * 3.0 * S), hip, lean)
        c.line([p0, p1], shade(rgb("#7c848e"), 0.6), 0.5 * S)
    tab = [(hip[0] - 2.0 * S, hip[1] - 12.0 * S), (hip[0] + 3.0 * S, hip[1] - 12.0 * S), (hip[0] + 3.3 * S, hip[1] + 6.0 * S),
           (hip[0] + 0.5 * S, hip[1] + 7.0 * S), (hip[0] - 2.3 * S, hip[1] + 6.0 * S)]
    tex_poly(c, [rot(p, hip, lean * 0.5) for p in tab], "cloth", rgb("#2a2a30"), dark=0.45, seed=31)
    c.shaded_poly([rot(p, hip, lean * 0.5) for p in [(hip[0] - 0.2 * S, hip[1] - 9 * S), (hip[0] + 1.8 * S, hip[1] - 9 * S),
                                                      (hip[0] + 1.6 * S, hip[1] - 4 * S), (hip[0] + 0.8 * S, hip[1] - 3 * S),
                                                      (hip[0], hip[1] - 4 * S)]], rgb("#9a1d16"), dark=0.45, ew=0.25)


def _talisman_front(c, S, P, hand, fsh):
    cx, cy = hand[0] + 2.5 * S, hand[1] - 1.5 * S
    glow(c, cx, cy, 8 * S, (120, 200, 255), 140 if P["atk"] < 0 else 200)
    c.shaded_ellipse(cx, cy, 3.4 * S, 3.4 * S, rgb("#b38a3a"), dark=0.45, light=1.5, ew=0.4)
    c.ellipse(cx, cy, 2.2 * S, 2.2 * S, rgb("#7fd0ff"))
    for a in range(6):
        ang = a * math.pi / 3
        c.line([(cx + math.cos(ang) * 0.6 * S, cy + math.sin(ang) * 0.6 * S),
                (cx + math.cos(ang) * 1.9 * S, cy + math.sin(ang) * 1.9 * S)], rgb("#e8f6ff"), 0.35 * S)


def _amulets(c, S, P, hip, sh, lean):
    for k in range(4):
        p = rot((hip[0] - 3.0 * S + k * 2.2 * S, hip[1] - 10.0 * S + (k % 2) * 1.0 * S), hip, lean)
        c.line([(p[0], p[1] - 2.0 * S), p], rgb("#3a2a1a"), 0.3 * S)
        c.shaded_ellipse(p[0], p[1] + 0.5 * S, 0.9 * S, 1.1 * S, [BONE, rgb("#4fa3dc"), BRASS, rgb("#8a2c22")][k],
                         dark=0.5, ew=0.2)


def _pouch(c, S, P, hip, sh, lean):
    c.shaded_poly([(hip[0] - 4.4 * S, hip[1] - 1.2 * S), (hip[0] - 1.6 * S, hip[1] - 1.2 * S), (hip[0] - 1.8 * S, hip[1] + 2.4 * S),
                   (hip[0] - 4.2 * S, hip[1] + 2.4 * S)], LEATHER, dark=0.5, ew=0.3)
    strap(c, rot((hip[0] - 4.0 * S, hip[1] - 12.5 * S), hip, lean), rot((hip[0] + 3.8 * S, hip[1] - 1.5 * S), hip, lean), S)


def _apron(c, S, P, hip, sh, lean):
    ap = [(hip[0] - 3.4 * S, hip[1] - 9.0 * S), (hip[0] + 4.2 * S, hip[1] - 9.0 * S), (hip[0] + 4.8 * S, hip[1] + 4.0 * S),
          (hip[0] - 2.8 * S, hip[1] + 4.0 * S)]
    tex_poly(c, [rot(p, hip, lean) for p in ap], "cloth", rgb("#6a4a2e"), dark=0.45, seed=41)
    for k in range(4):   # dirt
        p = rot((hip[0] - 2.0 * S + k * 1.8 * S, hip[1] - 2.0 * S + (k % 2) * 2.0 * S), hip, lean)
        c.ellipse(p[0], p[1], 0.9 * S, 0.6 * S, rgba(rgb("#3a2a1c"), 160))


def _ribs(c, S, P, hip, sh, lean):
    for k in range(4):
        y = hip[1] - 10.5 * S + k * 1.8 * S
        p0 = rot((hip[0] - 3.4 * S, y), hip, lean)
        p1 = rot((hip[0] + 3.6 * S, y + 0.6 * S), hip, lean)
        c.line([p0, (((p0[0] + p1[0]) / 2), ((p0[1] + p1[1]) / 2) + 0.8 * S), p1], BONE, 0.9 * S)
    c.line([rot((hip[0] + 0.2 * S, hip[1] - 12 * S), hip, lean), rot((hip[0] + 0.2 * S, hip[1] - 2 * S), hip, lean)],
           shade(BONE, 0.8), 1.0 * S)
    rag = [(hip[0] - 4.6 * S, hip[1] - 2.0 * S), (hip[0] + 4.4 * S, hip[1] - 2.0 * S), (hip[0] + 4.0 * S, hip[1] + 4.0 * S),
           (hip[0] + 1.0 * S, hip[1] + 2.5 * S), (hip[0] - 2.0 * S, hip[1] + 4.5 * S), (hip[0] - 4.8 * S, hip[1] + 2.0 * S)]
    tex_poly(c, rag, "cloth", rgb("#4a3e34"), dark=0.45, seed=51)


def _war_paint(c, S, P, hip, sh, lean):
    for k in range(3):
        p = rot((hip[0] - 2.5 * S + k * 2.2 * S, hip[1] - 11.5 * S), hip, lean)
        c.line([p, (p[0] + 1.0 * S, p[1] + 4.0 * S)], rgb("#9a1d16"), 0.7 * S)
    strap(c, rot((hip[0] - 4.5 * S, hip[1] - 12.5 * S), hip, lean), rot((hip[0] + 4.5 * S, hip[1] - 1.5 * S), hip, lean), S,
          w=1.6)


def _chief_coat(c, S, P, hip, sh, lean):
    coat = [(hip[0] - 5.6 * S, hip[1] - 2.0 * S), (hip[0] + 5.4 * S, hip[1] - 2.0 * S), (hip[0] + 6.6 * S, hip[1] + 8.5 * S),
            (hip[0] + 1.5 * S, hip[1] + 7.5 * S), (hip[0] - 2.0 * S, hip[1] + 9.0 * S), (hip[0] - 6.8 * S, hip[1] + 7.5 * S)]
    tex_poly(c, coat, "cloth", rgb("#7a1f18"), dark=0.45, seed=61)
    fur = [rot(p, hip, lean) for p in [(hip[0] - 6.4 * S, hip[1] - 13.8 * S), (hip[0] + 6.0 * S, hip[1] - 14.2 * S),
                                         (hip[0] + 6.6 * S, hip[1] - 10.5 * S), (hip[0] - 6.8 * S, hip[1] - 10.0 * S)]]
    mass(c, [("poly", fur)], rgb("#8a7558"), fur=1.6, fur_dir=(0.0, 1.0), seed=63, ew=0.4)
    for k in range(3):
        p = rot((hip[0] + 0.8 * S, hip[1] - 8.0 * S + k * 2.4 * S), hip, lean)
        c.ellipse(p[0], p[1], 0.5 * S, 0.5 * S, BRASS)


def _chief_shield(c, S, P, hand, fsh):
    pass


def _robe_rags(c, S, P, hip, sh, lean):
    sw = P["arms"] * 1.5 * S
    hem = [(hip[0] - 6.0 * S, hip[1] - 3.0 * S), (hip[0] + 6.0 * S, hip[1] - 3.0 * S), (hip[0] + 7.0 * S + sw, hip[1] + 12.0 * S)]
    for k in range(7):
        t = k / 6
        hem.append((hip[0] + 7.0 * S - t * 15.0 * S + sw, hip[1] + 12.5 * S + (2.2 if k % 2 else -0.5) * S))
    hem.append((hip[0] - 7.5 * S + sw, hip[1] + 11.0 * S))
    tex_poly(c, hem, "cloth", rgb("#2c3a26"), dark=0.42, seed=71)
    for k in range(5):
        x = hip[0] - 5.0 * S + k * 2.4 * S
        c.line([(x, hip[1] + 2 * S), (x + 0.5 * S, hip[1] + 11 * S)], rgba(rgb("#55663e"), 140), 0.4 * S)


SPECS = {
    "raider": dict(S=1.0, lean_add=0.12, head="topknot", skin=rgb("#c08a5e"), sleeve=rgb("#c08a5e"), trou=rgb("#5a4a3a"),
                   torso=("cloth", rgb("#6b5238")), details=_fur_vest, bw="axe", fw="axe", bracer=LEATHER,
                   cuff=rgb("#7a6a52"), stride=1.15, seed=5),
    "pikeman": dict(S=1.08, lean_k=0.5, head="greathelm", plume=rgb("#8c1d16"), helm=rgb("#7c848e"),
                    sleeve=rgb("#7c848e"), trou=rgb("#5d636b"), shin=rgb("#7c848e"), boot=rgb("#4d525c"),
                    torso=("plain", rgb("#7c848e")), details=_plate_details, fw="pike", bw="", pauldron=rgb("#8d949c"),
                    knee=rgb("#9aa1a8"), bracer=rgb("#8d949c"), limb_w=1.12, stride=0.7, chest=6.6, waist=4.8, seed=7),
    "talisman": dict(S=1.0, hunch=0.06, head="hood", hood=rgb("#2e2a52"), eye=(140, 200, 255), sleeve=rgb("#3a3466"),
                     trou=rgb("#2a2648"), torso=("cloth", rgb("#3a3466")), skirt=rgb("#332e5c"), skirt_len=8.0,
                     details=_amulets, fw="", front=_talisman_front, bw="staff", stride=0.8, seed=9, buckle=rgb("#4fa3dc")),
    "slinger": dict(S=0.98, head="wrap", wrap=rgb("#8c7a54"), skin=rgb("#b98a62"), sleeve=rgb("#7a6446"),
                    trou=rgb("#5e5040"), torso=("cloth", rgb("#7a6446")), details=_pouch, fw="sling", bw="", seed=11,
                    cuff=rgb("#8c7a54")),
    "digger": dict(S=1.02, hunch=0.1, head="minercap", skin=rgb("#c28e66"), sleeve=rgb("#6e5a46"), trou=rgb("#4e4034"),
                   torso=("cloth", rgb("#6e5a46")), details=_apron, fw="pick", bw="", boot=rgb("#3a2c20"),
                   cuff=rgb("#5a4a3a"), seed=13),
    "necro": dict(S=1.05, hunch=0.14, head="skullmask", hood=rgb("#241d2a"), sleeve=rgb("#2a2232"), trou=rgb("#1e1a24"),
                  torso=("cloth", rgb("#2a2232")), skirt=rgb("#241d2a"), skirt_len=10.0, fw="bonestaff", bw="",
                  cape=rgb("#1c1620"), cape_len=17, stride=0.7, skin=rgb("#b8b0a4"), seed=15, buckle=BONE),
    "skeleton": dict(S=0.95, head="bonehead", skin=BONE, sleeve=BONE, trou=BONE, shin=BONE, boot=shade(BONE, 0.8),
                     torso=("plain", rgb("#2a2420")), details=_ribs, fw="dagger", bw="", limb_w=0.55, belt=False,
                     chest=5.0, waist=3.4, seed=17),
    "berserker": dict(S=1.12, lean_add=0.08, head="horned", skin=rgb("#c99872"), sleeve=rgb("#c99872"),
                      trou=rgb("#4a3c30"), torso=("plain", rgb("#c99872")), details=_war_paint, fw="greataxe", bw="",
                      bracer=rgb("#5a4632"), cuff=rgb("#7a6a52"), chest=7.2, waist=5.0, limb_w=1.15, seed=19),
    "brigand": dict(S=1.75, w=66, h=72, ay=0.88, head="chief", skin=rgb("#c89068"), sleeve=rgb("#7a1f18"),
                    trou=rgb("#3a3028"), torso=("cloth", rgb("#7a1f18")), details=_chief_coat, fw="sabre", bw="dagger",
                    bracer=rgb("#5a4632"), boot=rgb("#2a1e16"), cuff=rgb("#5a4632"), chest=7.0, waist=5.2, belly=1.5,
                    lean_k=0.7, seed=23, cape=rgb("#4a1410"), cape_len=16),
    "witch": dict(S=1.65, w=66, h=78, ay=0.9, hunch=0.2, head="hag", skin=rgb("#8fa07a"), sleeve=rgb("#2c3a26"),
                  fore=rgb("#8fa07a"), trou=rgb("#2c3a26"), torso=("cloth", rgb("#2c3a26")), details=_robe_rags,
                  fw="lantern", bw="", cape=rgb("#1e281a"), cape_len=20, stride=0.5, limb_w=0.85, chest=5.4, waist=3.8,
                  head_r=3.4, seed=29, belt=False),
}


# ---------------------------------------------------------------- creatures
def draw_troll(frame):
    S = 1.35
    P = pose(frame)
    P["lean"] *= 0.6
    c, anchor = humanoid_canvas(S, w=70, h=68)
    hip, sh, neck, lean = rig(S, P, hunch=0.32, hip_h=12.5, torso_h=13.0)
    skin = rgb("#6f7f64")
    dskin = shade(skin, 0.72)
    moss = rgb("#4f6a2e")
    bsh = (sh[0] - 3.0 * S, sh[1] + 1.5 * S)
    ua, fa = key(P, (2.7, 2.9), (1.2, 1.0), (2.0, 2.5),
                 (0.1 - P["arms"] * 0.6, 0.3 - P["arms"] * 0.4))
    arm(c, bsh, ua, fa, S, dskin, dskin, dskin, L=8.4, w=4.6)
    leg(c, (hip[0] - 2.0 * S, hip[1]), -P["legs"] * 0.7, S, dskin, dskin, dskin, L=6.4, w=5.4, big=True)
    leg(c, (hip[0] + 1.8 * S, hip[1]), P["legs"] * 0.7, S, skin, skin, skin, L=6.4, w=5.4, big=True)
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 13.0 * S), S, chest=8.0, waist=5.6, belly=2.0)]
    mass(c, [("poly", pts)], skin, dark=0.48, light=1.15, fur=0.25, fur_dir=(0.2, 1.0), seed=81)
    # moss and lichen patches on the back
    for k in range(5):
        p = rot((hip[0] - 4.0 * S + k * 1.8 * S, hip[1] - 12.0 * S + (k % 2) * 2.0 * S), hip, lean)
        c.shaded_ellipse(p[0], p[1], 1.8 * S, 1.2 * S, moss, edge=False, dark=0.5, light=1.3)
    skirt = [(hip[0] - 5.5 * S, hip[1] - 2.0 * S), (hip[0] + 5.6 * S, hip[1] - 2.0 * S), (hip[0] + 5.8 * S, hip[1] + 3.5 * S),
             (hip[0] - 5.8 * S, hip[1] + 4.2 * S)]
    tex_poly(c, skirt, "cloth", rgb("#4a3c2a"), dark=0.45, seed=83)
    # long head with a hooked nose and lank hair
    hx, hy = sh[0] + 4.0 * S, sh[1] + 0.2 * S
    if P["hurt"]:
        hx -= 1.5 * S
    r = 3.2 * S
    c.shaded_poly([(hx - r * 1.0, hy - r * 0.5), (hx + r * 0.4, hy - r * 1.0), (hx + r * 1.2, hy - r * 0.3),
                   (hx + r * 2.1, hy + r * 0.5), (hx + r * 1.3, hy + r * 0.8), (hx + r * 1.1, hy + r * 1.3),
                   (hx - r * 0.4, hy + r * 1.2), (hx - r * 1.1, hy + r * 0.4)], skin, dark=0.5, light=1.2)
    eyes(c, (hx + r * 0.1, hy - r * 0.2), S, r, col=(255, 230, 90), glow_a=150)
    c.line([(hx + r * 0.3, hy + r * 0.9), (hx + r * 1.2, hy + r * 0.85)], rgb("#2a201a"), 0.6 * S)
    for k in range(3):
        c.shaded_poly([(hx + r * (0.4 + k * 0.3), hy + r * 0.85), (hx + r * (0.55 + k * 0.3), hy + r * 0.85),
                       (hx + r * (0.48 + k * 0.3), hy + r * 1.2)], rgb("#e6dcc0"), edge=False)
    for k in range(5):
        x = hx - r * 0.9 + k * r * 0.3
        c.line([(x, hy - r * 0.8), (x - r * 0.6, hy + r * 0.8)], rgb("#3a4a2a"), 0.5 * S)
    fsh = (sh[0] + 2.8 * S, sh[1] + 1.5 * S)
    ua, fa, wa = key(P, (2.8, 3.0, -0.4), (1.5, 1.3, 2.3), (2.2, 2.7, -0.2),
                     (0.2 + P["arms"] * 0.5, 0.4 + P["arms"] * 0.4, 2.6 + P["arms"] * 0.2))
    _, hand = arm(c, fsh, ua, fa, S, skin, skin, skin, L=8.4, w=4.8)
    # a torn-up sapling as a club
    dx, dy = _dir(wa)
    nx, ny = -dy, dx
    b = (hand[0] + dx * 16 * S, hand[1] + dy * 16 * S)
    c.shaded_poly([(hand[0] - dx * 2 * S + nx * 1.0 * S, hand[1] - dy * 2 * S + ny * 1.0 * S),
                   (b[0] + nx * 2.8 * S, b[1] + ny * 2.8 * S), (b[0] + dx * 1.5 * S, b[1] + dy * 1.5 * S),
                   (b[0] - nx * 2.6 * S, b[1] - ny * 2.6 * S),
                   (hand[0] - dx * 2 * S - nx * 1.0 * S, hand[1] - dy * 2 * S - ny * 1.0 * S)], rgb("#4e3a28"),
                  dark=0.45, light=1.2)
    for k in (0.5, 0.75):
        p = (hand[0] + dx * 16 * S * k, hand[1] + dy * 16 * S * k)
        c.line([p, (p[0] + nx * 3.5 * S + dx * 1.5 * S, p[1] + ny * 3.5 * S + dy * 1.5 * S)], rgb("#4e3a28"), 0.8 * S)
    c.shaded_ellipse(b[0], b[1], 2.6 * S, 2.2 * S, rgb("#5a4632"), dark=0.45, ew=0.3)
    return c.result(), anchor


def draw_giant(frame):
    S = 2.15
    P = pose(frame)
    P["lean"] *= 0.5
    c, anchor = humanoid_canvas(S, w=72, h=74, ay=0.88)
    hip, sh, neck, lean = rig(S, P, hunch=0.2, hip_h=13.5, torso_h=14.5)
    skin = rgb("#9a9488")
    dskin = shade(skin, 0.72)
    hide = rgb("#5a4632")
    chain = rgb("#5d636b")
    bsh = (sh[0] - 3.2 * S, sh[1] + 1.5 * S)
    # back arm carries the boulder overhead on wind-up
    ua, fa = key(P, (3.0, 3.1), (1.6, 1.4), (2.0, 2.5),
                 (0.3 - P["arms"] * 0.5, 0.6 - P["arms"] * 0.3))
    _, bhand = arm(c, bsh, ua, fa, S, dskin, dskin, dskin, L=7.2, w=6.0, bracer=shade(chain, 0.7))
    leg(c, (hip[0] - 2.2 * S, hip[1]), -P["legs"] * 0.6, S, dskin, dskin, shade(hide, 0.7), L=7.0, w=6.4, big=True)
    leg(c, (hip[0] + 1.8 * S, hip[1]), P["legs"] * 0.6, S, skin, skin, hide, L=7.0, w=6.4, big=True)
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 14.5 * S), S, chest=9.4, waist=6.6, belly=2.0)]
    c.shaded_poly(pts, skin, dark=0.46, light=1.15)
    # iron collar and hanging chains of a broken shackle
    col = [rot(p, hip, lean) for p in [(hip[0] - 6.0 * S, hip[1] - 15.0 * S), (hip[0] + 6.5 * S, hip[1] - 15.2 * S),
                                         (hip[0] + 6.8 * S, hip[1] - 12.8 * S), (hip[0] - 6.2 * S, hip[1] - 12.6 * S)]]
    c.shaded_poly(col, chain, dark=0.4, light=1.5, ew=0.5)
    for k in range(5):
        p = rot((hip[0] + 4.0 * S, hip[1] - 12.5 * S + k * 1.6 * S), hip, lean)
        c.ellipse(p[0], p[1], 0.9 * S, 0.7 * S, None, edge=shade(chain, 1.2), ew=0.4 * S)
    for k in range(3):
        p = rot((hip[0] - 1.0 * S + k * 1.5 * S, hip[1] - 9.0 * S), hip, lean)
        c.line([p, (p[0] + 1.6 * S, p[1] + 2.5 * S)], shade(skin, 0.55), 0.45 * S)
    skirt = [(hip[0] - 6.4 * S, hip[1] - 2.2 * S), (hip[0] + 6.6 * S, hip[1] - 2.2 * S), (hip[0] + 7.0 * S, hip[1] + 4.5 * S),
             (hip[0] + 2.5 * S, hip[1] + 6.0 * S), (hip[0] - 1.5 * S, hip[1] + 4.5 * S), (hip[0] - 6.8 * S, hip[1] + 5.5 * S)]
    tex_poly(c, skirt, "cloth", hide, dark=0.45, seed=91)
    belt(c, hip, S, 6.7, buckle=IRON, y=-2.2)
    # wooden plank pauldron strapped on
    pp = (sh[0] - 1.0 * S, sh[1] + 0.5 * S)
    tex_poly(c, [(pp[0] - 5 * S, pp[1] + 1 * S), (pp[0] - 3 * S, pp[1] - 3.5 * S), (pp[0] + 3.5 * S, pp[1] - 3.0 * S),
                 (pp[0] + 4.5 * S, pp[1] + 1.5 * S)], "plank", rgb("#6a4e34"), seed=93)
    hx, hy = sh[0] + 3.6 * S, sh[1] - 1.8 * S
    if P["hurt"]:
        hx, hy = hx - 1.5 * S, hy - 0.8 * S
    c.shaded_ellipse(sh[0] - 1.0 * S, sh[1] + 0.5 * S, 7.5 * S, 3.6 * S, skin, dark=0.5, light=1.15)
    head(c, "giant", (hx, hy), S, 3.3 * S, {"skin": skin})
    # boulder: held aloft on wind-up, otherwise slung at the hip in the back hand
    bx, by = (bhand[0], bhand[1] - 3.5 * S) if P["atk"] == 0 else (bhand[0] + 1.0 * S, bhand[1] + 1.5 * S)
    if P["atk"] < 1:
        r_ = random.Random(5)
        rp = [(bx + math.cos(a) * 4.6 * S * r_.uniform(0.85, 1.05), by + math.sin(a) * 4.2 * S * r_.uniform(0.85, 1.05))
              for a in np.linspace(0, 2 * math.pi, 10, endpoint=False)]
        c.shaded_poly(rp, rgb("#857f74"), dark=0.42, light=1.35, ew=0.5)
        for k in range(4):      # cracks and chipped facets
            a = r_.uniform(0, 2 * math.pi)
            p = (bx + math.cos(a) * 1.2 * S, by + math.sin(a) * 1.2 * S)
            q = (bx + math.cos(a + 0.4) * 3.4 * S, by + math.sin(a + 0.4) * 3.2 * S)
            c.line([p, ((p[0] + q[0]) / 2 + 0.5 * S, (p[1] + q[1]) / 2), q], rgba(rgb("#3a352e"), 190), 0.35 * S)
    fsh = (sh[0] + 2.5 * S, sh[1] + 1.5 * S)
    ua, fa = key(P, (2.4, 2.7), (1.3, 1.0), (2.2, 2.7),
                 (0.25 + P["arms"] * 0.5, 0.55 + P["arms"] * 0.4))
    arm(c, fsh, ua, fa, S, skin, skin, skin, L=7.2, w=6.2, bracer=chain)
    return c.result(), anchor


def draw_beetle(frame, S=1.0, seed=3, shell=rgb("#2b2a33"), sheen=rgb("#4f6a8a"), horn=True):
    c = Canvas(74, 46, (37, 40), out_scale=2 * UK, ss=4)
    c.soft = True
    hurt = frame == "h"
    ph = int(frame[1:]) / 8.0 if frame.startswith("w") else (0.1 if frame == "a0" else 0.6)
    lunge = 3.0 * S if frame in ("a1", "a2") else (-1.5 * S if frame == "a0" or hurt else 0.0)
    by = -9 * S - (0.6 * S if hurt else 0.0)
    tilt = 0.12 if hurt else (-0.08 if frame in ("a1", "a2") else 0.0)
    O = (0, by)

    def R(x, y):
        return rot((x * S + lunge, y * S + by), O, tilt)

    # six legs: three pairs, alternating tripod gait
    for side, near in ((-1, False), (1, True)):
        for k, x in enumerate((-8, 0, 8)):
            sw = math.sin((ph + (k + (0 if near else 1)) * 0.5) * 2 * math.pi) * 3.0
            hip = R(x, 1)
            knee = R(x + sw + 3 * (k - 1), -3 if near else -4)
            foot = (knee[0] + 2.5 * S + sw * S * 0.3, -0.4)
            col = rgb("#1e1d24") if near else rgb("#141318")
            limb(c, hip, knee, 1.6 * S, col, dark=0.5)
            limb(c, knee, foot, 1.2 * S, col, dark=0.5)
    # body: domed shell with a lit ridge, head with mandibles
    mass(c, [("ell", R(-2, -4)[0], R(-2, -4)[1], 15 * S, 8.5 * S)], shell, dark=0.5, light=1.25, seed=seed, ew=0.5)
    c.line([R(-15, -4), R(-2, -12.2), R(11, -7)], rgba(sheen, 200), 1.0 * S)
    c.line([R(-2, -12.2), R(-2, 3.5)], rgba(shade(shell, 0.6), 220), 0.6 * S)
    for k in range(4):
        p = R(-10 + k * 5, -8 + abs(k - 1.5) * 1.2)
        c.ellipse(p[0], p[1], 1.1 * S, 0.7 * S, rgba(sheen, 120))
    hx, hy = R(14, -3)
    c.shaded_ellipse(hx, hy, 4.2 * S, 3.6 * S, shade(shell, 0.85), dark=0.5, light=1.25, ew=0.4)
    jaw = 1.5 if frame in ("a1", "a2") else 0.6
    for sgn in (-1, 1):
        c.line([(hx + 3 * S, hy + sgn * 0.6 * S), (hx + 6.5 * S, hy + sgn * jaw * S), (hx + 7.5 * S, hy - sgn * 0.6 * S)],
               rgb("#6a4a2a"), 0.8 * S)
    if horn:
        c.shaded_poly([(hx - 0.5 * S, hy - 2.5 * S), (hx + 2.5 * S, hy - 3.0 * S), (hx + 4.5 * S, hy - 9.0 * S),
                       (hx + 1.5 * S, hy - 6.0 * S)], shade(shell, 1.1), dark=0.45, light=1.7, ew=0.35)
    eyes(c, (hx + 1.0 * S, hy - 0.8 * S), S, 1.2 * S, col=(255, 160, 60), glow_a=140)
    return c.result(), (37 * 2 * UK, 40 * 2 * UK)


def draw_mite(frame):
    return draw_beetle(frame, S=0.55, seed=5, shell=rgb("#3a3328"), sheen=rgb("#8a7a4a"), horn=False)


def draw_wyvern(frame):
    c = Canvas(104, 84, (50, 68), out_scale=2.2 * UK, ss=4)
    c.soft = True
    scale = rgb("#4a5a3a")
    belly = rgb("#a09a6a")
    membrane = rgb("#6a3a2e")
    hurt = frame == "h"
    ph = int(frame[1:]) / 8.0 if frame.startswith("w") else (0.25 if frame == "a0" else 0.75)
    up = math.cos(ph * 2 * math.pi)
    y = -30
    tilt = (0.15 if hurt else 0.0) + (0.12 if frame in ("a1", "a2") else 0.0)
    O = (0, y)

    def R(x, yy):
        return rot((x, yy + y), O, tilt)

    def wing(near):
        base = R(-1, -3)
        elbow = R(-8, -14 - up * 9)
        tip = R(-26, -10 - up * 16)
        col = membrane if near else shade(membrane, 0.7)
        fingers = [R(-30, -2 - up * 9), R(-24, 4 - up * 4), R(-14, 5 - up * 1)]
        pts = [base, elbow, tip, fingers[0], R(-24, 0 - up * 6), fingers[1], R(-16, 3 - up * 2), fingers[2], R(-4, 3)]
        c.shaded_poly(pts, col, dark=0.5, light=1.35)
        bone = shade(scale, 0.7 if near else 0.5)
        c.line([base, elbow, tip], bone, 1.6)
        for f in fingers:
            c.line([elbow, f], bone, 0.8)

    wing(False)
    # tail
    tail = [R(-8, -2), R(-18, 0), R(-28, 4), R(-36, 6), R(-40, 4), R(-34, 3), R(-24, 1), R(-14, 2)]
    mass(c, [("poly", tail)], scale, dark=0.45, light=1.3, seed=7)
    c.shaded_poly([R(-40, 4), R(-46, 0), R(-44, 7)], shade(scale, 0.7), dark=0.5, ew=0.3)
    # body and neck
    bx, by = R(0, -1)
    mass(c, [("ell", bx, by, 11, 6.5), ("poly", [R(6, -4), R(12, -10), R(16, -12), R(18, -8), R(12, -2), R(6, 2)])],
         scale, dark=0.45, light=1.35, belly=(belly, 0.55), seed=9)
    for k in range(5):
        p = R(-8 + k * 4, -7 + abs(k - 2) * 0.5)
        c.shaded_poly([(p[0] - 1.0, p[1]), (p[0], p[1] - 2.2), (p[0] + 1.0, p[1])], shade(scale, 0.7), edge=False)
    # legs with talons tucked under
    for k, x in enumerate((-4, 3)):
        hip = R(x, 3)
        foot = R(x + 3, 9 + (1 if k else 0))
        limb(c, hip, foot, 2.4, shade(scale, 0.8 if k else 0.6), dark=0.5)
        for t in range(3):
            c.line([foot, (foot[0] + 1.5 + t * 0.6, foot[1] + 1.8)], rgb("#d8cdb0"), 0.5)
    # head: long jaw, horns
    hx, hy = R(19, -12)
    jaw = 2.4 if frame in ("a1", "a2") or hurt else 0.6
    c.shaded_poly([(hx - 3, hy - 2), (hx + 2, hy - 3.5), (hx + 9, hy - 1.5), (hx + 10, hy + 0.5), (hx + 4, hy + 1.5),
                   (hx - 2, hy + 2.5)], scale, dark=0.45, light=1.35)
    c.shaded_poly([(hx, hy + 1.6), (hx + 8, hy + 0.8), (hx + 7, hy + 1.8 + jaw), (hx, hy + 3 + jaw)], shade(scale, 0.8),
                  dark=0.5, ew=0.3)
    if jaw > 1:
        glow(c, hx + 9, hy + 1.6, 4, (255, 140, 60), 150)
    for sgn in (0, 1):
        c.shaded_poly([(hx - 2 + sgn * 2, hy - 2.5), (hx - 7 + sgn * 2, hy - 7), (hx - 1 + sgn * 2, hy - 3.8)],
                      rgb("#d8cdb0") if sgn else shade(rgb("#d8cdb0"), 0.75), dark=0.5, ew=0.25)
    eyes(c, (hx + 2.5, hy - 1.8), 1.0, 1.2, col=(255, 200, 70), glow_a=190)
    wing(True)
    return c.result(), (50 * 2.2 * UK, 68 * 2.2 * UK)


def draw_ram(frame):
    S = 1.4
    c = Canvas(104, 60, (42, 54), out_scale=2 * UK, ss=4)
    hurt = frame == "h"
    ph = int(frame[1:]) / 8.0 if frame.startswith("w") else 0.0
    sway = math.sin(ph * 2 * math.pi) * 1.2 + (-2.0 if frame == "a0" else (3.0 if frame in ("a1", "a2") else 0.0))
    rock = (0.04 if hurt else 0.0) + math.sin(ph * 4 * math.pi) * 0.01
    O = (0, -12)

    def R(x, y):
        return rot((x * S, y * S), O, rock)

    wood = rgb("#6a4a30")
    hide = rgb("#7a5a3c")
    # far wheels
    for x in (-12, 10):
        p = R(x, -4)
        c.shaded_ellipse(p[0] - 1.5, p[1] - 1.0, 4.2 * S, 4.2 * S, shade(wood, 0.55), dark=0.5, ew=0.4)
    # the ram log hanging under the roof, iron-capped head
    lx0, lx1 = R(-18 + sway, -9), R(22 + sway, -9)
    c.line([lx0, lx1], shade(wood, 0.5), 4.4 * S)
    c.line([lx0, lx1], rgb("#5a4028"), 3.4 * S)
    hp = R(24 + sway, -9)
    c.shaded_poly([(hp[0] - 3 * S, hp[1] - 3 * S), (hp[0] + 2 * S, hp[1] - 3.5 * S), (hp[0] + 5 * S, hp[1] - 1.5 * S),
                   (hp[0] + 5 * S, hp[1] + 1.5 * S), (hp[0] + 2 * S, hp[1] + 3.5 * S), (hp[0] - 3 * S, hp[1] + 3 * S)],
                  rgb("#5d636b"), dark=0.4, light=1.5, ew=0.4)
    for sgn in (-1, 1):   # ram horns
        c.line([(hp[0] + 1 * S, hp[1] + sgn * 2.5 * S), (hp[0] - 1 * S, hp[1] + sgn * 5 * S), (hp[0] + 2.5 * S, hp[1] + sgn * 6 * S)],
               rgb("#d6c9a4"), 1.0 * S)
    # A-frame roof covered in wet hides
    roof = [R(-20, -8), R(-14, -24), R(14, -24), R(20, -8)]
    tex_poly(c, roof, "cloth", hide, dark=0.42, light=1.15, seed=101)
    for k in range(5):
        c.line([R(-16 + k * 8, -23.5), R(-19 + k * 9.6, -8.5)], shade(hide, 0.6), 0.5 * S)
    c.line([R(-14, -24), R(14, -24)], shade(wood, 0.8), 1.6 * S)
    for x in (-18, 18):
        c.line([R(x, -8), R(x * 0.75, -24)], shade(wood, 0.7), 1.4 * S)
    # near wheels
    for x in (-12, 10):
        p = R(x, -4)
        c.shaded_ellipse(p[0], p[1], 4.4 * S, 4.4 * S, wood, dark=0.5, light=1.3, ew=0.5)
        a0 = ph * 2 * math.pi
        for k in range(3):
            a = a0 + k * math.pi / 3
            c.line([(p[0] - math.cos(a) * 3.8 * S, p[1] - math.sin(a) * 3.8 * S),
                    (p[0] + math.cos(a) * 3.8 * S, p[1] + math.sin(a) * 3.8 * S)], shade(wood, 0.6), 0.6 * S)
        c.ellipse(p[0], p[1], 1.0 * S, 1.0 * S, rgb("#5d636b"))
    # a shield nailed on the side
    sp = R(-2, -15)
    c.shaded_ellipse(sp[0], sp[1], 3.4 * S, 3.4 * S, rgb("#7a2a20"), dark=0.45, light=1.4, ew=0.4)
    c.ellipse(sp[0], sp[1], 1.0 * S, 1.0 * S, IRON)
    return c.result(), (42 * 2 * UK, 54 * 2 * UK)


def draw_mound(frame):
    """Burrowed digger: a travelling ridge of earth."""
    c = Canvas(40, 22, (20, 18), out_scale=2 * UK, ss=4)
    k = int(frame[-1]) if frame[-1].isdigit() else 0
    r = random.Random(k + 3)
    mass(c, [("ell", 0, -3, 11, 4.2), ("ell", -8, -1.5, 6, 2.6)], rgb("#7a5f40"), dark=0.45, light=1.25, seed=k + 1)
    for i in range(9):
        x, y = r.uniform(-12, 10), r.uniform(-6, 0)
        c.shaded_ellipse(x, y, r.uniform(0.6, 1.4), r.uniform(0.5, 1.0), rgb("#5a4430"), dark=0.5, edge=False)
    return c.result(outline=0.6), (20 * 2 * UK, 18 * 2 * UK)


FRAMES = ["w%d" % k for k in range(8)] + ["i0", "a0", "a1", "a2", "h"]
CREATURES = {"troll": draw_troll, "giant": draw_giant, "beetle": draw_beetle, "mite": draw_mite,
             "wyvern": draw_wyvern, "ram": draw_ram}
NAMES = list(SPECS) + list(CREATURES)


def draw(name, frame):
    if name in CREATURES:
        return CREATURES[name](frame)
    return hum(frame, SPECS[name])


def _job(a):
    return draw(*a)


def all_enemies(pmap=map):
    out = {}
    jobs = [(n, f) for n in NAMES for f in FRAMES]
    for (n, f), r in zip(jobs, pmap(_job, jobs)):
        out["%s_%s" % (n, f)] = r
    for n in NAMES:
        flat = n in ("beetle", "mite", "wyvern", "ram")
        out["%s_dead" % n] = flat_dead(out["%s_i0" % n][0]) if flat else dead_frame(*out["%s_i0" % n])
    for k in range(2):
        out["mound_%d" % k] = draw_mound("m%d" % k)
    return out


if __name__ == "__main__":
    import sys
    from PIL import Image
    names = sys.argv[1].split(",") if len(sys.argv) > 1 and sys.argv[1] else NAMES
    rows = [[draw(n, f)[0] for f in FRAMES] for n in names]
    cw = max(i.size[0] for r in rows for i in r)
    ch = max(i.size[1] for r in rows for i in r)
    sheet = Image.new("RGBA", (cw * len(FRAMES), ch * len(rows)), (112, 128, 74, 255))
    for y, r in enumerate(rows):
        for x, im in enumerate(r):
            sheet.alpha_composite(im, (x * cw, y * ch + ch - im.size[1]))
    out = sys.argv[2] if len(sys.argv) > 2 else "/tmp/claude-0/s/741343705038/scratchpad/enemies2.png"
    sc = float(sys.argv[3]) if len(sys.argv) > 3 else 0.5
    sheet.resize((int(sheet.size[0] * sc), int(sheet.size[1] * sc))).save(out)
    print(out, sheet.size)
