class_name GameModel
extends RefCounted
## Oyunun tüm kuralları ve durumu. Sahne/UI bilmez; Game autoload'u bunu sürer.
## Test edilebilir olması için zaman dışarıdan verilir (tick(delta), now_unix).

const SAVE_VERSION := 1

var balance: Balance
var grid: MergeGrid

var coins: float = 0.0
var total_earned: float = 0.0
var highest_level: int = 1          # açılmış en yüksek oyuncak (kutu seviyesi buna bağlı, geri düşmez)
var boxes_bought: Dictionary = {}   # "seviye" -> adet
var merges_done: int = 0
var turbo_seconds: float = 0.0
var free_turbo_available: bool = true
var last_seen_unix: float = 0.0
var ad_day: String = ""
var ad_counts: Dictionary = {}      # yerleşim -> bugün izlenen
var created_unix: float = 0.0

# Kalıcı olmayan durum
var wind_timers: PackedFloat32Array = PackedFloat32Array()


func _init(b: Balance) -> void:
	balance = b
	grid = MergeGrid.new(b.slots, b.max_level)
	wind_timers.resize(b.slots)
	wind_timers.fill(0.0)


func new_game(now_unix: float) -> void:
	var start: Array = balance.data.get("start_levels", [1, 1])
	for i in start.size():
		grid.set_level(i, int(start[i]))
	highest_level = maxi(1, grid.max_level())
	created_unix = now_unix
	last_seen_unix = now_unix


# --- Gelir -------------------------------------------------------------------

func machine_income(i: int) -> float:
	var base := balance.income(grid.get_level(i))
	if wind_timers[i] > 0.0:
		base *= 1.0 + balance.num("wind_bonus", 0.5)
	return base


## Turbo ve kurma hariç taban gelir (offline hesabında kullanılır).
func base_income_per_sec() -> float:
	var total := 0.0
	for i in grid.size():
		total += balance.income(grid.get_level(i))
	return total


func income_per_sec() -> float:
	var total := 0.0
	for i in grid.size():
		total += machine_income(i)
	return total * turbo_multiplier()


func turbo_multiplier() -> float:
	return balance.num("turbo_multiplier", 2.0) if turbo_seconds > 0.0 else 1.0


func tick(delta: float) -> float:
	var earned := income_per_sec() * delta
	coins += earned
	total_earned += earned
	turbo_seconds = maxf(0.0, turbo_seconds - delta)
	for i in wind_timers.size():
		if wind_timers[i] > 0.0:
			wind_timers[i] = maxf(0.0, wind_timers[i] - delta)
	return earned


# --- Kutu (yeni makine) -------------------------------------------------------

func box_level() -> int:
	return maxi(1, highest_level - balance.box_level_gap)


func box_price() -> float:
	var lvl := box_level()
	return balance.box_price(lvl, int(boxes_bought.get(str(lvl), 0)))


func can_buy_box() -> bool:
	return grid.first_empty() >= 0 and coins >= box_price()


## Başarılıysa yerleştirilen slot indeksini, değilse -1 döner.
func buy_box() -> int:
	if not can_buy_box():
		return -1
	var lvl := box_level()
	var idx := grid.first_empty()
	coins -= box_price()
	boxes_bought[str(lvl)] = int(boxes_bought.get(str(lvl), 0)) + 1
	grid.set_level(idx, lvl)
	return idx


# --- Tezgâh etkileşimi --------------------------------------------------------

## Sürükle-bırak. Sonuç sözlüğüne new_toy (ilk kez açılan oyuncak) eklenir.
func move(from: int, to: int) -> Dictionary:
	var res := grid.move_or_merge(from, to)
	res["new_toy"] = false
	match res["action"]:
		"merge":
			merges_done += 1
			wind_timers[to] = maxf(wind_timers[from], wind_timers[to])
			wind_timers[from] = 0.0
			if res["level"] > highest_level:
				highest_level = res["level"]
				res["new_toy"] = true
		"move":
			wind_timers[to] = wind_timers[from]
			wind_timers[from] = 0.0
		"swap":
			var t := wind_timers[to]
			wind_timers[to] = wind_timers[from]
			wind_timers[from] = t
	return res


## Makineye dokunarak kurma: kısa süreli hız bonusu.
func wind(i: int) -> bool:
	if grid.is_empty(i):
		return false
	wind_timers[i] = balance.num("wind_duration", 5.0)
	return true


# --- Turbo ve reklam sınırları -------------------------------------------------

func add_turbo(seconds: float) -> void:
	turbo_seconds = minf(turbo_seconds + seconds, balance.num("turbo_cap_seconds", 1800.0))


func turbo_room() -> bool:
	return turbo_seconds + balance.num("turbo_seconds_per_ad", 300.0) \
		<= balance.num("turbo_cap_seconds", 1800.0) + 0.5


func _roll_day(today: String) -> void:
	if ad_day != today:
		ad_day = today
		ad_counts = {}


func ads_left(placement: String, today: String) -> int:
	_roll_day(today)
	return maxi(0, balance.ad_cap(placement) - int(ad_counts.get(placement, 0)))


func record_ad(placement: String, today: String) -> void:
	_roll_day(today)
	ad_counts[placement] = int(ad_counts.get(placement, 0)) + 1


# --- Offline ------------------------------------------------------------------

func offline_reward(now_unix: float) -> Dictionary:
	return OfflineCalc.compute(last_seen_unix, now_unix, base_income_per_sec(),
		balance.num("offline_cap_seconds", 7200.0), balance.num("offline_efficiency", 0.5))


func grant(amount: float) -> void:
	coins += amount
	total_earned += amount


# --- Kayıt --------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {
		"version": SAVE_VERSION,
		"coins": coins,
		"total_earned": total_earned,
		"grid": Array(grid.cells),
		"highest_level": highest_level,
		"boxes_bought": boxes_bought,
		"merges_done": merges_done,
		"turbo_seconds": turbo_seconds,
		"free_turbo_available": free_turbo_available,
		"last_seen_unix": last_seen_unix,
		"ad_day": ad_day,
		"ad_counts": ad_counts,
		"created_unix": created_unix,
	}


func from_dict(d: Dictionary) -> void:
	d = migrate(d)
	coins = float(d.get("coins", 0.0))
	total_earned = float(d.get("total_earned", 0.0))
	var cells: Array = d.get("grid", [])
	for i in grid.size():
		var lvl := int(cells[i]) if i < cells.size() else 0
		grid.set_level(i, clampi(lvl, 0, balance.max_level))
	highest_level = maxi(int(d.get("highest_level", 1)), grid.max_level())
	boxes_bought = d.get("boxes_bought", {})
	merges_done = int(d.get("merges_done", 0))
	turbo_seconds = float(d.get("turbo_seconds", 0.0))
	free_turbo_available = bool(d.get("free_turbo_available", true))
	last_seen_unix = float(d.get("last_seen_unix", 0.0))
	ad_day = str(d.get("ad_day", ""))
	ad_counts = d.get("ad_counts", {})
	created_unix = float(d.get("created_unix", 0.0))


## Eski kayıt sürümlerini güncel biçime çevirir. Yeni sürümde buraya adım eklenir.
static func migrate(d: Dictionary) -> Dictionary:
	var v := int(d.get("version", 1))
	# if v < 2: d = _migrate_1_to_2(d); v = 2
	d["version"] = v
	return d
