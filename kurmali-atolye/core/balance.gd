class_name Balance
extends RefCounted
## Denge tablosu: tüm ekonomi sayıları data/balance/*.json içinde durur.
## Kod yalnızca formülleri bilir; tasarımcı sayıları kodu değiştirmeden ayarlar.

var data: Dictionary = {}


static func load_from(path: String) -> Balance:
	var b := Balance.new()
	var text := FileAccess.get_file_as_string(path)
	var parsed: Variant = JSON.parse_string(text)
	assert(parsed is Dictionary, "Denge dosyası okunamadı: %s" % path)
	b.data = parsed
	return b


static func from_dict(d: Dictionary) -> Balance:
	var b := Balance.new()
	b.data = d
	return b


func num(key: String, default_value: float = 0.0) -> float:
	return float(data.get(key, default_value))


var slots: int:
	get: return int(data.get("slots", 12))

var max_level: int:
	get: return int(data.get("max_level", 12))

var box_level_gap: int:
	get: return int(data.get("box_level_gap", 4))


## L seviyeli makinenin saniyelik geliri (coin/sn).
func income(level: int) -> float:
	if level <= 0:
		return 0.0
	return num("income_base", 1.0) * pow(num("income_growth", 2.2), level - 1)


## L seviyeli kutunun fiyatı; aynı seviyeden alınan her kutu fiyatı artırır.
func box_price(level: int, bought_count: int) -> float:
	return num("box_base_price", 15.0) \
		* pow(num("box_level_growth", 4.0), level - 1) \
		* pow(num("box_count_growth", 1.12), bought_count)


func ad_cap(placement: String) -> int:
	var caps: Dictionary = data.get("ad_daily_caps", {})
	return int(caps.get(placement, 0))


func toy(level: int) -> Dictionary:
	var toys: Array = data.get("toys", [])
	if level >= 1 and level <= toys.size():
		return toys[level - 1]
	return {"level": level, "name": "Oyuncak %d" % level, "art": "frog", "color": "#cccccc"}
