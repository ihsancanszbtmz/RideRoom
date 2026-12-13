class_name Workbench
extends Control
## Ahşap tezgâh: oyuncak makinelerini çizer, sürükle-bırak ile taşıma/birleştirme
## ve dokunarak kurma girdisini işler. Kurallar Game/GameModel'dedir; burası yalnızca görünüm + girdi.

signal fx_request(kind: String, global_pos: Vector2, data: Dictionary)

const COLS := 4
const PADDING := Vector2(22, 26)
const GAP := 12.0
const DRAG_THRESHOLD := 16.0
const HINT_MERGES := 3  # ilk birkaç birleştirmede el ipucu göster

var _time := 0.0
var _scales := PackedFloat32Array()
var _press_slot := -1
var _press_pos := Vector2.ZERO
var _drag_pos := Vector2.ZERO
var _dragging := false
var _idle_time := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_scales.resize(Game.model.grid.size())
	_scales.fill(1.0)
	Game.merged.connect(_on_merged)
	Game.box_bought.connect(_on_box_bought)
	Game.wound.connect(_on_wound)
	Game.grid_changed.connect(queue_redraw)


func _process(delta: float) -> void:
	_time += delta
	_idle_time += delta
	for i in _scales.size():
		_scales[i] = lerpf(_scales[i], 1.0, minf(1.0, delta * 9.0))
	queue_redraw()


# --- Yerleşim -----------------------------------------------------------------------

func rows() -> int:
	return int(ceil(Game.model.grid.size() / float(COLS)))


func cell_size() -> float:
	var w := (size.x - PADDING.x * 2 - GAP * (COLS - 1)) / COLS
	var h := (size.y - PADDING.y * 2 - 8.0 - GAP * (rows() - 1)) / rows()
	return minf(w, h)


func cell_rect(i: int) -> Rect2:
	var cs := cell_size()
	var total := Vector2(COLS * cs + (COLS - 1) * GAP, rows() * cs + (rows() - 1) * GAP)
	var origin := (size - total) * 0.5
	var col := i % COLS
	var row := i / COLS
	return Rect2(origin + Vector2(col * (cs + GAP), row * (cs + GAP)), Vector2(cs, cs))


func slot_at(pos: Vector2) -> int:
	for i in Game.model.grid.size():
		if cell_rect(i).grow(GAP * 0.5).has_point(pos):
			return i
	return -1


func slot_global_center(i: int) -> Vector2:
	return get_global_transform() * cell_rect(i).get_center()


# --- Girdi (fare; mobilde dokunuş otomatik olarak fareye çevrilir) -------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			var idx := slot_at(event.position)
			if idx >= 0 and not Game.model.grid.is_empty(idx):
				_press_slot = idx
				_press_pos = event.position
				_drag_pos = event.position
				_dragging = false
				accept_event()
		elif _press_slot >= 0:
			_release(event.position)
			accept_event()
	elif event is InputEventMouseMotion and _press_slot >= 0:
		_drag_pos = event.position
		if not _dragging and _drag_pos.distance_to(_press_pos) > DRAG_THRESHOLD:
			_dragging = true
		accept_event()


func _release(pos: Vector2) -> void:
	var from := _press_slot
	_press_slot = -1
	_idle_time = 0.0
	if _dragging:
		_dragging = false
		var target := slot_at(pos)
		if target >= 0 and target != from:
			var res := Game.move(from, target)
			if res["action"] == "swap" and Game.model.grid.get_level(target) == Game.model.grid.get_level(from):
				fx_request.emit("text", slot_global_center(target), {"text": "En üst seviye!"})
	else:
		Game.wind(from)


# --- Olaylar ----------------------------------------------------------------------

func _on_merged(slot: int, level: int, new_toy: bool) -> void:
	_scales[slot] = 1.45
	fx_request.emit("burst", slot_global_center(slot), {"level": level, "big": new_toy})


func _on_box_bought(slot: int, _level: int) -> void:
	_scales[slot] = 0.15
	fx_request.emit("puff", slot_global_center(slot), {})


func _on_wound(slot: int) -> void:
	_scales[slot] = 1.15
	fx_request.emit("wind", slot_global_center(slot), {})


# --- Çizim ------------------------------------------------------------------------

func _draw() -> void:
	var grid := Game.model.grid
	var cs := cell_size()
	# Tezgâh tablası (ızgaranın etrafına sıkı oturur)
	var board := cell_rect(0).merge(cell_rect(grid.size() - 1)).grow_individual(PADDING.x, PADDING.y, PADDING.x, PADDING.y)
	draw_colored_polygon(ToyArt.rounded_rect_points(Rect2(board.position + Vector2(0, 8), board.size), 34), Palette.INK)
	var board_pts := ToyArt.rounded_rect_points(board, 34)
	draw_colored_polygon(board_pts, Palette.WOOD)
	for k in range(1, rows() * 2):  # tahta çizgileri
		var y := board.position.y + board.size.y * k / float(rows() * 2)
		draw_line(Vector2(board.position.x + 14, y), Vector2(board.end.x - 14, y), Palette.WOOD_DARK.lerp(Palette.WOOD, 0.45), 3.0, true)
	var closed := board_pts.duplicate()
	closed.append(board_pts[0])
	draw_polyline(closed, Palette.INK, 5.0, true)

	var drag_level := grid.get_level(_press_slot) if _dragging else 0
	var hint := grid.find_pair() if (Game.model.merges_done < HINT_MERGES and not _dragging) else Vector2i(-1, -1)

	for i in grid.size():
		var r := cell_rect(i)
		var slot_col := Palette.WOOD_SLOT
		var lvl := grid.get_level(i)
		var is_target := drag_level > 0 and i != _press_slot and lvl == drag_level and lvl < Game.balance.max_level
		draw_colored_polygon(ToyArt.rounded_rect_points(r.grow(2), 26), Palette.WOOD_DARK)
		draw_colored_polygon(ToyArt.rounded_rect_points(Rect2(r.position + Vector2(0, 4), r.size - Vector2(0, 4)), 24), slot_col)
		if is_target or (i == hint.x or i == hint.y):
			var pulse := 0.5 + 0.5 * sin(_time * 6.0)
			var glow_pts := ToyArt.rounded_rect_points(r.grow(-2), 24)
			glow_pts.append(glow_pts[0])
			draw_polyline(glow_pts, Palette.MINT.lerp(Color.WHITE, pulse * 0.4), 6.0, true)
		if lvl == 0:
			continue
		var alpha := 0.35 if (_dragging and i == _press_slot) else 1.0
		_draw_machine(i, r, lvl, cs, alpha)

	if hint.x >= 0 and _idle_time > 1.0:
		_draw_hand_hint(hint, cs)

	if _dragging and drag_level > 0:
		var toy := Game.balance.toy(drag_level)
		ToyArt.draw_toy(self, _drag_pos + Vector2(0, -cs * 0.15), cs * 1.05, toy, _time, 3.0)


func _draw_machine(i: int, r: Rect2, lvl: int, cs: float, alpha: float) -> void:
	var toy := Game.balance.toy(lvl)
	var wind_left: float = Game.model.wind_timers[i]
	var speed := 1.0 + (3.0 if wind_left > 0.0 else 0.0)
	speed *= Game.model.turbo_multiplier()
	var bob := sin(_time * 2.4 * speed + i * 1.3) * cs * 0.018
	var c := r.get_center() + Vector2(0, -cs * 0.02 + bob)
	ToyArt.draw_toy(self, c, cs * 0.92 * _scales[i], toy, _time * speed * 0.6 + i, speed, alpha)
	# Kurma süresi halkası
	if wind_left > 0.0:
		var frac := wind_left / Game.balance.num("wind_duration", 5.0)
		draw_arc(r.get_center(), cs * 0.47, -PI / 2, -PI / 2 + TAU * frac, 32, Color(Palette.MUSTARD, 0.9), 5.0, true)
	# Seviye rozeti
	var badge_c := r.position + Vector2(cs * 0.16, cs * 0.84)
	draw_circle(badge_c, cs * 0.12, Palette.INK)
	draw_circle(badge_c, cs * 0.095, Palette.MUSTARD if lvl >= 9 else Palette.PAPER)
	var font := ThemeFactory.bold()
	var fs := int(cs * 0.13)
	var txt := str(lvl)
	var tw := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string(font, badge_c + Vector2(-tw * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Palette.INK)


func _draw_hand_hint(pair: Vector2i, cs: float) -> void:
	var a := cell_rect(pair.x).get_center()
	var b := cell_rect(pair.y).get_center()
	var cycle := fmod(_time, 1.8) / 1.8
	var k := clampf((cycle - 0.15) / 0.6, 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	var p := a.lerp(b, k)
	var toy := Game.balance.toy(Game.model.grid.get_level(pair.x))
	ToyArt.draw_toy(self, p, cs * 0.8, toy, _time, 1.0, 0.45, false)
	var finger := p + Vector2(cs * 0.12, cs * 0.18)
	draw_circle(finger, cs * 0.11, Palette.INK)
	draw_circle(finger, cs * 0.085, Palette.PAPER)
