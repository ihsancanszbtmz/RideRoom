# İçerik Stüdyosu – CrashZoneX

Kısa bilgi videoları (Shorts / Reels / TikTok) için brif, kurallar ve 3D video üretim hattı.
Kurallar ve çalışma şekli: [CLAUDE.md](CLAUDE.md).

## Klasörler
| Klasör | İçerik |
|---|---|
| `pipeline/` | `frames.js` (kare kare render), `build_voice.py` (ElevenLabs seslendirme + kelime zamanlaması) |
| `assets/` | `car.glb` gerçekçi araba modeli (bkz. lisans notu) |
| `karakterler/` | Çizgi film karakter seti (`chars.js`: Bulut, Rüzgâr, Muhsin Dede, Saadet Hanım, Defne, Patpat, Tik, Turuncu, TRK 502, 250SR) ve 4 yönlü görünüm sayfası |
| `bolumler/` | Her video için sahne dosyası, satırlar, zamanlama, ses dosyaları ve ses miksajı |
| `paketler/` | Yayınlanan videoların başlık, açıklama, etiket paketleri |
| `kapaklar/` | Kapak görselleri |

## Bölümler
| # | Video | Sahne dosyası | Not |
|---|---|---|---|
| 00 | Boston melas seli (çizgi film denemesi) | `video.html` | Karakter testi, ses yok |
| 01 | Radar hızını nasıl ölçer? | `cine.html` | Uğur sesi, Doppler |
| 02 | Araba duvara 25/50/75/100 km/h | `crash2.html` | Gerçekçi araba + 3D Bulut sürücü, giriş-kapanış konuşması (Fatih) |
| 03 | Jelly Soft 0% → 100% | `soft2.html` | Kullanılmayacak (deneme) |
| 04 | ABS nasıl çalışır? (v2, koyu ton, 1080p) | `abs.html` (`abs_base.html` + `abs_part.js`) | Fatih sesi, 87 sn |
| 05 | Asansörün halatı koparsa düşer misin? | `elevator.html`, `cover.html` | Fatih sesi, 1080×1920 |
| 06 | Temassız kart pilsiz nasıl çalışıyor? | `tap.html`, `cover.html` | Fatih sesi, 1080×1920 |

## Kurulum
```bash
npm install          # three@0.160.0
# Playwright + Chromium ve ffmpeg sistemde kurulu olmalı
cd bolumler/05-asansor
DSF=1.5 PAGE=elevator.html node ../../pipeline/frames.js keys onizleme 2 20 31   # önizleme
DSF=1.5 PAGE=elevator.html node ../../pipeline/frames.js all frames                # tüm kareler
python3 mix.py                                                                     # mix.wav
```

## Lisans notu – araba modeli
`assets/car.glb`, Khronos glTF-Sample-Assets deposundaki **CarConcept** modelidir. Kaynak model kamu malı (CC0,
"Unity Fan", Sketchfab) olarak yayınlanmış, Khronos tarafından optimize edilmiştir. Ticari kullanım öncesi
Khronos deposundaki model klasörünün lisans dosyası kontrol edilmelidir. Videolarda plaka ve amblem gizlenir.
