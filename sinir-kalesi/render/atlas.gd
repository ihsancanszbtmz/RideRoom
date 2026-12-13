class_name Atlas
extends RefCounted
## The single sprite atlas. Everything in the battle is drawn from this one
## texture so the renderer can batch it into very few draw calls.

const SCALE := 0.5      # atlas is baked at 2x display size

static var tex: Texture2D
static var spr := {}
static var meta := {}
static var _ui_cache := {}


static func ensure() -> void:
	if tex != null:
		return
	tex = load("res://assets/art/atlas.png")
	var f := FileAccess.open("res://assets/art/atlas.json", FileAccess.READ)
	var data: Dictionary = JSON.parse_string(f.get_as_text())
	for k in data["sprites"]:
		var a: Array = data["sprites"][k]
		spr[k] = PackedFloat32Array(a)
	meta = data.get("meta", {})


static func has(name: String) -> bool:
	return spr.has(name)


## Draws sprite `name` with its anchor at `pos`.
static func draw(ci: CanvasItem, name: String, pos: Vector2, flip := false, mod := Color.WHITE, scale := 1.0) -> void:
	var d: PackedFloat32Array = spr[name]
	var k := SCALE * scale
	var w := d[2] * k
	var h := d[3] * k
	var ax := d[4] * k
	var ay := d[5] * k
	var src := Rect2(d[0], d[1], d[2], d[3])
	if flip:
		# Godot draws a negative-width rect from pos.x to the RIGHT, so start one width earlier
		ci.draw_texture_rect_region(tex, Rect2(pos.x + ax - w, pos.y - ay, -w, h), src, mod)
	else:
		ci.draw_texture_rect_region(tex, Rect2(pos.x - ax, pos.y - ay, w, h), src, mod)


## Draws a sprite rotated around its anchor.
static func draw_rot(ci: CanvasItem, name: String, pos: Vector2, angle: float, mod := Color.WHITE, scale := 1.0,
		flip := false) -> void:
	ci.draw_set_transform(pos, angle, Vector2.ONE)
	draw(ci, name, Vector2.ZERO, flip, mod, scale)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Draws a sprite with separate x / y scale around its anchor (squash, rise).
static func draw_ex(ci: CanvasItem, name: String, pos: Vector2, flip: bool, mod: Color, sx: float, sy: float) -> void:
	var d: PackedFloat32Array = spr[name]
	var w := d[2] * SCALE * sx
	var h := d[3] * SCALE * sy
	var ax := d[4] * SCALE * sx
	var ay := d[5] * SCALE * sy
	var src := Rect2(d[0], d[1], d[2], d[3])
	if flip:
		# Godot draws a negative-width rect from pos.x to the RIGHT, so start one width earlier
		ci.draw_texture_rect_region(tex, Rect2(pos.x + ax - w, pos.y - ay, -w, h), src, mod)
	else:
		ci.draw_texture_rect_region(tex, Rect2(pos.x - ax, pos.y - ay, w, h), src, mod)


## Stretches the (horizontal) sprite between two points: beams, lightning.
static func draw_seg(ci: CanvasItem, name: String, a: Vector2, b: Vector2, width: float, mod: Color) -> void:
	var d: PackedFloat32Array = spr[name]
	var v := b - a
	ci.draw_set_transform(a, v.angle(), Vector2.ONE)
	ci.draw_texture_rect_region(tex, Rect2(0, -width / 2, v.length(), width), Rect2(d[0], d[1], d[2], d[3]), mod)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## A plain rectangle (health bars etc.) from the atlas' white patch.
static func rect(ci: CanvasItem, r: Rect2, col: Color) -> void:
	var d: PackedFloat32Array = spr["white"]
	ci.draw_texture_rect_region(tex, r, Rect2(d[0] + 2, d[1] + 2, d[2] - 4, d[3] - 4), col)


static func size_of(name: String) -> Vector2:
	var d: PackedFloat32Array = spr[name]
	return Vector2(d[2], d[3]) * SCALE


## AtlasTexture for UI widgets (icons, medallions).
static func ui(name: String) -> AtlasTexture:
	ensure()
	if _ui_cache.has(name):
		return _ui_cache[name]
	var d: PackedFloat32Array = spr[name]
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(d[0], d[1], d[2], d[3])
	_ui_cache[name] = at
	return at
