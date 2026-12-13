# Sınır Kalesi

Godot 4.7 ile yapılmış, özgün bir 2D kule savunması (mobil, yatay ekran).

- 3 bölüm (Çayır Geçidi, Değirmen Köprüsü, Kuzey Surları), 4 kule türü × 3 seviye, 7 düşman (biri boss), komutan kahraman, 2 yetenek.
- III. seviyedeki her kule iki uzmanlaşmadan birine evrilir (`data/defs.json` → `branches`):
  Okçu → Alev / Ayaz, Kışla → Demir Muhafız / Pala Ustası, Büyücü → Yıldırım / Zehir Simyacısı, Mancınık → Neft / Gürz.
- Durum etkileri: yanma, yavaşlama, zehir (zırh aşındırır), kanama, sersemletme, yanan zemin.
- Her vuruşun gerçek hasarı düşmanın üstünde, kaynağının renginde sayı olarak çıkar; süreli hasar yarım saniyede bir toplanır, yoğun ateşte bir düşmandaki sayılar birleşir.
- Tüm görseller tek atlas'tan çizilir (kare başına ~25 çizim çağrısı). Parçacık, iz, çarpma, ölüm ve inşa animasyonları `render/battle_view.gd` içinde; FPS 45'in altına inerse efekt yoğunluğu otomatik yarıya iner.
- Ses: SFX / Müzik / Ortam veriyolları, sıkıştırıcı + sınırlayıcı, ses başına üst sınır ve varyasyonlar (`autoload/sfx.gd`).
- Sanat betikleri: `tools/art_lib.py` (çizim çekirdeği), `sprites_towers.py`, `sprites_units.py` (dost birlikler), `sprites_enemies.py` (düşmanlar: yürüme, saldırı, sarsılma kareleri), `sprites_fx.py`, `sprites_world.py`, `make_maps.py`.
- Görseller, haritalar, sesler ve müzik `tools/` altındaki Python betikleriyle üretilir (numpy + Pillow + ffmpeg).
- Reklamlar yalnızca isteğe bağlı ödüllü reklamdır; şu an Google test kimlikleri kullanılır.

## Komutlar
```
godot --headless --path . --import                       # görsel değişince şart
godot --headless --path . --script res://tests/run_tests.gd
godot --path . -- --selftest | --capture=KLASÖR | --perf
python3 tools/make_maps.py && python3 tools/make_atlas.py && python3 tools/make_audio.py
```

## Lisanslar
- Godot Engine: MIT. Poing Studios AdMob eklentisi: MIT.
- Yazı tipleri: Cinzel, Alegreya Sans — SIL Open Font License (`assets/fonts/OFL-*.txt`).
- Tüm görsel ve sesler bu projede kodla üretilmiştir.
