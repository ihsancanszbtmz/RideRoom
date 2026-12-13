"""Level geometry shared by the art tools.

The game (core/path_line.gd) smooths control points with the same uniform
Catmull-Rom spline and the same sample count, so baked backgrounds and the
simulation agree on where the road is.
"""
import json
import math
import os

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LEVEL_DIR = os.path.join(ROOT, "data", "levels")
SAMPLES_PER_SEG = 12

# Areas the HUD covers (world coordinates, 1280x720): no build spot here.
HUD_ZONES = [(0, 0, 430, 72), (1060, 0, 1280, 72), (0, 600, 340, 720)]


def catmull(ctrl):
    pts = [tuple(map(float, p)) for p in ctrl]
    ext = [pts[0]] + pts + [pts[-1]]
    out = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1], ext[i], ext[i + 1], ext[i + 2]
        for s in range(SAMPLES_PER_SEG):
            t = s / SAMPLES_PER_SEG
            t2, t3 = t * t, t * t * t
            out.append(tuple(
                0.5 * ((2 * p1[k]) + (-p0[k] + p2[k]) * t
                       + (2 * p0[k] - 5 * p1[k] + 4 * p2[k] - p3[k]) * t2
                       + (-p0[k] + 3 * p1[k] - 3 * p2[k] + p3[k]) * t3)
                for k in range(2)))
    out.append(pts[-1])
    return out


def seg_dist(p, a, b):
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    l2 = dx * dx + dy * dy
    t = 0.0 if l2 == 0 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - ay) * dy) / l2))
    qx, qy = ax + dx * t, ay + dy * t
    return math.hypot(p[0] - qx, p[1] - qy)


def dist_to_poly(p, poly):
    return min(seg_dist(p, poly[i], poly[i + 1]) for i in range(len(poly) - 1))


def load_level(n):
    with open(os.path.join(LEVEL_DIR, "level_%02d.json" % n), encoding="utf-8") as f:
        return json.load(f)


def level_paths(lv):
    return [catmull(p) for p in lv["paths"]]


def check_level(lv):
    """Return a list of problems with build spot placement."""
    probs = []
    polys = level_paths(lv)
    spots = lv["spots"]
    for i, s in enumerate(spots):
        d = min(dist_to_poly(s, poly) for poly in polys)
        if d < 52:
            probs.append("spot %d %s too close to road (%.0f)" % (i, s, d))
        if d > 125:
            probs.append("spot %d %s far from road (%.0f)" % (i, s, d))
        for z in HUD_ZONES:
            if z[0] - 30 < s[0] < z[2] + 30 and z[1] - 30 < s[1] < z[3] + 30:
                probs.append("spot %d %s under HUD" % (i, s))
        if not (45 < s[0] < 1235 and 80 < s[1] < 690):
            probs.append("spot %d %s off screen" % (i, s))
        for j in range(i):
            o = spots[j]
            if math.hypot(s[0] - o[0], s[1] - o[1]) < 84:
                probs.append("spots %d and %d overlap" % (j, i))
    return probs
