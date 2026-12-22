"""Raw ElevenLabs takes (tools/elevenlabs_src) -> assets/audio_el/, ready for the game.

Trims the start, matches the loudness of the CC0 sound of the same name in
assets/audio/, rounds off peaks and keeps bass-heavy sounds audible on phones.

Neither folder is in git: the repository is public and the ElevenLabs terms
forbid offering the output as loose audio files. It may ship inside the game.
Without assets/audio_el/ the game falls back to assets/audio/ and has no voices.
"""
import glob
import os
import subprocess
import wave

import numpy as np

import master_audio as m

SRC = os.path.join(m.HERE, "elevenlabs_src")
OUT = os.path.join(m.HERE, "..", "assets", "audio_el")
IMPORT = os.path.join(m.OUT, "bow0.wav.import")
VOICE_LOUD = 10 ** (-13 / 20)
# Where a track repeats: start and length in seconds (whole bars). Retaking it needs new points.
LOOPS = {"music_battle": (8.359, 43.2)}
MUSIC_LUFS = -21.0


def music(name, path):
    """Seamless loop: the end melts into what comes before the start. Quiet, and
    dipped where blades, shouts and speech live, so it stays under the battle."""
    start, length = LOOPS[name]
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-ac", "2", "-ar", str(m.SR), "-f", "f32le", "-"],
                         check=True, capture_output=True).stdout
    x = np.frombuffer(raw, np.float32).reshape(-1, 2)
    a, n, k = int(start * m.SR), int(length * m.SR), int(0.12 * m.SR)
    y = x[a:a + n].copy()
    t = np.linspace(0, np.pi / 2, k)[:, None]
    y[-k:] = y[-k:] * np.cos(t) + x[a - k:a] * np.sin(t)
    # three laps through the filter, the middle one kept: no filter edge at the seam
    f = "equalizer=f=2200:t=o:w=2.2:g=-5,equalizer=f=60:t=o:w=1:g=-2"
    z = subprocess.run(["ffmpeg", "-v", "error", "-f", "f32le", "-ac", "2", "-ar", str(m.SR), "-i", "-", "-af", f, "-f", "f32le", "-"],
                       input=np.concatenate([y, y, y]).tobytes(), check=True, capture_output=True).stdout
    z = np.frombuffer(z, np.float32).reshape(-1, 2)[n:2 * n]
    log = subprocess.run(["ffmpeg", "-hide_banner", "-f", "f32le", "-ac", "2", "-ar", str(m.SR), "-i", "-", "-af", "ebur128", "-f", "null", "-"],
                         input=z.tobytes(), capture_output=True).stderr.decode()
    lufs = float(log.split("I:")[-1].split("LUFS")[0])
    z = z * 10 ** ((MUSIC_LUFS - lufs) / 20)
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "f32le", "-ac", "2", "-ar", str(m.SR), "-i", "-", "-c:a", "libvorbis", "-q:a", "4",
                    os.path.join(OUT, name + ".ogg")], input=z.astype(np.float32).tobytes(), check=True)
    print("%-14s %.2fs loop, %.1f -> %.1f LUFS" % (name, length, lufs, MUSIC_LUFS))


def trimmed(x):
    e = np.sqrt(np.convolve(x ** 2, np.ones(220) / 220, "same"))
    on = np.nonzero(e > 0.05 * e.max())[0]
    return m.fade(x[max(0, on[0] - 200):on[-1] + int(0.12 * m.SR)], 0.06)


def main():
    os.makedirs(OUT, exist_ok=True)
    params = open(IMPORT).read().split("[params]")[1]
    for f in sorted(glob.glob(os.path.join(SRC, "*.mp3"))):
        name = os.path.basename(f)[:-4]
        if name in LOOPS:
            music(name, f)
            continue
        x = trimmed(m.decode(f))
        if name.startswith("v_"):
            x = m.band(x, 90, 14000)
            x = x * VOICE_LOUD / m.loud(x)
            over = np.abs(x) > 0.7
            x[over] = np.sign(x[over]) * (0.7 + 0.25 * np.tanh((np.abs(x[over]) - 0.7) / 0.25))
        else:
            _, x = m.save(name, x)
        path = os.path.join(OUT, name + ".wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(m.SR)
            w.writeframes((np.clip(x, -1, 1) * 32767).astype(np.int16).tobytes())
        if not os.path.exists(path + ".import"):
            with open(path + ".import", "w") as o:
                o.write('[remap]\n\nimporter="wav"\ntype="AudioStreamWAV"\n\n[deps]\n\nsource_file="res://assets/audio_el/%s.wav"\n\n[params]%s' % (name, params))
        print("%-14s %.2fs peak %.2f" % (name, len(x) / m.SR, np.abs(x).max()))


if __name__ == "__main__":
    main()
