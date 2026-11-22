# Biliyor muydun? – TikTok Canlı Yayın Sistemi: Adım Adım Rehber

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
4. **Deneme (TikTok olmadan):**
   ```
   npm run test
   ```
   Tarayıcıda açın:
   - http://localhost:8080/overlay.html → yayın ekranı
   - http://localhost:8080/panel.html → test paneli. "Aslan (1000)" butonuna basın, yoruma `999` yazıp gönderin, yayın ekranında çarpışmayı izleyin.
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
   adres: `http://localhost:8080/overlay.html` · genişlik **720**, yükseklik **1280** → yayın düzeni **dikey (9:16)**.
   LIVE Studio'da web sayfası kaynağı yoksa: **Pencere yakala** ile `overlay.html` açık tarayıcı penceresini seçin.
5. **Ses:** Bot cevaplarını Windows'un Türkçe sesiyle sesli okur. LIVE Studio'da **masaüstü sesini** açın.
   (Windows Ayarlar > Zaman ve dil > Konuşma > Türkçe ses paketini ekleyin.) İstemezseniz `config.json` → `"sesliYanit": false`.

---

## Sistem yayında ne yapıyor? (izleyiciyi yayında tutan kısımlar)

| İzleyici ne yapar | Sistem ne yapar |
|---|---|
| Hediye gönderir | "Teşekkürler Ahmet!" der, adını ekrana yazar, **8 saniye** "hızını yoruma yaz" geri sayımı açar, sonra çarpıştırır |
| Hediyeden sonra yoruma `999` yazar | Hızı 999'a çevirir (en fazla 999, en az 5). 300 üstü "HAYALİ HIZ" etiketiyle |
| Aynı anda çok hediye | Sıraya alır, "SIRADAKİLER" listesinde gösterir, kimseyi atlamaz |
| Yayına girer | Birkaç kişiyi toplayıp "Hoş geldin Zeynep, Mert!" der |
| "Nasıl oluyor?", "gerçek mi?", "selam" yazar | Hazır cevaplarla yanıtlar (aynı soruya 25 saniyede bir) |
| Beğeni atar | Alt çubuk dolar; her 1.000 beğenide **herkese bedava çarpışma** |
| Takip eder / paylaşır | Adıyla teşekkür eder |
| Kimse bir şey yapmazsa | Ekranda hediye–hız tablosu durur; 75 saniyede bir **deneme çarpışması** yapar; 3 dakikada bir hatırlatma mesajı okur |
| Küfürlü ad/yorum | Ad "bir izleyici" olarak gösterilir, yorum yok sayılır |

**"En çok destek"** listesi ilk 5 kişiyi gösterir: insanlar listeye girmek için hediye gönderir.

---

## Ayarlar (`config.json`)

| Ayar | Anlamı |
|---|---|
| `hediyeHizlari` | `[jeton, hız]` eşleşmeleri. Örn. `[30, 100]` → 30 jeton ve üstü 100 km/h |
| `hizSecimSn` | Hediyeden sonra hız yazma süresi (8 sn) |
| `bostaDenemeSn` | Boştayken deneme çarpışması aralığı |
| `begeniHedefi` | Bedava çarpışma için beğeni sayısı |
| `otomatikMesajlar`, `otomatikMesajDk` | Hatırlatma mesajları ve sıklığı |
| `sss` | Anahtar kelime → hazır cevap listesi; yenisini ekleyebilirsiniz |
| `yasakliKelimeler` | Filtrelenecek kelimeler |

---

## TikTok kurallarına uyum (önemli)

- **Döngüde video oynatmak yasak riskli**; bu sistem her çarpışmayı **o an**, izleyicinin isteğiyle hesaplar. Bu yüzden canlı ve etkileşimli sayılır.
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
