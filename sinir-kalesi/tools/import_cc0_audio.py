"""Blend recorded CC0 sound effects into the game's sound set.

Run after make_audio.py (which writes the synthesized sounds):

    python3 tools/make_audio.py && python3 tools/import_cc0_audio.py

Every source clip lives in tools/cc0_audio_src/ and is public domain (CC0);
see tools/cc0_audio_src/CREDITS.md for where each came from.

Each target sound is either replaced by a recording or layered with one (the
synthesized body keeps the weight, the recording adds the real texture). The
result is matched to the loudness of the sound it replaces, so the in-game mix
(autoload/sfx.gd) stays balanced.
"""
import os
import subprocess
import wave

import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "cc0_audio_src")
OUT = os.path.join(HERE, "..", "assets", "audio")
SR = 22050


def load(name, rate=1.0):
    """Decode any clip to mono float at SR; rate > 1 plays it faster/higher."""
    raw = subprocess.run(
        ["ffmpeg", "-v", "error", "-i", os.path.join(SRC, name), "-ac", "1",
         "-ar", str(int(SR / rate)), "-f", "f32le", "-"],
        check=True, capture_output=True).stdout
    x = np.frombuffer(raw, np.float32).astype(np.float64)
    # trim leading silence
    thr = 0.02 * (np.max(np.abs(x)) + 1e-9)
    nz = np.nonzero(np.abs(x) > thr)[0]
    return x[max(0, nz[0] - 40):] if len(nz) else x


def read_wav(name):
    with wave.open(os.path.join(OUT, name + ".wav")) as w:
        a = np.frombuffer(w.readframes(w.getnframes()), np.int16).astype(np.float64) / 32767.0
    return a


def write_wav(name, x):
    x = np.clip(x, -1.0, 1.0)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def fit(x, dur, fade=0.06):
    """Cut to dur seconds with a fade-out; short fade-in to avoid clicks."""
    n = int(dur * SR)
    x = x[:n].copy() if len(x) > n else np.pad(x, (0, n - len(x)))
    f = min(len(x), int(fade * SR))
    x[-f:] *= np.linspace(1, 0, f) ** 1.5
    x[:32] *= np.linspace(0, 1, 32)
    return x


def loud(x):
    """Loudness proxy: RMS over the loudest 150 ms."""
    w = int(0.15 * SR)
    if len(x) <= w:
        return np.sqrt(np.mean(x ** 2) + 1e-12)
    c = np.convolve(x ** 2, np.ones(w) / w, mode="valid")
    return np.sqrt(np.max(c) + 1e-12)


def at(x, t, total):
    """Place x at t seconds inside a buffer of total seconds."""
    out = np.zeros(int(total * SR))
    i = int(t * SR)
    seg = x[: max(0, len(out) - i)]
    out[i:i + len(seg)] += seg
    return out


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def finish(name, x, ref_name=None, gain=1.0):
    """Match loudness to the synthesized sound this replaces, keep peaks < 0.95."""
    ref = read_wav(ref_name or name)
    x = x * (loud(ref) / loud(x)) * gain
    pk = np.max(np.abs(x))
    if pk > 0.95:
        x *= 0.95 / pk
    write_wav(name, x)
    print("cc0 %-12s %.2fs" % (name, len(x) / SR))


def layer(synth, rec, wr):
    """Synth body + recorded texture, both peak-normalized, weighted."""
    n = max(len(synth), len(rec))
    a = np.pad(norm(synth), (0, n - len(synth)))
    b = np.pad(norm(rec), (0, n - len(rec)))
    return (1 - wr) * a + wr * b


def main():
    # Melee: real blade-on-blade clashes.
    for i, f in enumerate(["sword_clash.2.ogg", "sword_clash.5.ogg", "sword_clash.10.ogg"]):
        finish("clash%d" % i, fit(load(f), 0.5, 0.15))
    # Arrows: the synth twang plus a real air swish.
    for i, f in enumerate(["swish-1.wav", "swish-2.wav", "swish-3.wav"]):
        s = read_wav("bow%d" % i)
        total = len(s) / SR
        finish("bow%d" % i, layer(s, at(fit(load(f), 0.2, 0.08), 0.03, total), 0.45), "bow%d" % i)
    # Arrow strikes: a dull thunk into wood/hide, a ping off mail.
    finish("arrow_hit0", fit(load("bfh1_wood_hit_01.ogg"), 0.22))
    finish("arrow_hit1", fit(load("bfh1_wood_hit_02.ogg"), 0.24))
    finish("arrow_armor", fit(load("bfh1_metal_hit_01.ogg", 1.15), 0.22))
    # Catapult: the arm creaks, then the sling whips through the air.
    creak = fit(load("creak1.ogg", 1.1), 0.42, 0.12)
    whip = fit(load("rpg_swing.wav", 0.8), 0.3, 0.1)
    old = read_wav("launch")
    total = max(len(old) / SR, 0.7)
    rec = at(norm(creak) * 0.8, 0.0, total) + at(norm(whip), 0.16, total)
    finish("launch", layer(old, rec, 0.65), "launch")
    # Stone impacts: synth boom underneath real rock breaking and scattering.
    for name, f, w in (("crusher_hit", "bfh1_rock_breaking_02.ogg", 0.5), ("explosion", "stones_01.ogg", 0.45)):
        s = read_wav(name)
        finish(name, layer(s, at(fit(load(f), min(1.0, len(s) / SR)), 0.0, len(s) / SR), w), name)
    # Fire: recorded flame spells.
    finish("fire_shot", fit(load("spell_fire_07.ogg", 1.1), 0.5, 0.15))
    finish("fire_hit", fit(load("spell_fire_06.ogg"), 0.75, 0.25))
    # Ice: a real crackle on impact, a long freeze for the ad power.
    finish("ice_hit", fit(load("icespells_ice.wav", 1.1), 0.7, 0.25))
    write_wav("freeze", np.zeros(10))  # placeholder so finish() has a reference level
    fr = fit(load("freeze_spell.wav"), 1.8, 0.5)
    ref = read_wav("ice_hit")
    write_wav("freeze", fr * (loud(ref) / loud(fr)) * 1.1)
    print("cc0 %-12s %.2fs" % ("freeze", len(fr) / SR))
    # Gold.
    finish("coin", fit(load("item_coins_01.ogg", 1.1), 0.3, 0.1))
    finish("sell", fit(load("coins-shake-01.wav"), 0.75, 0.25))
    # Building: carpenters' chops over the synth.
    s = read_wav("build")
    total = len(s) / SR
    chop = norm(fit(load("chop.ogg"), 0.22, 0.05))
    rec = at(chop, 0.0, total) + at(chop * 0.85, 0.2, total) + at(chop * 0.95, 0.42, total)
    finish("build", layer(s, rec, 0.5), "build")
    # Orders: mail and kit rustling as men move out; steel drawn for reinforcements.
    finish("rally", fit(load("rpg_chainmail1.wav"), 0.5, 0.15))
    finish("hero_move", fit(load("rpg_armor-light.wav"), 0.45, 0.15))
    s = read_wav("reinforce")
    finish("reinforce", layer(s, at(fit(load("rpg_sword-unsheathe.wav"), 0.55, 0.15), 0.05, len(s) / SR), 0.4),
           "reinforce")
    # Ogre death: a real giant's groan, pitched down.
    finish("ogre_die", fit(load("rpg_giant2.wav", 0.85), 1.0, 0.3))


if __name__ == "__main__":
    main()
