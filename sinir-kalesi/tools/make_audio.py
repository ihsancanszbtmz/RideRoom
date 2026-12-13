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
    S["wolf_die"] = (sweep(1100, 520, 0.35) * (1 + 0.3 * np.sin(2 * np.pi * 28 * t))) * env(len(t), 0.01, 0.12) * 0.6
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
    if "music" in which:
        write_ogg("music_battle", battle_music())
        write_ogg("music_menu", menu_music())
        print("music ok")
