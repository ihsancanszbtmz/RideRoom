"""Generates the raw battle sounds and commander lines with the ElevenLabs API.

    python3 tools/gen_elevenlabs.py            # only what is missing in tools/elevenlabs_src/
    python3 tools/gen_elevenlabs.py bow1 roar  # make these again

Costs credits. The key comes from ELEVENLABS_API_KEY (never stored here).
Then: python3 tools/master_elevenlabs.py  -> assets/audio/
"""
import concurrent.futures as cf
import json
import os
import sys
import time
import urllib.error
import urllib.request

A = "https://api.elevenlabs.io/v1"
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "elevenlabs_src")
KEY = os.environ.get("ELEVENLABS_API_KEY", "dummy")
END = ". Realistic dark medieval fantasy game sound effect, dry close recording, starts immediately, no music"
NV = END + ", no voice"

SFX = {   # name: (prompt, seconds)
    "bow0": ("Single medieval longbow shot, close-up: tight bowstring snap, wooden limb thump, then the arrow whooshing away" + NV, 1.0),
    "bow1": ("Single recurve bow release: short tight string twang and a quick arrow whoosh" + NV, 0.8),
    "bow2": ("Single heavy war bow shot: deep string thump and arrow hiss flying away" + NV, 0.8),
    "bow_draw": ("Wooden bow being drawn, creaking wood and stretching string" + NV, 0.7),
    "arrow_hit0": ("Single arrow hits a leather-clad body with a dull wet thud" + NV, 0.5),
    "arrow_hit1": ("Single arrow strikes flesh and cloth, short thick thump" + NV, 0.5),
    "arrow_armor": ("Single arrow glances off a steel plate, short metallic ping" + NV, 0.5),
    "zap": ("Bright arcane energy bolt fired from a wizard staff: crisp electric zing with a quick airy whoosh, mid and high frequencies, no bass rumble" + NV, 0.7),
    "zap_hit": ("Arcane bolt hits: crisp crackling electric snap and sparks, mid and high frequencies, no bass rumble" + NV, 0.6),
    "fire_shot": ("Flaming arrow released from a bow: string snap and a fiery whoosh" + NV, 0.8),
    "fire_hit": ("Fire arrow impact: burst of flame igniting, short crackle" + NV, 0.9),
    "ice_shot": ("Loud icy whoosh: a frost arrow released from a bow with a sharp string snap and crackling ice crystals" + NV, 0.8),
    "ice_hit": ("Ice shard impact: ice cracking and shattering, short" + NV, 0.7),
    "thunder": ("Single close lightning strike: sharp electric crack then rolling thunder" + NV, 2.0),
    "flask_throw": ("Glass flask thrown through the air, short whoosh with a small glass clink" + NV, 0.5),
    "poison_hit": ("Glass flask shatters and acid bubbles and hisses" + NV, 1.1),
    "launch": ("Wooden catapult fires: rope tension released, heavy wooden arm slam, big whoosh" + NV, 1.2),
    "explosion": ("Catapult boulder impact explosion: powerful low boom, cracking rock, dirt and debris raining down" + NV, 2.2),
    "crusher_hit": ("Gigantic boulder slams into the ground: massive earth-shaking crash, rocks breaking and rolling" + NV, 1.8),
    "naphtha_hit": ("Clay pot of burning oil bursts: pottery smash, fiery explosion, roaring flames" + NV, 1.8),
    "clash0": ("Single hard medieval sword clash, two steel blades strike once, bright metallic ring with short decay" + NV, 1.2),
    "clash1": ("Single sword strikes a steel shield, heavy metallic clang, short" + NV, 0.7),
    "clash2": ("Single quick sword parry, blades scrape and ring, short" + NV, 0.7),
    "hurt0": ("Adult warrior man grunts in pain once, short, low voice" + END, 0.5),
    "hurt1": ("Gruff bandit man takes a hit, one short pained grunt" + END, 0.5),
    "hurt2": ("Deep voiced soldier, one short strained ugh" + END, 0.5),
    "die0": ("Adult warrior man dies: short low death groan, then the armored body falls to the ground" + END, 1.3),
    "die1": ("Bandit man killed: brief choked cry, body drops with a thud. Serious, not comedic" + END, 1.2),
    "die2": ("Gruff fighter's last breath, low groan, falls on dirt. Serious, not comedic" + END, 1.3),
    "unit_die": ("Knight soldier falls in battle: pained groan, chainmail and shield clatter on the ground" + END, 1.5),
    "ogre_die": ("Huge ogre death: deep guttural dying roar that fades to a groan, then its massive body crashes to the ground" + END, 3.0),
    "wolf_die": ("Large feral wolf killed: deep snarl cut short into a low growling exhale. Menacing, not a dog yelp" + END, 0.9),
    "crow_die": ("Giant raven killed in the air: one harsh hoarse caw and flapping feathers" + END, 0.9),
    "step_heavy": ("Single footstep of an armored giant on gravel: heavy thud with crunching stones and dirt" + NV, 0.6),
    "roar": ("Giant ogre battle roar, deep and terrifying, short" + END, 1.5),
    "boss": ("Dark warlord arrives: deep ominous war horn blast with a monstrous low growl" + END, 3.0),
    "boss_die": ("Enormous boss monster dies: long agonized deep roar, then collapses with an earth-shaking crash" + END, 4.0),
    "build": ("Building a wooden tower: a few quick hammer blows on wood and a stone block set in place" + NV, 1.2),
    "upgrade": ("Castle tower upgraded: stone blocks set in place, one anvil strike, short triumphant metallic shimmer" + NV, 1.4),
    "evolve": ("Heroic magical transformation: rising shimmering energy, stone blocks grinding, bright golden burst with ringing metal, mid and high frequencies" + NV, 2.2),
    "sell": ("Handful of gold coins poured into a leather pouch" + NV, 0.9),
    "coin": ("Two gold coins clink once, small and short" + NV, 0.5),
    "horn": ("Medieval war horn, one long blast announcing an enemy attack" + NV, 2.2),
    "leak": ("Enemy breaks through a wooden castle gate: wood splinters, alarm bell strikes once" + NV, 1.6),
    "rain": ("Volley of many arrows whistling down and striking the ground" + NV, 2.0),
    "reinforce": ("Group of armored soldiers rushes in: chainmail, boots and swords drawn" + NV, 1.5),
    "rally": ("Cloth battle banner planted in the ground, short snap and thud" + NV, 0.6),
    "hero_move": ("Armored knight sets off: quick chainmail and leather movement" + NV, 0.6),
    "heal": ("Gentle holy healing magic, soft warm shimmer" + NV, 1.0),
    "click": ("Small wooden button tap, very short and soft" + NV, 0.5),
    "open": ("Old parchment scroll unrolled quickly" + NV, 0.5),
    "deny": ("Dull low wooden double knock, refusal" + NV, 0.5),
    "star": ("Single bright medal awarded, warm golden chime with a metal stamp" + NV, 1.0),
    "freeze": ("Freezing blizzard spell: icy wind blast, everything freezes over with cracking ice" + NV, 2.0),
    "level_up": ("Heroic level up: short brass swell with golden shimmer" + NV, 2.0),
    "warcry": ("Company of soldiers shout one fierce battle cry together" + END, 1.5),
    "shield_up": ("Loud heavy steel shield slammed and braced, strong metallic clang" + NV, 1.0),
    "burrow": ("Large beetle digs into earth: dirt and gravel scraping" + NV, 0.9),
    "raise": ("Necromancer raises skeletons: bones rattle and rise from soil with a dark whisper" + END, 2.0),
    "teleport": ("Dark magic teleport: airy reversed whoosh and a sharp vanishing snap, no bass rumble" + NV, 1.0),
    "sling": ("Leather strap cracks and a small stone whips through the air, crisp fast swish, no bass rumble" + NV, 0.5),
    "hermit_heal": ("Old wizard casts a small healing spell, soft sparkling glow" + NV, 1.0),
    "hermit_die": ("Old man's quiet last sigh dissolving into fading magical dust" + END, 1.4),
    "hermit_out": ("Old wooden cottage door creaks open" + NV, 0.8),
    "victory": ("Short medieval victory fanfare, brass and war drums, triumphant", 4.0),
    "defeat": ("Short somber medieval defeat sting, low brass and a slow drum", 4.0),
    "hero_unlock": ("Epic hero reveal: rising drums, bright brass hit, golden shimmer", 3.5),
}

MUSIC = {   # name: (prompt, milliseconds)
    "music_battle": ("Instrumental battle music for a dark medieval fantasy tower defense game set on a Turkic steppe frontier. "
                     "Deep war drums (davul), frame drum pulse, low strings ostinato, solemn brass, a few phrases of kopuz lute and ney flute. "
                     "Tense, heroic, steady 100 BPM, consistent energy with no long intro or ending so it can loop. No vocals.", 60000),
}

VOICES = {   # commander: ElevenLabs voice
    "alp": "j9K9HnBcmgA6xNWqjlX0",     # Emin
    "sena": "973ByT3y0FasCLLTLBAL",    # Aslihan Murat
    "kerem": "GSt1jGGmtMKKZ1jv5H4x",   # ibrahim kinik
    "ayla": "UNFtSggnVHIA1rNSFC6k",    # Ceren
}
LINES = {   # sel = chosen in battle, s0/s1 = the two skills, die, win, hi = commander screen
    "alp": {"sel0": "[shouting] Askerler, benimle! Hücum!", "sel1": "[commanding] Emret, buradayım!", "s0": "[shouting] Safları sıkın! Vurun!",
            "s1": "[determined] Kalkanım kırılmaz!", "die": "[pained] Kaleyi... bırakmayın...", "win": "[proud] Sınır bizimdir! Zafer bizim!",
            "hi": "[confident] Ben Komutan İhsan. Bu kale düşmez."},
    "sena": {"sel0": "[whispers] Hedef görüldü. [determined] Okum şaşmaz!", "sel1": "[confident] Gözüm üstlerinde.", "s0": "[determined] Zırhın seni kurtaramaz!",
             "s1": "[shouting] Oklar yağsın!", "die": "[pained] Yayım... düştü...", "win": "[satisfied] Tek ok bile boşa gitmedi.",
             "hi": "[confident] Ben Avcı Hilal. Kaçabilirsin, saklanamazsın."},
    "kerem": {"sel0": "[calm] Bilgelik en keskin kılıçtır.", "sel1": "[serious] Yıldızlar beni çağırdı.", "s0": "[shouting] Gökler, vurun!",
              "s1": "[commanding] Donun, olduğunuz yerde!", "die": "[weakly] Işık... sönüyor...", "win": "[calm] Kader yazıldı. Kazandık.",
              "hi": "[mysterious] Ben Bilge Kerem. Fırtına sözümü dinler."},
    "ayla": {"sel0": "[warmly] Yanınızdayım, korkmayın.", "sel1": "[determined] Kimse geride kalmayacak.", "s0": "[warmly] Yaralarınız kapansın!",
             "s1": "[commanding] Kalkın, daha bitmedi!", "die": "[weakly] Gücüm... tükendi...", "win": "[happy] Hepiniz sağ salim. Şükürler olsun.",
             "hi": "[gentle] Ben Şifacı Elif. Umut hiç sönmez."},
}


def post(path, body):
    for wait in (3, 8, 20, 0):
        r = urllib.request.Request(A + path, json.dumps(body).encode(), {"xi-api-key": KEY, "Content-Type": "application/json"})
        try:
            with urllib.request.urlopen(r, timeout=90) as x:
                return x.read()
        except urllib.error.HTTPError as e:
            msg = "%d %s" % (e.code, e.read()[:200])
            if e.code not in (429, 500, 502, 503) or not wait:
                raise RuntimeError(msg)
            time.sleep(wait)


def make(name):
    fmt = "?output_format=mp3_44100_128"
    if name in SFX:
        text, sec = SFX[name]
        d = post("/sound-generation" + fmt, {"text": text, "duration_seconds": max(0.5, sec), "prompt_influence": 0.5})
    elif name in MUSIC:
        d = post("/music" + fmt, {"prompt": MUSIC[name][0], "music_length_ms": MUSIC[name][1], "force_instrumental": True})
    else:
        _, who, key = name.split("_")
        d = post("/text-to-speech/" + VOICES[who] + fmt, {"text": LINES[who][key], "model_id": "eleven_v3", "language_code": "tr"})
    with open(os.path.join(OUT, name + ".mp3"), "wb") as f:
        f.write(d)


if __name__ == "__main__":
    names = list(SFX) + list(MUSIC) + ["v_%s_%s" % (w, k) for w in LINES for k in LINES[w]]
    want = sys.argv[1:] or [n for n in names if not os.path.exists(os.path.join(OUT, n + ".mp3"))]
    with cf.ThreadPoolExecutor(3) as ex:
        jobs = {ex.submit(make, n): n for n in want}
        for j in cf.as_completed(jobs):
            print(("FAIL " + jobs[j] + " " + str(j.exception())) if j.exception() else "ok " + jobs[j], flush=True)
