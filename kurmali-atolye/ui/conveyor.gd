class_name Conveyor
extends Control
## Üretim bandı + kargo kamyonu. Tamamen görseldir: gerçek gelir GameModel.tick() ile hesaplanır.
## Bant, tezgâhtaki makinelerden örnek oyuncaklar taşır; kamyona ulaşan her oyuncak coin uçurur.

signal delivered(global_pos: Vector2, amount: float)

const MAX_ITEMS := 14
const SPEED := 170.0
const ITEM_SIZE := 62.0

var _items: Array[Dictionary] = []
var _spawn_left := 0.5
var _time := 0.0
var _truck_bump := 0.0
var _pending_value := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	Game.reset_done.connect(func():
		_items.clear()
		_pending_value = 0.0)


func truck_rect() -> Rect2:
	return Rect2(Vector2(size.x - 190, size.y - 128), Vector2(180, 112))


func belt_rect() -> Rect2:
	return Rect2(Vector2(10, size.y - 62), Vector2(size.x - 190, 38))


func _process(delta: float) -> void:
	var mult := Game.model.turbo_multiplier()
	_time += delta * mult
	_truck_bump = maxf(0.0, _truck_bump - delta * 4.0)
	_pending_value += Game.model.income_per_sec() * delta
	_spawn_left -= delta
	var grid := Game.model.grid
	var occupied: Array[int] = []
	for i in grid.size():
		if not grid.is_empty(i):
			occupied.append(grid.get_level(i))
	if _spawn_left <= 0.0 and not occupied.is_empty() and _items.size() < MAX_ITEMS:
		_spawn_left = clampf(2.6 / occupied.size(), 0.45, 1.6) / mult
		_items.append({"x": belt_rect().position.x + 20.0, "level": occupied.pick_random(), "phase": randf() * 10.0})
	var end_x := truck_rect().position.x + 30.0
	for item in _items:
		item["x"] += SPEED * delta * mult
	while not _items.is_empty() and _items[0]["x"] >= end_x:
		_items.pop_front()
		_truck_bump = 1.0
		if _pending_value >= 1.0:
			delivered.emit(get_global_transform() * (truck_rect().position + Vector2(90, 0)), _pending_value)
			_pending_value = 0.0
	queue_redraw()


func _draw() -> void:
	var belt := belt_rect()
	# Bant gövdesi
	draw_colored_polygon(ToyArt.rounded_rect_points(Rect2(belt.position + Vector2(0, 6), belt.size), 19), Palette.INK)
	draw_colored_polygon(ToyArt.rounded_rect_points(belt, 19), Color("#5A6478"))
	var stripe_gap := 34.0
	var off := fmod(_time * SPEED, stripe_gap)
	var x := belt.position.x + off
	while x < belt.end.x - 12:
		draw_line(Vector2(x, belt.position.y + 8), Vector2(x - 10, belt.end.y - 8), Color("#7B869B"), 5.0, true)
		x += stripe_gap
	for ex in [belt.position.x + 19, belt.end.x - 19]:
		draw_circle(Vector2(ex, belt.get_center().y), 13, Palette.INK)
		draw_circle(Vector2(ex, belt.get_center().y), 8, Palette.MUSTARD)
	var pts := ToyArt.rounded_rect_points(belt, 19)
	pts.append(pts[0])
	draw_polyline(pts, Palette.INK, 4.0, true)
	# Oyuncaklar
	for item in _items:
		var toy := Game.balance.toy(item["level"])
		var c := Vector2(item["x"], belt.position.y - ITEM_SIZE * 0.28 + sin(_time * 8.0 + item["phase"]) * 2.0)
		ToyArt.draw_toy(self, c, ITEM_SIZE, toy, _time + item["phase"], 1.0, 1.0, false)
	_draw_truck()


func _draw_truck() -> void:
	var r := truck_rect()
	var bump := -sin(_truck_bump * PI) * 6.0
	var o := r.position + Vector2(0, bump)
	# Kasa
	var box := Rect2(o + Vector2(0, 0), Vector2(118, 86))
	draw_colored_polygon(ToyArt.rounded_rect_points(Rect2(box.position + Vector2(0, 5), box.size), 14), Palette.INK)
	draw_colored_polygon(ToyArt.rounded_rect_points(box, 14), Palette.MUSTARD)
	var bp := ToyArt.rounded_rect_points(box, 14)
	bp.append(bp[0])
	draw_polyline(bp, Palette.INK, 4.0, true)
	var font := ThemeFactory.bold()
	draw_string(font, box.position + Vector2(10, 52), "KARGO", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Palette.INK)
	# Kabin
	var cab := Rect2(o + Vector2(122, 24), Vector2(56, 62))
	draw_colored_polygon(ToyArt.rounded_rect_points(cab, 14), Palette.RED)
	var cp := ToyArt.rounded_rect_points(cab, 14)
	cp.append(cp[0])
	draw_polyline(cp, Palette.INK, 4.0, true)
	draw_colored_polygon(ToyArt.rounded_rect_points(Rect2(cab.position + Vector2(10, 10), Vector2(36, 22)), 8), Palette.CREAM)
	# Tekerler
	for wx in [30.0, 150.0]:
		var wc := o + Vector2(wx, 96)
		draw_circle(wc, 17, Palette.INK)
		draw_circle(wc, 8, Palette.MUTED)
