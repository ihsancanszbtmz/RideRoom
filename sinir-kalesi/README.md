# Sınır Kalesi

Godot 4.7 ile yapılmış, özgün bir 2D kule savunması (mobil, yatay ekran).

- 3 bölüm (Çayır Geçidi, Değirmen Köprüsü, Kuzey Surları), 4 kule türü × 3 seviye, 7 düşman (biri boss), komutan kahraman, 2 yetenek.
- III. seviyedeki her kule iki uzmanlaşmadan birine evrilir (`data/defs.json` → `branches`):
  Okçu → Alev / Ayaz, Kışla → Demir Muhafız / Pala Ustası, Büyücü → Yıldırım / Zehir Simyacısı, Mancınık → Neft / Gürz.
- Kule seviyesi sayıyı artırır, hasarı az artırır: okçu 1-2-3 okçu, kışla 3-4-5 asker, mancınık atış başına 1-2-3 gülle.
- Komutan seçiliyken dokunulan her yere gider (kule ya da inşa alanı olsa bile), hedefte mor bayrak çıkar. Kışla toplanma yeri menzil dışına verilirse menzildeki en yakın yol noktasına düzeltilir (mavi bayrak). Bayraklar birlik varınca kalkar.
- Harita iki parmakla yakınlaştırılır, tek parmakla kaydırılır (fareyle: tekerlek + sürükle).
- Reklamlı güçler (isteğe bağlı): **Güçlendir** — sıradaki Ok Yağmuru alevli yağar ya da sıradaki Destek 4 asker getirir (hangisi önce kullanılırsa; diğeri için yeni reklam). **Buz Nefesi** — bütün düşmanlar birkaç saniye donar, kuleler vurmaya devam eder.
- Kale geliştirmeleri: 5 dal × 3 kademe (1★, 2★, 3★), sırayla açılır, her bölümde geçerlidir; "Sıfırla" yıldızları geri verir.
- Durum etkileri: yanma, yavaşlama, zehir (zırh aşındırır), kanama, sersemletme, yanan zemin.
- Her vuruşun gerçek hasarı düşmanın üstünde, kaynağının renginde sayı olarak çıkar; süreli hasar yarım saniyede bir toplanır, yoğun ateşte bir düşmandaki sayılar birleşir.
- Tüm görseller tek atlas'tan çizilir (kare başına ~30-35 çizim çağrısı). Parçacık, iz, çarpma, ölüm ve inşa animasyonları `render/battle_view.gd` içinde; FPS 45'in altına inerse efekt yoğunluğu otomatik yarıya iner.
- Ses: SFX / Müzik / Ortam veriyolları, sıkıştırıcı + sınırlayıcı, ses başına üst sınır ve varyasyonlar (`autoload/sfx.gd`).
- Sanat betikleri: `tools/art_lib.py` (çizim çekirdeği), `sprites_towers.py`, `sprites_units.py` (dost birlikler), `sprites_enemies.py` (düşmanlar: yürüme, saldırı, sarsılma kareleri), `sprites_fx.py`, `sprites_world.py`, `make_maps.py`.
- Görseller, haritalar, sesler ve müzik `tools/` altındaki Python betikleriyle üretilir (numpy + Pillow + ffmpeg).
- Reklamlar yalnızca isteğe bağlı ödüllü reklamdır; şu an Google test kimlikleri kullanılır.

## Komutlar
```
godot --headless --path . --import                       # görsel değişince şart
godot --headless --path . --script res://tests/run_tests.gd
godot --path . -- --selftest | --capture=KLASÖR | --perf
python3 tools/make_maps.py && python3 tools/make_atlas.py
python3 tools/make_audio.py && python3 tools/import_cc0_audio.py   # sentez + CC0 kayıtlar
godot --path . -- --fxshots=KLASÖR                       # mermi/bayrak/dondurma yakın plan
```

## Lisanslar
- Godot Engine: MIT. Poing Studios AdMob eklentisi: MIT.
- Yazı tipleri: Cinzel, Alegreya Sans — SIL Open Font License (`assets/fonts/OFL-*.txt`).
- Tüm görseller ve müzik bu projede kodla üretilmiştir.
- Seslerin bir kısmı (kılıç, ok saplanması, taş, ateş, buz, para, mancınık gıcırtısı...) OpenGameArt'taki CC0 (kamu malı) kayıtlarla katmanlanır; kaynak listesi: `tools/cc0_audio_src/CREDITS.md`.
