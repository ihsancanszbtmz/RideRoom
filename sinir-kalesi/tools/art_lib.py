"""Drawing helpers for the baked art (sprites and maps).

Everything is drawn large (supersampled) and reduced, which gives clean
anti-aliasing. The look aims at muted, painted-miniature realism: low
saturation earth tones, light from the upper left, soft cast shadows,
thin dark edges in the shape's own hue (never pure black cartoon lines).
"""
import math
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageChops

LIGHT = (-0.55, -0.83)  # light comes from upper-left


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


INK = (38, 26, 20)       # outline colour (warm near-black)
CEL = True               # soft banded shading (painted, not flat cartoon)
OUTLINE = 0.8            # silhouette outline width in display px
RIM = 0.32               # strength of the warm rim light on lit silhouette edges


def shade(c, f):
    """f<1 darker (saturated, slightly cool shadow), f>1 lighter (warm light)."""
    if f < 1:
        r, g, b = c
        return (int(r * f * 0.92), int(g * f * 0.97), int(min(255, b * f * 1.08 + 6 * (1 - f))))
    warm = (255, 248, 215)
    return mix(c, warm, min(1.0, (f - 1) * 1.2))


def _band(t):
    """Posterise a 0..1 light ramp into lit / base / shadow bands."""
    if not CEL:
        return t
    b = np.where(t < 0.3, 0.0, np.where(t < 0.68, 0.45, 1.0))
    return b * 0.45 + t * 0.55


_GRAIN = {}


def grain(w, h, seed=0, amount=0.1):
    """Low-frequency mottling (painted surface variation), values around 1."""
    key = (w // 16, h // 16, seed % 7)
    g = _GRAIN.get(key)
    if g is None:
        rnd = np.random.default_rng(seed % 7 + 11)
        small = (rnd.random((max(2, h // 22), max(2, w // 22))) * 255).astype(np.uint8)
        g = np.asarray(Image.fromarray(small, "L").resize((w, h), Image.BICUBIC), np.float32) / 255.0
        _GRAIN[key] = g
    if g.shape != (h, w):
        g = np.asarray(Image.fromarray((g * 255).astype(np.uint8), "L").resize((w, h), Image.BICUBIC),
                       np.float32) / 255.0
    return 1.0 - amount / 2 + g * amount


def rgba(c, a=255):
    return (c[0], c[1], c[2], a)


class Canvas:
    """A supersampled RGBA drawing surface with a local coordinate system.

    Coordinates are in display pixels relative to `origin` (in display px of
    the final image); `ss` is the supersampling factor and `out_scale` the
    final pixels per display pixel.
    """

    def __init__(self, w, h, origin, out_scale=2, ss=4):
        self.w, self.h = w, h
        self.ox, self.oy = origin
        self.k = out_scale * ss
        self.out_scale = out_scale
        self.ss = ss
        self.img = Image.new("RGBA", (int(w * self.k), int(h * self.k)), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.img)
        self.soft = False      # organic figures: rounded corners, volume light, contact shadows

    # coordinate transform
    def P(self, x, y):
        return ((x + self.ox) * self.k, (y + self.oy) * self.k)

    def pts(self, pts):
        return [self.P(x, y) for x, y in pts]

    def _blend(self, box, paint):
        """Runs paint(draw, dx, dy) on a clear tile and alpha-blends it in.
        ImageDraw overwrites alpha, so translucent paint drawn straight onto
        the sprite would punch see-through holes into it."""
        x0, y0 = max(0, int(box[0]) - 2), max(0, int(box[1]) - 2)
        x1, y1 = min(self.img.size[0], int(box[2]) + 3), min(self.img.size[1], int(box[3]) + 3)
        if x1 <= x0 or y1 <= y0:
            return
        t = Image.new("RGBA", (x1 - x0, y1 - y0), (0, 0, 0, 0))
        paint(ImageDraw.Draw(t), x0, y0)
        self.img.alpha_composite(t, (x0, y0))

    def poly(self, pts, fill, edge=None, ew=0.5):
        q = self.pts(pts)
        if len(fill) == 4 and fill[3] < 255:
            xs, ys = [a[0] for a in q], [a[1] for a in q]
            self._blend((min(xs), min(ys), max(xs), max(ys)),
                        lambda d, dx, dy: d.polygon([(x - dx, y - dy) for x, y in q], fill=fill))
        else:
            self.d.polygon(q, fill=rgba(fill) if len(fill) == 3 else fill)
        if edge is not None:
            self.d.line(q + [q[0]], fill=rgba(edge) if len(edge) == 3 else edge,
                        width=max(1, int(ew * self.k)), joint="curve")

    def ellipse(self, cx, cy, rx, ry, fill, edge=None, ew=0.5):
        a = self.P(cx - rx, cy - ry)
        b = self.P(cx + rx, cy + ry)
        if fill is not None and len(fill) == 4 and fill[3] < 255 and edge is None:
            self._blend((a[0], a[1], b[0], b[1]),
                        lambda d, dx, dy: d.ellipse([a[0] - dx, a[1] - dy, b[0] - dx, b[1] - dy], fill=fill))
            return
        self.d.ellipse([a, b], fill=None if fill is None else (rgba(fill) if len(fill) == 3 else fill),
                       outline=(rgba(edge) if edge and len(edge) == 3 else edge),
                       width=max(1, int(ew * self.k)) if edge else 0)

    def line(self, pts, col, w):
        q = self.pts(pts)
        c = rgba(col) if len(col) == 3 else col
        r = w * self.k / 2

        def paint(d, dx, dy):
            qq = [(x - dx, y - dy) for x, y in q]
            d.line(qq, fill=c, width=max(1, int(w * self.k)), joint="curve")
            for x, y in (qq[0], qq[-1]):
                d.ellipse([x - r, y - r, x + r, y + r], fill=c)
        if c[3] < 255:
            xs, ys = [a[0] for a in q], [a[1] for a in q]
            self._blend((min(xs) - r, min(ys) - r, max(xs) + r, max(ys) + r), paint)
        else:
            paint(self.d, 0, 0)

    def _contact(self, mask, x0, y0):
        """Soft shadow a new part casts on whatever is already painted under it."""
        px = max(2, int(0.9 * self.k))
        w, h = mask.size
        big = Image.new("L", (w + 4 * px, h + 4 * px), 0)
        big.paste(mask, (2 * px, 2 * px))
        big = big.filter(ImageFilter.GaussianBlur(px * 0.75))
        X, Y = x0 - 2 * px + int(px * 0.55), y0 - 2 * px + int(px * 0.9)
        cx0, cy0 = max(0, X), max(0, Y)
        cx1, cy1 = min(self.img.size[0], X + big.size[0]), min(self.img.size[1], Y + big.size[1])
        if cx1 <= cx0 or cy1 <= cy0:
            return
        big = big.crop((cx0 - X, cy0 - Y, cx1 - X, cy1 - Y))
        under = self.img.getchannel("A").crop((cx0, cy0, cx1, cy1))
        a = ImageChops.multiply(big, under).point(lambda v: int(v * 0.42))
        sh = Image.new("RGBA", a.size, (22, 14, 16, 0))
        sh.putalpha(a)
        self.img.alpha_composite(sh, (cx0, cy0))

    def _light(self, mask, w, h):
        """0 (lit) .. 1 (shadow) ramp. Soft canvases follow the part's own
        contour, so limbs, bellies and helmets read as rounded volumes."""
        gx = np.linspace(-1, 1, w)[None, :]
        gy = np.linspace(-1, 1, h)[:, None]
        t = np.clip(0.5 + 0.5 * (gx * -LIGHT[0] + gy * -LIGHT[1]) / 1.4, 0, 1)
        if not self.soft:
            return _band(t)
        r = max(2.0, min(w, h) * 0.17)
        pad = int(r * 2)
        m = Image.new("L", (w + 2 * pad, h + 2 * pad), 0)
        m.paste(mask, (pad, pad))
        b = np.asarray(m.filter(ImageFilter.GaussianBlur(r)), np.float32) / 255.0
        dy, dx = np.gradient(b)
        v = (dx * -LIGHT[0] + dy * -LIGHT[1]) * r * 2.4     # + on the lit side
        v = -v[pad:pad + h, pad:pad + w]
        t = np.clip(t * 0.55 + 0.27 + v * 0.62, 0, 1)
        return t * 0.8 + _band(t) * 0.2

    def shaded_poly(self, pts, base, edge=True, dark=0.62, light=1.18, ew=0.45):
        """Polygon with a lit-from-upper-left gradient and a same-hue edge."""
        q = self.pts(round_pts(pts) if self.soft else pts)
        xs = [p[0] for p in q]
        ys = [p[1] for p in q]
        x0, y0, x1, y1 = int(min(xs)) - 1, int(min(ys)) - 1, int(max(xs)) + 2, int(max(ys)) + 2
        w, h = max(1, x1 - x0), max(1, y1 - y0)
        mask = Image.new("L", (w, h), 0)
        ImageDraw.Draw(mask).polygon([(x - x0, y - y0) for x, y in q], fill=255)
        t = self._light(mask, w, h)
        if self.soft and edge:
            self._contact(mask, x0, y0)
        lo = np.array(shade(base, light), dtype=np.float32)
        hi = np.array(shade(base, dark), dtype=np.float32)
        arr = lo[None, None, :] * (1 - t[..., None]) + hi[None, None, :] * t[..., None]
        arr = np.clip(arr * grain(w, h, int(x0 + y0))[..., None], 0, 255)
        tile = Image.fromarray(np.dstack([arr.astype(np.uint8), np.array(mask)]), "RGBA")
        self.img.alpha_composite(tile, (x0, y0))
        if edge:
            ec = mix(shade(base, 0.4), INK, 0.6)
            self.d.line(q + [q[0]], fill=rgba(ec, 240), width=max(1, int(ew * 1.4 * self.k)), joint="curve")

    def shaded_ellipse(self, cx, cy, rx, ry, base, edge=True, dark=0.6, light=1.22, ew=0.45):
        n = 28
        pts = [(cx + rx * math.cos(a), cy + ry * math.sin(a)) for a in
               [i * 2 * math.pi / n for i in range(n)]]
        self.shaded_poly(pts, base, edge, dark, light, ew)

    def result(self, outline=None):
        """Reduce to the output scale, adding a bold silhouette outline."""
        ow = (OUTLINE * (0.72 if self.soft else 1.0)) if outline is None else outline
        img = self.img
        under = getattr(self, "under", None)
        bb = img.getbbox()
        if self.soft and under is None and bb is not None:      # work on the painted area only
            m, q = int(4 * self.k), self.ss
            W, H = img.size
            x0, y0 = max(0, bb[0] - m) // q * q, max(0, bb[1] - m) // q * q
            x1, y1 = min(W, (bb[2] + m) // q * q + q), min(H, (bb[3] + m) // q * q + q)
            fx = getattr(self, "fx", None)
            sub = Canvas.__new__(Canvas)
            sub.k, sub.ss, sub.soft, sub.img = self.k, self.ss, False, img.crop((x0, y0, x1, y1))
            sub.dark_ink = True
            out = Image.new("RGBA", (-(-W // q), -(-H // q)), (0, 0, 0, 0))
            out.paste(sub.result(ow), (x0 // q, y0 // q))
            if fx is not None:
                out.alpha_composite(fx.reduce(q))
            return out
        if RIM > 0 and ow > 0:
            # warm rim light where the silhouette faces the light (upper left)
            a = np.asarray(img.getchannel("A"), np.float32) / 255.0
            s = max(1, int(1.1 * self.k))
            sh = np.zeros_like(a)
            sh[s:, s:] = a[:-s, :-s]
            rim = np.clip(a - sh, 0, 1)
            rim = np.asarray(Image.fromarray((rim * 255).astype(np.uint8), "L").filter(
                ImageFilter.GaussianBlur(s * 0.6)), np.float32) / 255.0 * a
            arr = np.asarray(img, np.float32).copy()
            warm = np.array([255, 236, 190], np.float32)
            k = (rim * RIM)[..., None]
            arr[..., :3] = arr[..., :3] * (1 - k) + warm * k
            img = Image.fromarray(arr.astype(np.uint8), "RGBA")
        if ow > 0:
            px = int(ow * self.k)
            a = img.getchannel("A").point(lambda v: 255 if v > 60 else 0)
            grown = a.filter(ImageFilter.GaussianBlur(px * 0.5)).point(lambda v: 255 if v > 6 else 0)
            back = Image.new("RGBA", img.size, rgba((26, 18, 18) if getattr(self, "dark_ink", False) else INK))
            back.putalpha(grown)
            back.alpha_composite(img)
            img = back
        if under is not None:
            u = under.copy()
            u.alpha_composite(img)
            img = u
        if getattr(self, "fx", None) is not None:
            img = img.copy()
            img.alpha_composite(self.fx)
        return img.reduce(self.ss)


def round_pts(pts, k=0.28):
    """Rounds the blunt corners of a closed outline; sharp tips (blades,
    horns, fangs) stay sharp. One corner-cutting pass with curved cuts."""
    n = len(pts)
    if n < 4 or n > 24:
        return pts
    out = []
    for i in range(n):
        p0, p, p1 = pts[i - 1], pts[i], pts[(i + 1) % n]
        ax, ay, bx, by = p0[0] - p[0], p0[1] - p[1], p1[0] - p[0], p1[1] - p[1]
        la, lb = math.hypot(ax, ay), math.hypot(bx, by)
        if la < 1e-6 or lb < 1e-6:
            continue
        cosv = (ax * bx + ay * by) / (la * lb)
        if cosv > 0.36:            # tighter than ~69 degrees: a point, keep it
            out.append(p)
            continue
        a = (p[0] + ax * k, p[1] + ay * k)
        b = (p[0] + bx * k, p[1] + by * k)
        for t in (0.0, 0.33, 0.67, 1.0):
            u = 1 - t
            out.append((u * u * a[0] + 2 * u * t * p[0] + t * t * b[0], u * u * a[1] + 2 * u * t * p[1] + t * t * b[1]))
    return out


def limb(c, a, b, w, col, dark=0.7, edge=True):
    """A tapered limb from a to b drawn as a shaded capsule."""
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    L = math.hypot(dx, dy) or 1
    nx, ny = -dy / L * w / 2, dx / L * w / 2
    nx2, ny2 = nx * 0.8, ny * 0.8
    c.shaded_poly([(ax + nx, ay + ny), (bx + nx2, by + ny2), (bx - nx2, by - ny2), (ax - nx, ay - ny)],
                  col, dark=dark, edge=False)
    c.shaded_ellipse(bx, by, w * 0.42, w * 0.42, col, edge=False, dark=dark)
    c.shaded_ellipse(ax, ay, w * 0.5, w * 0.5, col, edge=False, dark=dark)
    if edge:
        # outline only the long sides, so joints read as one continuous limb
        ec = rgba(mix(shade(col, 0.4), INK, 0.6), 200)
        lw = max(1, int(0.4 * c.k))
        for s in (1, -1):
            c.d.line([c.P(ax + nx * s * 0.96, ay + ny * s * 0.96), c.P(bx + nx2 * s * 0.96, by + ny2 * s * 0.96)],
                     fill=ec, width=lw)


def soft_shadow(size_wh, cx, cy, rx, ry, alpha=110, blur=3):
    im = Image.new("RGBA", size_wh, (0, 0, 0, 0))
    ImageDraw.Draw(im).ellipse([cx - rx, cy - ry, cx + rx, cy + ry], fill=(10, 8, 6, alpha))
    return im.filter(ImageFilter.GaussianBlur(blur))


# ---------------------------------------------------------------- noise

def value_noise(w, h, cell, seed, octaves=4, persistence=0.5):
    rnd = np.random.default_rng(seed)
    out = np.zeros((h, w), np.float32)
    amp, tot = 1.0, 0.0
    c = cell
    for _ in range(octaves):
        gw, gh = max(2, int(w / c) + 2), max(2, int(h / c) + 2)
        g = (rnd.random((gh, gw)) * 255).astype(np.uint8)
        layer = np.asarray(Image.fromarray(g, "L").resize((int(gw * c), int(gh * c)), Image.BICUBIC),
                           np.float32)[:h, :w] / 255.0
        out += layer * amp
        tot += amp
        amp *= persistence
        c = max(2, c / 2)
    return out / tot


def dist_field(w, h, polyline, scale=1.0):
    """Distance (in output pixels) from each pixel to a polyline given in output px."""
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    best = np.full((h, w), 1e9, np.float32)
    for i in range(len(polyline) - 1):
        ax, ay = polyline[i]
        bx, by = polyline[i + 1]
        # skip segments far away from the image
        if max(ax, bx) < -400 or min(ax, bx) > w + 400:
            continue
        dx, dy = bx - ax, by - ay
        l2 = dx * dx + dy * dy
        if l2 == 0:
            continue
        t = np.clip(((xs - ax) * dx + (ys - ay) * dy) / l2, 0, 1)
        d = np.hypot(xs - (ax + dx * t), ys - (ay + dy * t))
        np.minimum(best, d, out=best)
    return best


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- materials

def pattern(kind, w, h, base, seed=1, unit=1.0):
    """Material texture (RGBA image w x h px). `unit` = px per display px."""
    r = random.Random(seed)
    im = Image.new("RGBA", (max(1, int(w)), max(1, int(h))), rgba(shade(base, 0.5)))
    d = ImageDraw.Draw(im)
    u = unit
    if kind == "stone":
        bw, bh = 7 * u, 4 * u
        y, row = 0.0, 0
        while y < h:
            x = -r.uniform(0, bw) if row % 2 else -bw * 0.5
            while x < w:
                ww = bw * r.uniform(0.7, 1.35)
                col = shade(base, r.uniform(0.8, 1.12))
                d.rectangle([x + 0.5 * u, y + 0.5 * u, x + ww - 0.5 * u, y + bh - 0.5 * u], fill=rgba(col))
                d.line([x + 0.5 * u, y + 0.6 * u, x + ww - 0.8 * u, y + 0.6 * u], fill=rgba(shade(col, 1.12)),
                       width=max(1, int(0.35 * u)))
                x += ww
            y += bh
            row += 1
    elif kind in ("wood", "plank"):
        bw = (3.2 if kind == "wood" else 4.5) * u
        x = 0.0
        while x < w:
            col = shade(base, r.uniform(0.82, 1.12))
            d.rectangle([x, 0, x + bw - 0.4 * u, h], fill=rgba(col))
            for _ in range(int(h / (3 * u)) + 1):
                gy = r.uniform(0, h)
                d.line([x + r.uniform(0.3, bw - 0.6 * u), gy, x + r.uniform(0.3, bw - 0.6 * u), gy + r.uniform(2, 6) * u],
                       fill=rgba(shade(col, 0.75), 150), width=max(1, int(0.25 * u)))
            x += bw
    elif kind == "thatch":
        for _ in range(int(w * h / (u * u * 1.2))):
            x, y = r.uniform(0, w), r.uniform(0, h)
            col = shade(base, r.uniform(0.7, 1.2))
            d.line([x, y, x + r.uniform(-0.6, 0.6) * u, y + r.uniform(2, 4) * u], fill=rgba(col), width=max(1, int(0.5 * u)))
    elif kind == "slate":
        bw, bh = 4 * u, 2.6 * u
        y, row = 0.0, 0
        while y < h:
            x = -bw * 0.5 * (row % 2)
            while x < w:
                col = shade(base, r.uniform(0.82, 1.15))
                d.rectangle([x + 0.3 * u, y, x + bw - 0.3 * u, y + bh - 0.4 * u], fill=rgba(col))
                x += bw
            y += bh
            row += 1
    elif kind == "cloth":
        d.rectangle([0, 0, w, h], fill=rgba(base))
        for _ in range(int(w / (2 * u)) + 1):
            x = r.uniform(0, w)
            d.line([x, 0, x + r.uniform(-2, 2) * u, h], fill=rgba(shade(base, 0.85), 90), width=max(1, int(0.5 * u)))
    elif kind == "mail":
        d.rectangle([0, 0, w, h], fill=rgba(shade(base, 0.7)))
        s = 1.1 * u
        y = 0.0
        row = 0
        while y < h:
            x = (s / 2) * (row % 2)
            while x < w:
                d.ellipse([x, y, x + s, y + s], outline=rgba(shade(base, 1.2)), width=max(1, int(0.3 * u)))
                x += s
            y += s * 0.75
            row += 1
    return im


def tex_poly(c, pts, kind, base, seed=1, dark=0.6, light=1.15, edge=True, ew=0.45):
    """Textured polygon on a Canvas with the same light gradient as shaded_poly."""
    q = c.pts(round_pts(pts) if c.soft else pts)
    xs = [p[0] for p in q]
    ys = [p[1] for p in q]
    x0, y0, x1, y1 = int(min(xs)) - 1, int(min(ys)) - 1, int(max(xs)) + 2, int(max(ys)) + 2
    w, h = max(1, x1 - x0), max(1, y1 - y0)
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).polygon([(x - x0, y - y0) for x, y in q], fill=255)
    tex = pattern(kind, w, h, base, seed, c.k)
    arr = np.asarray(tex, np.float32)
    t = c._light(mask, w, h)
    if c.soft and edge:
        c._contact(mask, x0, y0)
    f = (light + (dark - light) * t) * grain(w, h, seed, 0.14)
    rgb_ = arr[..., :3] * f[..., None]
    out = np.dstack([np.clip(rgb_, 0, 255), np.asarray(mask, np.float32)]).astype(np.uint8)
    c.img.alpha_composite(Image.fromarray(out, "RGBA"), (x0, y0))
    if edge:
        c.d.line(q + [q[0]], fill=rgba(mix(shade(base, 0.4), INK, 0.6), 240), width=max(1, int(ew * 1.4 * c.k)),
                 joint="curve")


def glow(c, cx, cy, r, col, alpha=180):
    """Soft radial glow (normal blending, bright core)."""
    size = int(r * 2 * c.k) + 4
    ys, xs = np.mgrid[0:size, 0:size].astype(np.float32)
    d = np.hypot(xs - size / 2, ys - size / 2) / (size / 2)
    a = np.clip(1 - d, 0, 1) ** 2 * alpha
    arr = np.zeros((size, size, 4), np.float32)
    arr[..., 0], arr[..., 1], arr[..., 2] = col
    core = np.clip(1 - d * 2.2, 0, 1)
    for i in range(3):
        arr[..., i] = arr[..., i] * (1 - core) + 255 * core
    arr[..., 3] = a
    im = Image.fromarray(arr.astype(np.uint8), "RGBA")
    px, py = c.P(cx, cy)
    # glows live on a separate layer so the silhouette outline ignores them
    if getattr(c, "fx", None) is None:
        c.fx = Image.new("RGBA", c.img.size, (0, 0, 0, 0))
    c.fx.alpha_composite(im, (int(px - size / 2), int(py - size / 2)))
