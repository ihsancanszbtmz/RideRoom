# Maydonoz Döner · Sadakat + QR Menü Sistemi

Canlı: **https://maydonoz.icsteknoloji.net** (Cloudflare Worker `maydonoz` + D1 veritabanı `maydonoz-qr`)

| Sayfa | Adres | Kim kullanır |
|---|---|---|
| Masa QR menüsü | `/m/<masa-kodu>` | Müşteri (masadaki QR ile açılır) |
| Personel ekranı | `/personel` | Garson, mutfak, kasa |
| QR menü yönetimi | `/yonetim` | Yönetici |
| Sadakat demosu | `/demo`, `/demo-yonetim` | Eski sistem, değiştirilmedi |

## Neler var
- **Sistem modu** (Yönetim › Sistem & Ödeme Ayarları): Yalnızca Sadakat / Yalnızca QR Menü / Sadakat + QR Menü.
- **QR ile masa tanıma:** Her masanın kendine özel QR'ı var. Okutunca "Giriş · Masa 2" gibi otomatik gelir.
- **Masa numaram hatalı mı?** Müşteri doğru masayı seçer, personel tek tuşla oturumu o masaya taşır.
- **Masa birleştir (+):** Aynı bölümdeki boş masalar yakından uzağa sıralanır. Birleşen masalar tek adisyonda toplanır.
- **Garson çağır (notlu):** Çağrı tüm personel ekranlarına sesli düşer. Garson "Üstlendim" der, müşteriye "Çağrınız yanıtlandı" gider.
- **Kısmi / tam hazır:** Mutfak ürünleri tek tek tikleyip "Seçilenleri hazır bildir" veya "Hepsi hazır" der. Müşteriye bildirim gider.
- **Ödeme modu:** Self servis (sipariş sonrası "Lütfen ödemenizi kasaya yapınız", metin düzenlenebilir) veya Normal (müşteri istediği zaman öder, "Hesap iste" butonu).
- **Akıllı sıralama:** Ürünler son 30 günün satışına göre dizilir, ama aynı cins (alt grup) ürünler birbirini takip eder (Büyük Ayran → Küçük Ayran → Ayran 1 Lt.).
- **Menü yönetimi:** Kategori/ürün ekle-düzenle-sil, fiyat, stokta yok, görünürlük, sıralama, fotoğraf. Seçenek grupları: Tavuk/Et, +95₺/+135₺ menü, boy, adet, ekstra.
- **Katlar & masalar:** Bölüm ekle/düzenle, masa ekle/sil/sırala. QR yazdır (A4, 3'lü) veya tek tek PNG indir.
- **Personel & raporlar:** Rol bazlı hesaplar, çevrimiçi personel, üstlenilen çağrı sayısı ve ortalama yanıt süresi, ciro, en çok satanlar, saatlik yoğunluk.

## Geliştirme
```
python3 build.py                                   # dist/worker.js üretir
npx wrangler@4 dev --local --port 8787             # yerel test (boş D1 ile otomatik kurulur)
```
- `src/app.js`: sunucu (API, şema, ilk menü verisi)
- `src/qr.html`, `src/personel.html`, `src/yonetim.html`: sayfalar
- `legacy/worker_canli_yedek.js`: QR menü eklenmeden önceki canlı sürümün birebir yedeği. Geri dönmek için bu dosyayı aynen yükleyin.
- İlk yönetici şifresi Worker'daki `ILK_SIFRE` gizli değişkeninden alınır. Kodda şifre yoktur, şifre panelden değiştirilir.
- Yayın: Cloudflare API ile `PUT /accounts/<id>/workers/scripts/maydonoz`. Bağlantılar: D1 `DB` = `a2c4b47d-5399-436f-960e-6241237269ed`, gizli değişken `ILK_SIFRE`.

## Sonraki sohbet için devir notu
> Maydonoz Döner QR menü sistemi `ihsancanszbtmz/RideRoom` deposunda, `ccr-addd9557-5psrny` dalındaki `maydonoz-qr/` klasöründe. README'yi oku. Değişiklikleri `src/` içinde yap, `python3 build.py` ile derle, `wrangler dev --local` ile test et, sonra Cloudflare'deki `maydonoz` worker'ına D1 bağlantısını (`DB`) koruyarak yükle. `ILK_SIFRE` gizli değişkenini silme. Canlı veritabanındaki sipariş ve menü verilerine dokunmadan önce sor.
