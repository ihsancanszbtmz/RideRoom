"""Campaign level data: paths, build spots and waves for the 12 battles.

Levels 1, 4 and 10 keep their hand-placed build spots; the others get spots
from place_spots(), a greedy search for plots that cover the most road while
keeping clear of the HUD, the river, pools and each other. Waves are written
here so the whole campaign's pacing can be read in one place.

    python3 tools/make_levels.py          # rewrite data/levels/*.json
"""
import json
import math
import os
import sys

sys.path.insert(0, os.path.dirname(__file__))
import levelgeo as lg


def G(e, n, gap=1.0, delay=0.0, path=0):
    return {"e": e, "n": n, "gap": gap, "delay": delay, "path": path}


def W(*groups):
    return {"groups": list(groups)}


def approach(gy):
    """The last stretch of every road: level into the castle gate at (1262, gy)."""
    return [[1212, gy], [1236, gy], [1460, gy]]


# ---------------------------------------------------------------- spot placement

def place_spots(lv, count, min_gap=92, seed_spots=()):
    polys = lg.level_paths(lv)
    road = [p for poly in polys for p in poly[::2] if -20 < p[0] < 1260]
    weight = [1.0] * len(road)
    river = lg.catmull(lv["river"]) if "river" in lv else None
    pools = lv.get("pools", [])
    gx, gy = lv["gate"]
    cands = []
    for x in range(60, 1226, 8):
        for y in range(92, 684, 8):
            d = min(lg.dist_to_poly((x, y), poly) for poly in polys)
            if not 60 <= d <= 108:
                continue
            if any(z[0] - 34 < x < z[2] + 34 and z[1] - 34 < y < z[3] + 34 for z in lg.HUD_ZONES):
                continue
            if river and lg.dist_to_poly((x, y), river) < 62:
                continue
            if any(math.hypot(x - px, y - py) < pr + 34 for px, py, pr in pools):
                continue
            if x > gx - 70 and abs(y - gy) < 120:
                continue   # the castle yard
            cands.append((x, y))
    spots = [list(s) for s in seed_spots]
    for s in spots:
        for i, q in enumerate(road):
            if math.hypot(q[0] - s[0], q[1] - s[1]) < 150:
                weight[i] *= 0.55
    while len(spots) < count:
        best, bs = None, 0.0
        for c in cands:
            if any(math.hypot(c[0] - s[0], c[1] - s[1]) < min_gap for s in spots):
                continue
            sc = sum(w for q, w in zip(road, weight) if math.hypot(q[0] - c[0], q[1] - c[1]) < 150)
            if sc > bs:
                best, bs = c, sc
        if best is None:
            break
        spots.append(list(best))
        for i, q in enumerate(road):
            if math.hypot(q[0] - best[0], q[1] - best[1]) < 150:
                weight[i] *= 0.55
    return spots


def hero_on_road(lv, frac=0.55):
    poly = lg.level_paths(lv)[0]
    seg = [math.hypot(poly[i + 1][0] - poly[i][0], poly[i + 1][1] - poly[i][1]) for i in range(len(poly) - 1)]
    total = sum(seg)
    acc = 0.0
    for i, s in enumerate(seg):
        if acc + s >= total * frac:
            p = poly[i]
            return [round(p[0]), round(p[1])]
        acc += s
    return list(map(round, poly[-1]))


# ---------------------------------------------------------------- the campaign

NEW = {}

NEW[2] = dict(name="Harman Yolu", theme="meadow", start_gold=280, wave_gap=20, spots=12, gate=[1262, 420],
    paths=[[[-260, 150], [-40, 150], [120, 160], [260, 230], [300, 360], [220, 480], [260, 600], [420, 640],
            [560, 560], [600, 420], [560, 290], [620, 170], [780, 140], [900, 220], [920, 360], [1000, 450],
            [1120, 440]] + approach(420)],
    waves=[W(G("bandit", 8, 1.1)),
           W(G("bandit", 6), G("raider", 4, 1.2, 4)),
           W(G("wolf", 8, 0.7), G("crow", 4, 1.0, 5)),
           W(G("raider", 8, 0.9), G("shield", 3, 1.6, 6)),
           W(G("bandit", 12, 0.8), G("crow", 6, 0.9, 6)),
           W(G("shield", 5, 1.4), G("raider", 8, 0.9, 5), G("wolf", 8, 0.6, 10)),
           W(G("ogre", 1), G("bandit", 12, 0.8, 3), G("crow", 8, 0.8, 8)),
           W(G("raider", 12, 0.8), G("shield", 6, 1.3, 4), G("shaman", 2, 3, 8)),
           W(G("ogre", 2, 6), G("raider", 14, 0.7, 2), G("shield", 6, 1.2, 8), G("crow", 8, 0.8, 12))])

NEW[3] = dict(name="Eşkıya Korusu", theme="meadow", start_gold=340, wave_gap=21, spots=14, gate=[1262, 300],
    paths=[[[-260, 120], [-40, 120], [150, 130], [300, 200], [420, 300], [560, 330], [700, 300], [800, 380],
            [880, 500], [1000, 520], [1100, 420], [1150, 320]] + approach(300),
           [[-260, 600], [-40, 600], [150, 590], [300, 520], [420, 420], [560, 330], [700, 300], [800, 380],
            [880, 500], [1000, 520], [1100, 420], [1150, 320]] + approach(300)],
    waves=[W(G("bandit", 6, 1.0, 0, 0), G("bandit", 6, 1.0, 3, 1)),
           W(G("raider", 6, 1.0, 0, 0), G("wolf", 8, 0.7, 2, 1)),
           W(G("shield", 4, 1.5, 0, 0), G("shaman", 2, 2, 4, 0), G("bandit", 10, 0.8, 0, 1)),
           W(G("crow", 8, 0.8, 0, 0), G("raider", 8, 0.9, 2, 1)),
           W(G("wolf", 10, 0.6, 0, 0), G("shield", 5, 1.4, 0, 1), G("shaman", 2, 2, 6, 1)),
           W(G("ogre", 1, 1, 0, 0), G("raider", 10, 0.8, 0, 1), G("crow", 6, 0.8, 8, 0)),
           W(G("shield", 8, 1.2, 0, 0), G("bandit", 14, 0.7, 0, 1), G("shaman", 3, 2, 6, 0)),
           W(G("raider", 14, 0.7, 0, 0), G("wolf", 14, 0.5, 2, 1), G("crow", 10, 0.7, 6, 0)),
           W(G("ogre", 2, 5, 0, 0), G("ogre", 1, 1, 4, 1), G("bandit", 16, 0.6, 2, 1), G("shaman", 3, 2, 8, 0)),
           W(G("shield", 10, 1.0, 0, 0), G("raider", 16, 0.7, 0, 1), G("crow", 12, 0.6, 8, 0)),
           W(G("brigand", 1, 1, 6, 0), G("bandit", 16, 0.7, 0, 1), G("raider", 10, 0.8, 0, 0),
             G("shield", 6, 1.2, 12, 1))])

NEW[5] = dict(name="Sazlık Geçidi", theme="river", start_gold=380, wave_gap=21, spots=13, gate=[1262, 200],
    paths=[[[-260, 560], [-40, 560], [140, 540], [300, 460], [380, 330], [330, 200], [420, 110], [600, 130],
            [700, 250], [720, 400], [760, 560], [900, 620], [1040, 560], [1080, 420], [1040, 290],
            [1100, 210]] + approach(200)],
    river=[[880, -40], [900, 150], [850, 330], [910, 480], [890, 760]],
    waves=[W(G("bandit", 8, 1.0), G("slinger", 3, 1.5, 5)),
           W(G("crow", 10, 0.8)),
           W(G("talisman", 3, 1.6), G("raider", 8, 0.9, 3)),
           W(G("wolf", 12, 0.6), G("crow", 8, 0.8, 4)),
           W(G("wyvern", 2, 4), G("bandit", 12, 0.8, 2)),
           W(G("talisman", 5, 1.4), G("shield", 5, 1.4, 4), G("slinger", 6, 1.0, 8)),
           W(G("crow", 16, 0.6), G("wyvern", 2, 4, 8)),
           W(G("raider", 14, 0.7), G("talisman", 6, 1.2, 6), G("shaman", 3, 2, 10)),
           W(G("wyvern", 4, 3), G("ogre", 2, 6, 6), G("slinger", 8, 0.9, 4)),
           W(G("crow", 20, 0.5), G("wyvern", 5, 3, 6), G("talisman", 8, 1.0, 2), G("shield", 8, 1.1, 10))])

NEW[6] = dict(name="Taş Köprüler", theme="river", start_gold=420, wave_gap=22, spots=15, gate=[1262, 480],
    paths=[[[-260, 140], [-40, 140], [180, 150], [320, 240], [380, 380], [500, 450], [640, 420], [760, 330],
            [880, 300], [980, 380], [1020, 500], [1100, 540]] + approach(480),
           [[-260, 600], [-40, 600], [200, 605], [360, 560], [500, 450], [640, 420], [760, 330],
            [880, 300], [980, 380], [1020, 500], [1100, 540]] + approach(480)],
    river=[[720, -40], [690, 150], [700, 330], [770, 500], [740, 760]],
    waves=[W(G("bandit", 8, 1.0, 0, 0), G("raider", 6, 1.0, 2, 1)),
           W(G("pikeman", 3, 2.0, 0, 0), G("wolf", 10, 0.6, 2, 1)),
           W(G("slinger", 6, 1.1, 0, 0), G("shield", 6, 1.3, 0, 1)),
           W(G("crow", 10, 0.7, 0, 0), G("pikeman", 4, 1.8, 0, 1), G("talisman", 3, 1.6, 6, 0)),
           W(G("ram", 1, 1, 0, 0), G("raider", 12, 0.8, 2, 1)),
           W(G("ogre", 2, 6, 0, 0), G("shaman", 4, 1.6, 0, 1), G("slinger", 6, 1.0, 4, 1)),
           W(G("pikeman", 6, 1.5, 0, 0), G("talisman", 5, 1.4, 0, 1), G("wyvern", 2, 4, 8, 0)),
           W(G("ram", 2, 8, 0, 1), G("raider", 16, 0.6, 0, 0), G("crow", 12, 0.6, 6, 1)),
           W(G("ogre", 3, 5, 0, 0), G("pikeman", 6, 1.4, 0, 1), G("shaman", 4, 1.6, 6, 0)),
           W(G("wyvern", 4, 3, 0, 0), G("slinger", 10, 0.8, 0, 1), G("shield", 10, 1.0, 6, 0)),
           W(G("ram", 2, 8, 0, 0), G("ogre", 2, 6, 0, 1), G("raider", 18, 0.6, 4, 0), G("talisman", 6, 1.2, 8, 1)),
           W(G("giant", 1, 1, 4, 0), G("pikeman", 8, 1.3, 0, 1), G("shaman", 4, 1.6, 10, 0),
             G("crow", 14, 0.6, 10, 1))])

NEW[7] = dict(name="Sisli Bataklık", theme="marsh", start_gold=420, wave_gap=21, spots=14, gate=[1262, 360],
    paths=[[[-260, 360], [-40, 360], [120, 340], [220, 220], [380, 150], [540, 200], [580, 330], [480, 450],
            [420, 580], [560, 650], [720, 600], [780, 470], [760, 330], [840, 190], [1000, 160], [1100, 250],
            [1130, 340]] + approach(360)],
    pools=[[300, 500, 52], [1000, 560, 70], [660, 90, 36], [640, 440, 40]],
    waves=[W(G("bandit", 10, 0.9), G("beetle", 2, 2, 6)),
           W(G("raider", 10, 0.8), G("wolf", 8, 0.6, 4)),
           W(G("beetle", 6, 1.6), G("crow", 8, 0.8, 4)),
           W(G("troll", 1), G("shaman", 3, 2, 3), G("bandit", 12, 0.8, 4)),
           W(G("talisman", 5, 1.4), G("beetle", 6, 1.4, 4), G("slinger", 6, 1.0, 8)),
           W(G("troll", 2, 5), G("raider", 14, 0.7, 3)),
           W(G("pikeman", 5, 1.6), G("beetle", 8, 1.2, 6), G("crow", 12, 0.6, 4)),
           W(G("troll", 2, 5), G("talisman", 6, 1.2, 2), G("wyvern", 2, 4, 10)),
           W(G("beetle", 12, 1.0), G("ogre", 2, 6, 6), G("slinger", 8, 0.9, 4)),
           W(G("troll", 3, 5), G("shield", 10, 1.0, 2), G("shaman", 4, 1.6, 8)),
           W(G("troll", 3, 5), G("beetle", 12, 0.9, 4), G("pikeman", 6, 1.4, 8), G("wyvern", 3, 4, 12))])

NEW[8] = dict(name="Batık Mabet", theme="marsh", start_gold=460, wave_gap=22, spots=15, gate=[1262, 560],
    paths=[[[-260, 180], [-40, 180], [160, 200], [300, 300], [460, 300], [600, 220], [760, 200], [880, 300],
            [900, 440], [1000, 540], [1110, 560]] + approach(560),
           [[-260, 560], [-40, 560], [150, 560], [300, 470], [460, 470], [620, 540], [760, 620], [900, 610],
            [1000, 540], [1110, 560]] + approach(560)],
    pools=[[560, 380, 48], [140, 380, 40], [1040, 300, 60]],
    waves=[W(G("skeleton", 12, 0.7, 0, 0), G("bandit", 8, 0.9, 2, 1)),
           W(G("digger", 4, 1.6, 0, 0), G("raider", 8, 0.9, 0, 1)),
           W(G("necro", 1, 1, 0, 0), G("shield", 6, 1.3, 0, 1), G("skeleton", 8, 0.7, 4, 1)),
           W(G("beetle", 6, 1.4, 0, 0), G("digger", 6, 1.3, 0, 1), G("crow", 8, 0.8, 6, 0)),
           W(G("necro", 2, 6, 0, 0), G("troll", 1, 1, 2, 1), G("raider", 10, 0.8, 4, 1)),
           W(G("digger", 8, 1.1, 0, 1), G("talisman", 5, 1.4, 0, 0), G("slinger", 6, 1.0, 6, 1)),
           W(G("necro", 2, 6, 0, 1), G("pikeman", 5, 1.6, 0, 0), G("raider", 12, 0.7, 6, 0)),
           W(G("troll", 2, 5, 0, 0), G("digger", 10, 1.0, 0, 1), G("wyvern", 2, 4, 10, 0)),
           W(G("necro", 3, 5, 0, 0), G("beetle", 10, 1.0, 0, 1), G("shaman", 4, 1.6, 6, 0)),
           W(G("ogre", 3, 5, 0, 1), G("digger", 12, 0.9, 0, 0), G("crow", 14, 0.6, 6, 1)),
           W(G("necro", 3, 5, 0, 1), G("troll", 3, 5, 0, 0), G("talisman", 8, 1.1, 6, 1)),
           W(G("necro", 4, 5, 0, 0), G("digger", 14, 0.8, 0, 1), G("troll", 2, 6, 8, 0), G("pikeman", 8, 1.3, 8, 1),
             G("wyvern", 4, 3, 14, 0))])

NEW[9] = dict(name="Cadı Kuyusu", theme="marsh", start_gold=500, wave_gap=22, spots=15, gate=[1262, 250],
    paths=[[[-260, 620], [-40, 620], [160, 600], [280, 500], [240, 370], [320, 250], [480, 200], [600, 280],
            [620, 420], [720, 520], [880, 540], [980, 440], [940, 300], [1000, 190], [1120, 200]] + approach(250)],
    pools=[[460, 420, 56], [800, 380, 44], [1100, 560, 70], [120, 200, 50]],
    waves=[W(G("skeleton", 16, 0.6), G("bandit", 8, 0.9, 4)),
           W(G("digger", 6, 1.3), G("beetle", 4, 1.6, 4)),
           W(G("necro", 2, 5), G("raider", 10, 0.8, 4)),
           W(G("troll", 2, 5), G("crow", 10, 0.7, 3)),
           W(G("talisman", 6, 1.3), G("digger", 8, 1.1, 4), G("slinger", 6, 1.0, 8)),
           W(G("pikeman", 6, 1.5), G("necro", 2, 5, 4)),
           W(G("beetle", 12, 1.0), G("wyvern", 3, 4, 6)),
           W(G("troll", 3, 5), G("shaman", 5, 1.5, 4), G("raider", 14, 0.7, 8)),
           W(G("necro", 3, 5), G("digger", 12, 0.9, 3), G("crow", 14, 0.6, 8)),
           W(G("ogre", 3, 5), G("pikeman", 8, 1.3, 4), G("talisman", 6, 1.2, 8)),
           W(G("troll", 4, 5), G("beetle", 14, 0.9, 4), G("wyvern", 4, 3, 10)),
           W(G("necro", 4, 5), G("digger", 14, 0.8), G("ram", 2, 8, 8), G("slinger", 10, 0.8, 6)),
           W(G("witch", 1, 1, 6), G("troll", 3, 6), G("beetle", 10, 1.0, 4), G("pikeman", 8, 1.3, 12),
             G("wyvern", 4, 3, 14))])

NEW[11] = dict(name="Buzul Geçidi", theme="snow", start_gold=520, wave_gap=22, spots=15, gate=[1262, 330],
    paths=[[[-260, 130], [-40, 130], [200, 140], [380, 220], [480, 330], [620, 360], [760, 330], [880, 420],
            [980, 560], [1100, 540], [1160, 420]] + approach(330),
           [[-260, 600], [-40, 600], [200, 600], [360, 530], [480, 420], [620, 360], [760, 330], [880, 420],
            [980, 560], [1100, 540], [1160, 420]] + approach(330)],
    waves=[W(G("berserker", 4, 1.6, 0, 0), G("wolf", 12, 0.6, 2, 1)),
           W(G("pikeman", 5, 1.6, 0, 0), G("raider", 12, 0.8, 0, 1)),
           W(G("wyvern", 3, 4, 0, 0), G("crow", 12, 0.6, 0, 1)),
           W(G("ram", 1, 1, 0, 0), G("berserker", 6, 1.3, 0, 1), G("shaman", 3, 2, 6, 0)),
           W(G("ogre", 3, 5, 0, 1), G("talisman", 6, 1.3, 0, 0)),
           W(G("digger", 10, 1.0, 0, 0), G("beetle", 8, 1.2, 0, 1)),
           W(G("necro", 2, 5, 0, 1), G("berserker", 10, 1.0, 0, 0), G("slinger", 8, 0.9, 6, 1)),
           W(G("wyvern", 5, 3, 0, 0), G("pikeman", 8, 1.3, 0, 1), G("crow", 16, 0.5, 6, 0)),
           W(G("troll", 3, 5, 0, 1), G("ram", 2, 8, 0, 0), G("raider", 16, 0.6, 4, 1)),
           W(G("ogre", 4, 5, 0, 0), G("berserker", 12, 0.9, 0, 1), G("shaman", 5, 1.5, 8, 0)),
           W(G("pikeman", 10, 1.1, 0, 0), G("talisman", 8, 1.1, 0, 1), G("wyvern", 4, 3, 8, 1)),
           W(G("ram", 3, 7, 0, 1), G("troll", 3, 5, 0, 0), G("digger", 14, 0.8, 6, 0), G("crow", 18, 0.5, 10, 1)),
           W(G("ogre", 4, 5, 0, 0), G("berserker", 14, 0.8, 0, 1), G("pikeman", 10, 1.1, 8, 0),
             G("wyvern", 6, 3, 10, 1), G("necro", 3, 5, 14, 0))])

NEW[12] = dict(name="Son Sur", theme="snow", start_gold=600, wave_gap=23, spots=16, gate=[1262, 420],
    paths=[[[-260, 110], [-40, 110], [180, 120], [340, 200], [420, 330], [560, 380], [700, 330], [820, 210],
            [980, 190], [1060, 300], [1040, 430], [1120, 460]] + approach(420),
           [[-260, 600], [-40, 600], [180, 600], [340, 550], [440, 470], [560, 380], [700, 330], [820, 210],
            [980, 190], [1060, 300], [1040, 430], [1120, 460]] + approach(420)],
    waves=[W(G("raider", 10, 0.8, 0, 0), G("berserker", 4, 1.6, 2, 1)),
           W(G("pikeman", 6, 1.5, 0, 0), G("wolf", 14, 0.5, 0, 1)),
           W(G("wyvern", 3, 4, 0, 1), G("talisman", 6, 1.3, 0, 0)),
           W(G("ram", 2, 8, 0, 0), G("slinger", 8, 0.9, 0, 1)),
           W(G("necro", 2, 5, 0, 0), G("troll", 2, 5, 0, 1), G("crow", 12, 0.6, 6, 0)),
           W(G("ogre", 3, 5, 0, 1), G("berserker", 10, 1.0, 0, 0)),
           W(G("digger", 12, 0.9, 0, 0), G("beetle", 10, 1.0, 0, 1), G("shaman", 4, 1.6, 6, 0)),
           W(G("wyvern", 5, 3, 0, 0), G("pikeman", 10, 1.2, 0, 1)),
           W(G("ram", 3, 7, 0, 1), G("troll", 3, 5, 0, 0), G("raider", 18, 0.6, 4, 0)),
           W(G("necro", 3, 5, 0, 1), G("ogre", 4, 5, 0, 0), G("talisman", 8, 1.1, 6, 1)),
           W(G("berserker", 16, 0.8, 0, 0), G("wyvern", 5, 3, 4, 1), G("shield", 12, 0.9, 8, 1)),
           W(G("troll", 4, 5, 0, 0), G("pikeman", 12, 1.0, 0, 1), G("crow", 20, 0.5, 8, 0)),
           W(G("ram", 3, 7, 0, 0), G("ogre", 4, 5, 0, 1), G("digger", 16, 0.7, 6, 0), G("necro", 3, 5, 10, 1)),
           W(G("wyvern", 8, 2.5, 0, 0), G("berserker", 16, 0.7, 0, 1), G("talisman", 10, 1.0, 8, 0),
             G("shaman", 5, 1.5, 12, 1)),
           W(G("warlord", 1, 1, 8, 0), G("ogre", 4, 5, 0, 1), G("pikeman", 12, 1.0, 4, 0),
             G("berserker", 14, 0.8, 12, 1), G("wyvern", 6, 3, 16, 0))])


# Changes to the three hand-made levels (renumbered 1, 4 and 10).
def patch_old(n, lv):
    if n == 4:
        lv.update(name="Değirmen Köprüsü", start_gold=340)
        w = lv["waves"]
        w[2]["groups"].append(G("slinger", 4, 1.3, 6, 1))
        w[5]["groups"].append(G("slinger", 6, 1.0, 6, 0))
        w[7]["groups"].append(G("raider", 8, 0.8, 4, 1))
        w[9]["groups"].append(G("slinger", 8, 0.9, 8, 1))
    if n == 10:
        lv.update(name="Kuzey Surları", start_gold=470)
        w = lv["waves"]
        w[4]["groups"].append(G("berserker", 4, 1.6, 6, 0))
        w[5]["groups"].append(G("wyvern", 2, 4, 8, 0))
        w[7]["groups"].append(G("pikeman", 5, 1.5, 6, 0))
        w[8]["groups"].append(G("berserker", 8, 1.1, 4, 0))
        w[9]["groups"].append(G("wyvern", 3, 4, 10, 0))
        w[10]["groups"].append(G("pikeman", 6, 1.4, 6, 0))
        w[11]["groups"] = [G("ram", 2, 8), G("berserker", 12, 0.9, 2), G("shield", 10, 1.0, 6),
                           G("ogre", 3, 5, 6), G("crow", 14, 0.6, 10), G("wyvern", 3, 4, 14)]
    return lv




# Enemy health multiplier per level, tuned with tools/diag_balance.gd (bot plays the
# campaign in order with the stars and hero XP it earned).
HP_TUNE = {2: 1.45, 4: 1.15, 5: 1.2, 6: 0.8, 7: 1.2, 8: 1.05, 9: 0.85, 10: 1.22, 11: 0.95, 12: 0.84}


def main():
    for n in range(1, 13):
        path = os.path.join(lg.LEVEL_DIR, "level_%02d.json" % n)
        if n in NEW:
            spec = dict(NEW[n])
            lv = {"id": n, "name": spec["name"], "theme": spec["theme"], "start_gold": spec["start_gold"],
                  "lives": 20, "wave_gap": spec["wave_gap"], "paths": spec["paths"], "gate": spec["gate"]}
            for k in ("river", "pools"):
                if k in spec:
                    lv[k] = spec[k]
            lv["spots"] = place_spots(lv, spec["spots"])
            lv["hero_start"] = hero_on_road(lv)
            lv["waves"] = spec["waves"]
        else:
            base = os.path.join(lg.ROOT, "tools", "levels_base", "level_%02d.json" % n)
            with open(base, encoding="utf-8") as f:
                lv = json.load(f)
            lv["id"] = n
            lv = patch_old(n, lv)
        lv.pop("hp", None)
        if n in HP_TUNE:
            lv["hp"] = HP_TUNE[n]
        with open(path, "w", encoding="utf-8") as f:
            json.dump(lv, f, ensure_ascii=False, indent=1)
        probs = lg.check_level(lv)
        print("level %2d %-18s spots %2d waves %2d %s" % (n, lv["name"], len(lv["spots"]), len(lv["waves"]),
                                                         ("PROBLEMS: " + "; ".join(probs)) if probs else "ok"))


if __name__ == "__main__":
    main()
