# Biliyor muydun? – TikTok Canlı BİLGİ ŞOVU: Adım Adım Rehber

Bu rehber, TikTok hesabını açmaktan canlı yayının sürekli dönmesine kadar her şeyi anlatıyor.
Bir yere takılırsanız bu dosyayı ve hata mesajını Claude'a gönderin.

---

## AŞAMA 1 – Hesap ve takipçi (canlı yayından önce)

1. **TikTok hesabını açın.** Ad: **Biliyor muydun?** · Kullanıcı adı: `kanal-gorselleri/KANAL-BILGILERI.md` içindeki listeden boş olanı seçin.
   Profil fotoğrafı ve biyografi o klasörde hazır. Doğum tarihiniz **18 yaş üstü** olmalı (canlı yayın ve hediye almak için şart).
2. **Kısa videoları yükleyin.** Hazır videolar: radar, ABS, asansör, temassız kart, araba çarpışması, jöle.
   Günde 1–2 video yükleyin. Açıklama ve etiketler her videonun `paket.md` dosyasında.
3. **Canlı yayın açılınca** (TikTok'ta canlı yayın için genelde **1.000 takipçi** gerekir; şart ülkeye göre değişebilir):
   TikTok > **+** > alt menüde **CANLI** sekmesi görünüyorsa hazırsınız.
4. **Bilgisayardan yayın için TikTok LIVE Studio** gerekiyor: https://www.tiktok.com/studio/download
   TikTok bilgisayardan yayını her hesaba hemen açmayabilir. LIVE Studio "erişiminiz yok" derse
   birkaç gün telefondan yayın yapıp tekrar deneyin (alternatif: OBS + "yayın anahtarı", aynı izin gerekir).

---

## AŞAMA 2 – Bilgisayar kurulumu (bir kez yapılır)

1. **Node.js** kurun (LTS sürüm): https://nodejs.org → indir, "Next" ile kur.
2. **Bu klasörü** (`canli-yayin`) bilgisayarınıza çıkarın, örn. `C:\canli-yayin`.
3. Klasörün içinde boş bir yere **Shift + sağ tık → "PowerShell penceresini burada aç"** deyin ve yazın:
   ```
   npm install
   ```
   (Bir kez, 1–2 dakika sürer.)
4. **Videoları koyun:** Klasördeki `videolar` klasörüne gönderdiğim videoları **şu adlarla** kopyalayın:
   | Dosya adı | Hangi video |
   |---|---|
   | `asansor.mp4` | asansor-halat-koparsa-fatih.mp4 |
   | `kart.mp4` | 06-temassiz-kart.zip içindeki video.mp4 |
   | `abs.mp4` | abs-nasil-calisir-v2.mp4 |
   | `radar.mp4` | radar-nasil-calisir.mp4 |
   | `carpisma.mp4` | araba-carpisma-25-50-75-100.mp4 |
   Yeni video ekledikçe `config.json` → `videolar` listesine bir satır, `sorular.json`'a o videonun sorularını ekleyin
   (ya da Claude'a "şu videoyu yayına ekle" deyin).
5. **Deneme (TikTok olmadan):**
   ```
   npm run test
   ```
   Tarayıcıda açın:
   - http://localhost:8080/sov.html → yayın ekranı (bir kez tıklayın, ses için)
   - http://localhost:8080/panel.html → test paneli: `HIZ 50` gibi deney yazın, hediye gönderip `VİDEO 3` yazın, soruya A/B/C, oylamaya 1/2/3 cevap verin.
   Sahte izleyicilerle kendi kendine dönen deneme için: `npm run sim`
   Kapatmak için PowerShell'de **Ctrl + C**.

> Sizin bilgisayarınız eski olsa da bu sayfa hafif; tarayıcıda çalışır. Takılırsa `overlay.html` sekmesi dışında
> her şeyi kapatın. RAM'i 8 GB'a çıkarmak (16 çipli low-density DDR3) belirgin fark yaratır.

---

## AŞAMA 3 – Gerçek yayın

1. `config.json` dosyasını Not Defteri ile açın, şu satıra **kendi TikTok kullanıcı adınızı** (@ olmadan) yazın:
   ```
   "tiktokKullaniciAdi": "biliyormuydun.tr",
   ```
2. **Önce TikTok'ta yayını başlatın** (LIVE Studio'da "Yayına başla").
3. Sonra PowerShell'de:
   ```
   npm start
   ```
   Ekranda **"TikTok yayınına bağlanıldı"** yazmalı. Yazmazsa bot 15 saniyede bir kendisi tekrar dener.
4. **LIVE Studio'ya yayın ekranını ekleyin:** Kaynak ekle → **Link / Web sayfası** (sürüme göre "Link" ya da "Browser") →
   adres: `http://localhost:8080/sov.html` · genişlik **720**, yükseklik **1280** → yayın düzeni **dikey (9:16)**.
   LIVE Studio'da web sayfası kaynağı yoksa: Chrome'da `http://localhost:8080/sov.html` açın, bir kez tıklayın, **Pencere yakala** ile o pencereyi seçin.
   Videoların sesi ve botun konuşması **masaüstü sesi** ile yayına gider.
5. **Ses:** Bot cevaplarını Windows'un Türkçe sesiyle sesli okur. LIVE Studio'da **masaüstü sesini** açın.
   (Windows Ayarlar > Zaman ve dil > Konuşma > Türkçe ses paketini ekleyin.) İstemezseniz `config.json` → `"sesliYanit": false`.

---

## Şov nasıl akıyor?

```
VİDEO → BİLGİ YARIŞMASI → CEVAP → DENEY ARASI (yazılan deneyler) → OYLAMA / hediyeyle seçilen video → VİDEO …
```

### İzleyici ne yapabileceğini nereden biliyor?
1. **Yayına girince adıyla karşılanır:** *"Ahmet hoş geldin! Şu an Asansör videosu. Yoruma HIZ 50 yaz, kabin o hızla düşmeye
   başlarsa ne olur? Video bitince adınla oynatırız. Hediye atıp VİDEO ve numara yazarsan istediğin video sıradaki olur."*
2. **Ekranın üstünde komut kutusu** o videoya göre değişir (örn. **HIZ 50 yaz**).
3. **Sağda video listesi** numaralarıyla durur (1. Asansör düşerse, 2. Kart kaç cm'den okunur …).
4. **Altta kayan bant** tüm kuralları tekrar eder; bot 3 dakikada bir hatırlatır.

### Her videonun deneyi (ücretsiz, herkes yazabilir)
| Video | Komut | Ne olur |
|---|---|---|
| Asansör | `HIZ 50` (m/s) | Halatlar kopar, kabin düşer, regülatör kilitler; "50 m/s'ye ulaşmak için 42 kat serbest düşüş gerekir, o hıza hiç ulaşamaz!" |
| Temassız kart | `MESAFE 8` (cm) | Kart o mesafeden okutulur: ✓ ONAYLANDI ya da ✕ OKUNAMADI, alan gücü çubuğu |
| ABS | `FREN 90` (km/h) | Islak yolda ABS'li motor kaç metrede durur, ABS'siz motor devrilir |
| Radar | `HIZ 120` (km/h) | Radar ekranı hızı gösterir, şehir içi 50 sınırı aşıldı mı, ölçülen frekans farkı |
| Çarpışma | `HIZ 999` (km/h) | 3D araba o hızla duvara çarpar, hasar bölgeleri ve kat karşılığı |

Sadece sayı yazmak da yeter (o anki videonun deneyi olur). Deneyler video bitince **"DENEY ARASI"**nda adıyla oynar (her arada en fazla 4).
Aynı kişi 60 saniyede bir deney yazabilir.

### Hediye ne kazandırır?
- **Deneyi sıranın en önüne geçer** (5 dakika boyunca öncelikli).
- **`VİDEO 3`** yazarsa sıradaki video onun seçimi olur (oylama atlanır).
- Oylama sırasında **99 jeton ve üstü** hediye oylamayı doğrudan kazandırır.
- Adı **"EN ÇOK DESTEK"** listesine girer.

### Bilgi yarışması
Her videodan sonra o videonun sorusu: yoruma **A / B / C**. İlk 3 doğru bilen 3–2–1 puan alır, **"BİLGİ USTALARI"** listesine girer.

### Her zaman
Selamlama, "nasıl oluyor / gerçek mi / puan / sıradaki video" sorularına cevap, takip–paylaşım teşekkürü,
beğeni hedefi (her 1.000 beğenide herkese bedava çarpışma), küfür filtresi.

## Ayarlar (`config.json`)

| Ayar | Anlamı |
|---|---|
| `videolar` | Yayında dönecek videolar (dosya adı, başlık, süre) |
| `deneyler` | Her videonun komutu, birimi, alt-üst sınırı ve örnek değeri |
| `deneyArasiMaks`, `kisiBasiBekleme` | Bir arada en fazla kaç deney, kişi başı bekleme (sn) |
| `soruSuresiSn`, `oylamaSuresiSn` | Soru ve oylama süreleri |
| `oylamaKazandiranJeton` | Oylamayı doğrudan kazandıran hediye büyüklüğü (99) |
| `sorular.json` | Her videonun bilgi yarışması soruları (her seferinde rastgele biri) |
| `begeniHedefi` | Bedava çarpışma için beğeni sayısı |
| `otomatikMesajlar`, `otomatikMesajDk` | Hatırlatma mesajları ve sıklığı |
| `sss` | Anahtar kelime → hazır cevap listesi; yenisini ekleyebilirsiniz |
| `yasakliKelimeler` | Filtrelenecek kelimeler |

---

## TikTok kurallarına uyum (önemli)

- **Önemli:** TikTok, önceden kaydedilmiş videoların art arda oynatıldığı yayınları "özgün olmayan / kayıtlı içerik" sayıp **erişimini kısabilir veya hediyeyi kapatabilir**.
  Bu şov bu riski azaltmak için tasarlandı: her videodan sonra canlı yarışma, canlı oylama ve o an hesaplanan çarpışmalar var. Ama risk **sıfır değil**.
  En güvenli yol: **sizin de yayında olmanız** (köşede kamera ya da mikrofonla arada yorum: "Elif yine bildi!", "Ahmet 999 seçti, bakalım!").
  İlk yayınlarda başında durun; uyarı gelmezse süreyi uzatın. Uyarı gelirse yayını video yerine sadece yarışma + çarpışma moduna alın.
- Yine de TikTok yayıncının **yayında bulunmasını** öneriyor. İlk yayınları başında yapın; ara sıra mikrofonla
  "Ahmet 999 seçti, bakalım!" demek erişimi ve hediyeleri ciddi artırır. Uzun süre başında olmadan yayın yaparsanız
  TikTok yayını düşük kaliteli sayıp az önerebilir.
- Hediye karşılığında **söz verilen şey gerçekten olmalı** (bu sistemde oluyor). "Hediye atana para/ödül" gibi vaatler yasak.
- Hediye okuma için kullanılan `tiktok-live-connector` TikTok'un resmî aracı **değil**; TikTok güncelleme yaparsa
  bir süre çalışmayabilir. O zaman `npm install tiktok-live-connector@latest` ile güncelleyin. Sistem sizin adınıza
  yorum yazmaz, sadece okur.

---

## Sık karşılaşılan sorunlar

| Sorun | Çözüm |
|---|---|
| "TikTok'a bağlanılamadı" | Önce yayını başlatın; kullanıcı adını @ olmadan yazın; bot 15 sn'de bir tekrar dener |
| Yayın ekranı siyah | Tarayıcıda donanım hızlandırma açık olmalı; LIVE Studio'da kaynağı silip tekrar ekleyin |
| Ses çıkmıyor | Windows Türkçe ses paketini kurun; LIVE Studio'da masaüstü sesi açık olsun |
| `npm` tanınmıyor | Node.js'i kurduktan sonra PowerShell'i kapatıp açın |
| Port kullanımda | `config.json` → `"port": 8081` yapın, adresleri de 8081 ile açın |
