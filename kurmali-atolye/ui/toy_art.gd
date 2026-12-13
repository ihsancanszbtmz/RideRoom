class_name ToyArt
extends RefCounted
## Kurmalı teneke oyuncakları vektör çizimle üretir (doku yok, bellek dostu, her çözünürlükte keskin).
## draw_toy(ci, merkez, boyut, seviye_verisi, zaman) bir CanvasItem'ın _draw() içinde çağrılır.

const INK := Color("#2B3A55")
const CREAM := Color("#FFF4E0")
const GOLD := Color("#F2B33D")
const RED := Color("#E8553D")
const PINK := Color("#F49AC1")
const WHITE := Color("#FFFFFF")
const OUTLINE := 0.022  # boyuta oranla kontur kalınlığı


static func draw_toy(ci: CanvasItem, c: Vector2, s: float, toy: Dictionary, t: float,
		key_speed: float = 1.0, alpha: float = 1.0, with_shadow: bool = true) -> void:
	var level: int = int(toy.get("level", 1))
	var col := Color(str(toy.get("color", "#cccccc")))
	var art := str(toy.get("art", "frog"))
	var ink := Color(INK, alpha)
	col.a = alpha
	var w := maxf(1.5, s * OUTLINE)

	if with_shadow:
		_ellipse(ci, c + Vector2(0, s * 0.36), s * 0.30, s * 0.065, Color(0, 0, 0, 0.13 * alpha))

	# Seviye 9+ için altın hale
	if level >= 9:
		var glow := Color(GOLD, 0.35 * alpha)
		ci.draw_arc(c, s * 0.42, 0, TAU, 48, glow, s * 0.05, true)

	# Kurma anahtarı (gövdenin arkasında, sağda) — dönüş hissi için kanatları daraltıp genişletiyoruz.
	var key_angle := t * 4.0 * key_speed
	_wind_key(ci, c + Vector2(s * 0.34, -s * 0.02), s, key_angle, ink, alpha)

	match art:
		"frog": _frog(ci, c, s, col, ink, w, t, alpha)
		"duck": _duck(ci, c, s, col, ink, w, t, alpha)
		"bear": _bear(ci, c, s, col, ink, w, t, alpha)
		"mouse": _mouse(ci, c, s, col, ink, w, t, alpha)
		"monkey": _monkey(ci, c, s, col, ink, w, t, alpha)
		"robot": _robot(ci, c, s, col, ink, w, t, alpha)
		"rabbit": _rabbit(ci, c, s, col, ink, w, t, alpha)
		"seal": _seal(ci, c, s, col, ink, w, t, alpha)
		"train": _train(ci, c, s, col, ink, w, t, alpha)
		"plane": _plane(ci, c, s, col, ink, w, t, alpha)
		"cat": _cat(ci, c, s, col, ink, w, t, alpha)
		"captain": _captain(ci, c, s, col, ink, w, t, alpha)
		_:
			_blob(ci, c, s * 0.3, s * 0.3, col, ink, w)
			_face(ci, c, s, ink, t, alpha)


# --- Yardımcılar -------------------------------------------------------------------

static func ellipse_points(c: Vector2, rx: float, ry: float, n: int = 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


static func rounded_rect_points(r: Rect2, radius: float, seg: int = 5) -> PackedVector2Array:
	var pts := PackedVector2Array()
	radius = minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var corners := [
		[r.position + Vector2(r.size.x - radius, radius), -PI / 2],
		[r.position + Vector2(r.size.x - radius, r.size.y - radius), 0.0],
		[r.position + Vector2(radius, r.size.y - radius), PI / 2],
		[r.position + Vector2(radius, radius), PI],
	]
	for corner in corners:
		for i in seg + 1:
			var a: float = corner[1] + (PI / 2) * i / seg
			pts.append(corner[0] + Vector2(cos(a), sin(a)) * radius)
	return pts


static func _ellipse(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	ci.draw_colored_polygon(ellipse_points(c, rx, ry), col)


static func _outlined(ci: CanvasItem, pts: PackedVector2Array, fill: Color, ink: Color, w: float) -> void:
	ci.draw_colored_polygon(pts, fill)
	var closed := pts.duplicate()
	closed.append(pts[0])
	ci.draw_polyline(closed, ink, w, true)


static func _blob(ci: CanvasItem, c: Vector2, rx: float, ry: float, fill: Color, ink: Color, w: float) -> void:
	_outlined(ci, ellipse_points(c, rx, ry, 36), fill, ink, w)
	# Teneke parlaklığı
	_ellipse(ci, c + Vector2(-rx * 0.38, -ry * 0.45), rx * 0.28, ry * 0.16, Color(1, 1, 1, 0.35 * fill.a))


static func _circle_o(ci: CanvasItem, c: Vector2, r: float, fill: Color, ink: Color, w: float) -> void:
	_outlined(ci, ellipse_points(c, r, r, 24), fill, ink, w)


static func _eyes(ci: CanvasItem, c: Vector2, spacing: float, r: float, ink: Color, t: float, alpha: float) -> void:
	var blink := fmod(t + c.x * 0.013, 4.2) < 0.12
	for sx in [-1.0, 1.0]:
		var e: Vector2 = c + Vector2(spacing * sx, 0)
		if blink:
			ci.draw_line(e - Vector2(r, 0), e + Vector2(r, 0), ink, maxf(1.5, r * 0.35), true)
		else:
			_ellipse(ci, e, r, r * 1.1, ink)
			ci.draw_circle(e + Vector2(-r * 0.3, -r * 0.35), r * 0.32, Color(1, 1, 1, alpha))


static func _cheeks(ci: CanvasItem, c: Vector2, spacing: float, r: float, alpha: float) -> void:
	for sx in [-1.0, 1.0]:
		_ellipse(ci, c + Vector2(spacing * sx, 0), r, r * 0.6, Color(PINK, 0.65 * alpha))


static func _smile(ci: CanvasItem, c: Vector2, r: float, ink: Color, w: float) -> void:
	ci.draw_arc(c, r, 0.25 * PI, 0.75 * PI, 12, ink, w * 0.8, true)


static func _face(ci: CanvasItem, c: Vector2, s: float, ink: Color, t: float, alpha: float) -> void:
	_eyes(ci, c + Vector2(0, -s * 0.04), s * 0.09, s * 0.035, ink, t, alpha)
	_cheeks(ci, c + Vector2(0, s * 0.05), s * 0.16, s * 0.035, alpha)
	_smile(ci, c + Vector2(0, s * 0.02), s * 0.05, ink, s * OUTLINE)


static func _wind_key(ci: CanvasItem, base: Vector2, s: float, angle: float, ink: Color, alpha: float) -> void:
	var w := maxf(1.5, s * OUTLINE)
	var shaft_end := base + Vector2(s * 0.12, 0)
	ci.draw_line(base, shaft_end, ink, s * 0.035, true)
	var gold := Color(GOLD, alpha)
	var squash := absf(cos(angle))  # dönüş illüzyonu
	var lobe_w := s * 0.065 * maxf(0.18, squash)
	for sy in [-1.0, 1.0]:
		var lc: Vector2 = shaft_end + Vector2(s * 0.02, sy * s * 0.075)
		_outlined(ci, ellipse_points(lc, lobe_w, s * 0.07, 18), gold, ink, w * 0.8)
	ci.draw_circle(shaft_end + Vector2(s * 0.02, 0), s * 0.025, ink)


# --- Oyuncaklar -------------------------------------------------------------------

static func _frog(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var hop := absf(sin(t * 3.0)) * s * 0.03
	c = c - Vector2(0, hop)
	for sx in [-1.0, 1.0]:
		_circle_o(ci, c + Vector2(sx * s * 0.15, -s * 0.22), s * 0.11, col, ink, w)
	_blob(ci, c, s * 0.32, s * 0.25, col, ink, w)
	_eyes(ci, c + Vector2(0, -s * 0.22), s * 0.15, s * 0.05, ink, t, a)
	_cheeks(ci, c + Vector2(0, s * 0.02), s * 0.2, s * 0.04, a)
	ci.draw_arc(c + Vector2(0, -s * 0.02), s * 0.12, 0.15 * PI, 0.85 * PI, 16, ink, w, true)


static func _duck(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var tilt := sin(t * 4.0) * 0.06
	var tuft := PackedVector2Array([c + Vector2(-s * 0.03, -s * 0.28), c + Vector2(s * 0.02, -s * 0.4), c + Vector2(s * 0.07, -s * 0.27)])
	_outlined(ci, tuft, col, ink, w)
	_blob(ci, c, s * 0.3, s * 0.29, col, ink, w)
	_eyes(ci, c + Vector2(0, -s * 0.08), s * 0.1, s * 0.035, ink, t, a)
	var beak := ellipse_points(c + Vector2(0, s * 0.06 + tilt * s), s * 0.11, s * 0.05, 20)
	_outlined(ci, beak, Color(RED.lightened(0.25), a), ink, w)
	_cheeks(ci, c + Vector2(0, s * 0.02), s * 0.19, s * 0.035, a)


static func _bear(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	for sx in [-1.0, 1.0]:
		_circle_o(ci, c + Vector2(sx * s * 0.21, -s * 0.22), s * 0.09, col, ink, w)
		_ellipse(ci, c + Vector2(sx * s * 0.21, -s * 0.22), s * 0.045, s * 0.045, Color(CREAM, a))
	_blob(ci, c, s * 0.3, s * 0.28, col, ink, w)
	_ellipse(ci, c + Vector2(0, s * 0.03), s * 0.12, s * 0.08, Color(CREAM, a))
	ci.draw_circle(c + Vector2(0, -s * 0.0), s * 0.03, ink)
	_eyes(ci, c + Vector2(0, -s * 0.1), s * 0.1, s * 0.032, ink, t, a)
	# Davul
	var drum := Rect2(c + Vector2(-s * 0.14, s * 0.14), Vector2(s * 0.28, s * 0.14))
	_outlined(ci, rounded_rect_points(drum, s * 0.03), Color(RED, a), ink, w)
	_outlined(ci, ellipse_points(c + Vector2(0, s * 0.14), s * 0.14, s * 0.035, 20), Color(CREAM, a), ink, w * 0.8)
	var stick := sin(t * 10.0) * s * 0.04
	ci.draw_line(c + Vector2(-s * 0.2, s * 0.02 + stick), c + Vector2(-s * 0.05, s * 0.13), ink, w, true)


static func _mouse(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	for sx in [-1.0, 1.0]:
		_circle_o(ci, c + Vector2(sx * s * 0.22, -s * 0.2), s * 0.14, col, ink, w)
		_ellipse(ci, c + Vector2(sx * s * 0.22, -s * 0.2), s * 0.08, s * 0.08, Color(PINK, a))
	_blob(ci, c + Vector2(0, s * 0.02), s * 0.27, s * 0.26, col, ink, w)
	_face(ci, c + Vector2(0, s * 0.02), s, ink, t, a)
	ci.draw_circle(c + Vector2(0, s * 0.06), s * 0.03, Color(PINK.darkened(0.1), a))
	for sx in [-1.0, 1.0]:
		ci.draw_line(c + Vector2(sx * s * 0.08, s * 0.07), c + Vector2(sx * s * 0.25, s * 0.04), ink, w * 0.5, true)
	# Zil
	var ring := sin(t * 12.0) * 0.4
	_circle_o(ci, c + Vector2(0, s * 0.26) + Vector2(ring * s * 0.02, 0), s * 0.045, Color(GOLD, a), ink, w * 0.8)


static func _monkey(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	# Bisiklet tekerleri
	for sx in [-1.0, 1.0]:
		var wc: Vector2 = c + Vector2(sx * s * 0.17, s * 0.3)
		ci.draw_arc(wc, s * 0.085, 0, TAU, 24, ink, w, true)
		var sp := t * 6.0
		ci.draw_line(wc + Vector2(cos(sp), sin(sp)) * s * 0.08, wc - Vector2(cos(sp), sin(sp)) * s * 0.08, ink, w * 0.5, true)
	for sx in [-1.0, 1.0]:
		_circle_o(ci, c + Vector2(sx * s * 0.29, -s * 0.03), s * 0.075, col, ink, w)
		_ellipse(ci, c + Vector2(sx * s * 0.29, -s * 0.03), s * 0.04, s * 0.04, Color(CREAM, a))
	_blob(ci, c - Vector2(0, s * 0.03), s * 0.27, s * 0.26, col, ink, w)
	_ellipse(ci, c + Vector2(0, s * 0.0), s * 0.18, s * 0.16, Color(CREAM, a))
	_face(ci, c + Vector2(0, s * 0.0), s, ink, t, a)


static func _robot(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var ant_top := c + Vector2(0, -s * 0.4)
	ci.draw_line(c + Vector2(0, -s * 0.25), ant_top, ink, w, true)
	var blink := 0.5 + 0.5 * sin(t * 5.0)
	_circle_o(ci, ant_top, s * 0.045, Color(RED.lerp(GOLD, blink), a), ink, w * 0.8)
	var body := Rect2(c + Vector2(-s * 0.27, -s * 0.26), Vector2(s * 0.54, s * 0.52))
	_outlined(ci, rounded_rect_points(body, s * 0.09), col, ink, w)
	_ellipse(ci, c + Vector2(-s * 0.13, -s * 0.17), s * 0.08, s * 0.03, Color(1, 1, 1, 0.35 * a))
	var screen := Rect2(c + Vector2(-s * 0.19, -s * 0.15), Vector2(s * 0.38, s * 0.18))
	_outlined(ci, rounded_rect_points(screen, s * 0.05), Color(CREAM, a), ink, w * 0.8)
	for sx in [-1.0, 1.0]:
		ci.draw_rect(Rect2(c + Vector2(sx * s * 0.08 - s * 0.03, -s * 0.1), Vector2(s * 0.06, s * 0.07)), ink)
	for i in 3:
		var y: float = s * (0.1 + i * 0.045)
		ci.draw_line(c + Vector2(-s * 0.12, y), c + Vector2(s * 0.12, y), ink, w * 0.6, true)
	for sx in [-1.0, 1.0]:
		ci.draw_circle(c + Vector2(sx * s * 0.21, s * 0.19), s * 0.02, ink)


static func _rabbit(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var flop := sin(t * 2.5) * 0.12
	for sx in [-1.0, 1.0]:
		var ec: Vector2 = c + Vector2(sx * s * 0.1, -s * 0.34)
		var pts := ellipse_points(Vector2.ZERO, s * 0.065, s * 0.17, 22)
		var rot := Transform2D(sx * (0.15 + flop), ec)
		_outlined(ci, rot * pts, col, ink, w)
		ci.draw_colored_polygon(rot * ellipse_points(Vector2.ZERO, s * 0.03, s * 0.12, 16), Color(PINK, a))
	_blob(ci, c, s * 0.28, s * 0.27, col, ink, w)
	_face(ci, c, s, ink, t, a)
	# Trompet
	var tr := PackedVector2Array([c + Vector2(s * 0.03, s * 0.1), c + Vector2(s * 0.24, s * 0.04), c + Vector2(s * 0.26, s * 0.2), c + Vector2(s * 0.03, s * 0.13)])
	_outlined(ci, tr, Color(GOLD, a), ink, w * 0.8)


static func _seal(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var bounce := absf(sin(t * 3.5)) * s * 0.06
	var ball_c := c + Vector2(0, -s * 0.36 - bounce)
	_circle_o(ci, ball_c, s * 0.08, Color(RED, a), ink, w)
	ci.draw_arc(ball_c, s * 0.05, PI * 1.1, PI * 1.6, 8, Color(1, 1, 1, a), w, true)
	for sx in [-1.0, 1.0]:
		var fl := ellipse_points(c + Vector2(sx * s * 0.27, s * 0.14), s * 0.1, s * 0.05, 16)
		_outlined(ci, fl, col.darkened(0.15), ink, w)
	_blob(ci, c + Vector2(0, s * 0.02), s * 0.25, s * 0.28, col, ink, w)
	_eyes(ci, c + Vector2(0, -s * 0.08), s * 0.09, s * 0.035, ink, t, a)
	_ellipse(ci, c + Vector2(0, s * 0.02), s * 0.08, s * 0.05, Color(CREAM, a))
	ci.draw_circle(c + Vector2(0, -s * 0.0), s * 0.025, ink)


static func _train(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	# Duman
	for i in 3:
		var ph := fmod(t * 0.8 + i / 3.0, 1.0)
		var pc := c + Vector2(-s * 0.17 - ph * s * 0.1, -s * 0.36 - ph * s * 0.18)
		ci.draw_circle(pc, s * (0.03 + ph * 0.05), Color(1, 1, 1, (1.0 - ph) * 0.8 * a))
	_outlined(ci, rounded_rect_points(Rect2(c + Vector2(-s * 0.22, -s * 0.33), Vector2(s * 0.1, s * 0.18)), s * 0.02), Color(INK.lightened(0.2), a), ink, w)
	_outlined(ci, rounded_rect_points(Rect2(c + Vector2(s * 0.03, -s * 0.32), Vector2(s * 0.24, s * 0.22)), s * 0.04), Color(INK.lightened(0.15), a), ink, w)
	_outlined(ci, rounded_rect_points(Rect2(c + Vector2(s * 0.08, -s * 0.27), Vector2(s * 0.13, s * 0.09)), s * 0.03), Color(CREAM, a), ink, w * 0.7)
	_outlined(ci, rounded_rect_points(Rect2(c + Vector2(-s * 0.32, -s * 0.12), Vector2(s * 0.62, s * 0.3)), s * 0.07), col, ink, w)
	_ellipse(ci, c + Vector2(-s * 0.15, -s * 0.06), s * 0.12, s * 0.03, Color(1, 1, 1, 0.35 * a))
	ci.draw_line(c + Vector2(-s * 0.3, s * 0.06), c + Vector2(s * 0.28, s * 0.06), Color(GOLD, a), w * 1.2, true)
	for i in 3:
		var wc := c + Vector2(-s * 0.2 + i * s * 0.2, s * 0.22)
		_circle_o(ci, wc, s * 0.075, Color(INK.lightened(0.3), a), ink, w)
		var sp := t * 5.0
		ci.draw_line(wc, wc + Vector2(cos(sp), sin(sp)) * s * 0.06, Color(GOLD, a), w * 0.8, true)


static func _plane(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var bob := sin(t * 2.0) * s * 0.03
	c = c + Vector2(0, bob)
	var wing := ellipse_points(c + Vector2(s * 0.02, s * 0.05), s * 0.34, s * 0.07, 24)
	_outlined(ci, wing, col.darkened(0.12), ink, w)
	var body := rounded_rect_points(Rect2(c + Vector2(-s * 0.3, -s * 0.12), Vector2(s * 0.56, s * 0.22)), s * 0.11)
	_outlined(ci, body, col, ink, w)
	var tail := PackedVector2Array([c + Vector2(s * 0.16, -s * 0.08), c + Vector2(s * 0.3, -s * 0.28), c + Vector2(s * 0.3, -s * 0.04)])
	_outlined(ci, tail, Color(RED, a), ink, w)
	_circle_o(ci, c + Vector2(-s * 0.05, -s * 0.03), s * 0.07, Color(CREAM, a), ink, w * 0.8)
	_eyes(ci, c + Vector2(-s * 0.05, -s * 0.03), s * 0.025, s * 0.015, ink, t, a)
	# Pervane
	var pc := c + Vector2(-s * 0.32, -s * 0.01)
	_circle_o(ci, pc, s * 0.035, Color(GOLD, a), ink, w * 0.7)
	var blade := s * 0.2 * absf(cos(t * 14.0))
	ci.draw_line(pc + Vector2(0, -blade), pc + Vector2(0, blade), ink, w * 1.4, true)


static func _cat(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	# Roket alevi
	var flick := 0.8 + 0.2 * sin(t * 18.0)
	var flame := PackedVector2Array([c + Vector2(-s * 0.12, s * 0.22), c + Vector2(0, s * (0.22 + 0.22 * flick)), c + Vector2(s * 0.12, s * 0.22)])
	ci.draw_colored_polygon(flame, Color(RED.lightened(0.1), a))
	var inner := PackedVector2Array([c + Vector2(-s * 0.06, s * 0.22), c + Vector2(0, s * (0.22 + 0.13 * flick)), c + Vector2(s * 0.06, s * 0.22)])
	ci.draw_colored_polygon(inner, Color(GOLD, a))
	for sx in [-1.0, 1.0]:
		var ear := PackedVector2Array([c + Vector2(sx * s * 0.08, -s * 0.24), c + Vector2(sx * s * 0.24, -s * 0.36), c + Vector2(sx * s * 0.26, -s * 0.12)])
		_outlined(ci, ear, col, ink, w)
	_blob(ci, c, s * 0.29, s * 0.27, col, ink, w)
	_face(ci, c, s, ink, t, a)
	for sx in [-1.0, 1.0]:
		for dy in [-1.0, 1.0]:
			ci.draw_line(c + Vector2(sx * s * 0.12, s * 0.05), c + Vector2(sx * s * 0.3, s * (0.05 + dy * 0.03)), ink, w * 0.45, true)


static func _captain(ci: CanvasItem, c: Vector2, s: float, col: Color, ink: Color, w: float, t: float, a: float) -> void:
	var ant := c + Vector2(s * 0.16, -s * 0.4)
	ci.draw_line(c + Vector2(s * 0.1, -s * 0.28), ant, ink, w, true)
	_circle_o(ci, ant, s * 0.035, Color(GOLD, a), ink, w * 0.7)
	_blob(ci, c, s * 0.31, s * 0.3, col, ink, w)
	_ellipse(ci, c + Vector2(0, -s * 0.03), s * 0.19, s * 0.17, Color(CREAM, a))
	_face(ci, c + Vector2(0, -s * 0.03), s, ink, t, a)
	# Kask camı
	ci.draw_colored_polygon(ellipse_points(c + Vector2(0, -s * 0.03), s * 0.23, s * 0.21, 28), Color(0.6, 0.85, 1.0, 0.25 * a))
	ci.draw_arc(c + Vector2(0, -s * 0.03), s * 0.23, PI * 1.1, PI * 1.45, 10, Color(1, 1, 1, 0.8 * a), w, true)
	# Altın yıldız rozet
	var star := PackedVector2Array()
	var sc := c + Vector2(0, s * 0.22)
	for i in 10:
		var r := s * (0.07 if i % 2 == 0 else 0.032)
		var ang := -PI / 2 + i * PI / 5 + sin(t) * 0.1
		star.append(sc + Vector2(cos(ang), sin(ang)) * r)
	_outlined(ci, star, Color(GOLD, a), ink, w * 0.7)
