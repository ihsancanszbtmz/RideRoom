# Kingdom Rush Araştırması ve Sınır Kalesi İçin Uyarlama Planı

Tarih: Aralık 2026. Amaç: Kingdom Rush'ı (Ironhide, 2011) neden bu kadar iyi
olduğunu anlamak için sayılarıyla incelemek ve **aynı derinlikte ama kendi
tasarımımızla** bir oyun kurmak.

> **Veri notu.** Sayılar hayran wiki'lerinden (çoğunlukla wikily.gg) alındı;
> resmî kaynak değiller ve bazıları oyunun sonraki güncellemelerine ait
> olabilir. Fandom wiki erişimi engelli (HTTP 402) olduğu için zorluk
> çarpanları ve bazı yetenek değerleri tek kaynaktan geliyor. Okunamayan
> değerler "—" ile gösterildi; hiçbir değer tahminle doldurulmadı.

> **Telif sınırı.** Tür mekanikleri (kule, yol, dalga, yıldız, uzmanlaşma)
> kimsenin malı değildir; serbestçe kullanılır. Ama Kingdom Rush'ın
> **bölüm haritaları, düşman/kahraman isimleri ve görünüşleri, kule adları,
> hikâyesi ve birebir sayı tabloları** onlarındır. Birebir kopya hem telif
> riski taşır hem de Google Play'in taklit (copycat) içerik politikasıyla
> uygulamanın reddedilmesine yol açabilir. Bu yüzden aşağıda **yapıyı ve
> denge oranlarını** referans alıyoruz; harita, isim, düşman tasarımı ve
> sayıları kendimiz üretiyoruz.

---

## 1. Genel yapı

| Konu | Kingdom Rush (2011) | Kaynak |
|---|---|---|
| Ana sefer | 12 bölüm (+14 ek bölüm, toplam 26) | wikily.gg/kingdom-rush/stages |
| Can | Her bölümde 20 | aynı |
| Yıldız | 18+ can = 3★, 6–17 = 2★, <6 = 1★; ayrıca Kahramanlık ve Demir modu 1'er ★ (bölüm başına 5★) | wikily.gg/kingdom-rush/game-modes |
| Kahramanlık modu | 1 can, 6 özel dalga, kendi altını; 3★ sonrası açılır | aynı |
| Demir modu | 1 can, tek uzun dalga, sadece bazı kuleler | aynı |
| Erken dalga | Kalan her saniye = 1 altın, büyü bekleme süreleri de o kadar ilerler | aynı |
| Kule satışı | Harcanan altının %60'ı (yıldız geliştirmesiyle %90) | wikily.gg/kingdom-rush/upgrades |
| Ekip / süre | 3 kişi, Flash sürümü ~1 yıl; iOS uyarlaması ~4 ay | Kodeco röportajı |
| Başarı | iOS'ta üst sıralar, "100 milyonu aşkın indirme" (Wikipedia, kapsamı belirsiz); Metacritic 89 | Wikipedia |

### Ana sefer bölümleri (dalga / başlangıç altını)

| # | Dalga | Altın | Öğretilen kavram (Game Developer makalesi) |
|---|---|---|---|
| 1 | 7 | 265 | Temeller; kışla askerleri yolu keser |
| 2 | 7 | 220 | Altın yönetimi; hızlı kurt sürüsü |
| 3 | 11 | 300 | İki yol; şifacı (büyü direnci), dev (800 can) |
| 4 | 13 | 520 | Ayrılan yollar; zırhlı düşman; topçu zırhın yarısını deler |
| 5 | 15 | 700 | **Nefes bölümü**; hızlı büyü dirençli örümcekler |
| 6 | 17 | 700 | **İlk boss**; uçan düşmanlar (asker durduramaz, top vuramaz) |
| 7 | 16 | 700 | Yolun ortasını atlayan kısa yol |
| 8 | 18 | 800 | Ağır zırhlı yürüyüşler |
| 9 | 19 | 800 | **İkinci boss**; zırh kıran büyücü |
| 10 | 19 | 800 | Mezarlık: ölen düşman iskelet olarak kalkar |
| 11 | 19 | 1300 | Kalabalık dalgalar |
| 12 | 15 | 1300 | **Final boss** |

**Tasarım dersleri (Game Developer, 2013):**
- Her bölüm tek bir yeni kavram öğretir; sonraki bölümler onu tekrar kullanır.
- Bir bölüm, bir sonrakinin kavramını önceden sezdirir.
- Zor bölümlerin arasına "nefes" bölümleri konur.
- En ilginç kuleler geç açılır.
- Zırh erken öğretilir; zırhı her şeyle delen çözümler sonra verilir.
- Dayanıklı düşmanlar oyuncunun tek kule türüne yaslanmasını cezalandırır.

---

## 2. Kuleler

### Temel kuleler (I / II / III)

| Kule | Maliyet | Hasar | Atış (sn) | Menzil |
|---|---|---|---|---|
| Okçu | 70 / 110 / 160 | 5–6 / 8–11 / 11–16 fiziksel | 0,8 / 0,6 / 0,5 | 140 / 160 / 180 |
| Büyücü | 100 / 160 / 240 | 10–17 / 24–43 / 41–74 büyü | 1,5 | 140 / 160 / 180 |
| Topçu | 125 / 220 / 320 | 8–15 / 20–40 / 30–60 patlayıcı | 3,0 | 160 / 160 / 179 |
| Kışla | 70 / 110 / 160 | 3 asker: can 50/100/150, zırh 0/15/30 %, hasar 1–3 / 3–4 / 6–10 | 1,0–1,37 | yeniden doğma 10 sn |

### IV. seviye uzmanlaşmalar

Her uzmanlaşmanın altınla açılan 2–3 yeteneği var. Bir kuleyi tam doldurmak
1.800–2.200 altın tutuyor.

| Hat | Uzmanlaşma | Temel değer | Yetenekler (özet) |
|---|---|---|---|
| Okçu | Korucu | 14–19, 0,4 sn, menzil 200 | zehirli ok (zırhı yok sayar), sarmaşıkla yakalama |
| Okçu | Tüfekçi | 36–65, 1,5 sn, menzil 235 | keskin nişancı (öldürme şansı), şarapnel |
| Kışla | Kutsal tarikat | 3 asker, 200 can, %50 zırh | iyileştirme, alan vuruşu, zırh artışı |
| Kışla | Barbar | 3 asker, 250 can, 16–24 | daha güçlü balta, balta fırlatma (uçanları da), kasırga |
| Büyücü | Arkan büyücü | 76–140, 2 sn | ölüm ışını (anında öldürme), geri ışınlama |
| Büyücü | Sihirbaz | 43–78 + zırhı yarıya indirir | koyuna çevirme, toprak elementali çağırma |
| Topçu | Dev top | 50–100, 3,65 sn | güdümlü füze (uçanlara), misket bombası |
| Topçu | Tesla | 26/39 elektrik, zincirleme | daha çok zincir, statik alan |

### Yıldızla alınan kalıcı geliştirmeler

6 ağaçta 30 geliştirme, toplam 65 yıldız; geliştirmeler 1–4 yıldız arası.
Örnek: okçu ağacı menzil +%10 → zırh delme → menzil +%10 → %10 kritik
vuruş.

---

## 3. Düşmanlar

### Hasar ve zırh kuralları

- Zırh ve büyü direnci %0–100 arasında. Kademeler:

  | Kademe | Oran |
  |---|---|
  | Yok | 0 |
  | Düşük | ≤ %30 |
  | Orta | %31–60 |
  | Yüksek | %61–90 |
  | Çok yüksek | %91–99 |
  | Bağışık | %100 |

- Fiziksel hasar zırhtan, büyü hasarı büyü direncinden düşülür.
- Patlayıcı ve elektrik hasarı zırhın yarısından düşülür; büyü direnci etkisizdir.
- Gerçek hasar ve zehir hiçbir korumaya takılmaz.
- Zorluk ayarı yalnızca canı değiştirir: Kolay ×0,8, Usta ×1,2. Hız, zırh, hasar ve altın aynı kalır.

### Örnek düşmanlar (normal zorluk)

| Düşman | Can | Hasar | Zırh | Hız | Altın | Can kaybı | Not |
|---|---|---|---|---|---|---|---|
| Küçük hızlı | 20 | 1–4 | yok | hızlı (46) | 3 | 1 | — |
| Ork | 80 | 4–8 | %30 | orta (31) | 9 | 1 | — |
| Haydut | 70 | 20–30 | yok | hızlı | 8 | 1 | yakın dövüş saldırılarının %50'sinden kaçar |
| Dev | 800 | 40–60 | yok | orta (27) | 50 | 3 | — |
| Ağır zırhlı | 1.200 | — | %95 | — | — | — | — |
| Şifacı | — | — | büyü direnci %85 | — | — | — | yakındakileri iyileştirir |

- Toplam 68 düşman; 4'ü uçuyor.
- Boss'lar çıkışa ulaşırsa 20 can götürüyor.
- Boss canları 4.500–18.000 arası (çoğu ~10.000).
- Boss yetenekleri:
  - kule dondurma,
  - asker öldürme,
  - yardımcı düşman çağırma,
  - iyileştirme,
  - yürürken hasar almama.

---

## 4. Büyüler ve kahramanlar

**Ateş Yağmuru:** 3 meteor, her biri 30–60 gerçek hasar, bekleme süresi 80 sn.
Yıldız geliştirmeleriyle (toplam 13★) şunlara kadar çıkıyor:
- 5 meteor, 150–180 hasar,
- yanan zemin,
- 60 sn bekleme süresi.

**Takviye:** 2 asker, 20 sn kalıyor.
- Temel: 30 can, 1–3 hasar.
- Yıldız geliştirmeleriyle (toplam 15★): 110 can, %30 zırh, mızrak fırlatma.

**Kahramanlar:** toplam 13 kahraman.
- Her savaş seviye 1'den başlıyor; savaş içinde seviye 10'a kadar çıkıyor.
- Deneyim eşikleri: 300 / 900 / 2.000 / 4.000 / 8.000 / 12.000 / 16.000 / 20.000 / 26.000.
- Deneyim, verilen hasardan geliyor.
- İki yeteneği var; yetenekler 2-5-8. ve 4-7-10. seviyelerde güçleniyor.
- Örnek ilk kahraman:
  - Can 400 → 580.
  - Zırh %30 → %80.
  - Hasar 11–18 → 24–40.
  - Yeniden doğma 15 sn.

---

## 5. Sınır Kalesi bugün nerede?

| Konu | Kingdom Rush | Sınır Kalesi (şu an) | Yapılacak |
|---|---|---|---|
| Bölüm | 12 ana (+14) | 3 | 12 bölümlük sefer (4 bölge × 3) |
| Kule hattı | 4 × 3 seviye + 8 uzmanlaşma | 4 × 3 + 8 uzmanlaşma ✔ | Uzmanlaşmalara altınla açılan 2'şer yetenek |
| Düşman | 68 (ana seferde ~25) | 7 | 12 bölüm için 18–20 kendi düşmanımız |
| Boss | 11 | 1 | Her bölgenin sonunda 1 boss (4 boss) |
| Hasar türü | fiziksel / büyü / patlayıcı / gerçek | fiziksel / büyü | "patlayıcı" (zırhın yarısı) + "gerçek" türü |
| Kahraman | 13, savaş içi seviye 1–10 | 1, seviye yok | Savaş içi seviye + 2 yetenek; sonra 2–3 kahraman daha |
| Büyü | 2, yıldızla 5'er geliştirme | 2 + 2 reklam gücü ✔ | Büyülere yıldız ağacı |
| Yıldız ağacı | 6 ağaç, 65★ | 5 ağaç × 3 kademe ✔ | Büyü ağaçları + 4. kademe |
| Modlar | Sefer + Kahramanlık + Demir, 3 zorluk | Sefer | Zorluk seçimi, sonra Kahramanlık/Demir |
| Can / yıldız kuralı | 20 can; 18 / 6 | 20 can; 18 / 8 | Aynı mantık |
| Erken dalga | saniye başına 1 altın + büyü bekleme süresi | saniye başına 1 altın | Büyü bekleme süresi indirimini ekle |
| Satış | %60 | %60 ✔ | — |

**Not:** Temel kule maliyetlerimiz (70/110/160, 100/160/240) bu türde çok
yaygın değerlere denk geliyor. Bölüm ve düşman sayılarını büyütürken bütün
ekonomi eğrisini kendi simülasyonumuzla (yapay oyuncu) yeniden ayarlayacağız;
tablolardan kopyalamayacağız.

---

## 6. Önerilen yol haritası

Her aşamanın sonunda APK + telefon testi yapılır. Sıra, oyunun derinliğine
en çok katkı yapan işten başlıyor.

> **Durum (Aralık 2026):** A, B, C ve D aşamalarının tamamı tek turda
> uygulandı. Planla farklar:
> - Zırh kademeleri rozet yerine düşman bilgi kartında yazıyla ("düşük / orta / yüksek") gösteriliyor.
> - Kahraman seviyesi savaş içinde değil, savaşlar boyunca birikiyor (XP kalıcı; 1–10).
> - Dalış kuşu yerine iki canlık uçan "Yaban Ejderi" yapıldı.
> - Gerçek hasar (zırh ve büyü direncini yok sayar) şimdilik iki yansıtmada var: kahramanın Kalkan Duvarı ve Demir Muhafız'ın Dikenler yeteneği.
> - Kuleleri sersemleten düşman koçbaşı değil, Kuşatma Devi boss'u; Koçbaşı engellenemeyen, 3 can götüren ağır birim oldu.
> - Bölgeler: Çayır, Nehir, Bataklık, Kuzey.

**Aşama A — Savaş sisteminin derinliği (~1 hafta)**
- Hasar türleri:
  - patlayıcı: mancınık, zırhın yarısını deler;
  - gerçek: zehir ve ateş yağmuru, korumayı yok sayar.
- Zırh kademeleri UI'de rozetle gösterilir.
- Uzmanlaşmış kulelere altınla açılan 2'şer yetenek, örnekler:
  - Alev okçu: yanma süresi ve "alev oku salvosu".
  - Muhafız: "kalkan duvarı".
  - Yıldırım: "fırtına alanı".
  - Neft: "yanan hendek".
- Kahraman savaş içinde seviye atlar (1–10). İki yeteneği olur: "savaş narası" ve "kalkan".
- Erken dalga çağırınca büyü bekleme süreleri de kısalır.

**Aşama B — Düşman kadrosu (~1 hafta)**
11–13 yeni, kendi tasarımımız düşman:
- yakın dövüşten kaçan çevik akıncı,
- kalkanlı mızrak duvarı,
- büyü dirençli tılsımcı,
- yere inen dalış kuşu,
- ölünce ikiye bölünen sürü böceği,
- askerleri uzaktan vuran sapancı,
- kendini iyileştiren trol,
- yeraltı kazıcısı (yolun bir kısmını atlar),
- gerçek hasar vuran karabüyücü,
- iskelet diriltici,
- ağır kuşatma koçu (kuleleri sersemletir).

Ayrıca 3 yeni boss yapılacak.

**Aşama C — 12 bölümlük sefer (~2 hafta)**
- 4 bölge × 3 bölüm: çayır, nehir ağzı, karlı dağlar ve dördüncü bir bölge (bataklık ya da çöl).
- Her bölüm tek bir kavram öğretir; 5. bölüm nefes bölümü olur.
- Boss'lar 3., 6., 9. ve 12. bölümde.
- Harita üretimi mevcut `make_maps.py` ile yapılır.
- Her bölüm, yapay oyuncuyla 8 tohumda test edilir. Hedef: tam kurulumla kazanmak, kötü kurulumla can kaybetmek.

**Aşama D — Modlar ve uzun ömür (~1 hafta)**
- Zorluk ayarı: Kolay ×0,8, Normal, Usta ×1,2 can.
- Kahramanlık modu: 1 can, 6 dalga, +1★.
- Büyü yıldız ağaçları.
- Bölüm başına en fazla 4–5 yıldız.

---

## Kaynaklar
- wikily.gg — Kingdom Rush kuleler: https://wikily.gg/kingdom-rush/towers
- wikily.gg — yıldız geliştirmeleri: https://wikily.gg/kingdom-rush/upgrades
- wikily.gg — düşmanlar / boss'lar / hasar-zırh: https://wikily.gg/kingdom-rush/enemies , https://wikily.gg/kingdom-rush/bosses , https://wikily.gg/kingdom-rush/damage-and-armor
- wikily.gg — bölümler ve modlar: https://wikily.gg/kingdom-rush/stages , https://wikily.gg/kingdom-rush/game-modes
- wikily.gg — büyüler, kahramanlar: https://wikily.gg/kingdom-rush/spells , https://wikily.gg/kingdom-rush/hero-levels , https://wikily.gg/kingdom-rush/heroes/sir-gerald
- Game Developer — "Kingdom Rush – the wonderful Campaign level design" (2013): https://www.gamedeveloper.com/design/kingdom-rush---the-wonderful-campaign-level-design
- Kodeco — Ironhide röportajı: https://www.kodeco.com/2769-making-a-hit-tower-defense-game-a-top-app-dev-interview
- Wikipedia — Kingdom Rush: https://en.wikipedia.org/wiki/Kingdom_Rush
- Kingdom Rush Wiki (Fandom): https://kingdomrushtd.fandom.com/wiki/Category:Ranged_Towers
