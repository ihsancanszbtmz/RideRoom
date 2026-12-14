"""Synthesizes every sound effect and both music loops (original, no samples).

Output: assets/audio/*.wav (effects, 22.05 kHz mono) and
assets/audio/music_*.ogg (32 kHz, encoded with ffmpeg/libvorbis).
"""
import os
import subprocess
import sys
import wave

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
import levelgeo as lg

OUT = os.path.join(lg.ROOT, "assets", "audio")
SR = 22050
rng = np.random.default_rng(42)


# ---------------------------------------------------------------- primitives

def t_(dur, sr=SR):
    return np.arange(int(dur * sr)) / sr


def env(n, a=0.005, d=0.2, sr=SR, sustain=0.0):
    t = np.arange(n) / sr
    e = np.where(t < a, t / max(a, 1e-6), np.exp(-(t - a) / max(d, 1e-6)) * (1 - sustain) + sustain)
    return e


def noise(dur, sr=SR):
    return rng.uniform(-1, 1, int(dur * sr))


def band(x, lo, hi, sr=SR):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1 / sr)
    m = ((f >= lo) & (f <= hi)).astype(float)
    # soft edges
    m = np.convolve(m, np.ones(9) / 9, mode="same")
    return np.fft.irfft(X * m, len(x))


def lowpass(x, fc, sr=SR):
    return band(x, 0, fc, sr)


def onepole(x, a):
    """Cheap smoothing (a close to 1 = darker)."""
    y = np.empty_like(x)
    s = 0.0
    for i in range(len(x)):
        s = s * a + x[i] * (1 - a)
        y[i] = s
    return y


def sweep(f0, f1, dur, sr=SR, shape="sin"):
    t = t_(dur, sr)
    f = f0 * (f1 / f0) ** (t / dur)
    ph = 2 * np.pi * np.cumsum(f) / sr
    if shape == "saw":
        return 2 * ((ph / (2 * np.pi)) % 1) - 1
    if shape == "tri":
        return 2 * np.abs(2 * ((ph / (2 * np.pi)) % 1) - 1) - 1
    return np.sin(ph)


def saw(freq, dur, sr=SR, detune=0.0):
    t = t_(dur, sr)
    out = np.zeros_like(t)
    for d in ((0.0,) if detune == 0 else (-detune, 0.0, detune)):
        ph = (freq * (1 + d) * t + rng.random()) % 1
        out += 2 * ph - 1
    return out / (1 if detune == 0 else 3)


def pluck(freq, dur, sr=SR, bright=0.5, decay=0.996):
    """Vectorised Karplus-Strong."""
    n = int(dur * sr)
    p = max(2, int(sr / freq))
    buf = rng.uniform(-1, 1, p)
    buf = lowpass(np.concatenate([buf, buf]), 800 + bright * 6000, sr)[:p]
    out = np.zeros(n + p)
    out[:p] = buf
    i = p
    while i < n + p:
        j = min(i + p, n + p)
        prev = out[i - p:j - p]
        prev2 = out[i - p - 1:j - p - 1] if i - p - 1 >= 0 else np.concatenate([[0], out[i - p:j - p - 1]])
        if len(prev2) < len(prev):
            prev2 = np.concatenate([prev2, np.zeros(len(prev) - len(prev2))])
        out[i:j] = decay * 0.5 * (prev + prev2)
        i = j
    return out[p:p + n]


def reverb(x, sr=SR, secs=1.4, wet=0.25, damp=3000):
    n = int(secs * sr)
    ir = rng.uniform(-1, 1, n) * np.exp(-np.arange(n) / sr * (6.9 / secs))
    ir = lowpass(ir, damp, sr)
    ir[: int(0.012 * sr)] = 0
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    L = len(x) + n
    nfft = 1 << (L - 1).bit_length()
    y = np.fft.irfft(np.fft.rfft(x, nfft) * np.fft.rfft(ir, nfft), nfft)[:L]
    out = np.zeros(L)
    out[: len(x)] += x * (1 - wet)
    out += y * wet * 0.9
    return out


def norm(x, peak=0.89):
    m = np.max(np.abs(x)) + 1e-9
    return x / m * peak


def fade_out(x, secs=0.02, sr=SR):
    n = min(len(x), int(secs * sr))
    x = x.copy()
    x[-n:] *= np.linspace(1, 0, n)
    return x


def write_wav(name, x, sr=SR, peak=0.89):
    x = fade_out(norm(x, peak), 0.01, sr)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2")
    os.makedirs(OUT, exist_ok=True)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())


def mixin(dst, src, at, sr=SR, gain=1.0):
    i = int(at * sr)
    j = min(len(dst), i + len(src))
    if j > i:
        dst[i:j] += src[: j - i] * gain


# ---------------------------------------------------------------- instruments

def drum_low(sr=SR, f=72):
    t = t_(0.45, sr)
    f_t = f * (1 + 1.2 * np.exp(-t * 30))
    body = np.sin(2 * np.pi * np.cumsum(f_t) / sr) * np.exp(-t * 7)
    hit = band(noise(0.45, sr), 80, 1200, sr) * np.exp(-t * 40) * 0.5
    return body + hit


def drum_high(sr=SR):
    t = t_(0.18, sr)
    x = band(noise(0.18, sr), 900, 5000, sr) * np.exp(-t * 38)
    x += np.sin(2 * np.pi * 330 * t) * np.exp(-t * 30) * 0.4
    return x


def brass(freq, dur, sr=SR, bright=2400):
    t = t_(dur, sr)
    vib = 1 + 0.006 * np.sin(2 * np.pi * 5.2 * t) * np.clip(t / 0.4, 0, 1)
    ph = np.cumsum(freq * vib) / sr
    x = 2 * (ph % 1) - 1
    x += 0.5 * (2 * ((ph * 1.003) % 1) - 1)
    a = np.clip(t / 0.08, 0, 1)
    rel = np.clip((dur - t) / 0.12, 0, 1)
    x = lowpass(x, bright, sr) * a * rel
    return x


def flute(freq, dur, sr=SR):
    t = t_(dur, sr)
    vib = 1 + 0.008 * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.15) / 0.4, 0, 1)
    ph = 2 * np.pi * np.cumsum(freq * vib) / sr
    x = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = band(noise(dur, sr), freq * 1.5, freq * 6, sr) * 0.12
    a = np.clip(t / 0.12, 0, 1)
    rel = np.clip((dur - t) / 0.25, 0, 1)
    return (x + breath) * a * rel


def strings(freqs, dur, sr=SR, fc=1400):
    t = t_(dur, sr)
    x = np.zeros_like(t)
    for f in freqs:
        x += saw(f, dur, sr, detune=0.004)
    x = lowpass(x, fc, sr)
    a = np.clip(t / 0.5, 0, 1)
    rel = np.clip((dur - t) / 0.6, 0, 1)
    return x * a * rel / max(1, len(freqs))


def hz(note):
    """'D3', 'Eb4', 'F#2' -> frequency."""
    names = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}
    n = names[note[0]]
    i = 1
    if note[1] in "#b":
        n += 1 if note[1] == "#" else -1
        i = 2
    octv = int(note[i:])
    midi = 12 * (octv + 1) + n
    return 440.0 * 2 ** ((midi - 69) / 12)


# ---------------------------------------------------------------- effects

# ---------------------------------------------------------------- v2 sound design

def voice(f0a, f0b, dur, formants, breath=0.25, sr=SR, jitter=0.03, rough=0.0):
    """Vocal grunt: glottal pulse train through formant band-passes."""
    n = int(dur * sr)
    t = np.arange(n) / sr
    f0 = np.linspace(f0a, f0b, n) * (1 + jitter * np.cumsum(rng.normal(0, 0.02, n)) / np.sqrt(n) * 30)
    ph = np.cumsum(f0 / sr)
    src = (ph % 1.0) * 2 - 1
    src = src ** 3 + 0.2 * src
    if rough > 0:
        src *= 1 + rough * np.sin(2 * np.pi * 31 * t)
    src += noise(dur, sr)[:n] * breath
    out = np.zeros(n)
    for f, g in formants:
        out += band(src, f * 0.86, f * 1.14, sr) * g
    return out


def env_ad(n, a, d, sr=SR):
    t = np.arange(n) / sr
    return np.clip(t / max(a, 1e-4), 0, 1) * np.exp(-np.clip(t - a, 0, None) / max(d, 1e-4))


def whoosh(dur, lo=1500, hi=6000, peak=0.35, sr=SR):
    n = int(dur * sr)
    t = np.arange(n) / sr
    x = band(noise(dur, sr), lo, hi, sr)[:n]
    e = np.sin(np.pi * np.clip(t / dur, 0, 1)) ** 2 * np.exp(-t * 3)
    return x * e * peak


def pings(dur, count, flo, fhi, decay=(30, 70), sr=SR, seed=0):
    rr = np.random.default_rng(seed)
    x = np.zeros(int(dur * sr))
    for _ in range(count):
        f = rr.uniform(flo, fhi)
        at = rr.uniform(0, dur * 0.5) ** 1.6 / (dur * 0.5) ** 0.6
        L = 0.12
        tt = t_(L)
        mixin(x, np.sin(2 * np.pi * f * tt + rr.random() * 6) * np.exp(-tt * rr.uniform(*decay)) * rr.uniform(0.2, 0.6), at)
    return x


def crackle(dur, rate=60, sr=SR, seed=1, lo=1500, hi=7000):
    rr = np.random.default_rng(seed)
    x = np.zeros(int(dur * sr))
    for _ in range(int(rate * dur)):
        at = rr.uniform(0, dur)
        L = rr.uniform(0.002, 0.008)
        mixin(x, rr.uniform(-1, 1, int(L * sr)) * rr.uniform(0.2, 1.0), at)
    return band(x, lo, hi, sr)


def beast_die():
    """Wolf death: a rough throat snarl that chokes into a low breathy grunt,
    then the body hitting the ground. No high whine: it must not read as comic."""
    snarl = voice(190, 120, 0.32, ((480, 1.0), (1150, 0.55), (2500, 0.18)), breath=0.55, rough=0.6)
    snarl = snarl * env_ad(len(snarl), 0.01, 0.12)
    gasp = voice(130, 80, 0.45, ((380, 1.0), (900, 0.4)), breath=0.9, rough=0.3)
    gasp = gasp * env_ad(len(gasp), 0.04, 0.16) * 0.55
    z = np.zeros(int(0.95 * SR))
    mixin(z, snarl, 0)
    mixin(z, gasp, 0.2)
    mixin(z, thud(0.3, 85, depth=0.9) * 0.9, 0.5)
    mixin(z, lowpass(noise(0.25), 900) * np.exp(-t_(0.25) * 18) * 0.35, 0.52)
    z = reverb(z, secs=0.5, wet=0.1)
    return z / max(1e-6, np.max(np.abs(z))) * 0.8


def thud(dur=0.25, f=120, sr=SR, depth=1.0):
    t = t_(dur)
    body = np.sin(2 * np.pi * np.cumsum(f * (1 + 0.8 * np.exp(-t * 30))) / sr) * np.exp(-t * 22)
    return body * depth + lowpass(noise(dur), 600) * np.exp(-t * 40) * 0.8


def extra(S):
    # bow release, three variants: string thump + slap + arrow fletching whoosh
    for v, (f, pf) in enumerate(((105, 170), (118, 190), (96, 155))):
        t = t_(0.45)
        thump = np.sin(2 * np.pi * f * t) * np.exp(-t * 38) * 0.9
        string = pluck(pf, 0.45, bright=0.55, decay=0.975) * 0.45
        slap = band(noise(0.45), 800, 3500) * np.exp(-t * 120) * 0.6
        x = thump + string + slap
        mixin(x, whoosh(0.22, 1800, 7000, 0.45), 0.02)
        S["bow%d" % v] = x
    # bow draw creak: wood and string under tension
    x = np.zeros(int(0.32 * SR))
    for k in range(14):
        at = 0.32 * (k / 14) ** 0.8
        mixin(x, band(noise(0.012), 600, 2200) * np.hanning(int(0.012 * SR)) * (0.3 + 0.5 * k / 14), at)
    S["bow_draw"] = x
    # arrow into flesh / armour
    for v in range(2):
        t = t_(0.18)
        x = thud(0.18, 150 + 30 * v, depth=0.7) + band(noise(0.18), 1200, 4000) * np.exp(-t * 90) * 0.4
        S["arrow_hit%d" % v] = x
    t = t_(0.3)
    S["arrow_armor"] = sum(np.sin(2 * np.pi * f * t + rng.random() * 6) * np.exp(-t * d) * a
                           for f, d, a in ((2930, 28, 0.4), (4370, 36, 0.3), (6110, 50, 0.2), (1620, 30, 0.2))) \
        + band(noise(0.3), 3000, 9000) * np.exp(-t * 120) * 0.7
    # fire arrows
    x = S["bow0"].copy()
    fl = band(noise(0.5), 250, 1800) * np.sin(np.pi * np.clip(t_(0.5) / 0.5, 0, 1)) * 0.5
    y = np.zeros(int(0.6 * SR))
    mixin(y, x, 0)
    mixin(y, fl + crackle(0.5, 40, seed=3) * 0.4, 0.01)
    S["fire_shot"] = y
    t = t_(0.7)
    whump = lowpass(noise(0.7), 420) * np.exp(-t * 9) * 1.6
    S["fire_hit"] = whump + band(noise(0.7), 500, 2500) * np.exp(-t * 6) * 0.4 + crackle(0.7, 70, seed=4) * 0.6 * np.exp(-t * 3)
    # frost arrows
    x = np.zeros(int(0.6 * SR))
    mixin(x, S["bow1"], 0)
    t = t_(0.5)
    mixin(x, np.sin(2 * np.pi * np.cumsum(2500 - 900 * t / 0.5 + 40 * np.sin(2 * np.pi * 9 * t)) / SR)
          * np.sin(np.pi * t / 0.5) * 0.12, 0.02)
    S["ice_shot"] = x
    t = t_(0.6)
    S["ice_hit"] = pings(0.6, 26, 2400, 7600, (25, 60), seed=5) + band(noise(0.6), 2500, 9000) * np.exp(-t * 40) * 0.6 \
        + thud(0.6, 180, depth=0.4)
    # lightning: crack, crackling buzz, rumble
    t = t_(1.3)
    crack = band(noise(1.3), 1500, 9000) * np.exp(-t * 60) * 1.4
    buzz = band(noise(1.3) * np.sign(np.sin(2 * np.pi * 57 * t)), 200, 3000) * np.exp(-t * 9) * 0.5
    rumble = lowpass(noise(1.3), 160) * np.clip(t / 0.1, 0, 1) * np.exp(-t * 2.8) * 2.2
    S["thunder"] = reverb(crack + buzz + rumble + crackle(1.3, 50, seed=6) * np.exp(-t * 6) * 0.5, secs=1.0, wet=0.2)
    # flask throw and shatter
    S["flask_throw"] = whoosh(0.35, 700, 3000, 0.5) + pings(0.35, 2, 3000, 4200, seed=7) * 0.3
    t = t_(1.1)
    glass = pings(0.5, 30, 2800, 8200, (30, 80), seed=8)
    splash = band(noise(1.1), 400, 1600) * np.exp(-t * 8) * (0.7 + 0.3 * np.sin(2 * np.pi * 13 * t))
    hiss = band(noise(1.1), 3000, 8000) * np.clip(t / 0.15, 0, 1) * np.exp(-t * 3.5) * 0.35
    y = np.zeros(len(t))
    mixin(y, glass, 0)
    y += splash * 0.8 + hiss
    for k in range(10):
        tt = t_(0.03)
        mixin(y, np.sin(2 * np.pi * np.cumsum(np.linspace(300, 900, len(tt))) / SR) * np.hanning(len(tt)) * 0.25,
              0.2 + rng.uniform(0, 0.8))
    S["poison_hit"] = y
    # siege impacts
    t = t_(1.4)
    sub = np.sin(2 * np.pi * np.cumsum(45 * (1 + np.exp(-t * 8))) / SR) * np.exp(-t * 4) * 1.4
    rubble = np.zeros(len(t))
    for k in range(40):
        mixin(rubble, lowpass(noise(0.04), rng.uniform(500, 1600)) * np.exp(-t_(0.04) * 60) * rng.uniform(0.2, 0.8),
              0.05 + rng.uniform(0, 0.7) ** 1.5)
    S["crusher_hit"] = reverb(sub + rubble + band(noise(1.4), 1500, 6000) * np.exp(-t * 30) * 0.6, secs=1.2, wet=0.2)
    S["explosion"] = reverb(S["explosion"][: int(1.1 * SR)] * 0.8 + rubble[: int(1.1 * SR)] * 0.5, secs=0.8, wet=0.15)
    t = t_(1.6)
    fireball = lowpass(noise(1.6), 500) * np.clip(t / 0.03, 0, 1) * np.exp(-t * 3.5) * 1.8
    S["naphtha_hit"] = reverb(fireball + crackle(1.6, 90, seed=9) * np.exp(-t * 1.8) * 0.8
                              + np.sin(2 * np.pi * 55 * t) * np.exp(-t * 6) * 0.8, secs=1.0, wet=0.2)
    # enemy voices: hurt grunts and death cries (no words)
    for v, (fa, fb, fm) in enumerate(((150, 120, ((640, 1.0), (1190, 0.6), (2390, 0.25))),
                                      (170, 135, ((570, 1.0), (840, 0.7), (2410, 0.2))),
                                      (135, 110, ((730, 1.0), (1090, 0.6), (2440, 0.25))))):
        x = voice(fa, fb, 0.2, fm, 0.3)
        S["hurt%d" % v] = x * env_ad(len(x), 0.015, 0.07)
        y = voice(fa * 1.15, fb * 0.65, 0.6, fm, 0.35, rough=0.15)
        y = y * env_ad(len(y), 0.03, 0.25)
        z = np.zeros(int(0.9 * SR))
        mixin(z, y, 0)
        mixin(z, thud(0.3, 90, depth=0.8), 0.42)
        S["die%d" % v] = reverb(z, secs=0.6, wet=0.12)
    x = voice(85, 55, 1.0, ((420, 1.0), (800, 0.6), (2000, 0.2)), 0.4, rough=0.4)
    z = np.zeros(int(1.5 * SR))
    mixin(z, x * env_ad(len(x), 0.05, 0.4), 0)
    mixin(z, thud(0.5, 55, depth=1.4), 0.65)
    S["ogre_die"] = reverb(z, secs=1.0, wet=0.2)
    S["step_heavy"] = thud(0.3, 55, depth=1.0) + lowpass(noise(0.3), 250) * np.exp(-t_(0.3) * 20) * 0.6
    # melee clashes get a body: blade ring + impact
    for v in range(3):
        x = S["clash%d" % v].copy()
        mixin(x, thud(0.4, 160 + 30 * v, depth=0.35), 0)
        S["clash%d" % v] = x
    # evolution fanfare: low drum, brass swell, shimmer
    x = np.zeros(int(2.6 * SR))
    mixin(x, drum_low(f=55), 0.0, gain=1.2)
    for nt, g in (("D3", 0.35), ("A3", 0.3), ("D4", 0.25), ("F#4", 0.18)):
        b = brass(hz(nt), 2.0, bright=2200) * g
        b *= np.clip(t_(2.0) / 0.5, 0, 1)
        mixin(x, b, 0.1)
    mixin(x, pings(1.6, 24, 2600, 6400, (4, 9), seed=11) * 0.6, 0.4)
    S["evolve"] = reverb(x, secs=2.0, wet=0.35)
    # commander joins: war-drum roll, horn call, rising brass chord, sword ring, shimmer
    x = np.zeros(int(4.2 * SR))
    for k in range(6):
        mixin(x, drum_low(f=58 + 2 * k), 0.12 * k, gain=0.45 + 0.1 * k)
    mixin(x, drum_low(f=50), 0.8, gain=1.5)
    for nt, at, du, g in (("A3", 0.0, 0.5, 0.3), ("D4", 0.45, 0.35, 0.32), ("E4", 0.62, 0.2, 0.28),
                          ("F#4", 0.8, 2.4, 0.34), ("A4", 0.8, 2.4, 0.26), ("D3", 0.8, 2.6, 0.3), ("D5", 1.25, 1.9, 0.16)):
        mixin(x, brass(hz(nt), du, bright=2600) * g, at)
    mixin(x, strings([hz("D3"), hz("A3"), hz("F#4")], 3.0, fc=1800) * 0.45, 0.8)
    ring = sum(np.sin(2 * np.pi * f * t_(1.4)) * np.exp(-t_(1.4) * d) * a
               for f, d, a in ((2150, 3, 0.18), (3420, 4, 0.12), (5310, 6, 0.08)))
    mixin(x, ring, 0.8)
    mixin(x, pings(1.8, 30, 2400, 6800, (3, 8), seed=23) * 0.5, 1.0)
    S["hero_unlock"] = reverb(x, secs=2.4, wet=0.33)
    # hermit healer: soft chime + breath when he mends someone
    tt = t_(0.9)
    x = sum(np.sin(2 * np.pi * f * tt) * np.exp(-tt * 4.5) * a for f, a in ((660, 0.25), (990, 0.2), (1320, 0.12), (1980, 0.06)))
    x += band(noise(0.9), 1500, 5000) * np.sin(np.pi * np.clip(tt / 0.9, 0, 1)) * 0.06
    S["hermit_heal"] = reverb(x, secs=1.2, wet=0.35)
    # hermit falls: short pained breath, staff drops on wood, body thud
    g = voice(210, 140, 0.3, ((620, 1.0), (1100, 0.5), (2600, 0.15)), breath=0.6, rough=0.2)
    z = np.zeros(int(0.9 * SR))
    mixin(z, g * env_ad(len(g), 0.01, 0.1) * 0.7, 0)
    st = t_(0.15)
    mixin(z, sum(np.sin(2 * np.pi * f * st) * np.exp(-st * 30) * 0.3 for f in (420, 910, 1530)), 0.28)
    mixin(z, thud(0.3, 95, depth=0.8), 0.36)
    S["hermit_die"] = reverb(z, secs=0.6, wet=0.12)
    # hermit steps out: door creak-ish scrape + cloth
    S["hermit_out"] = whoosh(0.35, 400, 2400, 0.5) + band(noise(0.35), 150, 700) * np.exp(-t_(0.35) * 9) * 0.3
    # construction: hammer on wood, plank set down
    x = np.zeros(int(0.8 * SR))
    for k, f in enumerate((520, 600, 480, 640)):
        tt = t_(0.1)
        knock = band(noise(0.1), f * 0.6, f * 1.8) * np.exp(-tt * 45) + np.sin(2 * np.pi * f * tt) * np.exp(-tt * 40) * 0.5
        mixin(x, knock, 0.12 * k + rng.uniform(0, 0.02))
    mixin(x, thud(0.25, 110, depth=0.6), 0.55)
    S["build"] = reverb(x, secs=0.6, wet=0.15)
    # hero level-up: rising brass arpeggio over a drum, bright shimmer
    x = np.zeros(int(2.0 * SR))
    mixin(x, drum_low(f=62), 0.0, gain=1.0)
    for k, nt in enumerate(("D4", "F#4", "A4", "D5")):
        b = brass(hz(nt), 0.9 - 0.1 * k, bright=2600) * (0.32 - 0.04 * k)
        mixin(x, b * np.clip(t_(len(b) / SR) / 0.04, 0, 1), 0.12 * k)
    mixin(x, pings(1.2, 30, 3000, 7800, (5, 12), seed=21) * 0.5, 0.35)
    S["level_up"] = reverb(x, secs=1.6, wet=0.3)
    # war cry: a hoarse shout over a drum hit (no words)
    y = voice(150, 115, 0.7, ((700, 1.0), (1150, 0.7), (2500, 0.3)), 0.45, rough=0.35)
    x = np.zeros(int(1.2 * SR))
    mixin(x, y * env_ad(len(y), 0.04, 0.3), 0.02)
    mixin(x, drum_low(f=58), 0.0, gain=1.2)
    mixin(x, drum_low(f=70), 0.3, gain=0.8)
    S["warcry"] = reverb(x, secs=0.9, wet=0.22)
    # shield raised: metal ring + leather slap
    t = t_(0.9)
    ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) * a for f, d, a in ((620, 6, 0.4), (1270, 9, 0.25), (2110, 14, 0.15)))
    x = ring + thud(0.9, 140, depth=0.7)
    mixin(x, whoosh(0.3, 600, 2600, 0.35), 0)
    S["shield_up"] = x
    # beast roar (rage, war lord's call)
    y = voice(95, 60, 1.1, ((380, 1.0), (760, 0.7), (1900, 0.25)), 0.5, rough=0.6)
    x = np.zeros(int(1.5 * SR))
    mixin(x, y * env_ad(len(y), 0.08, 0.45), 0)
    mixin(x, lowpass(noise(1.2), 300) * np.exp(-t_(1.2) * 2.5) * 0.8, 0.05)
    S["roar"] = reverb(x, secs=1.1, wet=0.25)
    # burrowing: dirt rumble and scraping
    t = t_(0.9)
    x = lowpass(noise(0.9), 220) * np.sin(np.pi * t / 0.9) * 1.6
    for k in range(18):
        mixin(x, band(noise(0.05), 600, 2400) * np.hanning(int(0.05 * SR)) * rng.uniform(0.2, 0.5), rng.uniform(0, 0.8))
    S["burrow"] = x
    # the dead rise: bone rattle, low breathy groan
    x = np.zeros(int(1.4 * SR))
    for k in range(26):
        tt = t_(0.025)
        f = rng.uniform(900, 2300)
        mixin(x, (np.sin(2 * np.pi * f * tt) + band(noise(0.025), 1500, 5000)) * np.exp(-tt * 140) * rng.uniform(0.2, 0.5),
              0.05 + rng.uniform(0, 0.9) ** 1.3)
    g = voice(70, 52, 1.2, ((350, 1.0), (620, 0.5), (1800, 0.15)), 0.8, rough=0.3)
    mixin(x, g * env_ad(len(g), 0.3, 0.5) * 0.5, 0.0)
    S["raise"] = reverb(x, secs=1.4, wet=0.35)
    # teleport: rising reversed whoosh + glassy shimmer
    t = t_(0.8)
    w = whoosh(0.8, 400, 5000, 0.6)[::-1]
    S["teleport"] = reverb(w + pings(0.8, 16, 1800, 5200, (8, 20), seed=23) * 0.35
                           + sweep(220, 880, 0.8) * np.exp(-((t - 0.6) / 0.2) ** 2) * 0.2, secs=1.0, wet=0.3)
    # sling: leather whirr then release
    t = t_(0.5)
    whirr = band(noise(0.5), 300, 1400) * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * t)) * np.clip(t / 0.3, 0, 1) * 0.5
    x = whirr.copy()
    mixin(x, band(noise(0.06), 1200, 4000) * np.exp(-t_(0.06) * 60), 0.4)
    S["sling"] = x
    # UI: wooden click, parchment open
    t = t_(0.06)
    S["click"] = band(noise(0.06), 1200, 4200) * np.exp(-t * 110) * 0.8 + np.sin(2 * np.pi * 900 * t) * np.exp(-t * 90) * 0.5
    t = t_(0.28)
    S["open"] = band(noise(0.28), 700, 4000) * np.sin(np.pi * t / 0.28) ** 2 * 0.4 + crackle(0.28, 30, seed=12) * 0.3


def ambience(kind, dur=24.0, sr=SR):
    n = int(dur * sr)
    t = np.arange(n) / sr
    lfo = 0.6 + 0.4 * np.sin(2 * np.pi * t / dur * 3 + 1) * np.sin(2 * np.pi * t / dur * 2)
    wind = lowpass(noise(dur, sr), 500 if kind != "snow" else 900, sr) * lfo * 0.5
    x = wind.copy()
    rr = np.random.default_rng({"meadow": 1, "river": 2, "snow": 3, "marsh": 4}[kind])
    if kind == "snow":
        howl = np.zeros(n)
        nn = noise(dur, sr)
        for lo in (380, 520, 700):
            howl += band(nn, lo, lo * 1.12, sr) * (0.5 + 0.5 * np.sin(2 * np.pi * t / dur * rr.integers(2, 5) + rr.random() * 6))
        x += howl * 0.9
    else:
        for _ in range(int(dur * (1.2 if kind == "meadow" else 0.6))):
            f = rr.uniform(2600, 4800)
            L = rr.uniform(0.06, 0.16)
            tt = np.arange(int(L * sr)) / sr
            chirp = np.sin(2 * np.pi * np.cumsum(f + rr.uniform(-900, 900) * tt / L + 300 * np.sin(2 * np.pi * 28 * tt)) / sr)
            chirp *= np.sin(np.pi * tt / L) * rr.uniform(0.05, 0.16)
            at = rr.uniform(0, dur - 1)
            for rep in range(rr.integers(1, 4)):
                mixin(x, chirp, at + rep * (L + 0.05), sr)
        if kind == "marsh":
            # frogs croak in slow clusters, bubbles rise from the mud
            for _ in range(int(dur * 1.5)):
                f = rr.uniform(140, 260)
                L = rr.uniform(0.08, 0.14)
                tt = np.arange(int(L * sr)) / sr
                croak = np.sign(np.sin(2 * np.pi * f * tt)) * np.sin(np.pi * tt / L) * (0.5 + 0.5 * np.sin(2 * np.pi * 30 * tt))
                croak = band(croak, 150, 1400, sr) * rr.uniform(0.08, 0.2)
                at = rr.uniform(0, dur - 1)
                for rep in range(rr.integers(1, 4)):
                    mixin(x, croak, at + rep * (L + 0.07), sr)
            for _ in range(int(dur * 2)):
                L = rr.uniform(0.03, 0.06)
                tt = np.arange(int(L * sr)) / sr
                bub = np.sin(2 * np.pi * np.cumsum(np.linspace(rr.uniform(300, 500), rr.uniform(700, 1100), len(tt))) / sr)
                mixin(x, bub * np.sin(np.pi * tt / L) * rr.uniform(0.03, 0.08), rr.uniform(0, dur - 1), sr)
        if kind == "river":
            water = band(noise(dur, sr), 300, 2600, sr) * 0.35 * (0.8 + 0.2 * np.sin(2 * np.pi * t * 0.31))
            x += water + crackle(dur, 120, sr, 13, 800, 3000) * 0.08
    # seamless loop: crossfade the last second into the first
    cf = int(1.0 * sr)
    head = x[:cf].copy()
    x[:cf] = head * np.linspace(0, 1, cf) + x[-cf:] * np.linspace(1, 0, cf)
    return x[:-cf]


def sfx():
    S = {}
    # bow release: twang + whoosh
    t = t_(0.32)
    tw = pluck(180, 0.32, bright=0.9, decay=0.985) * 0.8
    wh = band(noise(0.32), 1500, 6000) * np.exp(-t * 18) * 0.5
    S["bow"] = tw + wh
    t = t_(0.16)
    S["arrow_hit"] = band(noise(0.16), 200, 1500) * np.exp(-t * 35) + np.sin(2 * np.pi * 180 * t) * np.exp(-t * 40) * 0.5
    t = t_(0.45)
    S["zap"] = (sweep(260, 1100, 0.45) * 0.6 + sweep(262, 1110, 0.45, shape="tri") * 0.3) * env(len(t), 0.02, 0.18) \
        + band(noise(0.45), 3000, 9000) * env(len(t), 0.05, 0.12) * 0.25
    S["zap"] = reverb(S["zap"], secs=0.6, wet=0.3)
    t = t_(0.35)
    S["zap_hit"] = band(noise(0.35), 1500, 7000) * env(len(t), 0.002, 0.07) * (0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 37 * t))) \
        + np.sin(2 * np.pi * 880 * t) * env(len(t), 0.002, 0.1) * 0.4
    # catapult: creak + thump + whoosh
    x = np.zeros(int(0.7 * SR))
    for k in range(6):
        mixin(x, band(noise(0.03), 300, 900) * np.hanning(int(0.03 * SR)), 0.02 * k, gain=0.5)
    t = t_(0.5)
    mixin(x, drum_low(f=60)[: len(t)] * 0.9, 0.12)
    mixin(x, band(noise(0.5), 200, 1200) * np.sin(np.pi * t / 0.5) * 0.5, 0.15)
    S["launch"] = x
    # explosion / impact of a boulder
    t = t_(1.1)
    boom = lowpass(noise(1.1), 260) * np.exp(-t * 4.5) * 3.0
    sub = np.sin(2 * np.pi * np.cumsum(55 * (1 + np.exp(-t * 10))) / SR) * np.exp(-t * 5)
    crack = band(noise(1.1), 1500, 6000) * np.exp(-t * 14) * 0.6
    S["explosion"] = reverb(boom + sub + crack, secs=1.0, wet=0.2)
    # sword clash variants
    for v, base in enumerate((1.0, 1.13, 0.9)):
        t = t_(0.4)
        x = sum(np.sin(2 * np.pi * f * base * t + rng.random() * 6) * np.exp(-t * d) * a
                for f, d, a in ((2150, 9, 0.5), (3420, 12, 0.4), (5310, 16, 0.3), (7900, 22, 0.2), (1270, 14, 0.3)))
        x += band(noise(0.4), 2000, 9000) * np.exp(-t * 60) * 0.8
        S["clash%d" % v] = reverb(x, secs=0.5, wet=0.15)
    # deaths
    t = t_(0.4)
    v = sweep(150, 85, 0.4, shape="saw")
    S["die"] = band(v, 300, 1600) * env(len(t), 0.01, 0.12) * 0.7 + lowpass(noise(0.4), 500) * env(len(t), 0.002, 0.06) * 1.4
    t = t_(0.35)
    S["wolf_die"] = beast_die()
    t = t_(0.3)
    caw = band(sweep(620, 480, 0.3, shape="saw"), 700, 2600) * env(len(t), 0.01, 0.08)
    S["crow_die"] = caw + band(noise(0.3), 1000, 4000) * env(len(t), 0.002, 0.03) * 0.5
    t = t_(0.5)
    S["unit_die"] = lowpass(noise(0.5), 400) * env(len(t), 0.002, 0.08) * 1.5 + \
        sum(np.sin(2 * np.pi * f * t) * np.exp(-t * 18) * 0.2 for f in (1800, 2700, 4100))
    # boss roar / death
    t = t_(1.4)
    growl = saw(68, 1.4) * (1 + 0.5 * band(noise(1.4), 20, 60))
    roar = band(growl, 150, 1400) * np.clip(t / 0.15, 0, 1) * np.exp(-np.clip(t - 0.8, 0, 9) * 5) \
        + band(noise(1.4), 300, 2000) * 0.3 * np.clip(t / 0.15, 0, 1) * np.exp(-np.clip(t - 0.8, 0, 9) * 5)
    S["boss"] = reverb(roar, secs=1.4, wet=0.3)
    t = t_(2.0)
    roar2 = band(sweep(90, 45, 2.0, shape="saw"), 120, 1200) * np.exp(-t * 1.6)
    S["boss_die"] = reverb(roar2 + lowpass(noise(2.0), 200) * np.exp(-t * 3) * 1.5, secs=1.5, wet=0.3)
    # building: three hammer knocks
    x = np.zeros(int(0.55 * SR))
    for k, f in enumerate((620, 700, 560)):
        t = t_(0.09)
        knock = band(noise(0.09), f * 0.7, f * 1.6) * np.exp(-t * 50) + np.sin(2 * np.pi * f * t) * np.exp(-t * 45) * 0.6
        mixin(x, knock, 0.13 * k)
    S["build"] = reverb(x, secs=0.5, wet=0.15)
    x = S["build"].copy()
    t = t_(0.9)
    ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) * a for f, d, a in ((1320, 4, 0.3), (1980, 5, 0.2), (2640, 6, 0.12)))
    y = np.zeros(int(1.0 * SR))
    mixin(y, x, 0)
    mixin(y, ring, 0.4)
    S["upgrade"] = y
    # coins
    x = np.zeros(int(0.5 * SR))
    for k in range(5):
        t = t_(0.18)
        f = rng.uniform(3200, 5200)
        mixin(x, np.sin(2 * np.pi * f * t) * np.exp(-t * 30) * 0.5 + np.sin(2 * np.pi * f * 1.5 * t) * np.exp(-t * 40) * 0.2,
              0.05 * k + rng.uniform(0, 0.02))
    S["sell"] = x
    t = t_(0.15)
    S["coin"] = np.sin(2 * np.pi * 3900 * t) * np.exp(-t * 35) * 0.4 + np.sin(2 * np.pi * 5850 * t) * np.exp(-t * 45) * 0.15
    # war horn (wave start)
    x = brass(hz("A2"), 1.5, bright=1600) * 0.8 + brass(hz("A3"), 1.5, bright=1600) * 0.25
    bend = np.ones(len(x))
    S["horn"] = reverb(x * bend, secs=1.8, wet=0.35)
    # life lost: low bell
    t = t_(1.6)
    S["leak"] = reverb(sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) * a
                           for f, d, a in ((196, 2.2, 0.6), (470, 3.0, 0.4), (765, 4.0, 0.25), (1100, 6, 0.1))),
                       secs=1.2, wet=0.3)
    # arrow rain
    x = np.zeros(int(1.9 * SR))
    t = t_(1.2)
    mixin(x, band(noise(1.2), 1800, 7000) * np.sin(np.pi * t / 1.2) ** 2 * 0.6, 0)
    for k in range(16):
        t = t_(0.08)
        mixin(x, band(noise(0.08), 300, 1800) * np.exp(-t * 45) * 0.6, 0.7 + rng.uniform(0, 1.0))
    S["rain"] = x
    # reinforcements: drum roll + short horn
    x = np.zeros(int(1.4 * SR))
    for k in range(8):
        mixin(x, drum_low(f=90)[: int(0.3 * SR)] * (0.4 + 0.08 * k), 0.07 * k)
    mixin(x, brass(hz("D3"), 0.7, bright=1800) * 0.5, 0.6)
    S["reinforce"] = reverb(x, secs=1.0, wet=0.25)
    # acknowledgements
    x = np.zeros(int(0.25 * SR))
    for k in range(2):
        t = t_(0.06)
        mixin(x, band(noise(0.06), 200, 900) * np.exp(-t * 60), 0.09 * k)
    S["rally"] = x
    S["hero_move"] = x * 0.9
    t = t_(0.8)
    S["heal"] = reverb(sum(np.sin(2 * np.pi * f * t) * np.exp(-t * 5) * 0.2 for f in (880, 1320, 1760)) *
                       np.clip(t / 0.05, 0, 1), secs=0.8, wet=0.4)
    # UI
    t = t_(0.07)
    S["click"] = band(noise(0.07), 900, 3500) * np.exp(-t * 90) + np.sin(2 * np.pi * 1100 * t) * np.exp(-t * 80) * 0.4
    t = t_(0.25)
    S["open"] = band(noise(0.25), 400, 2500) * np.sin(np.pi * t / 0.25) * 0.5
    t = t_(0.2)
    S["deny"] = np.sin(2 * np.pi * 140 * t) * np.exp(-t * 18) + band(noise(0.2), 100, 600) * np.exp(-t * 30) * 0.5
    t = t_(1.0)
    S["star"] = reverb(sum(np.sin(2 * np.pi * f * t) * np.exp(-t * 4) * a for f, a in ((1568, 0.4), (2352, 0.25), (3136, 0.15))),
                       secs=1.0, wet=0.35)
    # victory fanfare
    x = np.zeros(int(4.0 * SR))
    seq = [("D4", 0.0, 0.28), ("F#4", 0.3, 0.28), ("A4", 0.6, 0.28), ("D5", 0.9, 1.4), ("A4", 0.9, 1.4), ("F#4", 0.9, 1.4)]
    for nt, at, du in seq:
        mixin(x, brass(hz(nt), du, bright=2800) * 0.35, at)
    for k in range(4):
        mixin(x, drum_low(), 0.3 * k, gain=0.8)
    mixin(x, drum_low(f=60), 0.9, gain=1.2)
    S["victory"] = reverb(x, secs=2.0, wet=0.35)
    # defeat
    x = np.zeros(int(4.0 * SR))
    for nt, at, du in (("A3", 0.0, 0.7), ("F3", 0.7, 0.7), ("D3", 1.4, 2.0), ("A2", 1.4, 2.0)):
        mixin(x, brass(hz(nt), du, bright=1300) * 0.4, at)
    mixin(x, drum_low(f=55), 1.4, gain=1.4)
    S["defeat"] = reverb(x, secs=2.4, wet=0.4)
    extra(S)
    for name in ("bow", "arrow_hit", "die"):
        S.pop(name, None)
    for name, data in S.items():
        write_wav(name, data, peak=0.8 if name in ("coin", "click") else 0.89)
    return list(S.keys())


# ---------------------------------------------------------------- music

MSR = 32000


def render_loop(events_fn, bars, bpm, sr=MSR, tail=4.0):
    beat = 60.0 / bpm
    length = bars * 4 * beat
    buf = np.zeros(int((length + tail) * sr))
    events_fn(buf, beat, sr)
    # wrap the tail around so the loop is seamless
    n = int(length * sr)
    out = buf[:n].copy()
    out[: len(buf) - n] += buf[n:]
    return out


def battle_music():
    bpm = 112
    # D Hijaz flavour: D Eb F# G A Bb C
    melody_a = ["D4", "Eb4", "F#4", "G4", "A4", "-", "G4", "F#4", "Eb4", "-", "D4", "-", "-", "-", "C4", "D4",
                "A4", "Bb4", "A4", "G4", "F#4", "-", "Eb4", "F#4", "G4", "-", "F#4", "Eb4", "D4", "-", "-", "-"]
    melody_b = ["A4", "-", "D5", "-", "C5", "Bb4", "A4", "-", "G4", "A4", "Bb4", "A4", "G4", "-", "F#4", "-",
                "G4", "F#4", "Eb4", "D4", "Eb4", "-", "F#4", "G4", "A4", "-", "G4", "F#4", "D4", "-", "-", "-"]
    chords = [["D2", "A2"], ["D2", "A2"], ["Eb2", "Bb2"], ["D2", "A2"], ["G2", "D3"], ["F#2", "C3"], ["Eb2", "Bb2"],
              ["D2", "A2"]]

    def ev(buf, beat, sr):
        bars = 32
        lo = drum_low(sr)
        hi = drum_high(sr)
        lo2 = drum_low(sr, f=95)
        for bar in range(bars):
            b0 = bar * 4 * beat
            # davul pattern: DUM . tek DUM | . tek DUM tek
            for pos, kind, g in ((0, "L", 1.0), (1.0, "H", 0.5), (1.5, "L", 0.7), (2.5, "H", 0.5), (3.0, "L", 0.9),
                                 (3.5, "H", 0.4)):
                mixin(buf, lo if kind == "L" else hi, b0 + pos * beat, sr, g * (0.85 if bar < 2 else 1.0))
            if bar % 4 == 3:
                for k in range(4):
                    mixin(buf, lo2, b0 + (3 + k * 0.25) * beat, sr, 0.5)
            # drone strings, chord per bar
            ch = chords[bar % 8]
            mixin(buf, strings([hz(n) for n in ch], 4 * beat + 0.4, sr, fc=900) * 0.55, b0, sr)
            # lute ostinato
            if bar >= 2:
                root = hz(ch[0]) * 4
                for k, mult in enumerate((1, 1.5, 2, 1.5, 1, 1.5, 2, 2.25)):
                    mixin(buf, pluck(root * mult / 2, 0.6, sr, bright=0.5, decay=0.993) * 0.18, b0 + k * 0.5 * beat, sr)
        # lead melody (lute + brass in the B section)
        for rep in range(2):
            for section, mel, start in (("a", melody_a, 4 + rep * 16), ("b", melody_b, 12 + rep * 16)):
                for i, nt in enumerate(mel):
                    if nt == "-":
                        continue
                    dur = beat * 0.5
                    j = i + 1
                    while j < len(mel) and mel[j] == "-":
                        dur += beat * 0.5
                        j += 1
                    at = start * 4 * beat + i * 0.5 * beat
                    if at >= bars * 4 * beat:
                        continue
                    mixin(buf, pluck(hz(nt), dur + 0.3, sr, bright=0.8, decay=0.996) * 0.42, at, sr)
                    if section == "b":
                        mixin(buf, brass(hz(nt) / 2, dur, sr, bright=1500) * 0.16, at, sr)

    x = render_loop(ev, 32, bpm)
    x = reverb(x, MSR, secs=1.6, wet=0.22, damp=4000)[: len(x)]
    return x


def menu_music():
    bpm = 70
    mel = ["D5", "-", "-", "C5", "A4", "-", "G4", "-", "A4", "-", "-", "-", "-", "-", "-", "-",
           "F4", "-", "G4", "A4", "Bb4", "-", "A4", "G4", "F4", "-", "E4", "-", "D4", "-", "-", "-"]

    def ev(buf, beat, sr):
        bars = 16
        for bar in range(bars):
            b0 = bar * 4 * beat
            ch = [["D2", "A2", "D3"], ["Bb1", "F2", "D3"], ["C2", "G2", "E3"], ["D2", "A2", "F3"]][bar % 4]
            mixin(buf, strings([hz(n) for n in ch], 4 * beat + 1.0, sr, fc=700) * 0.6, b0, sr)
            for k in range(4):
                nt = hz(ch[(k % 2) + 1]) * 2
                mixin(buf, pluck(nt, 1.6, sr, bright=0.3, decay=0.997) * 0.16, b0 + k * beat, sr)
            if bar % 2 == 0:
                mixin(buf, drum_low(sr, f=60), b0, sr, 0.35)
        for rep in (0, 1):
            start = (2 + rep * 8) * 4 * beat
            for i, nt in enumerate(mel):
                if nt == "-":
                    continue
                dur = beat * 0.5
                j = i + 1
                while j < len(mel) and mel[j] == "-":
                    dur += beat * 0.5
                    j += 1
                mixin(buf, flute(hz(nt), dur + 0.15, sr) * 0.33, start + i * 0.5 * beat, sr)

    x = render_loop(ev, 16, bpm, tail=6.0)
    x = reverb(x, MSR, secs=2.6, wet=0.35, damp=3000)[: len(x)]
    return x


def write_ogg(name, x, sr=MSR):
    tmp = os.path.join(OUT, name + "_tmp.wav")
    data = (np.clip(norm(x, 0.85), -1, 1) * 32767).astype("<i2")
    with wave.open(tmp, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(data.tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", tmp, "-c:a", "libvorbis", "-q:a", "3",
                    os.path.join(OUT, name + ".ogg")], check=True)
    os.remove(tmp)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    which = sys.argv[1:] or ["sfx", "music"]
    if "sfx" in which:
        print("sfx:", ", ".join(sfx()))
    if "amb_marsh" in which:
        write_ogg("amb_marsh", ambience("marsh"), sr=SR)
    if "music" in which:
        write_ogg("music_battle", battle_music())
        write_ogg("music_menu", menu_music())
        for k in ("meadow", "river", "snow", "marsh"):
            write_ogg("amb_" + k, ambience(k), sr=SR)
        print("music ok")
