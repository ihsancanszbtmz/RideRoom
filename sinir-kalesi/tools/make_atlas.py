"""Packs every sprite into assets/art/atlas.png + atlas.json.

JSON: name -> [x, y, w, h, anchor_x, anchor_y] in atlas pixels (2x display).
Extra per-sprite data (e.g. tower top height) goes into "meta".
"""
import json
import multiprocessing
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(__file__))
import levelgeo as lg
import sprites_enemies
import sprites_enemies2
import sprites_heroes
import sprites_units
import sprites_world

OUT = os.path.join(lg.ROOT, "assets", "art")
PAD = 2
ATLAS_W = 4096


def main():
    sprites = {}
    meta = {}
    with multiprocessing.Pool() as pool:     # figures are drawn in parallel
        def pmap(fn, jobs):
            return pool.map(fn, jobs, chunksize=4)
        for part in (sprites_units.all_units, sprites_enemies.all_enemies, sprites_enemies2.all_enemies,
                     sprites_heroes.all_heroes, sprites_units.all_villagers):
            sprites.update(part(pmap))
    sprites_heroes.write_portraits(OUT)
    for k, v in sprites_world.all_world().items():
        if len(v) == 3:
            meta[k] = v[2]
        sprites[k] = v[:2]
    # crop to content, keep anchors
    items = []
    alias = {}      # identical frames (flyers have no stand of their own) share one patch
    seen = {}
    for name, (im, (ax, ay)) in sprites.items():
        bb = im.getbbox() or (0, 0, 1, 1)
        if name == "white":
            bb = (0, 0, im.size[0], im.size[1])
        crop = im.crop(bb)
        h_ = (crop.size, crop.tobytes())
        if h_ in seen:
            alias[name] = (seen[h_], ax - bb[0], ay - bb[1])
            continue
        seen[h_] = name
        items.append((name, crop, ax - bb[0], ay - bb[1]))
    items.sort(key=lambda t: (-t[1].size[1], t[0]))
    x = y = 0
    row_h = 0
    places = {}
    for name, im, ax, ay in items:
        w, h = im.size
        if x + w + PAD > ATLAS_W:
            x = 0
            y += row_h + PAD
            row_h = 0
        places[name] = (x, y, w, h, ax, ay)
        x += w + PAD
        row_h = max(row_h, h)
    for name, (src, ax, ay) in alias.items():
        places[name] = places[src][:4] + (ax, ay)
    H = y + row_h
    H2 = (H + 3) // 4 * 4   # no power-of-two padding needed (GLES3), multiple of 4 for compression
    atlas = Image.new("RGBA", (ATLAS_W, H2), (0, 0, 0, 0))
    for name, im, ax, ay in items:
        px, py = places[name][:2]
        atlas.paste(im, (px, py))
    os.makedirs(OUT, exist_ok=True)
    atlas.save(os.path.join(OUT, "atlas.png"), compress_level=7)
    data = {"size": [ATLAS_W, H2], "sprites": {k: [round(v, 1) if isinstance(v, float) else v for v in p]
                                                for k, p in places.items()}, "meta": meta}
    with open(os.path.join(OUT, "atlas.json"), "w") as f:
        json.dump(data, f, separators=(",", ":"))
    print("atlas %dx%d, %d sprites, used height %d" % (ATLAS_W, H2, len(places), H))


if __name__ == "__main__":
    main()
