extends RefCounted
var t


func test_offline_normal() -> void:
	var r := OfflineCalc.compute(1000.0, 1000.0 + 3600.0, 10.0, 7200.0, 0.5)
	t.near(r["seconds"], 3600.0, 1e-6)
	t.near(r["coins"], 18000.0, 1e-6)
	t.eq(r["capped"], false)


func test_offline_capped() -> void:
	var r := OfflineCalc.compute(0.5, 100000.0, 10.0, 7200.0, 0.5)
	t.near(r["seconds"], 7200.0, 1e-6)
	t.eq(r["capped"], true)


func test_offline_clock_rewind_gives_nothing() -> void:
	var r := OfflineCalc.compute(5000.0, 1000.0, 10.0, 7200.0, 0.5)
	t.eq(r["coins"], 0.0)


func test_offline_no_previous_session() -> void:
	t.eq(OfflineCalc.compute(0.0, 1000.0, 10.0, 7200.0, 0.5)["coins"], 0.0)


func test_number_format() -> void:
	t.eq(NumberFormat.short(0), "0")
	t.eq(NumberFormat.short(999.9), "999")
	t.eq(NumberFormat.short(1234), "1.23K")
	t.eq(NumberFormat.short(56789), "56.8K")
	t.eq(NumberFormat.short(999999), "1.00M", "yuvarlama sınırı")
	t.eq(NumberFormat.short(2.5e9), "2.50B")
	t.eq(NumberFormat.short(1e15), "1.00aa")
	t.eq(NumberFormat.short(1e18), "1.00ab")
	t.eq(NumberFormat.short(-1500), "-1.50K")


func test_durations() -> void:
	t.eq(NumberFormat.duration(3725), "1 sa 2 dk")
	t.eq(NumberFormat.duration(90), "1 dk")
	t.eq(NumberFormat.clock(299.2), "5:00")
	t.eq(NumberFormat.clock(59), "0:59")


func test_save_store_atomic_and_backup() -> void:
	var s := SaveStore.new("user://test_save.json")
	s.wipe()
	t.check(s.load().is_empty(), "boş başlangıç")
	t.check(s.save({"version": 1, "coins": 1}))
	t.check(s.save({"version": 1, "coins": 2}))
	t.eq(int(s.load()["coins"]), 2, "son kayıt okunur")
	# Asıl dosya bozulursa yedekten okunmalı
	var f := FileAccess.open(s.path, FileAccess.WRITE)
	f.store_string("{bozuk")
	f.close()
	t.eq(int(s.load()["coins"]), 1, "yedekten kurtarma")
	s.wipe()
