# Mobil Oyun Projesi — Pazar Araştırması, Konsept Seçimi ve GDD (v0.1)

> Tarih: 13 Aralık 2026 · Durum: **Onay bekliyor, kod yazılmadı**
> Hazırlayan rolü: Oyun direktörü / teknik mimar / ekonomi tasarımcısı

**Okuma notu — veri ile tahmini ayırma kuralı**

- **[Veri]**: Kaynağı belirtilmiş, yayımlanmış bir rapordan veya sayfadan alınmış bilgi.
- **[İkincil]**: Ücretli raporun (Sensor Tower, AppMagic vb.) bir haber sitesi veya özet bülteni üzerinden aktarılmış hali. Orijinal panele erişimim yok.
- **[Uzman görüşü]**: Benim değerlendirmem; ölçülmüş veri değildir.
- **[Model]**: Bu klasördeki `ekonomi_sim.py` simülasyonunun çıktısı; tasarım varsayımlarına dayanır, gerçek oyuncu verisi değildir.

**Erişemediğim şeyler (açıkça):** Sensor Tower / AppMagic / data.ai ücretli panelleri, Google Play konsolu verileri ve Google Play yorumlarının toplu analizi. Google Play yorumlarını tek tek kazımadım. Oyuncu şikâyeti bulguları yorum toplayıcı sayfalar, itch.io ve bir r/incremental_games tartışmasından (üçüncü taraf ayna) geliyor. Bu nedenle "pazar araştırması" kısmı yön göstericidir ve kapalı testte kendi verimizle doğrulanmalıdır.

---

## 1. Güncel pazar araştırmasının özeti

### 1.1 Pazarın genel resmi

| Bulgu | Tür | Kaynak |
|---|---|---|
| 2025'te mobil oyun IAP geliri ~81,75 milyar $ (+%1,3). Pazar büyümesi neredeyse durdu. | [İkincil] | Sensor Tower State of Gaming 2026 özeti — globalgamesforum, gameworldobserver |
| Hybrid-casual, IAP geliri büyüyen tek segment oldu (+%20, ~4,2 milyar $). | [İkincil] | Sensor Tower özeti (gamedevreports, globalgamesforum) |
| AppMagic'e göre hybrid-casual geliri 788 milyon $ (+%75), indirme 14,1 milyar (−%4). Sensor Tower'la rakamlar çok farklı; metodoloji farkı var, doğrudan karşılaştırılmamalı. | [İkincil] | AppMagic Mobile Market Landscape 2026 özeti |
| Casual geliri ~20,7 milyar $ (−%1), casual indirmeleri +%7,2. Yani **indirme bol, gelir dağıtımı zor**. | [İkincil] | AppMagic özeti |
| Ödüllü (rewarded) reklamlar 2025'te tüm reklam gösterimlerinin ~%17,7'sine çıktı (2024'te ~%11,5). Bu, sektörün zorunlu reklamdan isteğe bağlı reklama kaydığını gösteriyor. | [İkincil] | Sensor Tower verisi — Mistplay ve globalgamesforum özetleri |
| Merge, casual içinde en hızlı büyüyen alt tür olarak geçiyor (bir rapora göre yıllık +%74). Gossip Harbor 2025'in en büyük merge oyunu oldu. | [İkincil] | breakingthelines, Naavik, Udonis |
| H1 2026'da casual harcamaların %44'ünden fazlası puzzle türünde. | [İkincil] | AppMagic Casual Report H1 2026 / PocketGamer.biz |
| 2025'te en sert gelir düşüşü action türünde yaşandı (−%24,5). | [İkincil] | AppMagic özeti |
| RPG geliri genel olarak düşerken MapleStory: Idle RPG bir yılda 350 milyon $ üzerine çıktı. Ancak bu sonuç büyük bir IP'ye dayanıyor. | [İkincil] | PocketGamer.biz H1 2026 genre analysis |
| Arcade idle bir hybrid-casual alt türü. İlk 50 oyun ayda toplam 60 milyondan fazla indirme alıyor. | [İkincil] | Udonis (AppMagic verisi) |
| Idle Miner Tycoon 2022'de 150 milyon indirmeyi geçti. Aynı stüdyonun Idle Factory Tycoon oyunu ise (tarihsiz bir rapora göre) Idle Miner'ın çok gerisinde gelir elde etti. | [Veri] / [İkincil, tarihi belirsiz] | PocketGamer.biz, WN Hub |

### 1.2 Tutma (retention) referansları

| Metrik | Değer | Tür / Kaynak |
|---|---|---|
| Tüm türler medyanı (GameAnalytics, 2025 verisi) | D1 ≈ %22, D7 ≈ %3,4–4, D30 ≈ %0,7 | [İkincil] gamedevreports GameAnalytics özetleri |
| Üst %10 | D1 ≈ %40 | [İkincil] aynı kaynak |
| Idle yayıncısı East Side Games'in iç hedefi | "İyi D1 ≈ %40, D7 hedefi %20" | [Veri] Russell Ovans (ESG), 2024 sunumu |
| Idle/AFK türü için D1 %35–50 / D7 %20–30 / D30 %10–15 | Metodolojisi yok; iyimser kabul et | [Zayıf kaynak] Juego Studio blogu |

**Sonuç [Uzman görüşü]:** Idle türü, ortalama mobil oyundan belirgin şekilde daha iyi tutma sağlayabilen az sayıdaki türden biri. Offline ilerleme, oyuncuya geri dönmek için yapısal bir sebep veriyor. Bizim hedeflerimiz bu yüzden tür medyanının değil, ESG tipi hedeflerin biraz altında olmalı (bkz. §14).

### 1.3 Araştırma sorularına cevaplar

**1. Hangi türler güçlü ilgi görüyor?**
Hybrid-casual (IAP büyüyen tek segment), merge (en hızlı büyüyen casual alt türü), puzzle (casual harcamanın %44'ü), idle RPG (tek tük ama büyük başarılar) ve arcade idle (yüksek indirme). Klasik action ve hyper-casual ise geliyle zorlanıyor. [İkincil]

**2. Kolay öğrenilen ama uzun oynanan oyunlar?**
Merge (sürükle–bırak, 5 saniyede öğrenilir, onlarca seviyelik derinlik), idle tycoon, idle RPG, match-3 ve survivors-like. Ortak noktaları şunlar: tek bir parmak hareketi, sayıların ve görselin birlikte büyümesi ve her zaman görünür bir "sonraki hedef". [Uzman görüşü]

**3. Oyuncular hangi mekanikler sayesinde oyunu silmiyor?** [Uzman görüşü + r/incremental_games tartışması]
- Oyuncu yokken de ilerleme (offline kazanç) ve dönüşte bunu "toplama" anı.
- Her an görünür bir sonraki hedef: "bir sonraki oyuncak", "bir sonraki atölye".
- Koleksiyon tamamlama, yani boş albüm kareleri.
- Kısa ama anlamlı seanslar (2–5 dk).
- Anlamlı kararlar. Reddit'teki bir yorum, en kötü idle oyunları "tek seçeneğin 1. kademeyi almak ya da 2. kademe için para biriktirmek olduğu" oyunlar olarak tarif ediyor.
- Başta yavaş, sonra patlayan ilerleme sevilmiyor; ilk dakikalar hızlı olmalı.

**4. Ödüllü reklamlar hangi oyunlarda doğal duruyor?**
Idle/tycoon (2x üretim, offline kazancı katlama), merge (ekstra kutu), roguelite (ölünce devam / ekstra seçim) ve puzzle (ekstra hamle). Idle, ödüllü reklamın "doğal evi"dir. Çünkü oyunun para birimi zamandır; reklam "zaman satın alır" ve bu oyuncuya dürüst bir takas olarak görünür. [Uzman görüşü]

**5. Oyuncular reklamdan en çok neden şikâyet ediyor?** [Yorum toplayıcılardan örnekler]
- Çok fazla, zorla gösterilen reklam (Idle Office Tycoon ve Idle Clickers yorumları).
- İlerlemenin reklama bağlanması: "ilerleme büyük ölçüde reklam izlemeye ya da para harcamaya bağlı" (Idle Heroes Tycoon).
- Gelirin devam etmesi için birkaç dakikada bir reklam izleme zorunluluğu (Little Farm Story).
- Ödeme duvarı (paywall).
- [Uzman görüşü, sektörde bilinen] Her aksiyondan sonra çıkan geçiş reklamları, izlenip ödülü verilmeyen reklamlar, sahte kapat düğmeleri ve yüklenmeyen reklam için oyuncuyu bekletmek.
- **Çıkarılan ders:** Reklam ilerlemeyi *hızlandırmalı*, ilerlemenin *koşulu* olmamalı. Zorunlu reklam olmamalı.

**6. Küçük ekip için gerçekçi türler?**
2D idle, merge, idle tycoon, puzzle ve hafif roguelite. 3D arcade idle, idle RPG (yüzlerce karakter/beceri), canlı servisli PvP ve gacha ise içerik ve sunucu maliyeti yüzünden zor. [Uzman görüşü]

**7. Niş fırsat nerede?**
Büyük oyuncular IAP ağırlıklı, gacha ve agresif monetizasyonla çalışıyor. Bizim fırsatımız **"saygılı reklam modeli + gerçek kararlar + sıcak, koleksiyonluk bir tema"** kombinasyonunda. Merge'in kolaylığı ile idle'ın offline döngüsü birleşiyor; buna "sipariş" katmanıyla gerçek kararlar ekleniyor. Tema olarak da sıradan fabrika yerine duygusal bağ kuran bir tema seçiliyor. [Uzman görüşü]

---

## 2. Mini Fabrika: güçlü ve zayıf yönler

### Güçlü yönler
- **Kanıtlanmış tür:** Idle tycoon büyük kitleye ulaştı (ör. Idle Miner Tycoon 150 milyonun üzerinde indirme). [Veri]
- **Ödüllü reklamla mükemmel uyum:** 2x üretim ve offline katlama gibi ödüller oyuncuya doğal gelir.
- **Offline ilerleme** sayesinde tutma için yapısal bir sebep var.
- **2D, küçük ekiple yapılabilir;** düşük donanımda rahat çalışır.
- **İçerik eklemek kolay:** yeni hat, yeni ürün, yeni bölge.

### Zayıf yönler
- **Doymuş ve markalı rakipler var:** "Factory/Miner tycoon" kategorisi yıllardır aynı büyük stüdyoların elinde. Aynı aramalarda, aynı reklam kreatifleriyle yarışırız.
- **Tema duygusal bağ kurmuyor:** "Fabrika" soyut ve gri. Mağaza sayfasında ve reklam videosunda ayırt edici değil. Aynı stüdyonun factory temalı oyunu bile miner temalısının çok gerisinde kaldı. [İkincil, tarihi belirsiz; yön göstergesi olarak]
- **Klasik "yükselt butonuna bas" döngüsünde karar derinliği düşük.** Oyuncu şikâyetlerinin çekirdeği tam olarak bu ("tek seçenek: al ya da bekle").
- **İlk 30 saniye zayıf:** Sayılar büyür ama ekranda dokunsal, tatmin edici bir aksiyon yoktur.
- **"Yeni üretim hattı" mantığı içerik maliyetini artırır:** Her hat için makine, ürün, animasyon ve UI gerekir.

**Hükmüm [Uzman görüşü]:** Mini Fabrika'yı *olduğu gibi* yapmayı önermiyorum. Ama DNA'sı (üretim, yükseltme, büyüme, offline kazanç, ödüllü reklam) çok değerli. Seçtiğim konsept bu DNA'yı koruyor; çekirdek etkileşimi ve temayı değiştiriyor.

---

## 3. Alternatif konseptler (Mini Fabrika dahil 7 konsept)

| # | Konsept | Özet |
|---|---|---|
| A | **Mini Fabrika** (klasik idle tycoon) | Makine satın al/yükselt, hat aç, offline üret. |
| B | **Kurmalı Atölye** (merge + idle + sipariş) | Kurmalı teneke oyuncak yapan makineleri tezgâhta birleştir. Oyuncaklar kendiliğinden üretilip satılır. Müşteri siparişleri ve koleksiyon albümü var. |
| C | **Arcade idle (3D)** | Karakterle yürü, stok taşı, istasyonları doldur ve genişlet. |
| D | **Oto-savaş roguelite (survivors-lite)** | Tek parmakla hareket et, silahlar otomatik ateş eder, run sonunda kalıcı geliştirme yap. |
| E | **Konveyör bulmaca-fabrika** | Küçük ızgarada bant ve makine yerleştirerek üretim zinciri tasarla (bulmaca + idle). |
| F | **Cozy idle kafe/restoran** | Müşterilere hizmet et, mutfağı ve dekoru büyüt. |
| G | **Idle RPG** | Kahramanlar otomatik savaşır; kahraman topla, ekipman yükselt. |

---

## 4. Karşılaştırmalı değerlendirme

> **Bu puanlar [Uzman görüşü]dür; ölçülmüş veri değildir.** 1 = zayıf, 5 = güçlü. "Geliştirme kolaylığı" ve "içerik maliyeti" satırlarında yüksek puan *kolay/ucuz* demektir.

| Kriter | A Mini Fabrika | **B Kurmalı Atölye** | C Arcade idle | D Roguelite | E Konveyör bulmaca | F Cozy kafe | G Idle RPG |
|---|---|---|---|---|---|---|---|
| İlk 30 sn kancası | 2 | **5** | 5 | 5 | 2 | 3 | 3 |
| Tekrar oynanabilirlik | 3 | **4** | 3 | 5 | 4 | 3 | 4 |
| D1 potansiyeli | 3 | **4** | 4 | 4 | 3 | 3 | 4 |
| D7 / D30 potansiyeli | 3 | **4** | 2 | 3 | 3 | 3 | 4 |
| Ödüllü reklam uyumu | 5 | **5** | 4 | 4 | 3 | 4 | 4 |
| Reklama doğal teşvik | 4 | **5** | 3 | 4 | 2 | 4 | 3 |
| Silinmeme potansiyeli | 3 | **4** | 2 | 3 | 3 | 3 | 4 |
| Özgünlük | 1 | **3** | 1 | 2 | 4 | 2 | 1 |
| Geliştirme kolaylığı | 5 | **4** | 2 | 3 | 3 | 3 | 1 |
| Grafik/içerik maliyeti | 4 | **4** | 2 | 2 | 4 | 2 | 1 |
| Düşük donanım uyumu | 5 | **5** | 3 | 3 | 5 | 4 | 4 |
| Küçük ekiple yapılabilirlik | 5 | **5** | 2 | 3 | 4 | 3 | 1 |
| Uzun vadeli içerik ekleme | 4 | **5** | 3 | 4 | 3 | 4 | 4 |
| Gelir potansiyeli (bizim ölçeğimizde) | 3 | **4** | 3 | 3 | 2 | 3 | 4 |
| **Toplam (70 üzerinden)** | **47** | **61** | **39** | **48** | **45** | **44** | **42** |

**Neden diğerleri değil?**
- **C Arcade idle:** 3D karakter, animasyon ve fizik maliyeti yüksek. Tür, büyük yayıncıların UA bütçesine bağımlı ve uzun vadeli tutması zayıf.
- **D Roguelite:** Kancası güçlü ama action geliri düşüşte (−%24,5) [İkincil]. Dengeleme ve içerik (düşman, silah, harita) yükü fazla.
- **E Konveyör bulmaca:** En özgün fikir ama ilk 30 saniyede öğretmesi zor ve kitlesi dar. Ödüllü reklam teşviki zayıf. **Yedek konsept** olarak saklıyorum.
- **F Cozy kafe:** Karakter ve animasyon yükü yüksek, tür doymuş.
- **G Idle RPG:** İçerik/gacha yükü küçük ekibin taşıyamayacağı ölçekte. Başarılı örnekler büyük IP'lere dayanıyor.

---

## 5. Seçilen konsept

# **Kurmalı Atölye** (uluslararası çalışma adı: *Windup Works*)
**Tür:** Merge + idle tycoon (hybrid-casual), 2D, dikey ekran, çevrimdışı oynanabilir.

**Tek cümle:** *Eski usul kurmalı teneke oyuncakları birleştirerek küçük bir tamirci tezgâhını dünyanın en ünlü oyuncak fabrikasına dönüştür.*

> İsim notu: "Kurmalı Atölye" ve "Windup Works" **çalışma adlarıdır**. Mağazaya çıkmadan önce Google Play'de, EUIPO/TÜRKPATENT'te ve USPTO'da benzer marka taraması yapılmalı.

## 6. Seçimin gerekçesi

1. **Mini Fabrika'nın güçlü DNA'sını koruyor:** üretim, büyüme, offline kazanç, yükseltme, ödüllü reklam.
2. **En zayıf iki noktasını düzeltiyor:**
   - *İlk 30 saniye:* İki oyuncağı birbirinin üstüne sürüklemek anında, dokunsal ve tatmin edici bir aksiyon (merge, en hızlı büyüyen casual alt türü [İkincil]).
   - *Karar derinliği:* Tezgâhtaki sınırlı slot, siparişler (bir makineyi teslim edip büyük ödül mü alırsın, yoksa üretimde mi tutarsın?) ve atölyeler arası yatırım tercihi.
3. **Tema farkı:** Kurmalı teneke oyuncaklar retro, sıcak ve koleksiyonluk. Bir mağaza ekran görüntüsünde "fabrika gri kutularından" ayrışıyor. Her yeni seviye *yeni bir oyuncak* demek; ilerleme görsel olarak hissediliyor.
4. **Ödüllü reklam bu oyunda doğal duruyor:** "Kurma Turbosu" (2x üretim), offline kazancı katlama, sipariş ödülünü katlama ve hediye kutusunu yükseltme.
5. **Küçük ekip ve düşük donanım için uygun:** 2D, sprite ve tween animasyonu yeterli. 3D, fizik ve sunucu gerekmiyor.
6. **Ölçeklenebilir içerik:** Yeni atölye = 12 yeni oyuncak sprite'ı + bir arka plan. Etkinlikler ve sezonlar aynı sistemle yapılabiliyor.

Rakip gerçeği: "Merge + idle" kombinasyonu da yeni değil, pazarda bu tarz oyunlar var. Farkı **tema + sipariş kararları + saygılı reklam modeli** oluşturacak. Bu yüzden özgünlüğe 5 değil 3 verdim.

---

## 7. Oyun Tasarım Dokümanı (GDD) — özet

### 7.1 Temel döngü (core loop)
```
Kutu al (coin) → Oyuncak makinesi tezgâha düşer
      ↓
Aynı seviyeden iki makineyi birleştir → üst seviye oyuncak makinesi (gelir ≈ 2,2x)
      ↓
Makineler kendiliğinden kurulur ve oyuncak üretir → bant → kargo kamyonu → coin
      ↓
Coin ile: daha çok kutu / tezgâh slotu / atölye yükseltmesi / yeni atölye
      ↑___________________________________________________|
Yan döngüler: Siparişler (makine teslim et → büyük ödül), Albüm (yeni oyuncak = yeni kart),
Günlük hediye, Fuar (prestij)
```

### 7.2 Sistemler

| Sistem | Açıklama | MVP? |
|---|---|---|
| **Tezgâh (merge ızgarası)** | 4×3 = 12 slot (yükseltmeyle 15). Sürükle–bırak ile birleştirme. Boş slota taşıma. | ✅ |
| **Kutu satın alma** | Kutu seviyesi = en yüksek seviye − 4 (en az 1). Fiyat üstel olarak artar. | ✅ |
| **Üretim** | Her makine kendi döngüsünde bir oyuncak üretir; oyuncaklar banda düşer. Gelir/sn tek formülle hesaplanır; görsel yalnızca temsilidir. | ✅ |
| **Kurma (aktif dokunuş)** | Bir makineye dokunmak onu 5 sn %50 hızlandırır. Aktif oyuncuya küçük, bağımlılık yaratmayan bir bonus. | ✅ |
| **Atölyeler** | Teneke → Ahşap → Pelüş (MVP'de 3 atölye × 12 oyuncak). Atölyeler paralel üretir. | ✅ (3) |
| **Siparişler** | Panoda aynı anda 3 sipariş. Ör. "L7 Teneke Robot teslim et → 10 dk'lık gelir + 5 Vida". | ✅ |
| **Albüm** | Her yeni oyuncak bir kart açar. Atölye albümü tamamlanınca kalıcı +%10 gelir. | ✅ |
| **Offline kazanç** | Başta 2 saat tavan, %50 verim. Yükseltmelerle 8 saate ve %100'e çıkar. | ✅ |
| **Günlük hediye takvimi** | 7 günlük döngü. Kaçırılan gün cezalandırılmaz; kaldığın yerden devam edilir. | ✅ |
| **Fuar (prestij)** | 3. atölye açıldıktan sonra kullanılabilir: sıfırla, "Patent" kazan, kalıcı bonus al. | ✅ (basit) |
| **Vida (ikincil para)** | Siparişlerden ve günlük hediyelerden gelir. Kalıcı atölye yükseltmelerinde kullanılır (slot, offline tavanı). **Satın alınamaz (MVP).** | ✅ |
| Etkinlikler, sezonlar, kozmetik, bulut kayıt, IAP | — | ❌ sonra |

### 7.3 Oyuncunun ilk deneyimi

**İlk 5 dakika**
- 0:00 — Tek dokunuşla oyuna başlanır; giriş/kayıt yok. Masada 2 adet L1 "Zıplayan Kurbağa" var; bir el animasyonu onları birleştirmeyi gösterir.
- 0:20 — İlk merge: "Yürüyen Ördek" (L2). Coin akışı başlar ve "Kutu Al" butonu parlar.
- 1:00–3:00 — L5–L7'ye ulaşılır [Model: L5 ≈ 1,2 dk, L7 ≈ 3,5 dk]. İlk sipariş tamamlanır ve Vida tanıtılır.
- ~3:00 — **İlk Kurma Turbosu reklamsız, hediye olarak verilir.** Oyuncu 2x'in nasıl hissettirdiğini öğrenir. Sonraki turbolar isteğe bağlı reklamla açılır.
- 5:00 — L8 civarı. Albümün ilk sayfası yarıya dolar.

**İlk 30 dakika**
- L12'ye ulaşılır [Model: reklamsız ≈ 27 dk]. Tezgâh slotu yükseltmesi (Vida ile) ve 5–8 sipariş tamamlanır.
- 2. atölye (Ahşap) görünür ve açılmasına az kalmıştır; hedef net.
- Oyuncu offline kazancı ilk kez görmek üzere bilgilendirilir ("2 saat boyunca atölye çalışmaya devam eder").

**İlk gün (3–4 seans, toplam ~60–90 dk aktif + offline)**
- 1. atölye tamamlanır (L12), 2. atölye açılır ve L6–8'e gelir.
- Albümün 1. sayfası tamamlanır (kalıcı +%10).
- Fuar (prestij) ekranı kilitli ama görünür: "3. atölyeyi aç → ilk Fuar'a katıl".

**Oyuncu ertesi gün neden geri döner?**
1. Offline tavanı dolmuştur; "kamyon dolu, teslim almayı bekliyor" hissi oluşur.
2. Günlük hediyenin 2. günü daha iyidir (ör. ücretsiz yüksek seviye kutu).
3. Sipariş panosu yenilenmiştir.
4. 3. atölye ve ilk Fuar ulaşılabilir bir hedeftir (2.–4. gün).
5. Albümde ne kadar oyuncak eksik olduğu görünür.

---

## 8. Oyun ekonomisi taslağı

### 8.1 Para birimleri
| Para | Kaynak | Harcama | Not |
|---|---|---|---|
| **Coin** (ana) | Üretim, siparişler, offline | Kutu, yeni atölye | Her Fuar'da sıfırlanır |
| **Vida** (ikincil) | Siparişler, günlük hediye, albüm | Kalıcı yükseltmeler (slot, offline tavanı/verimi, kutu kalitesi) | Fuar'da korunur. MVP'de satın alınamaz |
| **Patent** (prestij) | Fuar'a katılım | Kalıcı gelir çarpanları ve kolaylıklar | Uzun vade |

### 8.2 Formüller (1. atölye, başlangıç değerleri — kapalı testte ayarlanacak)
- **Gelir:** `gelir(L) = 1 × 2,2^(L−1)` coin/sn. L1 = 1/sn, L6 ≈ 51/sn, L12 ≈ 5.800/sn.
  - Merge, 2 slotu 1 slota indirip geliri 2,2 kat (yani çift başına %10 fazla) yaptığı için her zaman doğru hamledir. Karar, *kutu almak ile sipariş için makine saklamak* arasında yapılır.
- **Kutu fiyatı:** `15 × 4^(kutuSeviyesi−1) × 1,12^(o seviyeden alınan kutu sayısı)`.
- **Kutu seviyesi:** `max(1, enYüksekSeviye − 4)`. Oyuncu geriye düşmez, eski seviyeleri tekrar tekrar grind etmez.
- **Atölye geçişi:** 2. atölyenin L1'i, 1. atölyenin L8'i kadar kazandırır (×~250). Açılış maliyeti = 1. atölyenin ~10 dakikalık L12 geliri.
- **Sipariş ödülü:** Teslim edilen makinenin ~10–15 dakikalık geliri + 3–10 Vida. Makineyi kaybetmenin bedelinden açıkça daha cazip olmalı.
- **Offline:** `kazanç = kayıt anındaki gelir/sn × min(geçenSüre, tavan) × verim`. Başlangıçta tavan 2 saat, verim %50. Vida yükseltmeleriyle tavan 8 saate, verim %100'e çıkar.

### 8.3 İlerleme eğrisi [Model — `ekonomi_sim.py`, yalnızca aktif oyun, 1 atölye]

| Seviye | Reklamsız | Ort. ×1,3 | Ort. ×1,5 |
|---|---|---|---|
| L5 | 1,2 dk | 0,9 dk | 0,8 dk |
| L8 | 4,5 dk | 3,5 dk | 3,0 dk |
| L10 | 9,7 dk | 7,5 dk | 6,5 dk |
| L12 | 26,9 dk | 20,8 dk | 18,0 dk |
| L14 | 84 dk | 65 dk | 56 dk |
| L16 | 4,5 sa | 3,5 sa | 3,0 sa |

Her yeni seviyeye ulaşma süresi bir öncekinin ~1,8 katı. Bu, idle türünün klasik "hızlı başla, giderek yavaşla" ritmi. Yavaşlama hissedilmeye başladığında (L12 civarı) yeni atölye açılır ve tempo yeniden hızlanır.

### 8.4 Aşamalar
| Aşama | Süre (tahmini) | İçerik | Oyuncunun motivasyonu |
|---|---|---|---|
| **Erken** | Gün 1 | Atölye 1–2, temel merge, ilk siparişler | Keşif, hızlı ödül, yeni oyuncaklar |
| **Orta** | Gün 2–7 | Atölye 3, ilk 1–3 Fuar, Vida yükseltmeleri, albüm | Optimizasyon, kalıcı güçlenme |
| **İleri** | Hafta 2+ | Fuar döngüleri, (sonra) etkinlik atölyeleri, sezonluk oyuncaklar | Koleksiyon, verimlilik, sınırlı süreli içerik |

### 8.5 Reklamın ekonomiyi bozup bozmadığı — hesap

**Ödüllü reklam yerleşimleri (MVP'de 4 adet):**

| Yerleşim | Ödül | Sınır | Değer (30 sn reklam karşılığı) |
|---|---|---|---|
| **Kurma Turbosu** | 5 dk boyunca 2x üretim. Turbo süresi biriktirilebilir (en fazla 30 dk). | Günde 8 | 5 dakikalık ekstra üretim |
| **Kamyon Dolu** (offline dönüşü) | Offline kazanç ×2 | Her dönüşte 1 (en az 15 dk uzak kalınmışsa) | 1–8 saatlik offline'ın yarısı kadar |
| **Sipariş Bonusu** | Sipariş ödülü ×2 *veya* siparişi yenileme | Siparişte 1, günde 6 | ~10–15 dk'lık gelir |
| **Hediye Kutusu** | 15 dakikada bir ücretsiz kutu; reklamla kutu +2 seviye | Günde 6 | 3 kutu değeri |
| **Toplam günlük tavan** | | **~20** | Tavana ulaşılınca "yarın tekrar" yazar |

**Kullanıcının örneğine göre karşılaştırma:**
- Sizin örneğiniz: 2 dk oyun = 100 coin; 30 sn reklam = +100 coin. Reklam, oyunun 4 katı zaman verimliliği sağlıyor.
- Bizim turbomuz: 30 sn reklam = 5 dk üretim. Reklam, oyunun ~10 katı verimliliği sağlıyor. **Cazip.** Ama bu sonsuz değil; günde 8 turbo = toplam +40 dk üretim.

**Ekonomiyi neden bozmuyor? [Model + matematik]**
- Ekonomi üstel: Her seviye bir öncekinin ~1,8 katı süre istiyor. Gelire sabit bir çarpan eklemek, oyuncuyu yalnızca `log(çarpan)/log(1,8)` seviye öne taşır.
- Aktif oyunda ortalama ×1,5 (çok reklam izleyen oyuncu): ~0,7 seviye önde. Simülasyonda aynı seviyeye **~%33 daha kısa** sürede ulaşıyor.
- Ortalama ×1,3 (orta düzey izleyici): ~0,45 seviye önde, **~%23 daha kısa** sürede.
- Offline ×2 eklenince ağır reklam izleyicisinin günlük toplam kazancı reklamsız oyuncuya göre tahminen +%40–60 olur. Bu da milestone sürelerinde ~%30–35 kısalmaya ve **en fazla 1 seviyelik farka** denk gelir.
- **Sonuç:** Reklam izleyen oyuncu belirgin şekilde hızlı ilerler (cazip). Ama reklamsız oyuncu *aynı içeriğe* ~1,3–1,5 kat sürede ulaşır. Hiçbir içerik, atölye, oyuncak veya albüm kartı reklam izlemeye bağlı değildir.

**Reklamsız oyuncunun garantileri (tasarım kuralı):**
1. Hiçbir zorunlu reklam yok: geçiş (interstitial) yok, banner yok, açılış reklamı yok.
2. İlk turbo ücretsiz. Günlük hediye takviminde 2 ücretsiz turbo var.
3. Offline verim yükseltmesi (%100'e kadar) Vida ile alınabilir; reklam gerekmez.
4. Reklam yüklenmezse oyuncu beklemez; buton gri olur ve "şu an reklam yok" yazar.

---

## 9. Reklam gelir modeli

### 9.1 Model
- **MVP:** Yalnızca ödüllü reklam (AdMob, Google UMP onay yönetimiyle). IAP yok. Hedef, saf reklam ekonomisini ölçmek.
- **Sürüm 1.x (veriye göre):**
  - **"Altın Anahtar" tek seferlik satın alma:** Reklam ödülleri reklam izlemeden alınır + offline ×1,5. Klasik "reklamları kaldır" seçeneğinin ödüllü reklam karşılığı.
  - Başlangıç paketi (Vida + kozmetik) ve kozmetik atölye temaları.
  - **Kesinlikle yok:** Loot box / ücretli gacha (hem mevzuat riski hem tasarım ilkesi), zorunlu geçiş reklamı.
- **Reklam ağı:** AdMob ile başla. Ölçek oluşunca mediation (AdMob Mediation ile ikinci/üçüncü ağ) değerlendirilir.

### 9.2 Gelir tahmini — **tamamen [Varsayım]**, doğrulanmış veri değil
eCPM değerlerini güvenilir bir kaynaktan doğrulayamadım; ülkeye, mevsime ve ağa göre çok değişiyor. Aşağıdaki tablo yalnızca **büyüklük sırası** için.

| Senaryo | Reklam/DAU/gün | Ödüllü eCPM (varsayım) | ARPDAU (reklam) |
|---|---|---|---|
| Türkiye ağırlıklı, temkinli | 3 | 2 $ | ~0,006 $ |
| Karma (TR + Avrupa + LatAm) | 4 | 6 $ | ~0,024 $ |
| Tier-1 ağırlıklı | 5 | 15 $ | ~0,075 $ |

Örnek: 10.000 DAU × 0,024 $ ≈ günde 240 $ ≈ ayda 7.200 $ (karma senaryo, varsayım). **Kritik ders:** Gelir; DAU, Tier-1 payı ve reklam izleme oranının çarpımı. Kapalı ve açık testte ölçülecek ilk metrikler bunlar. Ücretli kullanıcı edinimi (UA), ancak LTV > CPI kanıtlanınca yapılmalı.

### 9.3 Ölçülecek reklam metrikleri
Reklam butonu gösterim → tıklama oranı, izleme tamamlama oranı, günlük izleyen DAU yüzdesi (hedef ≥ %35), oyuncu başına izleme dağılımı, reklam sonrası seans uzunluğu ve reklam izleyen/izlemeyen kohortların D7 farkı (reklam tutmayı düşürmemeli).

---

## 10. Oyuncu tutma sistemi

**MVP'ye girenler (en verimli 7 mekanik):**
1. **Offline kazanç + "Kamyon Dolu" anı** — en güçlü geri dönüş sebebi.
2. **Siparişler (3 slot, yenilenir)** — günlük kısa hedefler; günlük görev sisteminin yerini tutar ve oyuna gömülüdür.
3. **Albüm (koleksiyon)** — yeni oyuncak = yeni kart; sayfa tamamlanınca kalıcı bonus.
4. **7 günlük hediye takvimi (cezasız)** — kaçırılan gün sıfırlamaz.
5. **Fuar (prestij)** — D3–D30 arasında uzun vadeli hedef ve "yeniden hızlı ilerleme" keyfi.
6. **Kalıcı Vida yükseltmeleri** — kalıcı güçlenme hissi.
7. **Ölçülü bildirim** — günde en fazla 2: "Kamyon doldu" (offline tavanına ulaşınca) ve "Günlük hediye hazır". İzin, ilk offline dönüşünden sonra istenir (Android 13+ POST_NOTIFICATIONS); ayarlardan kapatılabilir.

**Sonraya bırakılanlar:** haftalık görevler, sezonluk oyuncak etkinlikleri (sınırlı süreli "Bayram Atölyesi"), kozmetik atölye temaları, liderlik tablosu, bulut kayıt (Play Games Services), sosyal/kulüp özellikleri.

---

## 11. Telif, özgünlük, lisans ve politika

- **Mekanik ile kopya ayrımı:** Merge, idle ve prestij genel oyun mekanikleridir; korunmazlar. Başka bir oyunun adı, karakterleri, sanat stili, UI düzeni, ses/müzik ve mağaza görselleri kopyalanmayacak. Referans oyunların ekran görüntüleri asset olarak kullanılmayacak.
- **Özgün kimlik:** Retro kurmalı teneke oyuncak teması, kendi oyuncak tasarımlarımız (ör. "Zıplayan Kurbağa", "Davulcu Ayı", "Roket Kedi") ve kendi logomuz.
- **Asset lisans kuralı:** Tüm üçüncü taraf assetler `assets/LICENSES.md` içinde kaydedilecek (kaynak, lisans, tarih). Prototipte CC0 (ör. Kenney) kullanılabilir; nihai görseller özgün olacak (kendi çizimimiz veya sözleşmeyle, haklar devredilerek). Fontlar SIL OFL lisanslı olacak. Müzik ve sesler sipariş edilecek veya CC0 / ticari kullanıma açık lisanslı olacak.
- **Motor lisansı:** Godot MIT lisanslıdır; telif ücreti veya gelir payı yoktur. Godot'un ve gömülü üçüncü taraf bileşenlerinin lisans metinleri oyunda bir "Krediler/Lisanslar" ekranında gösterilmeli (Godot bunları `Engine.get_license_text()` / `get_copyright_info()` ile sağlıyor).
- **Google Play:**
  - Yeni uygulamalar ve güncellemeler 31 Ağustos 2026'dan itibaren **Android 16 (API 36)** hedeflemeli [Veri — Play Console Yardım].
  - Kişisel geliştirici hesabı (13 Kasım 2023 sonrası açılmışsa): Üretime çıkmadan önce **en az 12 test kullanıcısıyla, kesintisiz 14 günlük kapalı test** gerekli [Veri — Play Console Yardım]. Takvimde buna yer ayrıldı.
  - Data Safety formu, gizlilik politikası URL'si ve IARC yaş derecelendirmesi doldurulacak.
- **Çocuk kitlesi riski (önemli):** Oyuncak teması çocuklara hitap ediyor gibi algılanabilir. Bu durumda Families politikası (sertifikalı reklam SDK'sı, kişiselleştirilmemiş reklam, ek kısıtlar) devreye girer. Önlemler: Görsel dili "nostaljik koleksiyon" çizgisinde, yetişkin/genç odaklı tutmak; hedef kitleyi 13+ (tercihen 18+) beyan etmek; mağaza metin ve görsellerinde çocuk odaklı pazarlamadan kaçınmak. Yine de karma kitle çıkarsa Families gereksinimlerine uyum planı hazırlanacak.
- **Gizlilik / reklam:** AdMob, AEA/UK/İsviçre kullanıcıları için Google sertifikalı bir CMP (Google UMP) kullanılmasını şart koşuyor. Kullanıcıya onayını geri çekme imkânı (gizlilik seçenekleri butonu) sunulmalı [Veri — AdMob Yardım / geliştirici belgeleri]. Türkiye için KVKK aydınlatma metni gizlilik politikasına eklenecek. Kişisel veri toplanmayacak: Hesap yok, analitikte reklam kimliği dışında kişisel veri tutulmayacak.

---

## 12. Teknik mimari

### 12.1 Kararlar ve gerekçeler

| Konu | Karar | Gerekçe / alternatif |
|---|---|---|
| **Motor** | **Godot 4 (güncel kararlı 4.x)** | MIT lisans, ücret yok. 2D'de çok güçlü, küçük APK, hızlı iterasyon. *Unity* reklam/IAP ekosisteminde daha olgun (en güçlü alternatif) ama 2D idle için gereğinden ağır; lisans koşulları da geçmişte değişti. *Unreal* bu tür için gereksiz. |
| **Dil** | **GDScript (statik tip ipuçlarıyla)** | Motorla en sıkı entegrasyon, en hızlı iterasyon. Performans ihtiyacı düşük (hücre sayısı az). C# Android'de daha yeni ve APK'yı büyütür. |
| **Render** | **Compatibility renderer (OpenGL ES 3)** | Düşük donanımlı Android'de en geniş uyumluluk. Bu oyun Vulkan özelliklerine ihtiyaç duymuyor. |
| **Grafik** | **2D vektör tabanlı çizim → PNG atlas**, sprite + tween animasyon | Ucuz, net ve ölçeklenebilir. İskelet animasyonu yok. |
| **Mimari** | **Saf mantık çekirdeği + sunum katmanı** | Ekonomi, ızgara ve offline hesabı Node'lara bağlı olmayan, test edilebilir sınıflar. Sahne ve UI yalnızca durumu gösterir, olay yayınlar. |
| **Veri** | **Denge tabloları JSON/Resource** (`data/balance/*.json`) | Tasarımcı, kod değiştirmeden dengeyi ayarlar. Aynı tablo Python simülatörüyle paylaşılır. |
| **Sayılar** | `float` (64-bit) + kısaltma formatlayıcısı (K, M, B, aa, ab…) | 1e308'e kadar yeterli; prestij tasarımıyla tavan kontrol altında. BigNumber sınıfı ancak gerekirse eklenir (gereksiz karmaşıklık). |
| **Kayıt** | `user://save.json`, `version` alanı + migrasyon fonksiyonları. **Atomik yazım** (tmp → rename) + bir önceki kaydın yedeği. | Basit, okunabilir, bozulmaya dayanıklı. Arka plana geçince (`NOTIFICATION_APPLICATION_PAUSED`), 30 sn'de bir ve kritik aksiyonlarda kaydet. |
| **Offline** | Kayıtta UTC zaman damgası + o anki gelir/sn. Dönüşte `Δt = clamp(şimdi − son, 0, tavan)`. Negatif Δt (saat geri alma) = 0. | Tek oyunculu, sunucu yok. Saat hilesinin etkisi tavanla sınırlı (en fazla 8 saat). Liderlik tablosu gelirse sunucu saati eklenir. |
| **Reklam** | `AdService` arayüzü + **AdMob eklentisi** (topluluk; ör. Poing Studios godot-admob veya cengiz-pz eklentisi) + editör/test için `MockAdService`. UMP onayı açılışta. | Godot'un resmî AdMob eklentisi yok; bu bir **risk**. 1. aşamada hangi eklentinin Godot sürümümüz ve API 36 ile çalıştığı test edilecek. |
| **IAP (sonra)** | Godot'un resmî **GodotGooglePlayBilling** eklentisi (Godot 4.2+) | Resmî destek var. |
| **Google Play** | AAB, Play App Signing, kapalı → açık test kanalları. Play Games Services (bulut kayıt) MVP sonrası. | |
| **Analitik** | İnce bir `Analytics` arayüzü. Arka uç seçimi 1. aşamada: **Firebase Analytics** veya **GameAnalytics** (her ikisi ücretsiz; Godot 4 eklentilerinin bakım durumu doğrulanacak). | Arayüz sayesinde arka uç değişse de oyun kodu değişmez. MVP'de ~15 olay (bkz. §12.3). |
| **Test** | Mantık katmanı için **GUT veya gdUnit4** (MIT) ile birim testleri; Python denge simülatörü; gerçek düşük donanımlı cihazda manuel test. | |
| **Build/CI** | Godot headless export ile GitHub Actions'ta debug APK/AAB. Release imzası yerelde veya gizli değişkenlerle. | |

### 12.2 Klasör yapısı (ayrı bir repo önerilir: `kurmali-atolye`)
```
kurmali-atolye/
├── project.godot
├── export_presets.cfg          # (imza bilgisi hariç)
├── addons/                     # admob, (sonra) play billing, gut/gdunit4
├── autoload/
│   ├── events.gd               # global sinyal veri yolu
│   ├── game_state.gd           # tek doğruluk kaynağı (state)
│   ├── save_service.gd         # atomik kayıt, migrasyon
│   ├── time_service.gd         # UTC zaman, offline Δt
│   ├── ad_service.gd           # arayüz + admob/mock seçimi, günlük tavanlar
│   └── analytics.gd            # arayüz + arka uç
├── core/                       # Node'suz, saf mantık — test edilen katman
│   ├── economy.gd              # gelir, fiyat formülleri (data'dan okur)
│   ├── merge_grid.gd           # slotlar, birleştirme kuralları
│   ├── orders.gd               # sipariş üretimi ve ödül
│   ├── offline_calc.gd
│   ├── prestige.gd
│   └── number_format.gd
├── data/balance/               # workshops.json, toys.json, orders.json, ad_rewards.json
├── scenes/
│   ├── main/                   # Main.tscn (önyükleme, UMP, kayıt yükleme)
│   ├── workshop/               # Workshop.tscn, MachineTile.tscn, Conveyor.tscn
│   └── ui/                     # HUD, OrderBoard, Album, Fair, OfflinePopup, Settings
├── assets/
│   ├── sprites/  fonts/  audio/
│   └── LICENSES.md
├── tests/                      # unit/ (core), integration/ (save/load)
└── tools/balance_sim.py        # bu klasördeki ekonomi_sim.py'nin büyümüş hali
```

### 12.3 Analitik olayları (MVP)
`session_start`, `tutorial_step`, `merge`(seviye), `toy_unlocked`(atölye, seviye), `workshop_unlocked`, `order_completed`, `offline_collected`(süre, x2?), `ad_offer_shown`(yerleşim), `ad_started`, `ad_rewarded`, `ad_failed`, `daily_gift_claimed`(gün), `fair_done`(sayı), `album_page_completed`, `session_end`(süre). Bu olaylarla D1/D7 kohortları, akış hunisi (funnel) ve reklam izleme oranı ölçülür.

### 12.4 Performans bütçesi (düşük donanım: 2 GB RAM, Android 8–10 sınıfı)
- 60 fps hedef, kötü durumda en az 30 fps sabit. Ekranda aynı anda ≤ 60 hareketli sprite. Partikül yalnızca merge anında (≤ 30 parçacık).
- Doku atlasları, toplam doku belleği < 64 MB. APK/AAB < 60 MB.
- Banttaki oyuncaklar yalnızca görsel; havuzlanır (object pooling). Ekonomi tick'i 1 Hz, render bağımsız.
- Arka planda işlem yok; offline hesap dönüşte tek formülle yapılır.

### 12.5 Test stratejisi
1. **Birim testleri (core):** formüller, merge kuralları, offline (negatif/aşırı Δt), kayıt migrasyonu, sayı formatlayıcı.
2. **Denge simülasyonu:** Her denge tablosu değişikliğinde milestone süreleri raporlanır (reklamsız / ×1,3 / ×1,5).
3. **Kayıt dayanıklılığı:** Yazım sırasında uygulamayı öldürme testi → yedekten kurtarma.
4. **Cihaz matrisi:** 1 düşük (2 GB), 1 orta, 1 yeni cihaz. Soğuk açılış < 5 sn.
5. **Reklam:** Test reklam birimleriyle; reklam yüklenmezse, yarıda kapatılırsa ve ağ yokken davranış.
6. **Kapalı test (12+ kişi, 14+ gün):** Nicel analitik + kısa anket.

---

## 13. Görsel kimlik

- **Ad:** Kurmalı Atölye (TR) / Windup Works (EN) — çalışma adı.
- **Logo fikri:** Kelebek başlı bir kurma anahtarı; anahtarın başı dişli çark şeklinde ve çarkın içinde küçük bir yıldız. Kalın, yuvarlak köşeli bir yazı karakteri (OFL lisanslı, ör. Baloo 2 / Fredoka sınıfı); harfler teneke baskı dokusunda.
- **Renk paleti:**
  | Rol | Hex |
  |---|---|
  | Arka plan (krem kâğıt) | `#FFF4E0` |
  | Ana vurgu (teneke kırmızı) | `#E8553D` |
  | İkincil (mint) | `#5CC8A8` |
  | Coin / ödül (hardal) | `#F2B33D` |
  | Metin / kontur (lacivert mürekkep) | `#2B3A55` |
  | Ahşap atölye | `#C98A52` |
  | Pelüş atölye | `#F49AC1` |
- **Ana ekran (oynanış):**
  - Üst: coin, gelir/sn, Vida, turbo göstergesi.
  - Orta: 4×3 ahşap tezgâh ve üzerinde oyuncak makineleri; her birinin sırtında dönen kurma anahtarı var.
  - Alt şerit: banda düşen oyuncaklar → sağda kargo kamyonu.
  - Altta büyük **"Kutu Al (fiyat)"** butonu.
  - Alt sekmeler: Atölye · Siparişler · Albüm · Fuar · Ayarlar.
- **Açılış ekranı:** Logo + tezgâhın canlı önizlemesi; "Dokun ve başla". Giriş veya kayıt yok.
- **UI ilkeleri:** Başparmakla ulaşılan alt yarıda aksiyonlar; dokunma hedefi en az 48 dp; en fazla 2 font boyutu ailesi; sayılar her zaman kısaltılmış (1,2M). Popup'lar tek bir birincil aksiyon içerir; reklam butonlarında her zaman net bir "Hayır, teşekkürler" seçeneği bulunur.
- **Animasyon:** Tween tabanlı squash & stretch (merge anında "boing"), kurma anahtarının dönmesi, coin uçuşu ve albüm kartı çevirme. Hepsi kodla; iskelet animasyon yok.
- **Oyuncak tasarımı:** Her seviye tanınabilir bir siluet. Teneke atölye örnekleri: Zıplayan Kurbağa → Yürüyen Ördek → Davulcu Ayı → Zilli Fare → Bisikletli Maymun → Ateşçi Robot → … → L12 "Uzay Gemisi Kaptanı". Seviye arttıkça renk doygunluğu ve detay artar, altın kenar süsleri eklenir.
- **İlerlemeyi görselleştirme:** Atölye arka planı büyür (çıplak duvar → raflar → posterler → avize ve vitrin). Kamyon büyür (el arabası → kamyonet → tır). Albüm dolar. Fuar sonrası atölye tabelası ve kurdeleler kalıcı olarak değişir.

---

## 14. MVP kapsamı

**Var:**
- 3 atölye × 12 oyuncak = **36 oyuncak sprite'ı**, 3 arka plan
- 12→15 slotlu tezgâh, kutu satın alma, merge, dokunarak kurma
- Siparişler (3 slot), albüm (3 sayfa), offline kazanç (yükseltilebilir)
- Vida ve 4 kalıcı yükseltme (slot, offline tavanı, offline verimi, kutu kalitesi)
- 7 günlük hediye takvimi, basit Fuar (prestij, 3 Patent yükseltmesi)
- 4 ödüllü reklam yerleşimi + UMP onayı + günlük tavanlar
- Kayıt/yükleme, ayarlar (ses, bildirim, gizlilik seçenekleri, krediler/lisanslar)
- Analitik (~15 olay), TR + EN dil

**Yok (sonraya):** IAP, etkinlik/sezon, kozmetik, bulut kayıt, liderlik tablosu, haftalık görevler, mediation, ek diller.

**Kapalı/açık test başarı ölçütleri ([Uzman görüşü] — hedeflerdir, veri değildir):**
| Metrik | Devam | İyileştir | Konsepti yeniden değerlendir |
|---|---|---|---|
| D1 | ≥ %35 | %25–35 | < %25 (2 iterasyon sonra) |
| D7 | ≥ %12 | %6–12 | < %6 |
| Günlük oynama süresi | ≥ 20 dk | 10–20 dk | < 10 dk |
| Reklam izleyen DAU oranı | ≥ %35 | %20–35 | < %20 |
| "Çok reklam" şikâyeti | ~0 | — | — |

"Yeniden değerlendir" sütununa düşülürse yedek plan, aynı teknik altyapıyı kullanarak **E (Konveyör bulmaca)** veya tema değişikliğine dönmek.

---

## 15. Geliştirme yol haritası (tek geliştirici + yarı zamanlı çizer varsayımıyla, ~14–18 hafta)

| # | Aşama | Süre | Hedef | Yapılacaklar / dosyalar | Bağımlılık | Test & tamamlanma koşulu | Riskler |
|---|---|---|---|---|---|---|---|
| 1 | Araştırma & konsept | ✅ | Konsept onayı | Bu doküman, `ekonomi_sim.py` | — | **Sizin onayınız** | Yanlış tür seçimi → test metrikleri |
| 2 | Teknik prototip | 1,5–2 hf | Riskli parçaları erken doğrula | Godot projesi, `core/merge_grid.gd`, `core/economy.gd`, `save_service.gd`, basit tezgâh sahnesi, Android export, **AdMob test reklamı spike'ı**, analitik spike'ı | Godot 4.x, Android SDK (API 36), AdMob test ID | Düşük cihazda 60 fps; test reklamı ödül callback'i çalışıyor; kayıt/yükleme birim testleri geçiyor | Godot AdMob eklentisinin API 36 uyumsuzluğu → yedek eklenti / Unity'ye dönüş kararı burada verilir |
| 3 | Ana oyun döngüsü | 2–3 hf | "Eğlenceli mi?" sorusunu cevapla | Kutu/merge/üretim, bant görseli, kurma, 1 atölye (placeholder görsellerle), offline | Aşama 2 | 5 kişilik iç oyun testi: ilk 10 dakikada kimse sıkılmıyor; merge "tatmin edici" | Eğlence yoksa ekonomi kurtarmaz → bu aşamada ölçülmeli |
| 4 | Oyun ekonomisi | 2 hf | Dengeli ilerleme | `data/balance/*.json`, siparişler, Vida, 3 atölye, Fuar, `tools/balance_sim.py` | Aşama 3 | Simülasyon ve iç test milestone süreleri §7.3 ile ±%30 tutarlı | Erken duvar (wall) → tablo ayarı |
| 5 | UI & görseller | 2–3 hf (çizim paralel) | Mağazaya layık görünüm | 36 oyuncak, 3 arka plan, UI kiti, logo, ses/müzik, `assets/LICENSES.md` | Aşama 3 (paralel başlar) | Görsel tutarlılık; tüm asset lisansları kayıtlı | Çizer bulunamaması / gecikme → stil basit tutuldu |
| 6 | Oyuncu tutma sistemleri | 1,5 hf | D1/D7 araçları | Albüm, hediye takvimi, bildirimler, offline popup | Aşama 4 | Bir saat ileri alma ile tüm döngü testi | Bildirim izinlerinin reddi |
| 7 | Reklam & gizlilik | 1 hf | Uyumlu ve adil reklam | `ad_service.gd`, 4 yerleşim, tavanlar, UMP, gizlilik politikası, Data Safety | Aşama 2 spike | Reklam yoksa/başarısızsa oyun bozulmuyor; UMP formu AEA'da görünüyor | Politika reddi → yayından önce kontrol listesi |
| 8 | Performans & QA | 1 hf | Kararlılık | Profil çıkarma, atlas, havuzlama, çökme testleri | Tümü | 3 cihazda 30 dk oturum çökme yok, soğuk açılış < 5 sn | Düşük cihazda bellek |
| 9 | Google Play kapalı test | ≥ 2 hf (**14 gün zorunlu**) | Üretim erişimi + ilk veri | Play Console kayıt, AAB, mağaza sayfası taslağı, 12+ test kullanıcısı (hedef 20–30, düşmelere karşı) | Aşama 8 | 14 gün kesintisiz 12+ tester; D1/D7 ölçüldü | Test kullanıcılarının düşmesi → yedek tester |
| 10 | Açık test / soft launch & iterasyon | 3–4 hf | Metrikleri hedefe getir | Denge güncellemeleri, onboarding iyileştirme, A/B (ör. turbo süresi) | Aşama 9 | §14 tablosunda "Devam" sütunu | Metrikler düşük → iterasyon veya pivot |

---

## 16. Başlıca riskler ve azaltma yöntemleri

| Risk | Olasılık | Etki | Azaltma |
|---|---|---|---|
| **Görünürlük/UA:** Organik indirme gelmez | Yüksek | Yüksek | Güçlü mağaza görselleri ve kısa merge videosu; Türkiye + birkaç pazarda ASO; küçük bütçeli UA testleri yalnızca D1/D7 hedefe ulaşınca |
| Tür doygunluğu (merge-idle) | Yüksek | Orta | Tema + sipariş kararları + saygılı reklam; mağaza metninde "zorunlu reklam yok" vurgusu |
| Godot reklam eklentisi riski (resmî değil) | Orta | Yüksek | Aşama 2'de spike; `AdService` arayüzü sayesinde eklenti değiştirilebilir; son çare Unity'ye geçiş kararı erken (2. hafta) verilir |
| Düşük reklam geliri (eCPM, Tier-2/3 kitle) | Yüksek | Yüksek | Erken ölçüm; Tier-1 dil desteği (EN); sonra "Altın Anahtar" IAP; mediation |
| Families politikası (oyuncak teması) | Orta | Yüksek | Nostaljik/yetişkin sanat yönü, 13+/18+ hedef beyanı, çocuk odaklı pazarlamadan kaçınma; gerekirse Families uyumu |
| Ekonomi duvarı (sıkılma) | Orta | Yüksek | Simülasyon + analitik huni; denge tablosu kod değişmeden güncellenir |
| Kapsam büyümesi | Yüksek | Orta | Bu dokümandaki MVP listesi dışına çıkmak için yazılı karar gerekir |
| Kayıt kaybı | Düşük | Yüksek | Atomik yazım + yedek + migrasyon testleri; sonra bulut kayıt |
| 14 günlük test şartı / tester bulma | Orta | Orta | 20–30 tester hedefi, testi erken başlatma |
| Marka/isim çakışması | Orta | Orta | Yayından önce marka taraması; yedek isim listesi |
| Hedef API değişiklikleri | Kesin | Düşük | Godot ve eklentileri yılda bir güncelleme planı |

---

## 17. Karar

**Bu proje için önerdiğim oyun konsepti: _Kurmalı Atölye (Windup Works)_ — retro kurmalı teneke oyuncak temalı, merge + idle tycoon hibriti. 2D, Godot 4 ile, yalnızca isteğe bağlı ödüllü reklamla.**

**Neden:**
1. Mini Fabrika'nın kanıtlanmış ve reklama uygun DNA'sını (üretim, büyüme, offline, 2x boost) koruyor.
2. En zayıf iki noktasını (ilk 30 saniyedeki kanca ve karar derinliği), pazarın büyüyen merge mekaniği ve sipariş sistemiyle düzeltiyor.
3. Doymuş "fabrika/maden" temasının yerine mağazada ayrışan, koleksiyon hissi veren, her seviyede yeni bir obje gösteren bir tema getiriyor.
4. Reklam ekonomisi hesaplanmış durumda: Reklam izleyen ~%25–35 daha hızlı ilerliyor (cazip). Reklamsız oyuncu her içeriğe ulaşabiliyor (adil). Üstel ekonomi reklam çarpanını en fazla ~1 seviyelik farkla sınırlıyor (ekonomi bozulmuyor).
5. Tek geliştirici + yarı zamanlı çizerle 14–18 haftada Google Play kapalı testine çıkabilecek boyutta; düşük donanımda rahat çalışır.

---

## Kaynaklar

- Sensor Tower State of Gaming 2026 özeti — https://gamedevreports.substack.com/p/sensor-tower-state-of-gaming-2026 · https://www.globalgamesforum.com/news/state-of-gaming-heres-what-the-mobile-data-actually-says · https://gameworldobserver.com/2026/01/21/in-2025-the-revenue-of-the-mobile-gaming-market-grew-but-only-slightly-analysis
- AppMagic Mobile Market Landscape 2026 — https://gamedevreports.substack.com/p/appmagic-mobile-market-landscape
- AppMagic hybridcasual Q2 2025 — https://appmagic.rocks/blog/q2hybridcasual-2025
- Mistplay mobile game trends 2026 (rewarded payı) — https://business.mistplay.com/resources/mobile-game-trends-2026
- Merge pazarı — https://www.breakingthelines.com/opinion/merge-games-market-size-revenue-players-and-growth-trends-in-2025-2026 · https://naavik.co/digest/gossip-harbors-meteoric-rise-in-merge/
- PocketGamer.biz H1 2026 genre analysis — https://www.pocketgamer.biz/h1-2026-genre-analysis-strategy-stumbles-rpgs-fall-and-puzzle-revenue-ramps-up/
- AppMagic Casual Report H1 2026 — https://appmagic.rocks/research/casual-report-H12026
- Arcade idle (Udonis) — https://www.blog.udonis.co/mobile-marketing/mobile-games/arcade-idle
- Survivors-like durumu — https://app2top.com/industry/how-much-do-survivors-like-subgenre-games-earn-niche-status-and-developer-comments-289478.html · https://www.globalgamesforum.com/news/how-survivor.io-continues-to-pull-in-5-million-a-month-three-years-later
- Idle Miner Tycoon 150M — https://www.pocketgamer.biz/idle-miner-tycoon-hits-150-million-downloads · Kolibri/Idle Factory gelir (tarihsiz) — https://wnhub.io/news/other/item-15793
- GameAnalytics benchmark özetleri — https://gamedevreports.substack.com/p/gameanalytics-mobile-gaming-benchmarks · https://gamedevreports.substack.com/p/gameanalytics-mobile-and-pc-game
- East Side Games idle retention (Russell Ovans) — https://investgame.net/wp-content/uploads/2025/12/russell-ovans-gameanalytics-retention.pdf
- Juego Studio retention tablosu (zayıf kaynak) — https://www.juegostudio.com/blog/how-to-increase-user-retention-and-increase-your-games-lifetime
- Oyuncu şikâyetleri — https://reddit.zackpollard.pro/r/incremental_games/comments/1ko0i7y/what_makes_an_idleincremental_game_actually · https://www.appgamer.com/idle-office-tycoon-get-rich/reviews/ · https://gamebrain.co/game/idle-heroes-tycoon · https://gamebrain.co/game/idle-clickers-money-tycoon · https://grand-screen.com/games/little-farm-story-idle-tycoon/reviews/
- Google Play hedef API — https://support.google.com/googleplay/android-developer/answer/11926878 · https://developer.android.com/google/play/requirements/target-sdk
- Google Play 12 tester / 14 gün — https://support.google.com/googleplay/android-developer/answer/14151465
- AdMob GDPR / CMP — https://support.google.com/admob/answer/10113207 · https://developers.google.com/admob/android/privacy/gdpr
- Godot Play Billing — https://docs.godotengine.org/en/stable/tutorials/platform/android/android_in_app_purchases.html · https://github.com/godot-sdk-integrations/godot-google-play-billing
- Godot AdMob eklentileri (topluluk) — https://github.com/poingstudios/godot-admob-plugin · https://godotengine.org/asset-library/asset/4483
