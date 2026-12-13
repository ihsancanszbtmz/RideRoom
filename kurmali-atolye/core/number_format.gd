class_name NumberFormat
extends RefCounted
## Büyük sayıları kısaltır: 1234 -> 1.23K, 5.6e9 -> 5.60B, sonra aa, ab, ...

const SUFFIXES := ["", "K", "M", "B", "T"]


static func short(value: float) -> String:
	if is_nan(value) or is_inf(value):
		return "∞"
	var sign_str := "-" if value < 0.0 else ""
	var v := absf(value)
	if v < 1000.0:
		return sign_str + str(int(floor(v)))
	var tier := int(floor(log(v) / log(10.0) / 3.0))
	var mant := v / pow(10.0, tier * 3)
	if mant >= 999.995:  # yuvarlama sonrası 1000.00K yerine 1.00M göster
		tier += 1
		mant /= 1000.0
	var text: String
	if mant < 10.0:
		text = "%.2f" % mant
	elif mant < 100.0:
		text = "%.1f" % mant
	else:
		text = "%d" % int(mant)
	return sign_str + text + suffix(tier)


static func suffix(tier: int) -> String:
	if tier < SUFFIXES.size():
		return SUFFIXES[tier]
	var n := tier - SUFFIXES.size()  # 0 -> aa, 1 -> ab, ... 26 -> ba
	var first := char(97 + int(n / 26) % 26)
	var second := char(97 + n % 26)
	return first + second


## 3725 sn -> "1 sa 2 dk"
static func duration(seconds: float) -> String:
	var s := int(seconds)
	var h := s / 3600
	var m := (s % 3600) / 60
	if h > 0:
		return "%d sa %d dk" % [h, m]
	if m > 0:
		return "%d dk" % m
	return "%d sn" % s


## 299 sn -> "4:59"
static func clock(seconds: float) -> String:
	var s := int(ceil(seconds))
	return "%d:%02d" % [s / 60, s % 60]
