# Sınır Kalesi

Godot 4.7 ile yapılmış, özgün bir 2D kule savunması (mobil, yatay ekran).

- 3 bölüm (Çayır Geçidi, Değirmen Köprüsü, Kuzey Surları), 4 kule türü × 3 seviye, 7 düşman (biri boss), komutan kahraman, 2 yetenek.
- Tüm görseller tek atlas'tan çizilir (kare başına ~20 çizim çağrısı).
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
