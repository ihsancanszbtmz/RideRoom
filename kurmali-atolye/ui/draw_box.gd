class_name DrawBox
extends Control
## Çizimi bir Callable'a devreden küçük kontrol (coin ikonu, oyuncak önizlemesi vb.).

var draw_fn: Callable
var animate := false
var time := 0.0


func _init(fn: Callable = Callable(), animated: bool = false, min_size: Vector2 = Vector2.ZERO) -> void:
	draw_fn = fn
	animate = animated
	custom_minimum_size = min_size
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	if animate and is_visible_in_tree():
		time += delta
		queue_redraw()


func _draw() -> void:
	if draw_fn.is_valid():
		draw_fn.call(self)


static func draw_coin(ci: CanvasItem, c: Vector2, r: float) -> void:
	ci.draw_circle(c + Vector2(0, r * 0.12), r, Palette.INK)
	ci.draw_circle(c, r, Palette.INK)
	ci.draw_circle(c, r * 0.84, Palette.MUSTARD)
	ci.draw_arc(c, r * 0.6, 0, TAU, 24, Palette.MUSTARD.darkened(0.2), r * 0.1, true)
	ci.draw_circle(c + Vector2(-r * 0.3, -r * 0.35), r * 0.15, Color(1, 1, 1, 0.7))
	# Yıldız amblemi
	var star := PackedVector2Array()
	for i in 10:
		var rr := r * (0.42 if i % 2 == 0 else 0.19)
		var ang := -PI / 2 + i * PI / 5
		star.append(c + Vector2(cos(ang), sin(ang)) * rr)
	ci.draw_colored_polygon(star, Palette.MUSTARD.darkened(0.28))
