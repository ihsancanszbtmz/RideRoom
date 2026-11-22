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
   - http://localhost:8080/panel.html → test paneli: hediye gönderin, `999` yazın, soruya A/B/C, oylamaya 1/2/3 cevap verin.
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
VİDEO (≈1 dk) → BİLGİ YARIŞMASI (20 sn) → CEVAP (8 sn) → [hediye geldiyse] ÇARPIŞMA ARASI → OYLAMA (20 sn) → VİDEO …
```

| Aşama | Ekranda | İzleyici ne yapar | Bot ne yapar |
|---|---|---|---|
| **Video** | Seçilen bilgi videosu | İzler, sohbet eder, hediye atar | Hediyeyi "video bitince çarpışman oynanacak" diye kuyruğa alır |
| **Bilgi yarışması** | O videoyla ilgili soru, A/B/C, geri sayım | Yoruma A, B ya da C yazar | İlk 3 doğru bilene 3–2–1 puan; "BİLGİ USTALARI" sıralaması |
| **Cevap** | Doğru şık yeşil, açıklama, ilk bilenler | — | Doğru cevabı ve kazananları sesli okur |
| **Çarpışma arası** | Hediye gönderenlerin çarpışmaları, adlarıyla | Hediye gönderen yoruma hız yazar | Sırayla çarpıştırır (en fazla 999 km/h, 300 üstü "hayali") |
| **Oylama** | 3 video seçeneği, canlı oy çubukları | Yoruma 1, 2 ya da 3 yazar | Çok oy alanı oynatır. **99 jeton ve üstü** hediye gönderen doğrudan seçer |

**Örnek:** Halat videosu oynarken Ahmet hediye atıp `999` yazar → bot: *"Ahmet, hızın 999 kilometre oldu! Hayali hız! Çarpışman video bitince."*
Video ve soru biter → çarpışma arasında **Ahmet → 999 km/h** oynar → sonra oylama.

**Her zaman çalışanlar:** girenleri selamlama, "nasıl oluyor / gerçek mi / puan nasıl" gibi sorulara cevap, takip ve paylaşım teşekkürü,
beğeni hedefi (her 1.000 beğenide herkese bedava çarpışma), alt bantta kayan kurallar, küfür filtresi.
**İzleyiciyi tutan şeyler:** sıradaki soruyu kaçırmama isteği, puan sıralamasında yükselme, kendi adının ekranda görünmesi, sıradaki videoyu kendisinin seçmesi.

## Ayarlar (`config.json`)

| Ayar | Anlamı |
|---|---|
| `videolar` | Yayında dönecek videolar (dosya adı, başlık, süre) |
| `hediyeHizlari` | `[jeton, hız]` eşleşmeleri. Örn. `[30, 100]` → 30 jeton ve üstü 100 km/h |
| `soruSuresiSn`, `oylamaSuresiSn` | Soru ve oylama süreleri |
| `oylamaKazandiranJeton` | Oylamayı doğrudan kazandıran hediye büyüklüğü (99) |
| `hizDegistirmeSn` | Hediyeden sonra yoruma hız yazma süresi |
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
