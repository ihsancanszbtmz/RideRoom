"""Raw ElevenLabs takes (tools/elevenlabs_src) -> assets/audio_el/, ready for the game.

Trims the start, matches the loudness of the CC0 sound of the same name in
assets/audio/, rounds off peaks and keeps bass-heavy sounds audible on phones.

Neither folder is in git: the repository is public and the ElevenLabs terms
forbid offering the output as loose audio files. It may ship inside the game.
Without assets/audio_el/ the game falls back to assets/audio/ and has no voices.
"""
import glob
import os
import wave

import numpy as np

import master_audio as m

SRC = os.path.join(m.HERE, "elevenlabs_src")
OUT = os.path.join(m.HERE, "..", "assets", "audio_el")
IMPORT = os.path.join(m.OUT, "bow0.wav.import")
VOICE_LOUD = 10 ** (-13 / 20)


def trimmed(x):
    e = np.sqrt(np.convolve(x ** 2, np.ones(220) / 220, "same"))
    on = np.nonzero(e > 0.05 * e.max())[0]
    return m.fade(x[max(0, on[0] - 200):on[-1] + int(0.12 * m.SR)], 0.06)


def main():
    os.makedirs(OUT, exist_ok=True)
    params = open(IMPORT).read().split("[params]")[1]
    for f in sorted(glob.glob(os.path.join(SRC, "*.mp3"))):
        name = os.path.basename(f)[:-4]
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
