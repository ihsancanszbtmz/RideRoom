# Sınır Kalesi

Godot 4.7 ile yapılmış, özgün bir 2D kule savunması (mobil, yatay ekran).

- 12 bölümlük sefer, 4 bölge (Çayır, Nehir, Bataklık, Kuzey) × 3 bölüm; her bölgenin son bölümünde boss (Haydut Ağası, Kuşatma Devi, Bataklık Cadısı, Savaş Beyi). Bölümler `tools/make_levels.py`, haritalar `tools/make_maps.py` ile üretilir.
- 4 kule türü × 3 seviye, 19 düşman türü + 4 boss, komutan kahraman, 2 büyü (Ok Yağmuru, Destek).
- Hasar türleri: fiziksel (zırh keser), patlayıcı (zırhın yarısı), büyü (büyü direnci keser), gerçek (hiçbiri kesmez).
- Uzmanlaşmış her kulenin altınla açılan 2 yeteneği vardır (3 kademe; örn. Alev Okçuları → Közler / Ateş Salvosu).
- 4 komutan (`data/defs.json` → `heroes`), her biri ayrı deneyim tutar, 10 seviyeye çıkar ve 2 otomatik yeteneği vardır:
  Komutan İhsan (yakın dövüş; Savaş Narası, Kalkan Duruşu), Avcı Hilal (okçu, uçanları vurur; Delici Ok, Ok Fırtınası),
  Bilge Kerem (büyücü; Zincir Yıldırım, Buz Halkası), Şifacı Elif (yakındaki yaralı dostu iyileştirir, yoksa saldırır; Şifa Halkası, Diriliş).
  Hilal 2., Kerem 4., Elif 6. bölüm kazanılınca katılır. Ana menüde **Komutanlar** ekranı: portre, seviye çubuğu, yetenekler, seçim ve reklamla eğitim (+600 deneyim).
- Komutan yetenekleri güçle dolar: verdiği hasarın %35'i (iyileştirdiği can ve aldığı hasarın yarısı da sayılır) her yeteneğin kendi sayacına eklenir. 1. yetenek 100, 2. yetenek 150 güç ister. Komutanın üstündeki çubuk hazır olmaya en yakın yeteneği gösterir (solda simgesi); dolunca kırmızı parlar ve yanıp söner.
- Komutan gücü III. seviye bir kuleye denk tutulur: Hilal bir vuruşta 140-220 (III. seviye okçu kulesi: 3 okçu × 50-80; 1,45 sn'de bir), İhsan 180-320 (can 4.000), Kerem 300-530 büyü (2,5 sn'de bir), Elif 170-310 kutsal hasar; menzilli komutanlar ölmediği için daha seyrek vurur, böylece dört komutan da toplam hasarın aşağı yukarı %15-25'ini verir (`tools/diag_share.gd`); her seviye biraz daha ekler. Komutanın okunun/büyüsünün izi ve kılıç savuruşunun parlayan yayı kule saldırılarından ayrı görünür, hasar sayıları daha büyük yazılır.
- Düşman yetenekleri: kaçınma, yenilenme, ikiye/üçe bölünme, yer altından geçme, iskelet diriltme, sapanla askere ateş, öfkelenme, kuleyi kaya ile susturma, ışınlanma, savaş narası.
- Modlar: zorluk (Acemi / Asker / Usta), Kahramanlık (3★ alınan bölümde; tek can, son 6 dalga, +1 yıldız). Yeni düşmanla ilk karşılaşmada oyun durur ve bilgi kartı çıkar (resmi, zayıf yönü kalın yazılı); düşmana dokununca bilgisi çıkar. İlk bölümde 6 adımlık eğitim.
- III. seviyedeki her kule iki uzmanlaşmadan birine evrilir (`data/defs.json` → `branches`):
  Okçu → Alev / Ayaz, Kışla → Demir Muhafız / Pala Ustası, Büyücü → Yıldırım / Zehir Simyacısı, Mancınık → Neft / Gürz.
- Bölüm zorluğu (`hp` çarpanı) `tools/tune_levels.gd` ile yapay oyuncuya göre ayarlanır, `tools/diag_heroes.gd --hero=ID --seed=N` her komutanla seferi kilitlerle baştan oynar.
- Kule seviyesi sayıyı artırır, hasarı az artırır: okçu 1-2-3 okçu, kışla 3-4-5 asker, mancınık atış başına 1-2-3 gülle.
- Komutan seçiliyken dokunulan her yere gider (kule ya da inşa alanı olsa bile), hedefte mor bayrak çıkar. Kışla toplanma yeri menzil dışına verilirse menzildeki en yakın yol noktasına düzeltilir (mavi bayrak). Bayraklar birlik varınca kalkar.
- Harita iki parmakla yakınlaştırılır, tek parmakla kaydırılır (fareyle: tekerlek + sürükle).
- Reklamlı güçler (isteğe bağlı): **Güçlendir** — sıradaki Ok Yağmuru alevli yağar ya da sıradaki Destek 4 asker getirir (hangisi önce kullanılırsa; diğeri için yeni reklam). **Buz Nefesi** — bütün düşmanlar birkaç saniye donar, kuleler vurmaya devam eder.
- Kule halkası: boş alanda sol üstte kırmızı X menüyü kapatır; bir seçim onay bekliyorken (yeşil tik) yanındaki kırmızı X seçimi geri alır.
- Boşta yıldız varken savaşa başlanırsa uyarı çıkar (Yıldızları Harca / Yine de Başla); Kule Geliştirmeleri düğmesi boşta yıldız varken parlar.
- Yapay oyuncu dört komutanla da 12 bölümün hepsini kazanıyor (en kötü bölüm 11 canla).
- Kule geliştirmeleri: 9 dal (4 kule, Sur Okçuları, Keskin Göz, kale, Ok Yağmuru, Destek) × 3 kademe (1★, 2★, 3★). Kademeler sefer ilerledikçe açılır (1. kademe kulesi/büyüsü gelince, 2. kademe 4. bölümde, 3. kademe 7. bölümde) ve **istenen sırayla** alınır; her bölümde geçerlidir; "Sıfırla" yıldızları geri verir.
- Bölüm bölüm açılanlar (`data/defs.json` → `rules.unlocks`; seferde geçerli, Kahramanlık ve testlerde de):

  | Bölüm | Kışla | Okçu | Mancınık | Büyücü | Diğer |
  |---|---|---|---|---|---|
  | 1 | II | I | – | – | Takviye, Sur Okçuları I, Gök Yıldırımı, Paralı Askerler |
  | 2 | III | II | I | – | Ok Yağmuru, Sur Okçuları II, Ateş Topu |
  | 3 | III | III | II | I | Sur Okçuları III, Buz Fırtınası |
  | 4 | III | III | III | II | Savaş Borusu |
  | 5 | III | III | III | III | uzmanlaşma |
  | 7+ | III | III | III | III | uzman yetenekleri |

  Sınırlar oynanan bölüme göredir: 12. bölüme gelmiş bir oyuncu 1. bölümü tekrar oynarsa yine yalnız Kışla II ve Okçu I kurar (`tests/test_unlocks.gd`).
  Düşmanlar açık kulelere uyar: uçanlar okçu açıkken, ağır zırhlılar büyücü açıldıktan sonra gelir (`tests/test_unlocks.gd`). Kilitli düğmede kaçıncı bölümde açılacağı yazar; yeni şey açan bölümün başında bilgi kartı çıkar.
- Can ve hasar sayıları ekranda 10 katı gösterilir (`Battle.SHOW`): okçu 40-60 vurur, haydudun canı 340. Oranlar ve denge aynıdır.
- Kritik vuruş: her kule, asker ve komutan %10 ihtimalle ×2 vurur; büyük, kırmızı, ünlemli sayı ve kısa kırmızı parlama. Keskin Göz dalı: şans %15, kritik hasarı ×2,5, ustalıkta +%5 / +×0,25. Büyüler ve diken hasarı kritik atmaz.
- Savaş kaydı: her kule (ve komutan) verdiği hasarı, öldürmeyi, kritiği, yakma / zehir / kanama / yanan zemin hasarını, sekme hasarını, yavaşlattığı ve sersemlettiği düşman sayısını (her düşman bir kez sayılır), kışlanın askerlerinin aldığı hasarı tutar. Kuleye dokununca bilgi kutusunda canlı görünür; duraklatma ve sonuç ekranındaki **Savaş Raporu** hepsini tablo olarak gösterir (`tests/test_record.gd`).
- **Sur Okçuları:** kale kapısının iki kulesine yalnızca sur okçusu kurulur (okçu kulesiyle aynı fiyat; 1. bölümde açılır, 2. bölümde II, 3. bölümde III). Her seviye bir okçu ekler (1-2-3), uzmanlaşmaz. Başta normal okçu kulesinin **⅓** gücüyle vurur; Kule Geliştirmeleri → Sur Okçuları: Sur Talimi (1★) ve Sur Ustaları (2★) birer ⅓ ekler (⅓ → ⅔ → tam, hangisi önce alınırsa), Gözcü Kuleleri (3★) menzil ve atış hızı +%15 (`tests/test_gate.gd`).
- **Kale içindeki köy** (`render/village.gd`): kapının arkasındaki avluda evler, kuyu, saman yığınları ve gezip dolaşan köylüler; yerleşim her haritada farklıdır (bölüm numarasıyla tohumlanır). Kaybedilen her can köyün aynı payını yakar: 20 candan 6'sı giderse (%30) evlerin ve köylülerin ~%30'u, 10'u giderse yarısı. Kapıya en yakın evler önce tutuşur: alev, kıvılcım, sonra yanık ev ve tüten duman; ölen köylüler yere düşer, diğerleri birkaç saniye panikle kaçar. Can geri gelse bile yıkım geri gelmez. Görseldir, oyunu etkilemez.
- **Altın Büyüleri** (`data/defs.json` → `gold_spells`, `tests/test_gold_spells.gd`): kule yerleri ve yükseltmeler bitince artan altın için. Sol alttaki altın düğmesi 5 büyülük tepsiyi açar:
  Gök Yıldırımı (en güçlü düşmana 2.000-2.600 büyü hasarı, 4 düşmana seker, sersemletir), Ateş Topu (gökten düşer, alanda 1.200-1.600 patlama hasarı, yakar, zemini 5 sn tutuşturur), Buz Fırtınası (alandakileri 3 sn dondurur, sonra yavaşlatır), Paralı Askerler (3 ağır zırhlı asker, 25 sn), Savaş Borusu (12 sn bütün kuleler %50 hızlı, %25 güçlü).
  Hepsi **aynı fiyattır**: **200 altın**. Hangisi kullanılırsa kullanılsın **hepsinin** fiyatı %20 artar (200 → 240 → 290 …); her yeni savaşta 200'e döner. Kullanılan büyü **60 sn** bekler, diğerleri **10 sn** kilitlenir. Tepsinin sonundaki reklam düğmesi (isteğe bağlı) o savaş boyunca bütün bekleme sürelerini **%80** kısaltır (60 → 12 sn, 10 → 2 sn). Savaş Raporu'nda her büyünün hasarı, kullanım sayısı ve harcanan altın görünür. Yıldırım gökten çatallı iner, Buz Fırtınası yerden buz sivrileri çıkarır.
- **Yakın dövüş kuralları** (bütün yakın dövüşçüler: askerler, milis, paralı askerler, Komutan İhsan ve sonradan eklenecekler; `core/battle.gd` → melee rules, `tests/test_melee.gd`):
  - Kışla menzili (askerlerin kuleden ayrılabileceği mesafe) 120 / 140 / 160.
  - Vuruşa gitme mesafesi ×1,5.
  - Bunun üçte biri kadar geniş ikinci bir bölge: orada 2 saniyeden uzun duran düşmana da gidilir.
  - Arkadan kimse tutmadan kaleye kaçan bir düşman varsa asker elindekini bırakıp kaleye daha yakın olanı yakalar.
- **Münzevi Şifacı:** yol kenarındaki çiftlik evlerinden (`data/houses.json`, `tools/make_maps.py` üretir) nadiren (35 sn'de bir %35 ihtimal, 2. dalgadan sonra, savaş başına en fazla 2) kukuletalı bir şifacı çıkar. Canı yarının altındaki komutanı ya da askeri biraz iyileştirir (3 kez %15); kimse yaralı değilse yola koşup bir canavarın önüne atılır: hasar vermez, canavar onu kesene kadar durur. İşi yoksa evine döner (`tests/test_hermit.gd`).
- **Yeni komutan gösterisi:** bir komutanı açan bölüm kazanılınca, bölüm sonu reklamından sonra tam ekran tanıtım çıkar (ışık huzmeleri, portre, yetenekler, savaş borusu fanfarı); bir kez gösterilir.
- Durum etkileri: yanma, yavaşlama, zehir (zırh aşındırır), kanama, sersemletme, yanan zemin.
- Her vuruşun gerçek hasarı düşmanın üstünde, kaynağının renginde sayı olarak çıkar; süreli hasar yarım saniyede bir toplanır, yoğun ateşte bir düşmandaki sayılar birleşir.
- Tüm görseller tek atlas'tan çizilir (kare başına ~30-35 çizim çağrısı). Parçacık, iz, çarpma, ölüm ve inşa animasyonları `render/battle_view.gd` içinde; FPS 45'in altına inerse efekt yoğunluğu otomatik yarıya iner.
- Ses: SFX / Müzik / Ortam veriyolları, sıkıştırıcı + sınırlayıcı, ses başına üst sınır ve varyasyonlar (`autoload/sfx.gd`).
- Sanat betikleri: `tools/art_lib.py` (çizim çekirdeği), `sprites_towers.py`, `sprites_units.py` (dost birlikler), `sprites_enemies.py` ve `sprites_enemies2.py` (düşmanlar: yürüme, saldırı, sarsılma kareleri), `sprites_fx.py`, `sprites_world.py`, `make_maps.py`.
- Görseller, haritalar, sesler ve müzik `tools/` altındaki Python betikleriyle üretilir (numpy + Pillow + ffmpeg).
- Reklamlar: isteğe bağlı ödüllü reklamlar ve bölüm sonunda (Ana Sayfa / Tekrar Dene'ye basınca) bir geçiş reklamı. Ana menüdeki "Reklam izle, 1 saat reklamsız oyna" düğmesi 6 ödüllü reklamı arka arkaya, kendiliğinden başlatır; sonuncudan sonra 1 saat geçiş reklamı çıkmaz (yarıda kalırsa ilerleme saklanır). Şu an Google test kimlikleri kullanılır.
- Abonelik (aylık, Google Play): `autoload/billing.gd`, Android köprüsü `addons/sk_billing` (kaynağı `tools/android-billing`, `build.sh` ile Gradle'sız derlenir; dışa aktarmada `com.android.billingclient:billing:8.0.0` eklenir).
  - **Reklamsız** (`sk_reklamsiz`, 50 TL): bölüm sonu reklamı yok, 2× hız reklamsız ve sınırsız.
  - **Yıldızlı Komutan** (`sk_komutan`, 100 TL): + yetenekler yarı güçle dolar (50 / 75), komutan yarı sürede doğar (20 sn → 10 sn), altın aura / iz / yetenek efektleri.
  - **Sınır Beyi** (`sk_sinir_beyi`, 150 TL): + GÜÇ (alevli Ok Yağmuru / 4 kişilik Destek) reklamsız.
  - Abonesiz oyuncu 2× hızı her savaşta bir kısa ödüllü reklamla açar (reklam yoksa ücretsiz açılır). Abonelik Google Play'den her açılışta okunur; çevrimdışıyken son durum 3 gün geçerli sayılır. Satın alımlar uygulama içinde onaylanır (acknowledge); sunucu tarafı doğrulama henüz yok.
  - Play Console'da yapılacaklar: bu üç ürün kimliğiyle üç abonelik, her birinde aylık otomatik yenilenen bir temel plan ve fiyat; test için lisans test kullanıcısı. Uygulama Play'e yüklenmeden ürünler listelenmez (oyun bu durumda yedek fiyatları gösterir).
- Komutanların yeniden doğma süresi 20 sn (Kerem 22 sn); yıldızlıysa yarısı.
- Kayıt `user://sinir_kalesi.json` içinde; oyundan çıkıp girince ilerleme korunur (`tests/test_save.gd`).

## Online, hesaplar ve web sürümü
- Sunucu: tek bir Cloudflare Worker (`server/`, ad `sinir-kalesi`), adres **https://sinirkalesi.icsteknoloji.net**
  (yedek: `sinir-kalesi.ihsancanszbtmz.workers.dev`). Aynı hesaptaki diğer worker'lara, alan adlarına ve
  veritabanlarına dokunmaz: kendi D1 veritabanı (`sinir-kalesi-db`), kendi KV deposu (`sinir-kalesi-web`) ve
  Durable Object'i (`Room`) vardır.
- **Hesap** (`autoload/net.gd`): ilk açılışta ad + şifre (PBKDF2, 8 yanlış denemede 10 dk kilit). İlerleme 5 sn
  sonra buluta yazılır; başka cihazda (telefon/web) aynı adla girince oynama süresi daha uzun olan kayıt kazanır.
  Ses, reklam ve abonelik ayarları cihazda kalır. Adlar `core/name_rules.gd` ve `server/src/names.js` ile
  denetlenir (küfür/argo, anlamsız harf dizileri); ortak test listesi `server/test/names.json`.
- **Global sıralama**: Yıldız (eşitlikte daha kısa oynama süresi önde), En Yüksek Bölüm (aynı kural), Komutan
  Puanı (tüm komutanlar arasında en yükseği). Her kategoride ilk 5. Sıra değişince ana menüde yeşil ▲ / kırmızı ▼
  bildirimi; bir kategoride 1. olan oyuncunun savaş başlarken ekranında "GLOBAL … BİRİNCİSİ" yazar.
- **Online savaş** (`autoload/online.gd`, `scenes/battle_screen.gd`, `core/coop_sync.gd`): oda kodu, arkadaş ekle
  / davet et, durum (Çevrimiçi · Lobide · Maçta · Maç izliyor), 2–6 savaşçı (odada en fazla 10 kişi; fazlası
  bekler ya da izler). Her oyuncunun kendi haritası; haritalar alt alta, parlayan çerçeveli ve adlı; ★ (BEN)
  ya da 6 sn hareketsizlik kendi haritana döndürür. Tek ortak kale, oyuncu sayısı kadar kapı ve can. Dalgaları
  oda yönetir (biri erken başlatınca herkese duyurulur); altın gönder / iste, altın büyülerini başkasının
  haritasına hediye et; sohbet; bitişte "Lobiye Dön (4/6 lobide)". Maçı izle: lobideki ya da arkadaş listesindeki
  oyuncu süren maçı izler.
- **Web sürümü** (iPhone Safari dahil): `tools/build_web.sh` (Godot Web dışa aktarma → `server/public`), sonra
  `tools/deploy_web.sh --remote` (dosyalar KV'ye) ve `cd server && npx wrangler deploy`. Her APK sürümünde web de
  aynı kodla güncellenir. Web'de reklamlar test (mock) reklamıdır, abonelik yoktur.
- Sunucu testleri: `cd server && npx wrangler dev` açıkken `node test/run.mjs` (63 kontrol). Çok oyunculu uçtan
  uca test: `godot --path . -- --coop=host|guest|watch --server=http://127.0.0.1:8787 --room-file=DOSYA`.

## Komutlar
```
godot --headless --path . --import                       # görsel değişince şart
godot --headless --path . --script res://tests/run_tests.gd
godot --path . -- --selftest | --capture=KLASÖR | --perf
python3 tools/make_maps.py && python3 tools/make_atlas.py
python3 tools/make_audio.py && python3 tools/import_cc0_audio.py && python3 tools/master_audio.py   # sentez + CC0 kayıtlar
# ElevenLabs sesleri ve komutan replikleri: tools/elevenlabs_src/ -> assets/audio_el/ (kredi harcar).
# Depo herkese açık olduğu için bu iki klasör git'te YOK; yayın paketinden önce yerinde olmalı.
# Klasör yoksa oyun assets/audio/ (CC0) seslerine döner ve komutanlar konuşmaz.
ELEVENLABS_API_KEY=... python3 tools/gen_elevenlabs.py && python3 tools/master_elevenlabs.py
godot --path . -- --fxshots=KLASÖR                       # mermi/bayrak/dondurma yakın plan
godot --headless --path . --script res://tools/diag_balance.gd -- --diff=easy,normal,hard   # sefer denge raporu
python3 tools/make_levels.py && python3 tools/make_maps.py   # bölüm verisi + haritalar
```

## Lisanslar
- Godot Engine: MIT. Poing Studios AdMob eklentisi: MIT.
- Yazı tipleri: Cinzel, Alegreya Sans — SIL Open Font License (`assets/fonts/OFL-*.txt`). Semboller (★ → ✓ ▲ ▼ ⅓ …) için DejaVu Sans alt kümesi — Bitstream Vera lisansı (`assets/fonts/LICENSE-DejaVu.txt`).
- Tüm görseller ve müzik bu projede kodla üretilmiştir.
- Seslerin bir kısmı (kılıç, ok saplanması, taş, ateş, buz, para, mancınık gıcırtısı...) OpenGameArt'taki CC0 (kamu malı) kayıtlarla katmanlanır; kaynak listesi: `tools/cc0_audio_src/CREDITS.md`.
