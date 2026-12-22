"""Enemy sprites: chunky, readable, menacing silhouettes.

Every enemy is drawn on a small skeletal rig (hip, chest, head, two legs,
two arms) posed per frame, then dressed with its own armour, cloth and
weapon. Facing right, feet on y = 0.

Frames: w0..w3 (walk cycle), a0 (wind-up), a1 (strike), h (hit flinch),
dead (lying body for the death animation).
"""
import math

import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from art_lib import Canvas, limb, rgb, shade, mix, tex_poly, glow, grain, rgba, INK, LIGHT
from sprites_units import UK, dead_frame, flat_dead

# shared materials
IRON = rgb("#8d949c")
DIRON = rgb("#4d525c")
BRASS = rgb("#b8913f")
LEATHER = rgb("#6a4429")
DLEATHER = rgb("#3f281a")
BONE = rgb("#d8cdb0")
WOOD = rgb("#5a3f28")
SKIN = rgb("#c98e64")
EYE_GLOW = (255, 196, 90)


# ---------------------------------------------------------------- pose
WALK_N = 8          # frames in a walk cycle
STEP = 7.6          # a foot travels from +STEP to -STEP (x S) while it is planted
DUTY = 0.58         # share of the cycle a foot stays on the ground


def _foot(ph):
    """(x, lift, pitch) of one foot at phase ph: planted and sliding back under
    the body, then peeled off the toe, swung through with a bent knee and set
    down on the heel."""
    ph %= 1.0
    if ph < DUTY:
        u = ph / DUTY
        pitch = -0.35 * max(0.0, 1 - u * 6) + 0.55 * max(0.0, (u - 0.72) / 0.28)
        return (STEP * (1 - 2 * u), 1.1 * max(0.0, (u - 0.72) / 0.28), pitch)
    u = (ph - DUTY) / (1 - DUTY)
    e = u * u * (3 - 2 * u)
    return (-STEP + 2 * STEP * e, 1.1 * (1 - u) + 4.4 * math.sin(math.pi * u) ** 1.2, 0.75 * (1 - u) ** 1.5 - 0.35 * u ** 3)


class Gait:
    """Both feet of a pose. -g gives the other leg, g * k scales the stride,
    float(g) is the old swing value (-1..1) used to sway cloth."""

    def __init__(self, near, far, k=1.0):
        self.near, self.far, self.k = near, far, k

    def __neg__(self):
        return Gait(self.far, self.near, self.k)

    def __mul__(self, k):
        return Gait(self.near, self.far, self.k * k)

    def __float__(self):
        return self.near[0] / STEP * 0.6


def pose(frame):
    """Returns a dict of pose parameters for a frame name.

    w0..w7 walk, i0 stand ready, a0 wind-up, a1 blow lands, a2 follow-through,
    h flinch. Attack poses blend: k = atk key pose, see key()."""
    p = dict(arms=0.0, bob=0.0, lean=0.06, atk=-1, hurt=False, ph=0.0, idle=False, rec=0.0, sway=0.0)
    if frame.startswith("w"):
        ph = int(frame[1:]) / float(WALK_N)
        p["legs"] = Gait(_foot(ph), _foot(ph + 0.5))
        s = math.cos(ph * 2 * math.pi)
        p["arms"] = -s * 0.5
        p["bob"] = -1.0 - 0.95 * math.cos(ph * 4 * math.pi)   # lowest at heel strike, highest as the legs pass
        p["lean"] = 0.09 + 0.02 * math.cos(ph * 4 * math.pi)
        p["ph"] = ph
        p["sway"] = math.sin(ph * 2 * math.pi - 0.8)
    elif frame == "i0":
        p.update(legs=Gait((3.4, 0, 0), (-3.4, 0, 0)), bob=-0.5, lean=0.04, idle=True, arms=0.08)
    elif frame == "a0":
        p.update(legs=Gait((3.0, 0, -0.1), (-5.5, 0, 0)), lean=-0.10, atk=0, bob=-0.7, sway=-0.6)
    elif frame == "a1":
        p.update(legs=Gait((9.0, 0, 0), (-7.5, 0.9, 0.4)), lean=0.26, atk=1, bob=-2.4, sway=1.0)
    elif frame == "a2":
        p.update(legs=Gait((8.0, 0, 0), (-6.5, 0.4, 0.2)), lean=0.20, atk=2, bob=-1.9, sway=0.5)
    elif frame == "h":
        p.update(legs=Gait((4.0, 0, -0.3), (-5.0, 0, 0)), lean=-0.24, hurt=True, bob=-0.9, sway=-0.8)
    else:
        p["legs"] = Gait((3.0, 0, 0), (-3.0, 0, 0))
    return p


def key(P, a0, a1, hurt, idle, a2=None):
    """Picks the joint angles for the pose; the follow-through is the blow
    carried a little further, already on its way back to the guard."""
    if P["atk"] == 0:
        return a0
    if P["atk"] == 1:
        return a1
    if P["atk"] == 2:
        return a2 if a2 is not None else tuple(x + (x - y) * 0.12 + (z - x) * 0.22 for x, y, z in zip(a1, a0, idle))
    return hurt if P["hurt"] else idle


def rot(pt, about, ang):
    """Rotate pt about `about` by ang (radians, + = clockwise on screen = lean forward)."""
    x, y = pt[0] - about[0], pt[1] - about[1]
    c, s = math.cos(ang), math.sin(ang)
    return (about[0] + x * c - y * s, about[1] + x * s + y * c)


def at(origin, ang, L):
    """Point L away from origin at angle ang (0 = down, +pi/2 = forward, pi = up)."""
    return (origin[0] + math.sin(ang) * L, origin[1] + math.cos(ang) * L)


# ---------------------------------------------------------------- unified masses
def mass(c, shapes, base, dark=0.45, light=1.25, fur=0.0, fur_dir=(-1.0, 0.25), belly=None, seed=1, ew=0.45):
    """Draws several shapes as ONE body: merged silhouette, one light ramp,
    optional fur strokes and a single contour (no seams between the parts).
    shapes: ("poly", [pts]) or ("ell", cx, cy, rx, ry)."""
    W, H = c.img.size
    m = Image.new("L", (W, H), 0)
    d = ImageDraw.Draw(m)
    for sh in shapes:
        if sh[0] == "poly":
            d.polygon(c.pts(sh[1]), fill=255)
        else:
            _, cx, cy, rx, ry = sh
            a, b = c.P(cx - rx, cy - ry), c.P(cx + rx, cy + ry)
            d.ellipse([a, b], fill=255)
    bb = m.getbbox()
    if not bb:
        return
    x0, y0, x1, y1 = bb
    w, h = x1 - x0, y1 - y0
    mk = np.asarray(m.crop(bb), np.float32) / 255.0
    gx = np.linspace(-1, 1, w)[None, :]
    gy = np.linspace(-1, 1, h)[:, None]
    t = np.clip(0.5 + 0.5 * (gx * -LIGHT[0] + gy * -LIGHT[1]) / 1.4, 0, 1)
    # soft form shading: darker towards the silhouette's lower edge (ambient occlusion)
    blur = np.asarray(m.crop(bb).filter(ImageFilter.GaussianBlur(max(2, h * 0.18))), np.float32) / 255.0
    t = np.clip(t * 0.75 + (1 - blur) * 0.45 + gy * 0.12, 0, 1)
    lo = np.array(shade(base, light), np.float32)
    hi = np.array(shade(base, dark), np.float32)
    arr = lo * (1 - t[..., None]) + hi * t[..., None]
    arr *= grain(w, h, seed, 0.12)[..., None]
    if belly is not None:
        bc, by = belly  # lighter underside below relative height `by`
        k = np.clip((np.linspace(0, 1, h)[:, None] - by) * 4.0, 0, 1) * blur
        arr = arr * (1 - k[..., None] * 0.55) + np.array(bc, np.float32) * k[..., None] * 0.55
    img = Image.fromarray(np.dstack([np.clip(arr, 0, 255), mk * 255]).astype(np.uint8), "RGBA")
    if fur > 0:
        r = random.Random(seed)
        fd = ImageDraw.Draw(img)
        n = int(w * h / (c.k * c.k) * fur)
        L = 1.6 * c.k
        for _ in range(n):
            x, y = r.uniform(0, w), r.uniform(0, h)
            if mk[int(min(h - 1, y)), int(min(w - 1, x))] < 0.5:
                continue
            col = shade(base, r.choice((0.55, 0.7, 1.25, 1.4)))
            ln = L * r.uniform(0.6, 1.3)
            fd.line([x, y, x + fur_dir[0] * ln, y + fur_dir[1] * ln + r.uniform(-0.3, 0.3) * c.k],
                    fill=rgba(col, 150), width=max(1, int(0.28 * c.k)))
        a = np.asarray(img, np.float32).copy()
        a[..., 3] = mk * 255
        img = Image.fromarray(a.astype(np.uint8), "RGBA")
    c.img.alpha_composite(img, (x0, y0))
    if ew > 0:
        e = m.filter(ImageFilter.MaxFilter(3))
        ring = np.clip(np.asarray(m.filter(ImageFilter.MaxFilter(max(3, int(ew * c.k) | 1))), np.float32)
                       - np.asarray(m.filter(ImageFilter.MinFilter(max(3, int(ew * c.k) | 1))), np.float32), 0, 255)
        ring = ring * (np.asarray(m, np.float32) / 255.0)
        ec = mix(shade(base, 0.4), INK, 0.6)
        lay = np.zeros((H, W, 4), np.float32)
        lay[..., 0], lay[..., 1], lay[..., 2] = ec
        lay[..., 3] = ring * 0.9
        c.img.alpha_composite(Image.fromarray(lay.astype(np.uint8), "RGBA"))


# ---------------------------------------------------------------- body parts
def boot(c, foot, S, col, cuff=None, big=False, pitch=0.0):
    fx, fy = foot
    k = 1.35 if big else 1.0

    def T(x, y):      # rotate about the ankle
        return rot((fx + x * S * k, fy + y * S), (fx, fy - 2.0 * S), pitch)
    c.shaded_poly([T(-1.9, -3.4), T(1.3, -3.6), T(2.0, -2.0), T(3.9, -1.2), T(4.1, 0.1), T(-2.0, 0.1), T(-2.2, -1.2)],
                  col, dark=0.5, light=1.3)
    c.line([T(-1.9, 0.0), T(4.0, 0.0)], shade(col, 0.45), 0.55 * S)
    if cuff:
        c.shaded_poly([T(-2.3, -5.0), T(1.8, -5.2), T(1.7, -3.2), T(-2.2, -3.1)], cuff, dark=0.5, ew=0.3)


def leg(c, hip, gait, S, thigh_col, shin_col, boot_col, cuff=None, L=7.4, w=4.3, big=False, knee_cap=None):
    """Two-bone leg solved from the foot: planted feet stay put, knees bend forward."""
    x, lift, pitch = gait.near
    L = max(L, 7.4) * S
    ankle = (hip[0] + x * gait.k * S, -2.2 * S - lift * min(1.0, gait.k + 0.15) * S)
    dx, dy = ankle[0] - hip[0], ankle[1] - hip[1]
    d = math.hypot(dx, dy)
    m = 2 * L * 0.985
    if d > m:             # out of reach: the heel lifts instead of the leg stretching
        ankle = (hip[0] + dx * m / d, hip[1] + dy * m / d)
        dx, dy, d = dx * m / d, dy * m / d, m
    h = math.sqrt(max(0.0, L * L - d * d / 4))
    knee = (hip[0] + dx / 2 + dy / d * h, hip[1] + dy / 2 - dx / d * h)
    limb(c, hip, knee, w * 1.08 * S, thigh_col, dark=0.55)
    limb(c, knee, ankle, w * 0.84 * S, shin_col, dark=0.55)
    if knee_cap:
        c.shaded_ellipse(knee[0] + 0.5 * S, knee[1], 1.9 * S, 1.7 * S, knee_cap, dark=0.4, light=1.4, ew=0.3)
    foot = (ankle[0], ankle[1] + 2.2 * S)
    boot(c, foot, S, boot_col, cuff, big, pitch * gait.k)
    return knee, foot


def arm(c, sh, ua, fa, S, upper_col, fore_col, hand_col, L=6.2, w=3.8, pauldron=None, bracer=None):
    elbow = at(sh, ua, L * S)
    hand = at(elbow, fa, L * 0.95 * S)
    limb(c, sh, elbow, w * S, upper_col, dark=0.55)
    limb(c, elbow, hand, w * 0.85 * S, fore_col, dark=0.55)
    if bracer:
        mid = ((elbow[0] * 0.4 + hand[0] * 0.6), (elbow[1] * 0.4 + hand[1] * 0.6))
        limb(c, at(mid, fa + math.pi, 1.6 * S), at(mid, fa, 1.6 * S), w * 0.98 * S, bracer, dark=0.5)
    c.shaded_ellipse(hand[0], hand[1], 1.5 * S, 1.5 * S, hand_col, dark=0.55, ew=0.3)
    if pauldron:
        # two lames that follow the upper arm
        for k, w_ in ((1.0, 2.7), (0.0, 3.2)):
            p = at((sh[0] - 0.7 * S, sh[1] + 0.9 * S), ua * 0.5, k * 2.0 * S)
            c.shaded_poly([(p[0] - w_ * S, p[1] + 1.0 * S), (p[0] - w_ * 0.85 * S, p[1] - 1.2 * S), (p[0], p[1] - 2.1 * S),
                           (p[0] + w_ * 0.9 * S, p[1] - 1.1 * S), (p[0] + w_ * S, p[1] + 1.1 * S), (p[0], p[1] + 1.9 * S)],
                          pauldron if k == 0 else shade(pauldron, 0.85), dark=0.42, light=1.45, ew=0.35)
    return elbow, hand


def torso_shape(hip, sh, S, chest=6.2, waist=4.3, belly=0.0, lean=0.0):
    """V-shaped torso polygon from hip (centre) to shoulder line (centre)."""
    hx, hy = hip
    sx, sy = sh
    pts = [(hx - waist * S, hy + 0.5 * S), (hx + waist * 0.95 * S + belly * 0.3 * S, hy + 0.5 * S),
           ((hx + sx) / 2 + (waist + 1.0 + belly) * S, (hy + sy) / 2 + 1.5 * S),
           (sx + chest * 0.92 * S, sy + 1.8 * S), (sx + chest * 0.5 * S, sy - 0.9 * S),
           (sx - chest * 0.55 * S, sy - 1.0 * S), (sx - chest * S, sy + 1.6 * S),
           ((hx + sx) / 2 - (waist + 0.6) * S, (hy + sy) / 2 + 1.0 * S)]
    return pts


def belt(c, hip, S, half, col=DLEATHER, buckle=BRASS, y=-1.8):
    hx, hy = hip
    c.shaded_poly([(hx - half * S, hy + (y - 0.9) * S), (hx + half * S, hy + (y - 1.1) * S),
                   (hx + half * S, hy + (y + 0.9) * S), (hx - half * S, hy + (y + 1.1) * S)], col, dark=0.5, ew=0.3)
    c.shaded_poly([(hx + 0.6 * S, hy + (y - 1.0) * S), (hx + 2.4 * S, hy + (y - 1.0) * S),
                   (hx + 2.4 * S, hy + (y + 1.0) * S), (hx + 0.6 * S, hy + (y + 1.0) * S)], buckle, dark=0.45, light=1.4,
                  ew=0.25)


def strap(c, a, b, S, col=DLEATHER, w=1.3):
    c.line([a, b], shade(col, 0.6), (w + 0.5) * S)
    c.line([a, b], col, w * S)


def eyes(c, hc, S, r, col=EYE_GLOW, glow_a=150, two=False, dy=0.0):
    ex, ey = hc[0] + r * 0.55, hc[1] + dy
    glow(c, ex, ey, 2.4 * S, col, glow_a)
    c.ellipse(ex, ey, 0.75 * S, 0.5 * S, mix(col, (255, 255, 255), 0.5))
    if two:
        c.ellipse(ex - 1.6 * S, ey, 0.6 * S, 0.45 * S, mix(col, (255, 255, 255), 0.3))


def face(c, hc, S, r, skin, beard=None, brow=None, stern=True, eye=(40, 28, 24), ear=True, lip=None):
    """A side-on human head on a neck: brow, nose, jaw, a real eye and an ear.
    Helmets, hoods and hair are drawn over it."""
    hx, hy = hc
    brow = brow or shade(skin, 0.34)
    c.shaded_poly([(hx - r * 0.72, hy + r * 0.35), (hx + r * 0.42, hy + r * 0.55), (hx + r * 0.5, hy + r * 1.75),
                   (hx - r * 0.95, hy + r * 1.75)], shade(skin, 0.74), dark=0.5, ew=0.25)
    c.shaded_poly([(hx - r * 0.95, hy - r * 0.35), (hx - r * 0.55, hy - r * 0.98), (hx + r * 0.25, hy - r * 1.05),
                   (hx + r * 0.80, hy - r * 0.62), (hx + r * 0.86, hy - r * 0.18), (hx + r * 1.13, hy + r * 0.26),
                   (hx + r * 0.86, hy + r * 0.38), (hx + r * 0.88, hy + r * 0.72), (hx + r * 0.62, hy + r * 1.02),
                   (hx + r * 0.05, hy + r * 0.96), (hx - r * 0.55, hy + r * 0.42), (hx - r * 0.92, hy + r * 0.15)],
                  skin, dark=0.74, light=1.42, ew=0.35)
    # eye socket, eye, brow
    c.ellipse(hx + r * 0.52, hy - r * 0.10, r * 0.30, r * 0.19, rgba(shade(skin, 0.5), 130))
    c.ellipse(hx + r * 0.56, hy - r * 0.07, r * 0.17, r * 0.10, rgb("#efe6d6"))
    c.ellipse(hx + r * 0.62, hy - r * 0.07, r * 0.085, r * 0.105, eye)
    c.line([(hx + r * 0.26, hy - r * (0.30 if stern else 0.36)), (hx + r * 0.84, hy - r * (0.20 if stern else 0.32))], brow, 0.15 * r)
    c.line([(hx + r * 0.52, hy + r * 0.66), (hx + r * 0.86, hy + r * 0.62)], lip or shade(skin, 0.42), 0.11 * r)
    c.ellipse(hx + r * 0.32, hy + r * 0.38, r * 0.24, r * 0.17, rgba((200, 90, 70), 46))
    if ear:
        c.shaded_ellipse(hx - r * 0.28, hy + r * 0.06, r * 0.19, r * 0.27, shade(skin, 0.92), dark=0.5, ew=0.22)
    if beard:
        c.shaded_poly([(hx - r * 0.34, hy + r * 0.12), (hx + r * 0.10, hy + r * 0.46), (hx + r * 0.62, hy + r * 0.44),
                       (hx + r * 0.94, hy + r * 0.52), (hx + r * 0.92, hy + r * 0.95), (hx + r * 0.52, hy + r * 1.42),
                       (hx - r * 0.02, hy + r * 1.16), (hx - r * 0.44, hy + r * 0.62)], beard, dark=0.45, light=1.25, ew=0.28)
        c.line([(hx + r * 0.52, hy + r * 0.68), (hx + r * 0.84, hy + r * 0.66)], shade(beard, 0.4), 0.10 * r)


def cape(c, top_l, top_r, hip, S, col, sw, length=13.0, ragged=True, trim=None, seed=3):
    """Cloak hanging from the shoulders, behind the body, swaying with sw."""
    fl = sw * 2.6 * S
    bot = hip[1] + length * 0.45 * S
    pts = [top_l, top_r, (hip[0] - 1.0 * S, hip[1] + 2 * S), (hip[0] - 3.5 * S - fl, bot)]
    if ragged:
        for k in range(4):
            t = k / 4
            pts.append((hip[0] - 4.5 * S - fl - t * 4.5 * S, bot + (1.6 if k % 2 else -0.6) * S - t * 1.2 * S))
    pts.append((hip[0] - 9.5 * S - fl, bot - 3.0 * S))
    pts.append((top_l[0] - 3.0 * S, top_l[1] + 5 * S))
    tex_poly(c, pts, "cloth", col, dark=0.42, light=1.1, seed=seed)
    if trim:
        c.line([pts[3], pts[-2]], trim, 0.7 * S)


# ---------------------------------------------------------------- weapons (angle: 0 = up, + = forward)
def _dir(a):
    return math.sin(a), -math.cos(a)


def w_dagger(c, hand, a, S, L=7.0, curved=False):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    g = (hx + dx * 1.3 * S, hy + dy * 1.3 * S)
    c.line([(g[0] + nx * 1.8 * S, g[1] + ny * 1.8 * S), (g[0] - nx * 1.8 * S, g[1] - ny * 1.8 * S)], DIRON, 0.9 * S)
    bend = 1.6 * S if curved else 0.0
    tip = (g[0] + dx * L * S + nx * bend, g[1] + dy * L * S + ny * bend)
    mid = (g[0] + dx * L * 0.5 * S + nx * bend * 0.5, g[1] + dy * L * 0.5 * S + ny * bend * 0.5)
    c.shaded_poly([(g[0] + nx * 1.0 * S, g[1] + ny * 1.0 * S), (mid[0] + nx * 1.1 * S, mid[1] + ny * 1.1 * S), tip,
                   (mid[0] - nx * 0.5 * S, mid[1] - ny * 0.5 * S), (g[0] - nx * 0.8 * S, g[1] - ny * 0.8 * S)],
                  rgb("#c4cad0"), dark=0.45, light=1.4, ew=0.3)
    c.line([(hx - dx * 1.8 * S, hy - dy * 1.8 * S), (hx, hy)], DLEATHER, 1.2 * S)


def w_spear(c, hand, a, S, back=8.0, front=17.0):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    a0 = (hx - dx * back * S, hy - dy * back * S)
    b = (hx + dx * front * S, hy + dy * front * S)
    c.line([a0, b], shade(WOOD, 0.6), 1.9 * S)
    c.line([a0, b], WOOD, 1.3 * S)
    tip = (b[0] + dx * 6 * S, b[1] + dy * 6 * S)
    c.shaded_poly([(b[0] + nx * 1.7 * S, b[1] + ny * 1.7 * S), (b[0] + dx * 2.2 * S + nx * 1.4 * S, b[1] + dy * 2.2 * S + ny * 1.4 * S),
                   tip, (b[0] + dx * 2.2 * S - nx * 1.4 * S, b[1] + dy * 2.2 * S - ny * 1.4 * S),
                   (b[0] - nx * 1.7 * S, b[1] - ny * 1.7 * S)], rgb("#b9c0c7"), dark=0.4, light=1.45, ew=0.3)
    c.line([(b[0] - dx * 1.2 * S, b[1] - dy * 1.2 * S), (b[0] + dx * 0.4 * S, b[1] + dy * 0.4 * S)], rgb("#8a2c22"), 2.0 * S)


def w_club(c, hand, a, S, L=15.0):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    b = (hx + dx * L * S, hy + dy * L * S)
    c.shaded_poly([(hx - dx * 2 * S + nx * 1.2 * S, hy - dy * 2 * S + ny * 1.2 * S),
                   (b[0] + nx * 3.4 * S, b[1] + ny * 3.4 * S), (b[0] + dx * 2.2 * S + nx * 1.5 * S, b[1] + dy * 2.2 * S + ny * 1.5 * S),
                   (b[0] + dx * 2.2 * S - nx * 1.5 * S, b[1] + dy * 2.2 * S - ny * 1.5 * S),
                   (b[0] - nx * 3.2 * S, b[1] - ny * 3.2 * S),
                   (hx - dx * 2 * S - nx * 1.2 * S, hy - dy * 2 * S - ny * 1.2 * S)], rgb("#5c4330"), dark=0.45, light=1.2)
    # iron spikes driven through the head of the club
    for k, side in ((0.62, 1), (0.78, -1), (0.9, 1), (0.72, 1), (0.95, -1)):
        base = (hx + dx * L * S * k + nx * side * 2.4 * S * k, hy + dy * L * S * k + ny * side * 2.4 * S * k)
        tipp = (base[0] + nx * side * 2.0 * S + dx * 0.6 * S, base[1] + ny * side * 2.0 * S + dy * 0.6 * S)
        c.shaded_poly([(base[0] - dx * 0.7 * S, base[1] - dy * 0.7 * S), tipp, (base[0] + dx * 0.7 * S, base[1] + dy * 0.7 * S)],
                      rgb("#a3a8ad"), dark=0.4, light=1.4, ew=0.2)
    # iron band
    m = (hx + dx * L * 0.5 * S, hy + dy * L * 0.5 * S)
    c.line([(m[0] + nx * 2.3 * S, m[1] + ny * 2.3 * S), (m[0] - nx * 2.3 * S, m[1] - ny * 2.3 * S)], DIRON, 1.1 * S)


def w_greataxe(c, hand, a, S):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    a0 = (hx - dx * 6 * S, hy - dy * 6 * S)
    b = (hx + dx * 19 * S, hy + dy * 19 * S)
    c.line([a0, b], rgb("#221a16"), 2.0 * S)
    c.line([a0, b], rgb("#3d2e24"), 1.4 * S)
    for k in (0.15, 0.3):
        p = (hx + dx * 19 * S * k, hy + dy * 19 * S * k)
        c.line([(p[0] + nx * 1.0 * S, p[1] + ny * 1.0 * S), (p[0] - nx * 1.0 * S, p[1] - ny * 1.0 * S)], DLEATHER, 0.9 * S)
    hb = (b[0] - dx * 4 * S, b[1] - dy * 4 * S)
    # crescent blade forward, hooked beard behind
    blade = [(b[0] + dx * 1.5 * S, b[1] + dy * 1.5 * S), (b[0] + nx * 3.0 * S + dx * 4.5 * S, b[1] + ny * 3.0 * S + dy * 4.5 * S),
             (b[0] + nx * 7.0 * S + dx * 3.0 * S, b[1] + ny * 7.0 * S + dy * 3.0 * S),
             (hb[0] + nx * 8.0 * S - dx * 2.5 * S, hb[1] + ny * 8.0 * S - dy * 2.5 * S),
             (hb[0] + nx * 5.0 * S - dx * 5.5 * S, hb[1] + ny * 5.0 * S - dy * 5.5 * S),
             (hb[0] - dx * 2.5 * S, hb[1] - dy * 2.5 * S)]
    c.shaded_poly(blade, rgb("#6e747d"), dark=0.38, light=1.35, ew=0.45)
    edge = [blade[1], blade[2], blade[3], blade[4]]
    c.line(edge, rgb("#d6dbe0"), 0.7 * S)
    c.shaded_poly([(hb[0] - dx * 1.0 * S, hb[1] - dy * 1.0 * S), (hb[0] - nx * 3.5 * S - dx * 2.5 * S, hb[1] - ny * 3.5 * S - dy * 2.5 * S),
                   (hb[0] - nx * 3.0 * S + dx * 2.0 * S, hb[1] - ny * 3.0 * S + dy * 2.0 * S),
                   (b[0], b[1])], rgb("#5d636b"), dark=0.4, light=1.3, ew=0.35)
    c.ellipse(b[0] - dx * 1.5 * S, b[1] - dy * 1.5 * S, 0.9 * S, 0.9 * S, BRASS)


def w_staff(c, hand, a, S):
    dx, dy = _dir(a)
    nx, ny = -dy, dx
    hx, hy = hand
    a0 = (hx - dx * 9 * S, hy - dy * 9 * S)
    b = (hx + dx * 13 * S, hy + dy * 13 * S)
    pts = [a0, (hx + nx * 0.4 * S, hy + ny * 0.4 * S), (b[0] - nx * 0.5 * S, b[1] - ny * 0.5 * S)]
    c.line(pts, shade(WOOD, 0.55), 1.8 * S)
    c.line(pts, rgb("#4a3626"), 1.2 * S)
    # forked top holding a skull and a green ember
    for side in (-1, 1):
        c.line([b, (b[0] + dx * 3.5 * S + nx * side * 2.4 * S, b[1] + dy * 3.5 * S + ny * side * 2.4 * S)], rgb("#4a3626"), 0.9 * S)
    sk = (b[0] + dx * 1.2 * S, b[1] + dy * 1.2 * S)
    c.shaded_ellipse(sk[0], sk[1], 1.9 * S, 1.7 * S, BONE, dark=0.5, ew=0.3)
    c.ellipse(sk[0] + 0.6 * S, sk[1] - 0.1 * S, 0.45 * S, 0.45 * S, rgb("#1a1410"))
    c.ellipse(sk[0] - 0.5 * S, sk[1] - 0.1 * S, 0.45 * S, 0.45 * S, rgb("#1a1410"))
    orb = (b[0] + dx * 4.0 * S, b[1] + dy * 4.0 * S)
    glow(c, orb[0], orb[1], 4.5 * S, (120, 230, 110), 170)
    c.shaded_ellipse(orb[0], orb[1], 1.2 * S, 1.2 * S, rgb("#9cf08a"), edge=False, dark=0.7, light=1.4)
    # hanging charms
    for k, ln in ((0.25, 3.0), (0.4, 4.2)):
        p = (b[0] - dx * 2 * S * k * 4, b[1] - dy * 2 * S * k * 4)
        e = (p[0] + 0.2 * S, p[1] + ln * S)
        c.line([p, e], rgb("#3d2e22"), 0.35 * S)
        c.shaded_ellipse(e[0], e[1], 0.7 * S, 0.9 * S, BONE if k < 0.3 else rgb("#8a2c22"), edge=False)


def tower_shield(c, center, S, col, emblem, boss_col=IRON):
    cx, cy = center
    w, h = 5.4 * S, 10.5 * S
    pts = [(cx - w, cy - h * 0.5), (cx + w * 0.8, cy - h * 0.55), (cx + w, cy - h * 0.1), (cx + w * 0.85, cy + h * 0.38),
           (cx - w * 0.2, cy + h * 0.55), (cx - w * 0.95, cy + h * 0.35)]
    tex_poly(c, pts, "plank", col, dark=0.42, light=1.1, seed=7)
    # iron rim, studs, central boss and a painted fang emblem
    c.line(pts + [pts[0]], DIRON, 1.0 * S)
    for k in range(6):
        p = pts[k]
        q = (p[0] * 0.86 + cx * 0.14, p[1] * 0.86 + cy * 0.14)
        c.ellipse(q[0], q[1], 0.5 * S, 0.5 * S, rgb("#b3b7bb"))
    for side in (-1, 1):
        c.shaded_poly([(cx + 0.3 * S, cy - 0.5 * S), (cx + side * 0.2 * S + 1.8 * S, cy + side * 3.8 * S - 1.0 * S),
                       (cx + side * 0.4 * S + 0.4 * S, cy + side * 1.0 * S)], emblem, edge=False)
    c.shaded_ellipse(cx + 0.4 * S, cy - 0.3 * S, 1.8 * S, 1.9 * S, boss_col, dark=0.35, light=1.5, ew=0.3)


# ---------------------------------------------------------------- humanoid rig
def rig(S, P, hunch=0.0, hip_h=15.0, torso_h=14.0):
    """Joint positions for a pose (body leaning about the hip)."""
    hip = (0.0, -(hip_h + 1.4) * S - P["bob"] * S)
    lean = P["lean"] + hunch
    sh = rot((hip[0], hip[1] - torso_h * S), hip, lean)
    neck = rot((hip[0] + 0.6 * S, hip[1] - (torso_h + 2.2) * S), hip, lean)
    return hip, sh, neck, lean


def humanoid_canvas(S, w=62, h=66, ax=0.45, ay=0.86):
    # roomy on every side (raised axes, levelled pikes); the atlas crops it
    foot = h * (1.0 - ay) + 4.0
    w, h = w + 44.0, h + 26.0
    ax, ay = (w * 0.40) / w, 1.0 - foot / h
    W_, H_ = w * S, h * S
    c = Canvas(W_, H_, (W_ * ax, H_ * ay), out_scale=2 * UK, ss=4)
    c.soft = True
    return c, (W_ * ax * 2 * UK, H_ * ay * 2 * UK)


# ---- bandit: hooded cutthroat with a scarf mask and two knives
def draw_bandit(frame):
    S = 1.0
    P = pose(frame)
    c, anchor = humanoid_canvas(S)
    hip, sh, neck, lean = rig(S, P, torso_h=13.0)
    tunic = rgb("#6b4f36")
    jerk = rgb("#4a3424")
    red = rgb("#9a2a22")
    hood = rgb("#3e3a34")
    trou = rgb("#4b4038")
    # back arm (knife held low, or slashing)
    bsh = rot((sh[0] - 2.5 * S, sh[1] + 1.2 * S), sh, 0)
    ua, fa, wa = key(P, (2.5, 2.9, -0.5), (1.2, 1.6, 1.7), (2.2, 2.7, -0.8),
                     (0.3 - P["arms"] * 0.8, 0.8 - P["arms"] * 0.6, 1.2))
    _, hand = arm(c, bsh, ua, fa, S, shade(jerk, 0.7), shade(tunic, 0.7), shade(SKIN, 0.7), bracer=shade(LEATHER, 0.6))
    w_dagger(c, hand, wa, S, curved=True)
    # ragged scarf tail behind
    cape(c, (neck[0] - 1.5 * S, neck[1] + 1.5 * S), (neck[0] + 1.0 * S, neck[1] + 1.5 * S), (hip[0] + 2 * S, hip[1] - 4 * S),
         S, red, P["arms"], length=7.0, seed=4)
    leg(c, (hip[0] - 1.2 * S, hip[1]), -P["legs"], S, shade(trou, 0.72), shade(trou, 0.72), shade(DLEATHER, 0.75),
        cuff=shade(LEATHER, 0.7))
    leg(c, (hip[0] + 1.0 * S, hip[1]), P["legs"], S, trou, trou, DLEATHER, cuff=LEATHER)
    # torso: tunic under a studded leather jerkin, crossed bandolier
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 13.0 * S), S, chest=5.8, waist=4.2)]
    tex_poly(c, pts, "cloth", jerk, dark=0.45, light=1.15, seed=2)
    skirt = [(hip[0] - 4.6 * S, hip[1] - 2.0 * S), (hip[0] + 4.4 * S, hip[1] - 2.0 * S), (hip[0] + 5.2 * S, hip[1] + 4.5 * S),
             (hip[0] + 1.5 * S, hip[1] + 3.5 * S), (hip[0] - 1.0 * S, hip[1] + 5.0 * S), (hip[0] - 5.2 * S, hip[1] + 4.0 * S)]
    tex_poly(c, skirt, "cloth", tunic, dark=0.45, seed=6)
    for k in range(4):
        p = rot((hip[0] - 2.0 * S + k * 1.6 * S, hip[1] - 8.0 * S + (k % 2) * 2.5 * S), hip, lean)
        c.ellipse(p[0], p[1], 0.45 * S, 0.45 * S, rgb("#a59a85"))
    strap(c, rot((hip[0] - 4.0 * S, hip[1] - 12.5 * S), hip, lean), rot((hip[0] + 3.8 * S, hip[1] - 1.5 * S), hip, lean), S)
    belt(c, hip, S, 4.6)
    # pouch on the belt
    c.shaded_poly([(hip[0] - 4.2 * S, hip[1] - 1.2 * S), (hip[0] - 1.8 * S, hip[1] - 1.2 * S), (hip[0] - 1.9 * S, hip[1] + 1.8 * S),
                   (hip[0] - 4.0 * S, hip[1] + 1.9 * S)], LEATHER, dark=0.5, ew=0.3)
    # head: deep hood, scarf mask, glinting eyes
    hc = rot((hip[0] + 1.3 * S, hip[1] - 17.2 * S), hip, lean + (-0.25 if P["hurt"] else 0.0))
    hx, hy = hc
    r = 3.7 * S
    c.shaded_poly([(hx - r * 1.25, hy + r * 1.1), (hx - r * 1.35, hy - r * 0.3), (hx - r * 0.7, hy - r * 1.25),
                   (hx + r * 0.5, hy - r * 1.3), (hx + r * 1.15, hy - r * 0.4), (hx + r * 1.2, hy + r * 0.9),
                   (hx + r * 0.2, hy + r * 1.4)], hood, dark=0.42, light=1.2)
    c.shaded_ellipse(hx + r * 0.45, hy + r * 0.1, r * 0.62, r * 0.78, rgb("#17130f"), edge=False)
    c.shaded_poly([(hx - r * 0.1, hy + r * 0.25), (hx + r * 1.15, hy + r * 0.15), (hx + r * 1.0, hy + r * 1.0),
                   (hx - r * 0.2, hy + r * 1.25)], red, dark=0.45, ew=0.3)
    eyes(c, (hx, hy - r * 0.2), S, r, col=(240, 215, 160), glow_a=90)
    # front arm
    fsh = rot((sh[0] + 1.8 * S, sh[1] + 1.0 * S), sh, 0)
    ua, fa, wa = key(P, (2.0, 2.6, -1.0), (1.4, 1.75, 1.9), (2.6, 3.0, -0.3),
                     (0.35 + P["arms"] * 0.8, 1.0 + P["arms"] * 0.6, 1.3))
    _, hand = arm(c, fsh, ua, fa, S, jerk, tunic, SKIN, bracer=LEATHER)
    w_dagger(c, hand, wa, S)
    return c.result(), anchor


# ---- shield: mercenary spearman behind a tower shield
def draw_shield(frame):
    S = 1.06
    P = pose(frame)
    P["lean"] *= 0.6
    c, anchor = humanoid_canvas(S, w=66)
    hip, sh, neck, lean = rig(S, P, torso_h=13.5)
    mail = rgb("#8e959c")
    sur = rgb("#7e2219")
    trou = rgb("#3d342e")
    # spear arm behind the shield
    bsh = (sh[0] - 1.5 * S, sh[1] + 1.0 * S)
    ua, fa, wa = key(P, (2.3, 2.6, 1.45), (1.7, 1.65, 1.5), (2.0, 2.4, 0.6),
                     (0.5 - P["arms"] * 0.3, 1.9, 0.25))
    if P["atk"] == 0:
        bsh = (bsh[0] - 2.5 * S, bsh[1])
    elif P["atk"] >= 1:
        bsh = (bsh[0] + 2.5 * S, bsh[1])
    _, hand = arm(c, bsh, ua, fa, S, shade(mail, 0.7), shade(mail, 0.7), shade(DLEATHER, 0.8))
    w_spear(c, hand, wa, S)
    leg(c, (hip[0] - 1.2 * S, hip[1]), -P["legs"] * 0.8, S, shade(trou, 0.72), shade(DIRON, 0.8), shade(DLEATHER, 0.75),
        knee_cap=shade(IRON, 0.75))
    leg(c, (hip[0] + 1.0 * S, hip[1]), P["legs"] * 0.8, S, trou, DIRON, DLEATHER, knee_cap=IRON)
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 13.5 * S), S, chest=6.4, waist=4.6)]
    tex_poly(c, pts, "mail", mail, dark=0.45, light=1.25)
    tab = [rot(p, hip, lean) for p in [(hip[0] - 2.2 * S, hip[1] - 12.0 * S), (hip[0] + 3.4 * S, hip[1] - 12.0 * S),
                                         (hip[0] + 3.6 * S, hip[1] + 5.5 * S), (hip[0] - 2.6 * S, hip[1] + 5.5 * S)]]
    tex_poly(c, tab, "cloth", sur, dark=0.45, seed=5)
    belt(c, hip, S, 4.8)
    # head: conical helm with nasal and mail aventail
    hc = rot((hip[0] + 1.0 * S, hip[1] - 17.6 * S), hip, lean + (-0.25 if P["hurt"] else 0.0))
    hx, hy = hc
    r = 3.6 * S
    tex_poly(c, [(hx - r * 1.2, hy - r * 0.2), (hx + r * 0.2, hy - r * 0.3), (hx + r * 0.4, hy + r * 1.4),
                 (hx - r * 1.3, hy + r * 1.5)], "mail", mail, dark=0.45)
    face(c, (hx + r * 0.05, hy + r * 0.05), S, r * 0.98, SKIN, beard=rgb("#3a2a20"), ear=False)
    c.shaded_poly([(hx - r * 1.1, hy - r * 0.15), (hx + r * 1.15, hy - r * 0.15), (hx + r * 0.75, hy - r * 1.1),
                   (hx + r * 0.05, hy - r * 2.0), (hx - r * 0.7, hy - r * 1.1)], IRON, dark=0.38, light=1.45)
    c.line([(hx - r * 1.1, hy - r * 0.2), (hx + r * 1.15, hy - r * 0.2)], BRASS, 0.7 * S)
    c.line([(hx + r * 0.85, hy - r * 0.2), (hx + r * 0.85, hy + r * 0.6)], DIRON, 0.9 * S)
    # shield arm: big tower shield carried in front
    fsh = (sh[0] + 1.5 * S, sh[1] + 1.2 * S)
    sx = 6.5 * S + (2.5 * S if P["atk"] >= 1 else 0) + (-1.5 * S if P["hurt"] else 0)
    arm(c, fsh, 0.9, 1.6, S, mail, mail, DLEATHER, L=4.5)
    tower_shield(c, (fsh[0] + sx, fsh[1] + 7.5 * S), S, rgb("#7a2a20"), rgb("#2a2420"))
    return c.result(), anchor


# ---- shaman: hunched bone-witch with an antlered skull and a glowing staff
def draw_shaman(frame):
    S = 1.0
    P = pose(frame)
    c, anchor = humanoid_canvas(S, w=64, h=72, ay=0.88)
    hip, sh, neck, lean = rig(S, P, hunch=0.16, torso_h=12.5)
    robe = rgb("#3f4a2c")
    fur = rgb("#5b4936")
    skin = rgb("#8f9a6a")
    sw = P["arms"]
    cape(c, (sh[0] - 5 * S, sh[1]), (sh[0] + 2 * S, sh[1] - 0.5 * S), hip, S, rgb("#4a3a2a"), sw, length=17, seed=11)
    # back arm: open claw, casting
    bsh = (sh[0] - 2.0 * S, sh[1] + 1.0 * S)
    if P["atk"] >= 0 or P["hurt"]:
        ua, fa = (2.6, 3.0) if P["atk"] == 0 or P["hurt"] else (1.6, 1.5)
    else:
        ua, fa = 0.4 - sw * 0.5, 1.0
    _, hand = arm(c, bsh, ua, fa, S, shade(robe, 0.65), shade(skin, 0.7), shade(skin, 0.7), w=3.2)
    for k in (-0.5, 0.0, 0.5):
        c.line([hand, at(hand, fa + k, 2.0 * S)], shade(BONE, 0.7), 0.5 * S)
    if P["atk"] >= 1:
        glow(c, hand[0] + 2 * S, hand[1], 5 * S, (120, 230, 110), 200)
    leg(c, (hip[0] - 1.0 * S, hip[1]), -P["legs"] * 0.7, S, shade(robe, 0.6), shade(skin, 0.6), shade(DLEATHER, 0.7),
        w=3.6, cuff=shade(fur, 0.7))
    leg(c, (hip[0] + 1.0 * S, hip[1]), P["legs"] * 0.7, S, shade(robe, 0.85), skin, DLEATHER, w=3.6, cuff=fur)
    # long ragged robe
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 12.5 * S), S, chest=5.6, waist=4.6)]
    tex_poly(c, pts, "cloth", robe, dark=0.42, seed=3)
    skirt = [(hip[0] - 5.2 * S, hip[1] - 2.0 * S), (hip[0] + 5.0 * S, hip[1] - 2.0 * S), (hip[0] + 6.4 * S, hip[1] + 9.0 * S)]
    for k in range(5):
        t = k / 4
        skirt.append((hip[0] + 6.0 * S - t * 12.5 * S, hip[1] + (9.0 + (1.8 if k % 2 else 0.0)) * S - float(P["legs"]) * 2 * S * (t - 0.5)))
    tex_poly(c, skirt, "cloth", shade(robe, 0.9), dark=0.42, seed=8)
    belt(c, hip, S, 5.0, col=rgb("#3b2c1e"), buckle=BONE)
    # bone necklace and fur mantle
    c.shaded_ellipse(sh[0], sh[1] + 0.8 * S, 6.4 * S, 2.6 * S, fur, dark=0.45)
    for k in range(5):
        p = (sh[0] - 3.0 * S + k * 1.5 * S, sh[1] + 3.0 * S + abs(k - 2) * -0.4 * S)
        c.shaded_poly([(p[0] - 0.4 * S, p[1]), (p[0] + 0.4 * S, p[1]), (p[0], p[1] + 1.8 * S)], BONE, edge=False)
    # head: skull mask with antlers, green glowing eyes
    hc = rot((hip[0] + 2.0 * S, hip[1] - 16.4 * S), hip, lean + (-0.3 if P["hurt"] else 0.0))
    hx, hy = hc
    r = 3.5 * S
    c.shaded_ellipse(hx - r * 0.2, hy + r * 0.2, r * 1.2, r * 1.15, rgb("#2b241c"), dark=0.6)
    for sx in (-1, 1):
        b = (hx + sx * r * 0.45, hy - r * 0.8)
        p1 = (b[0] + sx * r * 0.7 - r * 0.3, b[1] - r * 1.5)
        p2 = (b[0] + sx * r * 1.7 - r * 0.5, b[1] - r * 2.5)
        c.line([b, p1, p2], shade(BONE, 0.45), 1.3 * S)
        c.line([b, p1, p2], BONE, 0.8 * S)
        c.line([p1, (p1[0] - sx * r * 0.2 + r * 0.6, p1[1] - r * 1.1)], BONE, 0.7 * S)
        c.line([(b[0] * 0.5 + p1[0] * 0.5, b[1] * 0.5 + p1[1] * 0.5),
                (b[0] * 0.5 + p1[0] * 0.5 + sx * r * 0.8, b[1] * 0.5 + p1[1] * 0.5 - r * 0.4)], BONE, 0.6 * S)
    c.shaded_poly([(hx - r * 0.6, hy - r * 0.9), (hx + r * 0.6, hy - r * 1.0), (hx + r * 1.4, hy - r * 0.1),
                   (hx + r * 1.2, hy + r * 0.7), (hx + r * 0.3, hy + r * 1.0), (hx - r * 0.7, hy + r * 0.4)], BONE,
                  dark=0.45, light=1.25)
    c.line([(hx + r * 0.4, hy + r * 0.75), (hx + r * 1.1, hy + r * 0.55)], rgb("#4a3c2c"), 0.4 * S)
    eyes(c, (hx + r * 0.15, hy - r * 0.2), S, r, col=(130, 240, 110), glow_a=200)
    # staff arm in front
    fsh = (sh[0] + 1.6 * S, sh[1] + 1.0 * S)
    ua, fa, wa = key(P, (2.3, 2.7, 0.0), (1.6, 1.8, 1.0), (2.4, 2.8, -0.4),
                     (0.6 + sw * 0.3, 1.3, 0.12 + sw * 0.1))
    _, hand = arm(c, fsh, ua, fa, S, robe, skin, skin, w=3.2, bracer=fur)
    w_staff(c, hand, wa, S)
    return c.result(), anchor


# ---- ogre: hulking brute with a spiked club
def draw_ogre(frame):
    S = 1.5
    P = pose(frame)
    P["lean"] = P["lean"] * 0.6
    c, anchor = humanoid_canvas(S, w=70, h=66)
    hip, sh, neck, lean = rig(S, P, hunch=0.22, hip_h=13.0, torso_h=14.0)
    skin = rgb("#7f8f4c")
    dskin = shade(skin, 0.75)
    hide = rgb("#6b4a2e")
    # back arm (club in two-handed swing uses the front arm; back arm braces)
    bsh = (sh[0] - 3.0 * S, sh[1] + 1.5 * S)
    ua, fa = key(P, (2.7, 2.9), (1.3, 1.1), (2.0, 2.5),
                 (0.2 - P["arms"] * 0.6, 0.45 - P["arms"] * 0.4))
    arm(c, bsh, ua, fa, S, dskin, dskin, dskin, L=7.0, w=5.6, bracer=shade(hide, 0.65))
    leg(c, (hip[0] - 2.2 * S, hip[1]), -P["legs"] * 0.7, S, dskin, dskin, shade(hide, 0.7), L=6.8, w=6.2, big=True)
    leg(c, (hip[0] + 1.8 * S, hip[1]), P["legs"] * 0.7, S, skin, skin, hide, L=6.8, w=6.2, big=True)
    # barrel body with belly
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 14.0 * S), S, chest=9.0, waist=6.4, belly=2.4)]
    c.shaded_poly(pts, skin, dark=0.48, light=1.15)
    belly = rot((hip[0] + 2.5 * S, hip[1] - 5.0 * S), hip, lean)
    c.shaded_ellipse(belly[0], belly[1], 5.0 * S, 4.6 * S, shade(skin, 1.05), edge=False, dark=0.6, light=1.2)
    for k in range(3):  # chest scars
        p = rot((hip[0] - 1.0 * S + k * 1.5 * S, hip[1] - 11.0 * S), hip, lean)
        c.line([p, (p[0] + 1.6 * S, p[1] + 2.2 * S)], shade(skin, 0.55), 0.45 * S)
    # hide loincloth with a skull and crossing strap
    skirt = [(hip[0] - 6.0 * S, hip[1] - 2.2 * S), (hip[0] + 6.2 * S, hip[1] - 2.2 * S), (hip[0] + 6.5 * S, hip[1] + 4.0 * S),
             (hip[0] + 2.5 * S, hip[1] + 5.5 * S), (hip[0] - 1.5 * S, hip[1] + 4.0 * S), (hip[0] - 6.4 * S, hip[1] + 5.0 * S)]
    tex_poly(c, skirt, "cloth", hide, dark=0.45, seed=13)
    strap(c, rot((hip[0] - 6.5 * S, hip[1] - 12.0 * S), hip, lean), rot((hip[0] + 6.0 * S, hip[1] - 2.5 * S), hip, lean), S, w=1.8)
    belt(c, hip, S, 6.3, buckle=BONE, y=-2.2)
    sk = (hip[0] + 1.4 * S, hip[1] - 2.2 * S)
    c.shaded_ellipse(sk[0], sk[1], 1.5 * S, 1.4 * S, BONE, dark=0.5, ew=0.3)
    c.ellipse(sk[0] + 0.5 * S, sk[1], 0.35 * S, 0.35 * S, rgb("#201812"))
    # small head sunk between the shoulders: heavy brow, tusks, angry eye
    hx, hy = sh[0] + 3.2 * S, sh[1] - 1.6 * S
    if P["hurt"]:
        hx, hy = hx - 1.5 * S, hy - 0.8 * S
    r = 3.4 * S
    # trapezius hump behind the head
    c.shaded_ellipse(sh[0] - 1.0 * S, sh[1] + 0.5 * S, 7.0 * S, 3.4 * S, skin, dark=0.5, light=1.15)
    c.shaded_poly([(hx - r * 1.0, hy - r * 0.6), (hx + r * 0.3, hy - r * 1.05), (hx + r * 1.15, hy - r * 0.5),
                   (hx + r * 1.35, hy + r * 0.5), (hx + r * 0.9, hy + r * 1.15), (hx - r * 0.5, hy + r * 1.1),
                   (hx - r * 1.1, hy + r * 0.3)], skin, dark=0.5, light=1.2)
    c.shaded_poly([(hx - r * 0.2, hy - r * 0.55), (hx + r * 1.3, hy - r * 0.45), (hx + r * 1.25, hy - r * 0.1),
                   (hx - r * 0.1, hy - r * 0.15)], dskin, edge=False)
    eyes(c, (hx + r * 0.25, hy - r * 0.05), S, r, col=(255, 150, 60), glow_a=140)
    c.shaded_poly([(hx + r * 0.3, hy + r * 0.55), (hx + r * 1.3, hy + r * 0.45), (hx + r * 1.1, hy + r * 0.95),
                   (hx + r * 0.3, hy + r * 1.0)], rgb("#3a2a20"), edge=False)
    for tx in (0.55, 1.05):
        c.shaded_poly([(hx + r * tx - 0.4 * S, hy + r * 0.75), (hx + r * tx + 0.4 * S, hy + r * 0.75),
                       (hx + r * tx + 0.1 * S, hy - r * 0.05)], rgb("#efe5c8"), dark=0.6, ew=0.25)
    c.shaded_ellipse(hx - r * 0.75, hy + r * 0.0, r * 0.3, r * 0.42, dskin, edge=False)  # ear
    # front arm with the spiked club
    fsh = (sh[0] + 2.5 * S, sh[1] + 1.5 * S)
    ua, fa, wa = key(P, (2.8, 3.0, -0.4), (1.5, 1.4, 2.2), (2.2, 2.7, -0.2),
                     (0.25 + P["arms"] * 0.5, 0.55 + P["arms"] * 0.4, 2.35 + P["arms"] * 0.2))
    _, hand = arm(c, fsh, ua, fa, S, skin, skin, skin, L=7.0, w=5.8, bracer=hide)
    w_club(c, hand, wa, S)
    return c.result(), anchor


# ---- warlord (boss): black-plated giant, spiked pauldrons, horned helm, greataxe
def draw_warlord(frame):
    S = 1.9
    P = pose(frame)
    P["lean"] *= 0.7
    c, anchor = humanoid_canvas(S, w=70, h=74, ay=0.88)
    hip, sh, neck, lean = rig(S, P, hip_h=15.0, torso_h=14.0)
    plate = rgb("#3e424d")
    lplate = rgb("#555b68")
    red = rgb("#8c1d16")
    cape(c, (sh[0] - 6 * S, sh[1] + 0.5 * S), (sh[0] + 3 * S, sh[1] - 0.5 * S), hip, S, red, P["arms"], length=18,
         trim=BRASS, seed=17)
    # back arm: grips the haft lower down
    bsh = (sh[0] - 3.0 * S, sh[1] + 1.2 * S)
    ua, fa = key(P, (2.9, 2.7), (1.5, 1.6), (2.1, 2.5),
                 (0.6 - P["arms"] * 0.3, 1.5))
    arm(c, bsh, ua, fa, S, shade(plate, 0.7), shade(plate, 0.7), shade(plate, 0.6), w=4.4,
        pauldron=shade(plate, 0.7))
    leg(c, (hip[0] - 1.6 * S, hip[1]), -P["legs"] * 0.7, S, shade(plate, 0.7), shade(plate, 0.7), shade(plate, 0.6),
        w=4.8, knee_cap=shade(lplate, 0.7), big=True)
    leg(c, (hip[0] + 1.4 * S, hip[1]), P["legs"] * 0.7, S, plate, plate, shade(plate, 0.85), w=4.8, knee_cap=lplate,
        big=True)
    pts = [rot(p, hip, lean) for p in torso_shape(hip, (hip[0], hip[1] - 14 * S), S, chest=7.2, waist=5.0)]
    c.shaded_poly(pts, plate, dark=0.38, light=1.45)
    # breastplate ridge, rivets and a red tabard
    top = rot((hip[0] + 0.8 * S, hip[1] - 13.5 * S), hip, lean)
    low = rot((hip[0] + 0.6 * S, hip[1] - 2.0 * S), hip, lean)
    c.line([top, low], shade(lplate, 1.4), 0.6 * S)
    for k in range(3):
        p = rot((hip[0] - 3.5 * S + k * 3.6 * S, hip[1] - 4.0 * S), hip, lean)
        c.ellipse(p[0], p[1], 0.45 * S, 0.45 * S, BRASS)
    tab = [(hip[0] - 2.2 * S, hip[1] - 2.5 * S), (hip[0] + 3.2 * S, hip[1] - 2.5 * S), (hip[0] + 3.0 * S, hip[1] + 7.0 * S),
           (hip[0] + 0.5 * S, hip[1] + 8.0 * S), (hip[0] - 2.0 * S, hip[1] + 7.0 * S)]
    tex_poly(c, tab, "cloth", red, dark=0.42, seed=19)
    for side in (-1, 1):  # tassets
        x0 = hip[0] + side * 3.8 * S
        c.shaded_poly([(x0 - 2.2 * S, hip[1] - 2.2 * S), (x0 + 2.2 * S, hip[1] - 2.2 * S), (x0 + 2.0 * S, hip[1] + 3.5 * S),
                       (x0 - 2.0 * S, hip[1] + 3.5 * S)], lplate if side > 0 else plate, dark=0.38, light=1.4, ew=0.4)
    belt(c, hip, S, 5.4, buckle=BRASS, y=-2.4)
    # horned great helm with a burning eye slit
    hc = rot((hip[0] + 1.3 * S, hip[1] - 18.0 * S), hip, lean + (-0.2 if P["hurt"] else 0.0))
    hx, hy = hc
    r = 3.6 * S
    for sx in (-1, 1):
        b = (hx + sx * r * 0.85, hy - r * 0.7)
        c.shaded_poly([b, (b[0] + sx * r * 1.3, b[1] - r * 0.2), (b[0] + sx * r * 2.0, b[1] - r * 1.4),
                       (b[0] + sx * r * 1.7, b[1] - r * 2.2), (b[0] + sx * r * 1.4, b[1] - r * 1.3),
                       (b[0] + sx * r * 0.4, b[1] - r * 0.7)], rgb("#cfc3a2") if sx > 0 else shade(rgb("#cfc3a2"), 0.75),
                      dark=0.45, light=1.2, ew=0.35)
    c.shaded_poly([(hx - r * 1.1, hy + r * 1.0), (hx + r * 1.15, hy + r * 1.0), (hx + r * 1.2, hy - r * 0.6),
                   (hx + r * 0.7, hy - r * 1.25), (hx - r * 0.6, hy - r * 1.3), (hx - r * 1.15, hy - r * 0.7)],
                  plate, dark=0.35, light=1.5)
    c.line([(hx + r * 0.6, hy - r * 1.25), (hx + r * 0.6, hy + r * 1.0)], shade(lplate, 1.3), 0.4 * S)
    c.shaded_poly([(hx + r * 0.05, hy - r * 0.35), (hx + r * 1.2, hy - r * 0.35), (hx + r * 1.2, hy + r * 0.05),
                   (hx + r * 0.05, hy + r * 0.05)], rgb("#120d0c"), edge=False)
    glow(c, hx + r * 0.75, hy - r * 0.15, 3.2 * S, (255, 90, 40), 210)
    c.line([(hx + r * 0.35, hy - r * 0.15), (hx + r * 1.0, hy - r * 0.15)], rgb("#ffb070"), 0.35 * S)
    for k in range(3):  # breathing holes
        c.ellipse(hx + r * 0.75, hy + r * (0.35 + k * 0.2), 0.2 * S, 0.2 * S, rgb("#120d0c"))
    # front arm with greataxe and a spiked pauldron
    fsh = (sh[0] + 2.2 * S, sh[1] + 1.4 * S)
    ua, fa, wa = key(P, (2.9, 3.0, -0.6), (1.4, 1.3, 2.25), (2.3, 2.6, -0.3),
                     (0.5 + P["arms"] * 0.3, 1.3, 0.75))
    _, hand = arm(c, fsh, ua, fa, S, plate, plate, shade(plate, 0.8), w=4.6, bracer=lplate)
    w_greataxe(c, hand, wa, S)
    ps = (fsh[0] - 0.5 * S, fsh[1] - 0.6 * S)
    c.shaded_poly([(ps[0] - 3.8 * S, ps[1] + 1.0 * S), (ps[0] - 3.2 * S, ps[1] - 2.6 * S), (ps[0] + 0.6 * S, ps[1] - 3.8 * S),
                   (ps[0] + 3.8 * S, ps[1] - 1.8 * S), (ps[0] + 3.8 * S, ps[1] + 2.0 * S), (ps[0], ps[1] + 3.2 * S)],
                  lplate, dark=0.36, light=1.5, ew=0.45)
    for k in range(3):
        b = (ps[0] - 2.2 * S + k * 2.2 * S, ps[1] - 2.6 * S - (k == 1) * 0.8 * S)
        c.shaded_poly([(b[0] - 0.7 * S, b[1] + 0.5 * S), (b[0] - 0.2 * S, b[1] - 2.6 * S), (b[0] + 0.7 * S, b[1] + 0.5 * S)],
                      rgb("#b8bcc2"), dark=0.4, light=1.5, ew=0.25)
    return c.result(), anchor


# ---- wolf: dire wolf with a bristling mane and glowing eyes
def draw_wolf(frame):
    S = 1.0
    c = Canvas(92, 58, (44, 52), out_scale=2 * UK, ss=4)
    c.soft = True
    fur = rgb("#6c6560")
    dark = rgb("#3a3532")
    belly = rgb("#9c9284")
    hurt = frame == "h"
    if frame.startswith("w"):
        ph = int(frame[1:]) / 8.0
    elif frame == "a0":
        ph = 0.1
    else:
        ph = 0.6
    s = math.sin(ph * 2 * math.pi)
    gallop = math.cos(ph * 2 * math.pi) if frame.startswith("w") else 0.0
    lunge = 5.0 if frame in ("a1", "a2") else (-2.0 if frame == "a0" else (-3.0 if hurt else 0.0))
    crouch = 3.0 if frame == "a0" else 0.0
    by = -18 - abs(gallop) * 1.6 + crouch
    tilt = (-0.1 if frame in ("a1", "a2") else 0.0) + (0.14 if hurt else 0.0) + gallop * 0.06
    O = (lunge, by)

    def R(x, y):
        return rot((x + lunge, y + by), O, tilt)

    def leg_(hip, a, front, near):
        # a = phase angle: the paw is on the ground while it travels back, lifted while it swings forward
        sw = math.sin(a) * 1.15
        up = max(0.0, math.cos(a)) * 3.4 if frame.startswith("w") else 0.0
        col = fur if near else shade(fur, 0.62)
        if front:
            knee = (hip[0] + sw * 5.0, hip[1] + 8.0)
            paw = (knee[0] + sw * 2.5 + 1.0 - up * 0.7, -0.6 - up)
        else:
            knee = (hip[0] - 3.5 + sw * 4.0, hip[1] + 6.5 - up * 0.4)   # hock bends backwards
            paw = (knee[0] + 2.5 + sw * 3.0, -0.6 - up)
        if frame in ("a1", "a2") and front and near:
            knee = (hip[0] + 7, hip[1] + 4)
            paw = (hip[0] + 11, hip[1] + 7)
        c.shaded_ellipse(hip[0], hip[1] + 1.5, 4.4 if not front else 3.6, 5.2, col, edge=False, dark=0.5)
        limb(c, hip, knee, 4.4 if not front else 3.8, col, dark=0.5)
        limb(c, knee, paw, 2.5, col, dark=0.5)
        c.shaded_ellipse(paw[0] + 1.2, paw[1] - 0.7, 2.2, 1.2, shade(col, 0.7), edge=False)
        for k in range(3):
            c.ellipse(paw[0] + 2.0 + k * 0.7, paw[1] - 0.1, 0.25, 0.25, rgb("#d9d2c2"))

    A = ph * 2 * math.pi   # gallop: hind pair, then fore pair, near leg slightly behind the far one
    leg_(R(-11, 0), A, False, False)
    leg_(R(9, 1), A + math.pi * 0.95, True, False)
    # tail: bushy, streaming behind
    tail = [R(-15, -4), R(-21, -5 + s), R(-28, -3 + s * 2.5), R(-31, 1 + s * 3), R(-27, 2 + s * 2), R(-21, 1 + s),
            R(-15, 1)]
    mass(c, [("poly", tail)], shade(fur, 0.85), fur=0.9, fur_dir=(-1.0, 0.3), seed=5)
    # body: haunch, ribcage and deep chest merged into one furred mass
    hx_, hy_ = R(-10, -1)
    cx_, cy_ = R(8, -2)
    mass(c, [("ell", hx_, hy_, 7.5, 6.5),
             ("poly", [R(-12, -6), R(0, -8.5), R(10, -9), R(12, 3), R(4, 5), R(-6, 3.5), R(-13, 3)]),
             ("ell", cx_, cy_, 7.2, 7.8)], fur, fur=1.1, fur_dir=(-1.0, 0.35), belly=(belly, 0.55), seed=7)
    # ragged dark mane over shoulders and spine
    mane = [R(-13, -5)]
    jag = (2.4, 1.0, 3.2, 1.4, 3.6, 1.8, 4.2, 1.2, 3.6, 2.0)
    for k, j in enumerate(jag):
        t = k / (len(jag) - 1)
        mane.append(R(-13 + t * 26 + (0.8 if k % 2 else 0), -7.0 - t * 4.5 - j))
    mane += [R(15, -4), R(11, 0), R(6, -4), R(-3, -5.5)]
    mass(c, [("poly", mane)], dark, dark=0.5, light=1.35, fur=1.4, fur_dir=(-0.9, -0.5), seed=9)
    # head and neck
    hx, hy = R(16, -10)
    snarl = frame in ("a0", "a1", "a2") or hurt
    c.shaded_poly([(hx - 5, hy + 4), (hx - 4, hy - 3.5), (hx + 1, hy - 4.6), (hx + 5.5, hy - 2.6), (hx + 11, hy - 0.8),
                   (hx + 12, hy + 1.4), (hx + 6.5, hy + 3.4), (hx + 1.5, hy + 5.5)], fur, dark=0.42, light=1.25)
    c.shaded_poly([(hx - 3.0, hy - 3.0), (hx - 1.8, hy - 9.0), (hx + 1.6, hy - 3.8)], dark, dark=0.5, ew=0.35)
    c.shaded_poly([(hx - 0.2, hy - 4.0), (hx + 2.0, hy - 8.4), (hx + 3.6, hy - 3.4)], shade(dark, 0.8), dark=0.5, ew=0.3)
    c.shaded_poly([(hx - 4.5, hy + 3.5), (hx - 3.5, hy - 1.0), (hx - 6.5, hy + 0.5), (hx - 7.5, hy + 4.5)], dark,
                  edge=False)  # cheek ruff
    c.ellipse(hx + 11.4, hy + 0.2, 1.1, 0.85, rgb("#141110"))
    if snarl:
        jaw = 3.0 if frame in ("a1", "a2") else 1.4
        c.shaded_poly([(hx + 3, hy + 2.6), (hx + 11, hy + 1.8), (hx + 10, hy + 2.8 + jaw), (hx + 3, hy + 4.2 + jaw)],
                      rgb("#5a1a16"), edge=False)
        for k in range(4):
            x = hx + 4.5 + k * 1.6
            c.shaded_poly([(x - 0.45, hy + 2.1), (x + 0.45, hy + 2.1), (x, hy + 3.5)], rgb("#efe6d0"), edge=False)
            c.shaded_poly([(x - 0.4, hy + 4.0 + jaw), (x + 0.4, hy + 4.0 + jaw), (x, hy + 2.9 + jaw)], rgb("#e4dac2"),
                          edge=False)
        c.line([(hx + 4, hy - 1.6), (hx + 8.5, hy - 0.6)], shade(dark, 0.7), 0.5)
    else:
        c.line([(hx + 4, hy + 2.8), (hx + 11, hy + 1.9)], rgb("#1c1614"), 0.6)
    eyes(c, (hx + 1.8, hy - 1.7), S, 1.6, col=(255, 205, 70), glow_a=180)
    leg_(R(-10, 1), A - 0.9, False, True)
    leg_(R(10, 2), A + math.pi * 0.95 - 0.9, True, True)
    return c.result(), (44 * 2 * UK, 52 * 2 * UK)


# ---- crow: giant carrion raven with ragged wings and red eyes
def draw_crow(frame):
    c = Canvas(92, 64, (44, 50), out_scale=2.5 * UK, ss=4)
    c.soft = True
    black = rgb("#262a36")
    sheen = rgb("#3b4660")
    hurt = frame == "h"
    if frame.startswith("w"):
        ph = int(frame[1:]) / 8.0
    else:
        ph = 0.25 if frame == "a0" else (0.75 if frame in ("a1", "a2") else 0.5)
    up = math.cos(ph * 2 * math.pi)
    y = -24
    dive = 0.25 if frame in ("a1", "a2") else (-0.3 if hurt else 0.0)
    O = (0, y)

    def R(x, yy):
        return rot((x, yy + y), O, dive)

    def wing(near, base_y, col):
        wy = base_y - up * 11
        tip_x = -22 if near else -19
        pts = [R(-2, base_y + 1), R(3, wy - 1)]
        # ragged primary feathers
        for k in range(6):
            t = k / 5
            x = 3 - t * (tip_x * -1 + 3)
            yy = wy - 1 + t * 3 + (2.6 if k % 2 else 0)
            pts.append(R(x, yy))
        pts.append(R(-8, base_y + 3))
        c.shaded_poly(pts, col, dark=0.5, light=1.6)
        # feather separations and a covert band
        for k in range(1, 6):
            t = k / 5
            root = R(1 - t * 8, base_y + 1 - up * 4)
            c.line([root, pts[2 + k]], shade(col, 0.65), 0.35)
        c.line([R(1, wy + 0.5), R(-12, wy + 2.5)], sheen, 0.7)

    wing(False, -2, shade(black, 0.8))
    # tail fan
    bx_, by_ = R(0, 0)
    mass(c, [("poly", [R(-8, -1), R(-17, -3), R(-21, 0), R(-19, 2), R(-21, 4), R(-16, 4), R(-8, 2)]),
             ("ell", bx_, by_, 9.5, 4.2),
             ("poly", [R(5, -3), R(9, -5.5), R(12, -5.2), R(14, -2.5), R(11, 1.5), R(6, 2)])],
         black, dark=0.5, light=1.7, fur=0.8, fur_dir=(-1.0, 0.15), seed=3)
    c.line([R(-6, -2.5), R(6, -3.2)], sheen, 0.7)
    for k in range(3):
        c.shaded_poly([R(6 + k * 1.5, 1), R(7 + k * 1.5, 3.5), R(8 + k * 1.5, 1)], black, edge=False)
    beak_open = frame in ("a1", "a2") or hurt
    c.shaded_poly([R(13.5, -4), R(20, -2.2), R(13.5, -1.4)], rgb("#33302c"), dark=0.5, light=1.6, ew=0.3)
    if beak_open:
        c.shaded_poly([R(13.5, -1.2), R(18.5, 0.6), R(13.5, 0.4)], rgb("#2a2724"), ew=0.3)
    eyes(c, R(11.2, -3.4), 1.0, 1.0, col=(255, 70, 50), glow_a=200)
    wing(True, 0, black)
    # talons
    for k in (-1, 1):
        f = R(1 + k * 1.5, 4.5)
        c.line([f, (f[0] + 1.5, f[1] + 2.4)], rgb("#5a5246"), 0.7)
    return c.result(), (44 * 2.5 * UK, 50 * 2.5 * UK)


ENEMIES = {"bandit": draw_bandit, "shield": draw_shield, "shaman": draw_shaman, "ogre": draw_ogre,
           "warlord": draw_warlord, "wolf": draw_wolf, "crow": draw_crow}
FRAMES = ["w%d" % k for k in range(8)] + ["i0", "a0", "a1", "a2", "h"]


def _job(a):
    return ENEMIES[a[0]](a[1])


def all_enemies(pmap=map):
    out = {}
    jobs = [(n, f) for n in ENEMIES for f in FRAMES]
    for (n, f), r in zip(jobs, pmap(_job, jobs)):
        out["%s_%s" % (n, f)] = r
    for n in ENEMIES:
        out["%s_dead" % n] = flat_dead(out["%s_i0" % n][0]) if n in ("wolf", "crow") else dead_frame(*out["%s_i0" % n])
    return out


if __name__ == "__main__":
    import sys
    names = sys.argv[1].split(",") if len(sys.argv) > 1 else list(ENEMIES)
    rows = [[ENEMIES[n](f)[0] for f in FRAMES] for n in names]
    cw = max(i.size[0] for r in rows for i in r)
    ch = max(i.size[1] for r in rows for i in r)
    sheet = Image.new("RGBA", (cw * len(FRAMES), ch * len(rows)), (112, 128, 74, 255))
    for y, r in enumerate(rows):
        for x, im in enumerate(r):
            sheet.alpha_composite(im, (x * cw, y * ch + ch - im.size[1]))
    out = sys.argv[2] if len(sys.argv) > 2 else "/tmp/claude-0/s/741343705038/scratchpad/enemies_new.png"
    sc = float(sys.argv[3]) if len(sys.argv) > 3 else 0.6
    sheet.resize((int(sheet.size[0] * sc), int(sheet.size[1] * sc)), Image.LANCZOS).save(out)
    print(out, sheet.size)
