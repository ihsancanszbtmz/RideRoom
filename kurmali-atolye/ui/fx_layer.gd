class_name FxLayer
extends Control
## Hafif efektler: parçacık patlamaları, uçan yazılar, coin uçuşu. Doku kullanmaz.

const MAX_PARTICLES := 120

var _particles: Array[Dictionary] = []
var _texts: Array[Dictionary] = []
var coin_target := Vector2(80, 90)  # coinlerin uçtuğu nokta (HUD coin ikonu, global)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func to_local_pos(global_pos: Vector2) -> Vector2:
	return get_global_transform().affine_inverse() * global_pos


func burst(global_pos: Vector2, big: bool = false) -> void:
	var p := to_local_pos(global_pos)
	var n := 26 if big else 14
	var colors := [Palette.MUSTARD, Palette.MINT, Palette.RED, Palette.PINK, Palette.PAPER]
	for i in n:
		var ang := randf() * TAU
		var spd := randf_range(220, 520) * (1.3 if big else 1.0)
		_add_particle({"pos": p, "vel": Vector2(cos(ang), sin(ang)) * spd, "life": 0.0,
			"max": randf_range(0.45, 0.8), "size": randf_range(6, 13), "color": colors.pick_random(), "star": randf() < 0.4})


func puff(global_pos: Vector2) -> void:
	var p := to_local_pos(global_pos)
	for i in 10:
		var ang := randf() * TAU
		_add_particle({"pos": p, "vel": Vector2(cos(ang), sin(ang)) * randf_range(80, 200), "life": 0.0,
			"max": 0.5, "size": randf_range(10, 18), "color": Palette.PAPER, "star": false})


func coins_fly(global_pos: Vector2, count: int = 4) -> void:
	var p := to_local_pos(global_pos)
	for i in count:
		_add_particle({"pos": p + Vector2(randf_range(-20, 20), randf_range(-10, 10)),
			"vel": Vector2(randf_range(-120, 120), randf_range(-320, -160)), "life": 0.0,
			"max": 0.9 + i * 0.05, "size": 13, "color": Palette.MUSTARD, "coin": true})


func float_text(global_pos: Vector2, text: String, color: Color = Palette.INK, size: int = 34) -> void:
	_texts.append({"pos": to_local_pos(global_pos), "text": text, "life": 0.0, "max": 1.1, "color": color, "size": size})


func _add_particle(p: Dictionary) -> void:
	if _particles.size() < MAX_PARTICLES:
		_particles.append(p)


func _process(delta: float) -> void:
	var target := to_local_pos(coin_target)
	for p in _particles:
		p["life"] += delta
		if p.get("coin", false):
			var k := clampf((p["life"] - 0.25) / (p["max"] - 0.25), 0.0, 1.0)
			if k > 0.0:
				p["pos"] = p["pos"].lerp(target, k * k)
			else:
				p["pos"] += p["vel"] * delta
		else:
			p["pos"] += p["vel"] * delta
			p["vel"] *= 1.0 - minf(1.0, delta * 3.5)
			p["vel"].y += 400.0 * delta
	_particles = _particles.filter(func(p): return p["life"] < p["max"])
	for t in _texts:
		t["life"] += delta
		t["pos"].y -= 70.0 * delta
	_texts = _texts.filter(func(t): return t["life"] < t["max"])
	queue_redraw()


func _draw() -> void:
	for p in _particles:
		var a: float = 1.0 - p["life"] / p["max"]
		if p.get("coin", false):
			DrawBox.draw_coin(self, p["pos"], p["size"])
		elif p.get("star", false):
			_star(p["pos"], p["size"], Color(p["color"], a))
		else:
			draw_circle(p["pos"], p["size"] * (0.5 + a * 0.5), Color(p["color"], a))
	var font := ThemeFactory.bold()
	for t in _texts:
		var a: float = clampf(2.0 * (1.0 - t["life"] / t["max"]), 0.0, 1.0)
		var w := font.get_string_size(t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, t["size"]).x
		var pos: Vector2 = t["pos"] - Vector2(w * 0.5, 0)
		draw_string_outline(font, pos, t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, t["size"], 10, Color(Palette.PAPER, a))
		draw_string(font, pos, t["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, t["size"], Color(t["color"], a))


func _star(c: Vector2, r: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var rr := r if i % 2 == 0 else r * 0.45
		var ang := -PI / 2 + i * PI / 5
		pts.append(c + Vector2(cos(ang), sin(ang)) * rr)
	draw_colored_polygon(pts, col)
