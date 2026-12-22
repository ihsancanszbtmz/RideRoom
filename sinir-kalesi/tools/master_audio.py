"""Final sound design pass: battle sounds layered from real recordings, 44.1 kHz.

    python3 tools/make_audio.py && python3 tools/import_cc0_audio.py && python3 tools/master_audio.py

Every clip in tools/cc0_audio_src/ is public domain (CC0), see CREDITS.md there.
Each sound here is a small mix: the recorded action (steel, wood, voice, fire),
a low body for weight where something heavy lands, and a short outdoor tail.
The loudness of the sound it replaces is kept, so autoload/sfx.gd stays the mix.
"""
import os
import subprocess
import sys
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "cc0_audio_src")
OUT = os.path.join(HERE, "..", "assets", "audio")
SR = 44100
RNG = np.random.default_rng(5)


def decode(path, rate=1.0):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "1", "-ar", str(int(SR / rate)), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    return np.frombuffer(raw, np.float32).astype(np.float64)


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def fade(x, out=0.05, inn=0.001):
    x = x.copy()
    n, m = min(len(x), max(1, int(out * SR))), min(len(x), max(1, int(inn * SR)))
    x[-n:] *= np.linspace(1, 0, n) ** 1.6
    x[:m] *= np.linspace(0, 1, m)
    return x


def band(x, lo=0.0, hi=1e9, soft=0.25):
    """Gentle band-pass in the frequency domain (soft = width of the slope in octaves x4)."""
    X = np.fft.rfft(x, len(x) + 2048)
    f = np.fft.rfftfreq(len(x) + 2048, 1 / SR) + 1e-6
    g = 1.0 / np.sqrt(1 + (lo / f) ** (2 / soft)) if lo > 0 else np.ones_like(f)
    g = g / np.sqrt(1 + (f / hi) ** (2 / soft))
    return np.fft.irfft(X * g)[: len(x)]


def rec(name, rate=1.0, t0=0.0, dur=None, lo=0.0, hi=1e9, out=0.05):
    """A recorded clip: trimmed, optionally cut, pitched and filtered, peak 1."""
    x = decode(os.path.join(SRC, name), rate)
    thr = 0.02 * np.max(np.abs(x))
    x = x[max(0, np.nonzero(np.abs(x) > thr)[0][0] - 60):]
    x = x[int(t0 * SR):]
    if dur:
        x = x[: int(dur * SR)]
    if lo > 0 or hi < 1e8:
        x = band(x, lo, hi)
    return norm(fade(x, min(out, len(x) / SR * 0.6)))


def old(name):
    return norm(decode(os.path.join(OUT, name + ".wav")))


def boom(dur, f0, f1, k=5.0):
    """Falling thump: the weight under a heavy landing. Driven, because a phone
    speaker plays nothing below ~250 Hz and only the overtones carry it there."""
    t = np.arange(int(dur * SR)) / SR
    f = f1 + (f0 - f1) * np.exp(-t * 14)
    env = np.exp(-t * k) * np.minimum(1, t * 400)
    s = np.sin(2 * np.pi * np.cumsum(f) / SR)
    return norm(0.55 * s * env + 0.45 * np.tanh(3.5 * (s + 0.25) * env) * env)


def string(f, dur, damp=0.9965, bright=0.5):
    """Plucked bowstring (Karplus-Strong): a low, tight, quickly dying twang."""
    n = int(SR / f)
    b = RNG.uniform(-1, 1, n)
    b = band(np.tile(b, 3), 0, 2500 + 5000 * bright)[n:2 * n]
    out = np.zeros(int(dur * SR))
    for i in range(len(out)):
        j = i % n
        out[i] = b[j]
        b[j] = damp * 0.5 * (b[j] + b[(j + 1) % n])
    return norm(out)


def mix(*parts):
    """mix((clip, gain, start seconds), ...)"""
    n = max(len(x) + int(t * SR) for x, _, t in parts)
    y = np.zeros(n)
    for x, g, t in parts:
        i = int(t * SR)
        y[i:i + len(x)] += x * g
    return y


def space(x, wet=0.12, size=0.35):
    """Short diffuse outdoor tail."""
    n = int(size * SR)
    ir = RNG.normal(0, 1, n) * np.exp(-np.linspace(0, 6.5, n))
    ir = band(ir, 180, 4200)
    ir[: int(0.012 * SR)] = 0
    m = len(x) + n
    w = np.fft.irfft(np.fft.rfft(x, m) * np.fft.rfft(ir, m), m)
    return np.pad(x, (0, n)) + norm(w) * np.max(np.abs(x)) * wet


def loud(x):
    w = int(0.12 * SR)
    if len(x) <= w:
        return np.sqrt(np.mean(x ** 2) + 1e-12)
    return np.sqrt(np.max(np.convolve(x ** 2, np.ones(w) / w, mode="valid")) + 1e-12)


def save(name, x, gain=1.0):
    """Same loudness as before; peaks are rounded off instead of clipped."""
    ref = loud(decode(os.path.join(OUT, name + ".wav")))
    # recordings with little above 300 Hz get overtones, so they are heard on a phone too
    x = norm(x)
    X = np.abs(np.fft.rfft(x)) ** 2
    if X[np.fft.rfftfreq(len(x), 1 / SR) > 300].sum() < 0.35 * X.sum():
        x = x * 0.75 + band(np.tanh(4.0 * x), 280, 5000) * 0.6
    end = np.nonzero(np.abs(x) > 0.003 * np.max(np.abs(x)))[0][-1]
    x = fade(x[: end + 1], 0.04)
    x = x * ref / loud(x) * gain
    over = np.abs(x) > 0.7
    x[over] = np.sign(x[over]) * (0.7 + 0.25 * np.tanh((np.abs(x[over]) - 0.7) / 0.25))
    return name, x


def write(name, x):
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
    print("%-12s %.2fs" % (name, len(x) / SR))


def fall(rate=1.0, mail=True):
    """A body going down: dull ground thud, then kit settling."""
    p = [(boom(0.22, 120 * rate, 48 * rate, 16), 0.9, 0.0), (rec("wood_falling_03.ogg", 0.7 * rate, hi=900), 0.8, 0.0)]
    if mail:
        p.append((rec("chain_03.ogg", 0.9 * rate, dur=0.5, hi=5000, out=0.3), 0.22, 0.03))
    return mix(*p)


def sounds():
    # --- bows: string twang + limb knock + the arrow's air
    for i, (f, sw, w) in enumerate(((98, "swish-1.wav", "wood_hit_03.ogg"), (108, "swish-2.wav", "wood_hit_06.ogg"),
                                    (91, "swish-3.wav", "wood_hit_09.ogg"))):
        yield save("bow%d" % i, space(mix((fade(string(f, 0.26, 0.985), 0.15), 0.75, 0.0), (rec(w, 1.25, dur=0.09, lo=250, out=0.06), 0.4, 0.0),
                                          (rec(sw, 1.15, dur=0.3, lo=500, out=0.2), 0.55, 0.012)), 0.05, 0.18))
    yield save("bow_draw", mix((rec("wood_squeak_01.ogg", 0.9, lo=300, out=0.2), 1.0, 0.0), (rec("creak1.ogg", 1.5, dur=0.35, lo=400, out=0.2), 0.4, 0.05)))
    # --- arrows landing
    yield save("arrow_hit0", mix((rec("hit_flesh_a.ogg"), 0.8, 0.0), (rec("wood_hit_04.ogg", 0.8, dur=0.12, hi=1800), 0.7, 0.0), (boom(0.08, 160, 80, 30), 0.5, 0.0)))
    yield save("arrow_hit1", mix((rec("hit_flesh_b.ogg", 0.95), 0.8, 0.0), (rec("wood_hit_05.ogg", 0.75, dur=0.12, hi=1600), 0.7, 0.0), (boom(0.08, 150, 75, 30), 0.5, 0.0)))
    yield save("arrow_armor", mix((rec("metal_hit_02.ogg", 1.1, dur=0.3, out=0.2), 0.8, 0.0), (rec("hit_steel_b.ogg"), 0.5, 0.0)))
    yield save("sling", mix((rec("rpg_swing.wav", 1.15, dur=0.3, out=0.15), 1.0, 0.0), (rec("wood_hit_06.ogg", 1.4, dur=0.06), 0.25, 0.1)))
    yield save("flask_throw", mix((rec("rpg_swing.wav", 0.95, dur=0.35, out=0.2), 1.0, 0.0), (rec("sfx100v2_glass_04.ogg", 1.2), 0.12, 0.02)))
    # --- steel
    for i, (a, b) in enumerate((("sword_clash.2.ogg", "hit_steel_a.ogg"), ("sword_clash.5.ogg", "hit_steel_b.ogg"), ("sword_clash.10.ogg", "metal_hit_04.ogg"))):
        yield save("clash%d" % i, space(mix((rec(a, dur=0.6, out=0.3), 1.0, 0.0), (rec(b, 0.95, out=0.1), 0.45, 0.004)), 0.10, 0.3))
    yield save("shield_up", space(mix((rec("metal_slam_01.ogg", 0.85), 0.9, 0.0), (boom(0.2, 140, 70, 14), 0.5, 0.0), (old("shield_up"), 0.35, 0.02)), 0.12))
    # --- voices: men, pitched a little lower than recorded, then the body falls
    for i, (f, r) in enumerate((("grunt_c.ogg", 0.80), ("grunt_k.ogg", 0.84), ("grunt_o.ogg", 0.82))):
        yield save("hurt%d" % i, rec(f, r, dur=0.42, hi=5500, out=0.16))
    for i, (f, r, d) in enumerate((("grunt_a.ogg", 0.80, 1.0), ("grunt_n.ogg", 0.82, 0.95), ("grunt_s.ogg", 0.90, 1.05))):
        yield save("die%d" % i, space(mix((rec(f, r, dur=d, hi=5200, out=0.4), 0.9, 0.0), (fall(1.0 - 0.06 * i), 0.55, d * 0.62)), 0.07))
    yield save("unit_die", space(mix((rec("grunt_r.ogg", 0.84, dur=0.8, hi=5200, out=0.3), 0.85, 0.0), (fall(), 0.6, 0.5),
                                     (rec("metal_falling_02.ogg", 0.8, hi=4500, out=0.4), 0.28, 0.52)), 0.08))
    yield save("hermit_die", space(mix((rec("grunt_q.ogg", 0.84, dur=0.9, hi=3800, out=0.5), 0.6, 0.0), (old("hermit_die"), 0.5, 0.35)), 0.2, 0.7))
    # --- beasts
    yield save("roar", space(mix((rec("troll_b.ogg", 0.78, out=0.4), 1.0, 0.0), (rec("monster_roar_cut.ogg", 1.1, dur=1.3, out=0.6), 0.55, 0.0)), 0.16, 0.6))
    yield save("ogre_die", space(mix((rec("troll_e.ogg", 0.76, dur=1.5, out=0.6), 1.0, 0.0), (boom(0.5, 85, 34, 7), 1.0, 1.05), (rec("stones_02.ogg", 0.7, hi=2500), 0.45, 1.08)), 0.12, 0.5))
    yield save("wolf_die", space(rec("wolf_monster_5.ogg", 1.22, dur=0.75, out=0.4), 0.06))
    yield save("boss", space(mix((old("boss"), 0.8, 0.0), (rec("monster_roar_cut.ogg", 0.9, dur=2.4, out=1.2), 0.8, 0.35), (boom(1.2, 70, 32, 3), 0.7, 0.0)), 0.18, 0.9))
    yield save("boss_die", space(mix((rec("monster_roar_cut.ogg", 0.85, dur=2.6, out=1.3), 1.0, 0.0), (boom(1.3, 80, 28, 3), 1.0, 1.9),
                                     (rec("metal_falling_01.ogg", 0.6, hi=4000, out=0.8), 0.45, 1.92), (rec("stones_03.ogg", 0.65, hi=3500), 0.4, 1.95)), 0.2, 0.9))
    yield save("step_heavy", mix((boom(0.3, 95, 38, 13), 1.0, 0.0), (rec("stomp_01.ogg", 0.75, hi=2200), 0.8, 0.0), (rec("stones_04.ogg", 0.8, hi=3000), 0.18, 0.03)))
    # --- siege and fire
    yield save("launch", space(mix((rec("creak1.ogg", 1.0, dur=0.3, out=0.1), 0.35, 0.0), (rec("wood_slam_02.ogg", 0.7), 1.0, 0.2), (boom(0.25, 130, 55, 14), 0.7, 0.2),
                                   (rec("rpg_swing.wav", 0.7, dur=0.5, out=0.25), 0.55, 0.22)), 0.1))
    yield save("explosion", space(mix((rec("cannon_02.ogg", 0.85, dur=1.5, out=0.8), 1.0, 0.0), (boom(0.7, 95, 32, 6), 0.8, 0.0), (rec("stones_03.ogg", 0.85, out=0.4), 0.45, 0.1)), 0.12, 0.5))
    yield save("crusher_hit", space(mix((rec("cannon_01.ogg", 0.62, out=0.9), 0.9, 0.0), (boom(1.0, 80, 26, 4.2), 1.0, 0.0), (rec("bfh1_rock_breaking_02.ogg", 0.8, out=0.5), 0.6, 0.03),
                                        (rec("stones_02.ogg", 0.75, out=0.4), 0.35, 0.35)), 0.14, 0.6))
    yield save("naphtha_hit", space(mix((rec("bang_06.ogg", 0.8, out=0.8), 0.8, 0.0), (rec("spell_fire_03.ogg", 0.85, out=0.9), 0.75, 0.05), (boom(0.6, 90, 36, 7), 0.7, 0.0),
                                        (rec("sfx100v2_glass_02.ogg", 0.9, lo=600), 0.2, 0.0)), 0.1, 0.4))
    yield save("fire_shot", mix((rec("spell_fire_07.ogg", 1.05, out=0.3), 0.8, 0.0), (rec("swish-2.wav", 0.9, lo=300), 0.45, 0.0), (fade(string(98, 0.2, 0.985), 0.12), 0.3, 0.0)))
    yield save("fire_hit", mix((rec("spell_fire_01.ogg", 1.0, dur=0.85, out=0.45), 1.0, 0.0), (boom(0.2, 120, 60, 16), 0.45, 0.0)))
    yield save("thunder", space(mix((rec("bang_03.ogg", 1.35, dur=0.4, lo=700, out=0.3), 1.1, 0.0), (rec("sfx100v2_thunder_01.ogg", 1.25, dur=1.2, lo=350, out=0.8), 0.8, 0.02), (rec("sfx100v2_thunder_01.ogg", 1.0, dur=2.0, out=1.1), 1.0, 0.03), (boom(0.8, 75, 30, 5), 0.25, 0.02)), 0.15, 0.8))
    # --- ice and poison
    yield save("ice_hit", mix((rec("icespells_ice.wav", 1.1, dur=0.7, out=0.35), 1.0, 0.0), (rec("sfx100v2_glass_01.ogg", 1.25, lo=900), 0.35, 0.0)))
    yield save("poison_hit", mix((rec("sfx100v2_glass_03.ogg", 1.0, lo=500, out=0.2), 0.6, 0.0), (rec("slime_09.ogg", 0.9), 0.8, 0.04), (rec("bubble_01.ogg", 0.9), 0.5, 0.25)))
    # --- castle work, orders, gold
    yield save("build", space(mix((rec("wood_hammer_01.ogg", 0.95), 0.8, 0.0), (rec("wood_hammer_02.ogg"), 0.75, 0.19), (rec("wood_hammer_01.ogg", 1.05), 0.85, 0.38),
                                  (rec("item_stone_01.ogg", 0.8), 0.7, 0.55), (boom(0.25, 110, 50, 13), 0.6, 0.58)), 0.1))
    yield save("upgrade", space(mix((rec("item_stone_02.ogg", 0.75), 0.8, 0.0), (boom(0.22, 120, 55, 14), 0.5, 0.0), (rec("hammer_04.ogg", 1.0), 0.45, 0.14), (old("upgrade"), 0.6, 0.12)), 0.12))
    yield save("leak", space(mix((old("leak"), 0.8, 0.0), (rec("wood_breaking_01.ogg", 0.8), 0.7, 0.05), (boom(0.35, 100, 42, 10), 0.6, 0.05)), 0.1))
    yield save("burrow", mix((rec("stones_02.ogg", 0.9, hi=4200), 0.9, 0.0), (rec("stones_01.ogg", 0.7, hi=2800), 0.8, 0.15), (boom(0.25, 90, 45, 12), 0.4, 0.0)))
    yield save("raise", space(mix((old("raise"), 0.8, 0.0), (rec("item_wood_01.ogg", 1.1), 0.35, 0.3), (rec("item_wood_02.ogg", 1.2), 0.35, 0.52), (rec("item_wood_03.ogg", 1.0), 0.35, 0.7),
                                  (rec("stones_01.ogg", 0.7, hi=2600), 0.5, 0.1)), 0.2, 0.7))
    yield save("reinforce", space(mix((old("reinforce"), 0.5, 0.0), (rec("chain_03.ogg", 0.95), 0.6, 0.0), (rec("rpg_sword-unsheathe.wav", 1.0, dur=0.7, out=0.3), 0.6, 0.12), (rec("chain_01.ogg", 0.9), 0.5, 0.45)), 0.1))
    rain = [(rec("swish-%d.wav" % (1 + i % 3), RNG.uniform(0.8, 1.25), lo=500, out=0.1), RNG.uniform(0.3, 0.7), i * 0.07 + RNG.uniform(0, 0.04)) for i in range(16)]
    rain += [(rec("wood_hit_0%d.ogg" % (3 + i % 4), RNG.uniform(0.7, 1.0), dur=0.1, hi=2200), RNG.uniform(0.25, 0.55), 0.35 + i * 0.075 + RNG.uniform(0, 0.05)) for i in range(15)]
    yield save("rain", space(mix(*rain), 0.1))
    yield save("coin", rec("item_coins_02.ogg", 1.1, dur=0.4, out=0.25))
    yield save("sell", mix((rec("item_coins_04.ogg", 1.0, dur=0.9, out=0.4), 1.0, 0.0), (rec("item_wood_02.ogg", 0.8, hi=1500), 0.4, 0.0)))
    # --- interface: wood, leather and parchment
    yield save("click", mix((rec("wood_misc_02.ogg", 1.1, dur=0.09, hi=3200, out=0.06), 1.0, 0.0), (rec("lock_01.ogg", 1.2, dur=0.06, lo=900, hi=5000), 0.15, 0.0)))
    yield save("open", rec("book_02.ogg", 1.25, dur=0.4, out=0.2))
    yield save("deny", mix((rec("wood_hit_08.ogg", 0.7, dur=0.16, hi=1200), 1.0, 0.0), (rec("wood_hit_08.ogg", 0.62, dur=0.18, hi=1100), 0.9, 0.11)))


def music():
    """Orchestral loops at the loudness of the tracks they replace (about -19 LUFS)."""
    for src, dst in (("music_determined_pursuit.ogg", "music_battle"), ("music_bards_tale.ogg", "music_menu")):
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", os.path.join(SRC, src), "-c", "copy", os.path.join(OUT, dst + ".ogg")], check=True)


if __name__ == "__main__":
    for n, x in list(sounds()):
        write(n, x)
    music()
