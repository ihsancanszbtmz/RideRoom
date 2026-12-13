# Sınır Kalesi

Godot 4.7 ile yapılmış, özgün bir 2D kule savunması (mobil, yatay ekran).

- 12 bölümlük sefer, 4 bölge (Çayır, Nehir, Bataklık, Kuzey) × 3 bölüm; her bölgenin son bölümünde boss (Haydut Ağası, Kuşatma Devi, Bataklık Cadısı, Savaş Beyi). Bölümler `tools/make_levels.py`, haritalar `tools/make_maps.py` ile üretilir.
- 4 kule türü × 3 seviye, 19 düşman türü + 4 boss, komutan kahraman, 2 büyü (Ok Yağmuru, Destek).
- Hasar türleri: fiziksel (zırh keser), patlayıcı (zırhın yarısı), büyü (büyü direnci keser), gerçek (hiçbiri kesmez).
- Uzmanlaşmış her kulenin altınla açılan 2 yeteneği vardır (3 kademe; örn. Alev Okçuları → Közler / Ateş Salvosu).
- Komutan savaşlarda XP kazanır, 10 seviyeye çıkar (can, hasar, zırh artar); 2 otomatik yeteneği vardır: Savaş Narası (iyileştirir, hasar verir), Kalkan Duvarı (hasar emer, yansıtır).
- Düşman yetenekleri: kaçınma, yenilenme, ikiye/üçe bölünme, yer altından geçme, iskelet diriltme, sapanla askere ateş, öfkelenme, kuleyi kaya ile susturma, ışınlanma, savaş narası.
- Modlar: zorluk (Acemi / Asker / Usta), Kahramanlık (3★ alınan bölümde; tek can, son 6 dalga, +1 yıldız). Yeni düşmanla ilk karşılaşmada bilgi kartı; düşmana dokununca bilgisi çıkar.
- III. seviyedeki her kule iki uzmanlaşmadan birine evrilir (`data/defs.json` → `branches`):
  Okçu → Alev / Ayaz, Kışla → Demir Muhafız / Pala Ustası, Büyücü → Yıldırım / Zehir Simyacısı, Mancınık → Neft / Gürz.
- Kule seviyesi sayıyı artırır, hasarı az artırır: okçu 1-2-3 okçu, kışla 3-4-5 asker, mancınık atış başına 1-2-3 gülle.
- Komutan seçiliyken dokunulan her yere gider (kule ya da inşa alanı olsa bile), hedefte mor bayrak çıkar. Kışla toplanma yeri menzil dışına verilirse menzildeki en yakın yol noktasına düzeltilir (mavi bayrak). Bayraklar birlik varınca kalkar.
- Harita iki parmakla yakınlaştırılır, tek parmakla kaydırılır (fareyle: tekerlek + sürükle).
- Reklamlı güçler (isteğe bağlı): **Güçlendir** — sıradaki Ok Yağmuru alevli yağar ya da sıradaki Destek 4 asker getirir (hangisi önce kullanılırsa; diğeri için yeni reklam). **Buz Nefesi** — bütün düşmanlar birkaç saniye donar, kuleler vurmaya devam eder.
- Kale geliştirmeleri: 7 dal (4 kule, kale, Ok Yağmuru, Destek) × 3 kademe (1★, 2★, 3★), sırayla açılır, her bölümde geçerlidir; "Sıfırla" yıldızları geri verir.
- Durum etkileri: yanma, yavaşlama, zehir (zırh aşındırır), kanama, sersemletme, yanan zemin.
- Her vuruşun gerçek hasarı düşmanın üstünde, kaynağının renginde sayı olarak çıkar; süreli hasar yarım saniyede bir toplanır, yoğun ateşte bir düşmandaki sayılar birleşir.
- Tüm görseller tek atlas'tan çizilir (kare başına ~30-35 çizim çağrısı). Parçacık, iz, çarpma, ölüm ve inşa animasyonları `render/battle_view.gd` içinde; FPS 45'in altına inerse efekt yoğunluğu otomatik yarıya iner.
- Ses: SFX / Müzik / Ortam veriyolları, sıkıştırıcı + sınırlayıcı, ses başına üst sınır ve varyasyonlar (`autoload/sfx.gd`).
- Sanat betikleri: `tools/art_lib.py` (çizim çekirdeği), `sprites_towers.py`, `sprites_units.py` (dost birlikler), `sprites_enemies.py` ve `sprites_enemies2.py` (düşmanlar: yürüme, saldırı, sarsılma kareleri), `sprites_fx.py`, `sprites_world.py`, `make_maps.py`.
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
godot --headless --path . --script res://tools/diag_balance.gd -- --diff=easy,normal,hard   # sefer denge raporu
python3 tools/make_levels.py && python3 tools/make_maps.py   # bölüm verisi + haritalar
```

## Lisanslar
- Godot Engine: MIT. Poing Studios AdMob eklentisi: MIT.
- Yazı tipleri: Cinzel, Alegreya Sans — SIL Open Font License (`assets/fonts/OFL-*.txt`).
- Tüm görseller ve müzik bu projede kodla üretilmiştir.
- Seslerin bir kısmı (kılıç, ok saplanması, taş, ateş, buz, para, mancınık gıcırtısı...) OpenGameArt'taki CC0 (kamu malı) kayıtlarla katmanlanır; kaynak listesi: `tools/cc0_audio_src/CREDITS.md`.
