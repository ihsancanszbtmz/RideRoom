extends Node
## Geliştirici sürücüsü: gerçek arayüz üzerinde uçtan uca test ve ekran görüntüsü.
##   --selftest            : fare olaylarıyla oynar, sonuçları doğrular, çıkış kodu döner
##   --capture=<klasör>    : tanıtım durumunda ekran görüntüleri kaydeder
## Pencere boyutu viewport ile aynı olmalı: --resolution 720x1280

var main: Control
var failures: Array[String] = []


func _ready() -> void:
	main = get_parent()
	AdService.mock_seconds = 0.4
	var capture_dir := ""
	var selftest := false
	var perf := false
	for arg in OS.get_cmdline_user_args():
		if arg == "--perf":
			perf = true
		if arg.begins_with("--capture="):
			capture_dir = arg.trim_prefix("--capture=")
		elif arg == "--selftest":
			selftest = true
	await _frames(5)
	if perf:
		await _run_perf()
	if selftest:
		await _run_selftest()
	if capture_dir != "":
		await _run_capture(capture_dir)
	get_tree().quit(1 if failures.size() > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


func _check(cond: bool, msg: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + msg)
	if not cond:
		failures.append(msg)


# --- Fare simülasyonu ----------------------------------------------------------------

func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	Input.parse_input_event(e)


func _mouse_move(pos: Vector2, held: bool = true) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)


func _drag(from: Vector2, to: Vector2, steps: int = 8) -> void:
	_mouse_move(from, false)
	await _frames(1)
	_mouse_button(from, true)
	await _frames(1)
	for i in range(1, steps + 1):
		_mouse_move(from.lerp(to, float(i) / steps))
		await _frames(1)
	_mouse_button(to, false)
	await _frames(2)


func _tap(pos: Vector2) -> void:
	_mouse_move(pos, false)
	await _frames(1)
	_mouse_button(pos, true)
	await _frames(1)
	_mouse_button(pos, false)
	await _frames(2)


func _slot(i: int) -> Vector2:
	return main.workbench.slot_global_center(i)


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _find_button(text: String) -> Button:
	for n in main.popup_layer.find_children("*", "Button", true, false):
		var b := n as Button
		if b.text == text:
			return b
		for l in b.find_children("*", "Label", true, false):
			if (l as Label).text == text:
				return b
	return null


# --- Uçtan uca test --------------------------------------------------------------

func _run_selftest() -> void:
	print("Uçtan uca arayüz testi")
	Game.debug_reset()
	await _frames(3)
	var m := Game.model

	await _drag(_slot(0), _slot(1))
	_check(m.grid.get_level(1) == 2 and m.grid.is_empty(0), "sürükle-bırak iki kurbağayı birleştirir")
	_check(m.merges_done == 1 and m.highest_level == 2, "yeni oyuncak açıldı")

	await _drag(_slot(1), _slot(6))
	_check(m.grid.get_level(6) == 2 and m.grid.is_empty(1), "boş slota taşıma")

	await _tap(_slot(6))
	_check(m.wind_timers[6] > 0.0, "dokunarak kurma")

	m.coins = 500.0
	await _frames(2)
	await _tap(_center(main.buy_button))
	_check(m.grid.size() - m.grid.empty_count() == 2, "Kutu Al butonu makine ekler")
	_check(m.coins < 500.0, "kutu parası düşüldü")

	await _tap(_center(main.turbo_button))
	_check(m.turbo_seconds > 290.0 and not m.free_turbo_available, "ilk turbo hediye")

	var before := m.turbo_seconds
	await _tap(_center(main.turbo_button))
	await _wait(1.0)
	_check(m.turbo_seconds > before + 250.0, "reklamlı turbo ödülü verildi")
	_check(m.ads_left("turbo", AdService.today()) == Game.balance.ad_cap("turbo") - 1, "günlük reklam sayacı")

	var coins_before := m.coins
	Game.debug_simulate_offline(3600.0)
	await _frames(5)
	var take := _find_button("Topla")
	_check(take != null, "offline penceresi açıldı")
	if take:
		await _tap(_center(take))
		_check(m.coins > coins_before + 1000.0 and Game.pending_offline.is_empty(), "offline kazanç toplandı")

	Game.debug_simulate_offline(3600.0)
	await _frames(5)
	coins_before = m.coins
	var dbl := _find_button("2× Topla")
	_check(dbl != null, "2× Topla butonu var")
	if dbl:
		var expected: float = Game.pending_offline["coins"] * 2.0
		await _tap(_center(dbl))
		await _wait(1.0)
		_check(absf(m.coins - coins_before - expected) < expected * 0.05 + 50.0, "reklamla offline x2")

	Game.save_now()
	var saved_coins := m.coins
	Game._load_or_new()
	_check(absf(Game.model.coins - saved_coins) < 1.0 and Game.model.grid.get_level(6) == 2, "kaydet / yükle")
	print("Arayüz testi: %d hata" % failures.size())


# --- Ekran görüntüleri ----------------------------------------------------------

func _shot(dir: String, name: String) -> void:
	await _frames(2)
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(dir)
	var path := dir.path_join(name + ".png")
	img.save_png(path)
	print("ekran görüntüsü: ", path)


func _run_capture(dir: String) -> void:
	Game.debug_reset()
	var m := Game.model
	var levels := [6, 7, 5, 8, 4, 6, 3, 9, 5, 2, 7, 0]
	for i in levels.size():
		m.grid.set_level(i, levels[i])
	m.highest_level = 9
	m.merges_done = 12
	m.coins = 48350.0
	m.free_turbo_available = false
	Game.grid_changed.emit()
	await _wait(2.5)
	await _shot(dir, "01_oyun")

	# Sürükleme anı: aynı seviyeler yeşil parlar
	_mouse_move(_slot(0), false)
	await _frames(1)
	_mouse_button(_slot(0), true)
	await _frames(1)
	for k in range(1, 7):
		_mouse_move(_slot(0).lerp(_slot(5), k / 6.0 * 0.8))
		await _frames(1)
	await _wait(0.3)
	await _shot(dir, "02_surukleme")
	_mouse_move(_slot(5))
	await _frames(1)
	_mouse_button(_slot(5), false)
	await _wait(0.25)
	await _shot(dir, "03_birlesme")
	await _wait(0.4)
	await _shot(dir, "04_yeni_oyuncak")

	await _wait(3.0)
	Game.debug_simulate_offline(5400.0)
	await _wait(0.5)
	await _shot(dir, "05_offline")
	var take := _find_button("Topla")
	if take:
		await _tap(_center(take))

	# İlk dakika görünümü
	Game.debug_reset()
	await _wait(1.6)
	await _shot(dir, "06_ilk_acilis")

	# Tüm oyuncakların kataloğu
	await _shot_catalog(dir)


func _shot_catalog(dir: String) -> void:
	var layer := ColorRect.new()
	layer.color = Palette.CREAM
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	main.add_child(layer)
	var box := DrawBox.new(func(ci: DrawBox):
		var font := ThemeFactory.bold()
		ci.draw_string(font, Vector2(40, 90), "Teneke Atölye — 12 oyuncak", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Palette.INK)
		for i in 12:
			var col := i % 3
			var row := i / 3
			var c := Vector2(130 + col * 230, 230 + row * 270)
			var toy := Game.balance.toy(i + 1)
			ToyArt.draw_toy(ci, c, 190, toy, ci.time + i)
			var name: String = "%d. %s" % [i + 1, toy["name"]]
			var w := font.get_string_size(name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
			ci.draw_string(font, c + Vector2(-w / 2, 125), name, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Palette.INK),
		true)
	box.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(box)
	await _wait(0.5)
	await _shot(dir, "07_oyuncak_katalogu")
	layer.queue_free()


# --- Performans ölçümü (dolu tezgâh, 3 sn) ----------------------------------------

func _run_perf() -> void:
	Game.debug_reset()
	var m := Game.model
	for i in m.grid.size():
		m.grid.set_level(i, (i % 12) + 1)
	m.highest_level = 12
	m.merges_done = 99
	print("perf: tezgâh dolduruldu")
	await _frames(3)
	print("perf: ilk kareler çizildi")
	var frames := 0
	var draw_calls := 0.0
	var prims := 0.0
	var t0 := Time.get_ticks_usec()
	var cpu := 0.0
	while Time.get_ticks_usec() - t0 < 3_000_000:
		var f0 := Time.get_ticks_usec()
		await get_tree().process_frame
		frames += 1
		if frames <= 5:
			print("kare %d: %.1f ms" % [frames, (Time.get_ticks_usec() - f0) / 1000.0])
		draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		cpu += Performance.get_monitor(Performance.TIME_PROCESS)
	# Tek bir oyuncağın çizim maliyeti (CPU): üçgenleme dahil
	var ci := DrawBox.new()
	var tri_t := Time.get_ticks_usec()
	var n := 0
	for k in 200:
		for lvl in range(1, 13):
			ToyArt.ellipse_points(Vector2.ZERO, 30, 30, 28)
			Geometry2D.triangulate_polygon(ToyArt.ellipse_points(Vector2.ZERO, 30, 30, 28))
			n += 1
	ci.free()
	print("PERF kare/sn(yazılım GPU)=%.1f  çizim çağrısı/kare=%.0f  ilkel/kare=%.0f  süreç ms/kare=%.2f  elips+üçgenleme us=%.1f" % [
		frames / 3.0, draw_calls / frames, prims / frames, cpu / frames * 1000.0, float(Time.get_ticks_usec() - tri_t) / n])
