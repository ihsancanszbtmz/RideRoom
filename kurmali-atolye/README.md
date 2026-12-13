# Kurmalı Atölye — Teknik Prototip (Aşama 2)

Merge + idle oyuncak atölyesi. Tasarım: `../docs/oyun-projesi/OYUN_KONSEPT_VE_GDD.md`.

**Motor:** Godot 4.7.2 (GDScript, Compatibility renderer) · **Hedef:** Android 7.0+ (minSdk 24), targetSdk 36

## Prototipte neler var
- 4×3 tezgâh: sürükle-bırak ile taşıma/birleştirme, dokunarak "kurma" (5 sn +%50)
- 12 seviyeli Teneke Atölye oyuncakları (kodla çizilmiş, doku yok)
- Kutu satın alma (üstel fiyat), kendiliğinden gelir, bant + kargo kamyonu görseli
- Turbo ×2 (ilki hediye, sonrası ödüllü reklam, 30 dk tavan, günlük sınır)
- Offline kazanç (2 saat tavan, %50 verim) + reklamla ×2
- Atomik kayıt (.tmp → asıl, .bak yedek), sürüm/migrasyon alanı
- Reklam katmanı: Android'de **AdMob** (Poing eklentisi, UMP onayı, test kimlikleri), masaüstünde test reklamı
- Analitik arayüzü (şimdilik günlük; arka uç Aşama 2 sonunda seçilecek)

## Klasörler
```
autoload/   game.gd (yaşam döngüsü), ad_service.gd (+ ads/admob_backend.gd), analytics.gd
core/       Saf mantık, motor düğümü bilmez: balance, merge_grid, game_model, offline_calc, save_store, number_format
data/       balance/workshop_tin.json — tüm ekonomi sayıları (kod değiştirmeden ayarlanır)
scenes/     main/ (ekran yerleşimi)
ui/         toy_art (oyuncak çizimleri), workbench, conveyor, fx_layer, tema
tests/      birim testleri + bağımlılıksız test çalıştırıcı
tools/      dev_driver.gd (arayüz üzerinden uçtan uca test + ekran görüntüsü)
addons/     admob (üçüncü taraf, MIT)
```

## Çalıştırma
```bash
godot --path .                       # editörsüz oyunu aç
godot -e --path .                    # editörde aç
```
Ayarlar (≡) menüsünde test kolaylıkları var: "Offline'ı test et", "Kaydı sıfırla".

## Testler
```bash
# Birim testleri (ekonomi, birleştirme, offline, kayıt, sayı biçimi) — 25 test
godot --headless --path . --script res://tests/run_tests.gd

# Gerçek arayüz üzerinde uçtan uca test (fare olaylarıyla oynar) — 14 kontrol
xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 -- --selftest

# Ekran görüntüleri
xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 720x1280 -- --capture=/tmp/shots
```

## Android derlemesi
1. Godot 4.7.2 Android dışa aktarma şablonları, Android SDK (platform-tools, build-tools 36, platforms;android-36) ve JDK 17+.
2. Editör Ayarları > Export > Android: SDK yolu.
3. Hata ayıklama imzası için ortam değişkenleri:
   `GODOT_ANDROID_KEYSTORE_DEBUG_PATH`, `GODOT_ANDROID_KEYSTORE_DEBUG_USER`, `GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD`
4. `godot --headless --path . --install-android-build-template --export-debug "Android" build/kurmali-atolye-debug.apk`

Gradle derlemesi açık (AdMob eklentisi için gerekli). AdMob'un Android/iOS ikilileri depoda tutulmaz; eklenti, proje editörde veya `--headless` ile ilk açıldığında Godot sürümüne uygun ikilileri kendisi indirir (`addons/admob/android/bin`). Yayın (release) imzası ve AAB ayarı Aşama 9'da yapılacak.
**Paket adı `com.kurmaliatolye.prototype` geçicidir**; Play Console'a yüklemeden önce kalıcı ad seçilmeli (sonradan değiştirilemez).

## Yayından önce yapılacaklar (bilinçli olarak eksik)
- AdMob panelinde uygulama + ödüllü reklam birimi oluşturup test kimliklerini değiştirmek
- Gizlilik politikası, Data Safety formu, KVKK metni
- Analitik arka ucu (Firebase / GameAnalytics)
- Kalıcı paket adı, uygulama ikonu, release keystore
