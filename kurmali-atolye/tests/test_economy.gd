extends RefCounted
var t


func _model() -> GameModel:
	var m := GameModel.new(Balance.load_from("res://data/balance/workshop_tin.json"))
	m.new_game(1000.0)
	return m


func test_income_formula() -> void:
	var b := Balance.load_from("res://data/balance/workshop_tin.json")
	t.near(b.income(1), 1.0, 1e-9, "L1")
	t.near(b.income(2), 2.2, 1e-9, "L2")
	t.near(b.income(6), pow(2.2, 5), 1e-6, "L6")
	t.eq(b.income(0), 0.0, "boş slot")


func test_box_price_grows() -> void:
	var b := Balance.load_from("res://data/balance/workshop_tin.json")
	t.near(b.box_price(1, 0), 15.0, 1e-9)
	t.near(b.box_price(1, 1), 15.0 * 1.12, 1e-9)
	t.near(b.box_price(2, 0), 60.0, 1e-9)


func test_new_game_starts_with_two_frogs() -> void:
	var m := _model()
	t.eq(m.grid.get_level(0), 1)
	t.eq(m.grid.get_level(1), 1)
	t.near(m.income_per_sec(), 2.0, 1e-9)


func test_buy_box_needs_coins_and_space() -> void:
	var m := _model()
	t.eq(m.buy_box(), -1, "parasız alınamaz")
	m.coins = 1000.0
	var idx := m.buy_box()
	t.eq(idx, 2, "ilk boş slot")
	t.near(m.coins, 1000.0 - 15.0, 1e-6)
	for i in m.grid.size():
		m.grid.set_level(i, 1)
	t.eq(m.buy_box(), -1, "dolu tezgâh")


func test_box_level_follows_highest_and_never_drops() -> void:
	var m := _model()
	m.highest_level = 9
	t.eq(m.box_level(), 5, "9 - 4")
	m.grid.cells.fill(0)
	t.eq(m.box_level(), 5, "tezgâh boşalsa da düşmez")


func test_merge_unlocks_new_toy() -> void:
	var m := _model()
	var r := m.move(0, 1)
	t.eq(r["action"], "merge")
	t.check(r["new_toy"], "L2 ilk kez açıldı")
	t.eq(m.highest_level, 2)
	t.eq(m.merges_done, 1)


func test_tick_and_turbo() -> void:
	var m := _model()
	m.tick(10.0)
	t.near(m.coins, 20.0, 1e-6, "2 coin/sn x 10 sn")
	m.add_turbo(300.0)
	m.tick(10.0)
	t.near(m.coins, 60.0, 1e-6, "turbo x2")
	m.add_turbo(99999.0)
	t.near(m.turbo_seconds, 1800.0, 1e-6, "turbo tavanı")


func test_wind_boost_is_temporary() -> void:
	var m := _model()
	t.check(m.wind(0))
	t.near(m.income_per_sec(), 2.5, 1e-9, "bir makine %50 hızlı")
	m.tick(5.1)
	t.near(m.income_per_sec(), 2.0, 1e-9, "süre bitince normal")
	t.check(not m.wind(5), "boş slot kurulamaz")


func test_ad_daily_caps_reset_next_day() -> void:
	var m := _model()
	for i in 8:
		m.record_ad("turbo", "2026-12-13")
	t.eq(m.ads_left("turbo", "2026-12-13"), 0)
	t.eq(m.ads_left("turbo", "2026-12-14"), 8, "ertesi gün sıfırlanır")


func test_save_roundtrip() -> void:
	var m := _model()
	m.coins = 12345.5
	m.move(0, 1)
	m.add_turbo(120)
	m.free_turbo_available = false
	m.record_ad("turbo", "2026-12-13")
	var d := m.to_dict()
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(d))  # gerçek kayıt gibi JSON'dan geçsin
	var m2 := GameModel.new(m.balance)
	m2.from_dict(parsed)
	t.near(m2.coins, 12345.5, 1e-6)
	t.eq(m2.grid.get_level(1), 2)
	t.eq(m2.highest_level, 2)
	t.near(m2.turbo_seconds, 120.0, 1e-6)
	t.eq(m2.free_turbo_available, false)
	t.eq(m2.ads_left("turbo", "2026-12-13"), 7)


func test_load_clamps_corrupt_levels() -> void:
	var m := GameModel.new(Balance.load_from("res://data/balance/workshop_tin.json"))
	m.from_dict({"version": 1, "grid": [99, -3, 2]})
	t.eq(m.grid.get_level(0), 12, "üst sınır")
	t.eq(m.grid.get_level(1), 0, "alt sınır")
	t.eq(m.grid.get_level(2), 2)


## Oyun içi model, GDD'deki Python simülasyonuyla aynı eğriyi üretmeli (açgözlü oyuncu, reklamsız).
func test_progression_matches_design_curve() -> void:
	var m := _model()
	var reached := {}
	var sec := 0
	while sec < 60 * 60 and m.highest_level < 13:
		m.tick(1.0)
		sec += 1
		while m.buy_box() >= 0:
			pass
		var merged := true
		while merged:
			merged = false
			var p := m.grid.find_pair()
			if p.x >= 0:
				m.move(p.x, p.y)
				merged = true
		if not reached.has(m.highest_level):
			reached[m.highest_level] = sec
	# GDD §8.3: L8 ~4.5 dk, L10 ~9.7 dk, L12 ~26.9 dk (±%35 tolerans; başlangıç 2 kurbağa farkı var)
	t.check(reached.has(8) and absf(reached[8] / 60.0 - 4.5) <= 4.5 * 0.35, "L8 zamanı: %s sn" % str(reached.get(8)))
	t.check(reached.has(10) and absf(reached[10] / 60.0 - 9.7) <= 9.7 * 0.35, "L10 zamanı: %s sn" % str(reached.get(10)))
	t.check(reached.has(12) and absf(reached[12] / 60.0 - 26.9) <= 26.9 * 0.35, "L12 zamanı: %s sn" % str(reached.get(12)))
	print("       ilerleme (dk): L8=%.1f L10=%.1f L12=%.1f" % [reached.get(8, 0) / 60.0, reached.get(10, 0) / 60.0, reached.get(12, 0) / 60.0])
