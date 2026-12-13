# Aşama 2 — Teknik Prototip Raporu

> Tarih: 13 Aralık 2026 · Kod: `kurmali-atolye/` · Ekran görüntüleri: `ekran-goruntuleri/`

## Özet
Godot 4.7.2 ile oynanabilir bir prototip hazır:
- Tezgâhta birleştirme (merge), kutu satın alma, dokunarak kurma
- Kendiliğinden gelir, turbo ve offline kazanç
- Kayıt sistemi, 12 oyuncak ve ödüllü reklam katmanı

Android APK derleniyor; AdMob eklentisi Gradle derlemesine başarıyla girdi. **Henüz gerçek bir telefonda çalıştırılmadı** (çalışma ortamında emülatör yok). Bu aşamanın kalan tek kritik maddesi bu.

## Tamamlanma koşulları (GDD §15, Aşama 2)

| Koşul | Durum | Kanıt |
|---|---|---|
| Kayıt/yükleme birim testleri geçiyor | ✅ | 25 birim testi, 83 doğrulama, 0 hata. Atomik yazım, bozuk kayıttan yedekle kurtarma, JSON gidiş-dönüş testleri dahil |
| Ekonomi modeli tasarım eğrisini üretiyor | ✅ | Oyun içi model: L8 = 4,0 dk, L10 = 9,2 dk, L12 = 26,4 dk. GDD'deki tahmin: 4,5 / 9,7 / 26,9 dk |
| Arayüz uçtan uca çalışıyor | ✅ | Fare olaylarıyla 14 kontrol (birleştirme, taşıma, kurma, kutu, turbo, reklam, offline ×1/×2, kaydet-yükle), 0 hata |
| Android APK derleniyor | ✅ | targetSdk 36 (Play'in Ağustos 2026 şartı), minSdk 24 (Android 7.0), arm64 + armv7, imzalı |
| AdMob eklentisi entegre | ✅ (derleme) / ⏳ (cihaz) | Poing godot-admob v5.1.0. Manifest'te test uygulama kimliği, dex'te Google ödüllü reklam sınıfları, UMP onay akışı kodlandı |
| Test reklamı ödül callback'i çalışıyor | ⏳ | **Cihazda doğrulanmalı.** Masaüstünde test (mock) reklamıyla akış doğrulandı |
| Düşük cihazda 60 fps | ⏳ | **Cihazda ölçülmeli.** Mimari bütçeye göre kuruldu: doku yok, ≤120 parçacık, 1 Hz'ye gerek kalmadan hafif tick |
| Analitik arka ucu seçimi | ❌ ertelendi | `Analytics` arayüzü hazır ve olaylar loglanıyor. Firebase / GameAnalytics seçimi Aşama 3'te yapılacak |

## Teknik kararlar ve öğrenilenler
- **Godot AdMob riski büyük ölçüde azaldı.** Poing eklentisi aktif bakımda (son sürüm Eylül 2026), Godot 4.7.2 için hazır Android ikilileri var ve Gradle derlemesi ilk denemede geçti. Unity'ye dönme ihtiyacı şu an yok.
- **Eklenti belgeleri ile kod uyuşmuyor.** Eklentinin UMP (onay) belgesindeki API adları koddakiyle farklı; entegrasyon koda göre yazıldı. Eklenti güncellenirken bu dosya (`autoload/ads/admob_backend.gd`) kontrol edilmeli.
- **APK boyutu:**
  - Release arm64 APK 81 MB, ancak 71 MB'ı sıkıştırılmadan saklanan Godot motoru. Play üzerinden tahmini indirme ~31 MB (bütçe: 60 MB).
  - Play AAB ile mimari ayrımını kendisi yapar.
  - İleride motorun kullanılmayan modülleri (3D, fizik vb.) kapatılarak özel şablonla ciddi küçültme mümkün (Aşama 8).
- **Reklam SDK'sının eklediği izinler:** INTERNET, AD_ID, ACCESS_NETWORK_STATE, WAKE_LOCK, FOREGROUND_SERVICE, READ_BASIC_PHONE_STATE. Data Safety formunda reklam kimliği beyan edilmeli.
- **Görsellik:** Oyuncaklar kodla çiziliyor. Doku belleği sıfır, her çözünürlükte keskin, telif riski yok. 12 oyuncak ekran görüntüsünde: `ekran-goruntuleri/07_oyuncak_katalogu.png`.

## Sizden gereken (cihaz testi)
1. APK'yı bir Android telefona kurun (arm64; 2018 sonrası telefonların neredeyse tamamı).
2. Kontrol listesi:
   - [ ] Oyun açılıyor, ilk ekranda iki kurbağa ve el ipucu görünüyor
   - [ ] Sürükle-bırak akıcı; birleştirmede patlama efekti ve "Yeni oyuncak" afişi çıkıyor
   - [ ] İlk turbo hediye; ikinci turboda **Google test reklamı** ("Test Ad" etiketli) açılıyor ve kapanınca +5 dk ekleniyor
   - [ ] Uygulamayı kapatıp birkaç dakika sonra açınca "Sen yokken" penceresi çıkıyor
   - [ ] Ayarlar > "Offline'ı test et" çalışıyor
   - [ ] Oynarken takılma/ısınma yok (mümkünse eski/düşük bir telefonda da deneyin)
3. Gözlemlerinizi (ve varsa ekran kaydını) paylaşın. Aşama 3'te bunlara göre ilerleyeceğim.

## Sonraki adım: Aşama 3 (ana döngü, "eğlenceli mi?")
- Siparişler, Vida, Ahşap ve Pelüş atölyeleri, hediye kutusu
- 5 kişilik iç oyun testi (ilk 10 dakikada sıkılan var mı?)
- Analitik arka ucunun seçimi ve bağlanması
