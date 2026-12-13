# Üçüncü taraf varlık ve kod lisansları

Her yeni varlık (görsel, ses, font, kod) eklendiğinde bu tabloya satır eklenir. Kaynağı belirsiz hiçbir dosya projeye girmez.

| Varlık | Konum | Kaynak | Lisans | Eklenme |
|---|---|---|---|---|
| Fredoka yazı tipi (600, 700; latin + latin-ext) | `assets/fonts/` | Fontsource `@fontsource/fredoka` 5.3.1 (Fredoka Project Authors) | SIL OFL 1.1 (`assets/fonts/OFL.txt`) | 2026-12-13 |
| Godot AdMob Plugin v5.1.0 (+ Android ikilileri, Godot 4.7.2) | `addons/admob/` | Poing Studios — github.com/poingstudios/godot-admob-plugin | MIT (`addons/admob/LICENSE`) | 2026-12-13 |
| Godot Engine 4.7.2 | motor | godotengine.org | MIT — oyunda "Ayarlar > Lisanslar" ekranında gösterilir | 2026-12-13 |
| Oyuncak, tezgâh, kamyon, coin, ikon çizimleri | `ui/toy_art.gd`, `ui/*.gd`, `icon.svg` | Proje içinde kodla çizildi (özgün) | Projeye ait | 2026-12-13 |

Notlar:
- Google Mobile Ads SDK ve UMP SDK, Gradle ile Google Maven'dan çekilir; Google'ın kendi koşulları geçerlidir.
- Reklam kimlikleri şu an Google'ın resmi **test** kimlikleridir (`autoload/ads/admob_backend.gd`, Proje Ayarları > admob).
