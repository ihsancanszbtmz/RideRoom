class_name MedalButton
extends TextureButton
## Round bronze medallion button with an icon and an optional caption
## (price, cooldown) underneath.

signal tapped(btn: MedalButton)

var icon_rect: TextureRect
var caption: Label
var cooldown: TextureProgressBar
var key := ""
var usable := true
var _base_scale := 1.0


func setup(icon_name: String, sz := 76.0, caption_text := "", p_key := "") -> MedalButton:
	key = p_key
	texture_normal = Atlas.ui("medal")
	ignore_texture_size = true
	stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	custom_minimum_size = Vector2(sz, sz)
	size = Vector2(sz, sz)
	pivot_offset = Vector2(sz, sz) / 2
	icon_rect = TextureRect.new()
	icon_rect.texture = Atlas.ui(icon_name)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon_rect.position = Vector2(sz, sz) * 0.17
	icon_rect.size = Vector2(sz, sz) * 0.66
	add_child(icon_rect)
	cooldown = TextureProgressBar.new()
	cooldown.texture_progress = Atlas.ui("medal")
	cooldown.fill_mode = TextureProgressBar.FILL_COUNTER_CLOCKWISE
	cooldown.tint_progress = Color(0, 0, 0, 0.62)
	cooldown.nine_patch_stretch = true
	cooldown.position = Vector2.ZERO
	cooldown.size = Vector2(sz, sz)
	cooldown.max_value = 1.0
	cooldown.step = 0.001
	cooldown.value = 0.0
	cooldown.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(cooldown)
	caption = UiTheme.outlined(UiTheme.label(caption_text, 20, UiTheme.GOLD, UiTheme.bold_font()), 6)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.position = Vector2(-20, sz - 14)
	caption.size = Vector2(sz + 40, 24)
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption)
	pressed.connect(func(): tapped.emit(self))
	return self


func set_usable(ok: bool) -> void:
	usable = ok
	icon_rect.modulate = Color.WHITE if ok else Color(0.45, 0.42, 0.4)
	texture_normal = Atlas.ui("medal" if ok else "medal_dim")


func set_selected(on: bool) -> void:
	scale = Vector2.ONE * (1.14 if on else 1.0)
	self_modulate = Color(1.25, 1.15, 0.85) if on else Color.WHITE
