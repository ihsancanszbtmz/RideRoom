"""Friendly units: soldiers, militia, mercenaries, the hermit, townsfolk and
Commander Ihsan ("hero"). They share the jointed humanoid rig of
sprites_enemies2 (hum); this file holds their equipment.

Frames per unit: w0..w7 (walk cycle), i0 (stand ready), a0 (wind-up),
a1 (blow lands), a2 (follow-through), dead.
"""
UK = 1.32  # units are drawn 32% larger than their logical size (readability on phones)

import numpy as np
from PIL import Image

from art_lib import rgb, shade, mix, tex_poly

SKIN = rgb("#dba177")
STEEL = rgb("#b9c1c9")
DSTEEL = rgb("#6b7482")
LEATHER = rgb("#7d5332")
BOOT = rgb("#4a2f1e")
GOLD = rgb("#e0b54e")
BLUE = rgb("#2f62b5")


def dead_frame(img, anchor):
    """Lying body: rotate the standing frame onto its back, darkened."""
    w, h = img.size
    r = img.rotate(80, resample=Image.BICUBIC, expand=True)
    out = Image.new("RGBA", r.size)
    out.paste(r)
    a = np.asarray(out, np.float32)
    a[..., :3] *= 0.7
    out = Image.fromarray(a.astype("uint8"), "RGBA")
    bb = out.getbbox() or (0, 0, 1, 1)
    out = out.crop(bb)
    return out, (out.size[0] * 0.5, out.size[1] * 0.85)


def flat_dead(img):
    a = np.asarray(img, np.float32).copy()
    a[..., :3] *= 0.65
    im = Image.fromarray(a.astype("uint8"), "RGBA")
    bb = im.getbbox() or (0, 0, 1, 1)
    im = im.crop(bb).transpose(Image.FLIP_TOP_BOTTOM)
    im = im.resize((im.size[0], max(1, int(im.size[1] * 0.55))), Image.BICUBIC)
    return im, (im.size[0] * 0.5, im.size[1] * 0.8)


def _tabard(col, trim=None, badge=None):
    """Surcoat over armour: split skirt, collar line and a small charge."""
    def f(c, S, P, hip, sh, lean):
        import sprites_enemies2 as e2
        sw = P["sway"] * 0.9 * S
        top = [e2.rot(p, hip, lean) for p in [(hip[0] - 2.8 * S, hip[1] - 12.2 * S), (hip[0] + 3.6 * S, hip[1] - 12.2 * S),
                                                (hip[0] + 4.0 * S, hip[1] - 1.0 * S), (hip[0] - 3.4 * S, hip[1] - 1.0 * S)]]
        low = [(hip[0] - 4.4 * S, hip[1] - 1.6 * S), (hip[0] + 4.4 * S, hip[1] - 1.6 * S), (hip[0] + 5.4 * S - sw, hip[1] + 6.2 * S),
               (hip[0] + 1.2 * S - sw, hip[1] + 5.6 * S), (hip[0] + 0.4 * S, hip[1] + 2.0 * S), (hip[0] - 0.6 * S - sw, hip[1] + 6.4 * S),
               (hip[0] - 5.4 * S - sw, hip[1] + 5.6 * S)]
        tex_poly(c, low, "cloth", shade(col, 0.92), dark=0.42, light=1.15, seed=6)
        tex_poly(c, top, "cloth", col, dark=0.45, light=1.2, seed=5)
        if trim:
            c.line([low[2], low[3]], trim, 0.7 * S)
            c.line([low[5], low[6]], trim, 0.7 * S)
        if badge:
            p = e2.rot((hip[0] + 1.0 * S, hip[1] - 7.6 * S), hip, lean)
            c.line([(p[0], p[1] - 2.2 * S), (p[0], p[1] + 2.2 * S)], badge, 1.0 * S)
            c.line([(p[0] - 1.8 * S, p[1] - 0.4 * S), (p[0] + 1.8 * S, p[1] - 0.4 * S)], badge, 1.0 * S)
    return f


def _tunic(col, hem=None, apron=None, strap=True):
    """Belted tunic with a hem that swings; optional apron or shoulder strap."""
    def f(c, S, P, hip, sh, lean):
        import sprites_enemies2 as e2
        sw = P["sway"] * 0.9 * S
        low = [(hip[0] - 4.4 * S, hip[1] - 2.2 * S), (hip[0] + 4.3 * S, hip[1] - 2.2 * S), (hip[0] + 5.3 * S - sw, hip[1] + 4.8 * S),
               (hip[0] - 5.3 * S - sw, hip[1] + 4.8 * S)]
        tex_poly(c, low, "cloth", shade(col, 0.94), dark=0.42, light=1.15, seed=6)
        if hem:
            c.line([low[2], low[3]], hem, 0.8 * S)
        if apron:
            ap = [(hip[0] - 0.6 * S, hip[1] - 2.0 * S), (hip[0] + 4.2 * S, hip[1] - 2.0 * S), (hip[0] + 5.0 * S - sw, hip[1] + 6.2 * S),
                  (hip[0] - 0.8 * S - sw, hip[1] + 6.2 * S)]
            tex_poly(c, ap, "cloth", apron, dark=0.5, light=1.15, seed=8)
        if strap:
            e2.strap(c, e2.rot((hip[0] - 4.0 * S, hip[1] - 12.4 * S), hip, lean), e2.rot((hip[0] + 3.8 * S, hip[1] - 1.8 * S), hip, lean), S)
    return f


def _robe(c, S, P, hip, sh, lean):
    sw = P["sway"] * 1.2 * S
    hem = [(hip[0] - 4.8 * S, hip[1] - 2.0 * S), (hip[0] + 4.6 * S, hip[1] - 2.0 * S), (hip[0] + 6.2 * S - sw, hip[1] + 11.0 * S)]
    for k in range(6):
        t = k / 5
        hem.append((hip[0] + 5.6 * S - t * 12.0 * S - sw, hip[1] + (11.6 + (1.0 if k % 2 else -0.4)) * S))
    tex_poly(c, hem, "cloth", rgb("#5f543f"), dark=0.42, seed=8)
    c.line([(hip[0] + 1.6 * S, hip[1] - 1.0 * S), (hip[0] + 2.0 * S - sw * 0.5, hip[1] + 6.0 * S)], rgb("#c9b98e"), 0.7 * S)


_PL = rgb("#cfd6dc")
UNITS = {
    # the garrison: blue and steel, better armoured with every tower level
    "soldier1": dict(S=1.0, head="kettle", helm=STEEL, skin=SKIN, sleeve=BLUE, trou=rgb("#6b4a2c"), torso=("cloth", BLUE),
                     details=_tunic(BLUE, rgb("#e8d9a8")), fw="spear", shield=("round", rgb("#2b5cae"), rgb("#f0c75a")),
                     bracer=LEATHER, boot=BOOT, cuff=LEATHER, seed=3),
    "soldier2": dict(S=1.02, head="nasal", helm=STEEL, skin=SKIN, beard=rgb("#5a3a22"), sleeve=rgb("#9aa2aa"), trou=rgb("#5a4a3c"),
                     torso=("mail", STEEL), details=_tabard(rgb("#2d66c0"), None, GOLD), fw="sword",
                     shield=("kite", rgb("#2a5cb4"), rgb("#f0c75a")), bracer=LEATHER, boot=BOOT, cuff=LEATHER, knee=STEEL, seed=5),
    "soldier3": dict(S=1.04, head="knight", helm=_PL, skin=SKIN, sleeve=_PL, trou=DSTEEL, shin=_PL, torso=("plain", _PL),
                     details=_tabard(rgb("#2a62bd"), GOLD, GOLD), fw="sword", shield=("kite", rgb("#2356b0"), rgb("#f3cd60")),
                     pauldron=_PL, knee=_PL, boot=DSTEEL, cape=rgb("#1f4c9c"), cape_len=14, seed=7),
    "guard": dict(S=1.08, head="knight", helm=rgb("#aab3bd"), skin=SKIN, sleeve=rgb("#aab3bd"), trou=DSTEEL, shin=rgb("#aab3bd"),
                  torso=("plain", rgb("#aab3bd")), details=_tabard(rgb("#4a5868"), GOLD), fw="sword",
                  shield=("big", rgb("#3e4c5e"), rgb("#e6bd55")), pauldron=rgb("#c3cad1"), knee=rgb("#c3cad1"), boot=DSTEEL,
                  limb_w=1.12, chest=6.6, waist=4.8, stride=0.85, seed=9),
    "blade": dict(S=1.04, head="spike", helm=rgb("#c8ccd0"), skin=SKIN, beard=rgb("#2a1a12"), sleeve=rgb("#8e241c"),
                  trou=rgb("#3a2a22"), torso=("mail", rgb("#9ea4aa")), details=_tabard(rgb("#8e241c"), GOLD), fw="saber", bw="saber",
                  bw_angles=lambda P: _off_blade(P), bracer=rgb("#5a4632"), pauldron=rgb("#9ea4aa"), boot=rgb("#2a1e16"),
                  cape=rgb("#5a1712"), cape_len=13, seed=11),
    # gold-bought mercenaries: blackened plate, gold-trimmed black surcoat, horned helm
    "merc": dict(S=1.12, head="knight", helm=rgb("#6e6a66"), rivet=rgb("#d9a93c"), horns=True, skin=SKIN, sleeve=rgb("#6e6a66"),
                 trou=rgb("#3a3430"), shin=rgb("#5e5a56"), torso=("plain", rgb("#6e6a66")), details=_tabard(rgb("#2a2422"), rgb("#d9a93c"), rgb("#d9a93c")),
                 fw="longsword", shield=("big", rgb("#2a2220"), rgb("#d9a93c")), pauldron=rgb("#7e7a76"), knee=rgb("#7e7a76"),
                 boot=rgb("#3a3532"), cape=rgb("#5c1a14"), cape_trim=rgb("#d9a93c"), cape_len=15, limb_w=1.12, chest=6.6, waist=4.8, seed=13),
    # roadside hermit healer: hooded robe, gnarled staff, slightly stooped and small
    "hermit": dict(S=0.94, hunch=0.12, head="hermit", hood=rgb("#574c3d"), skin=SKIN, sleeve=rgb("#6b5f4c"), trou=rgb("#4b4236"),
                   torso=("cloth", rgb("#6b5f4c")), details=_robe, fw="gnarled", belt=False, stride=0.75, seed=15),
    "militia": dict(S=0.98, head="cap", hat=rgb("#6b4c32"), skin=SKIN, beard=rgb("#6a4526"), sleeve=rgb("#c9b48c"), fore=SKIN,
                    trou=rgb("#6b4a2c"), torso=("cloth", rgb("#a5713a")), details=_tunic(rgb("#a5713a"), None, None, True), fw="pitchfork",
                    boot=BOOT, seed=17),
    # Commander Ihsan: polished plate, royal-blue cape, raised visor, red plume
    "hero": dict(S=1.18, head="knight", open=True, helm=rgb("#dfe4e8"), plume=rgb("#cf3226"), skin=SKIN, beard=rgb("#3a2416"),
                 sleeve=rgb("#dde2e6"), trou=DSTEEL, shin=rgb("#dde2e6"), torso=("plain", rgb("#dde2e6")),
                 details=_tabard(rgb("#2559b0"), rgb("#efc252"), rgb("#efc252")), fw="longsword", pauldron=rgb("#efe9d8"),
                 knee=rgb("#efc252"), boot=rgb("#8b939c"), cape=rgb("#1d469a"), cape_trim=rgb("#efc252"), cape_len=17,
                 chest=6.8, waist=4.7, limb_w=1.08, buckle=rgb("#efc252"), seed=19, w=72, h=72),
}


def _off_blade(P):
    """The second sabre of the dual wielders strikes on the off beat."""
    if P["atk"] >= 0:
        return [(1.1, 1.6, 1.5), (2.7, 3.2, -0.6), (1.3, 1.5, 1.95)][P["atk"]]
    return 0.2 - P["arms"] * 0.8, 0.9 - P["arms"] * 0.5, 1.1


VILLAGERS = {
    "vil_a": dict(S=0.94, head="hair", hat=rgb("#3b2a1c"), skin=SKIN, beard=rgb("#3b2a1c"), sleeve=rgb("#c8b893"), fore=SKIN,
                  trou=rgb("#4f3b28"), torso=("cloth", rgb("#7a5a36")), details=_tunic(rgb("#7a5a36")), boot=BOOT, seed=21),
    "vil_b": dict(S=0.90, head="scarf", hat=rgb("#d9c79a"), skin=rgb("#e3ae86"), sleeve=rgb("#8e3a2c"), trou=rgb("#5a3428"),
                  torso=("cloth", rgb("#8e3a2c")), skirt=rgb("#7c3226"), skirt_len=11.0, details=_tunic(rgb("#8e3a2c"), None, rgb("#d8cdb2"), False),
                  boot=BOOT, stride=0.8, chest=5.2, waist=3.8, seed=23),
    "vil_c": dict(S=0.92, head="cap", hat=rgb("#6b4c32"), skin=SKIN, sleeve=rgb("#5d6a3e"), trou=rgb("#463a2c"),
                  torso=("cloth", rgb("#5d6a3e")), details=_tunic(rgb("#5d6a3e"), rgb("#c9b98e")), boot=BOOT, seed=25),
    "vil_d": dict(S=0.88, head="scarf", hat=rgb("#b8473a"), skin=rgb("#e3ae86"), sleeve=rgb("#3f5874"), trou=rgb("#3e352c"),
                  torso=("cloth", rgb("#3f5874")), skirt=rgb("#374d66"), skirt_len=11.0, details=_tunic(rgb("#3f5874"), None, None, False),
                  boot=BOOT, stride=0.8, chest=5.2, waist=3.8, seed=27),
}
FRAMES = ["w%d" % k for k in range(8)] + ["i0", "a0", "a1", "a2"]


def draw_humanoid(name, frame):
    import sprites_enemies2 as e2
    return e2.hum(frame, UNITS.get(name) or VILLAGERS[name])


def _job(a):
    return draw_humanoid(*a)


def _all(names, frames, pmap):
    out = {}
    jobs = [(n, f) for n in names for f in frames]
    for (n, f), r in zip(jobs, pmap(_job, jobs)):
        out["%s_%s" % (n, f)] = r
    for n in names:
        out["%s_dead" % n] = dead_frame(*out["%s_i0" % n])
    return out


def all_villagers(pmap=map):
    """Unarmed townsfolk for the village inside the walls: walk frames, standing and a fallen pose."""
    return _all(VILLAGERS, FRAMES[:9], pmap)


def all_units(pmap=map):
    """Returns {sprite_name: (image, anchor)}."""
    return _all(UNITS, FRAMES, pmap)
