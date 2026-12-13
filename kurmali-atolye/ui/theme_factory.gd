class_name ThemeFactory
extends RefCounted
## Oyunun tek UI teması: Fredoka (OFL) yazı tipi, "çıkartma" tarzı kalın konturlu butonlar.

const FONT_BOLD := "res://assets/fonts/fredoka-latin-700-normal.woff2"
const FONT_BOLD_EXT := "res://assets/fonts/fredoka-latin-ext-700-normal.woff2"
const FONT_SEMI := "res://assets/fonts/fredoka-latin-600-normal.woff2"
const FONT_SEMI_EXT := "res://assets/fonts/fredoka-latin-ext-600-normal.woff2"

static var _bold: Font
static var _semi: Font


static func bold() -> Font:
	if _bold == null:
		_bold = _with_fallback(FONT_BOLD, FONT_BOLD_EXT)
	return _bold


static func semi() -> Font:
	if _semi == null:
		_semi = _with_fallback(FONT_SEMI, FONT_SEMI_EXT)
	return _semi


static func _with_fallback(main_path: String, ext_path: String) -> Font:
	var main: FontFile = load(main_path)
	var ext: FontFile = load(ext_path)
	var f := FontVariation.new()
	f.base_font = main
	f.fallbacks = [ext]  # Türkçe ğ, ş, İ latin-ext alt kümesinde
	return f


static func button_box(bg: Color, radius: int = 30, shadow: int = 7) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(4)
	sb.border_color = Palette.INK
	sb.shadow_color = Palette.INK
	sb.shadow_size = 0
	sb.shadow_offset = Vector2(0, shadow)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 10
	sb.anti_aliasing = true
	return sb


static func panel_box(bg: Color = Palette.PAPER, radius: int = 28) -> StyleBoxFlat:
	var sb := button_box(bg, radius, 6)
	sb.content_margin_left = 22
	sb.content_margin_right = 22
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	return sb


## Bir butona renk teması uygular (normal / basılı / pasif).
static func style_button(b: Button, bg: Color) -> void:
	var normal := button_box(bg)
	var hover := button_box(bg.lightened(0.08))
	var pressed := button_box(bg.darkened(0.08), 30, 2)
	pressed.content_margin_top += 5
	var disabled := button_box(Palette.MUTED.lerp(bg, 0.25))
	disabled.border_color = Palette.INK.lightened(0.35)
	disabled.shadow_color = Palette.INK.lightened(0.35)
	b.add_theme_stylebox_override("normal", normal)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", pressed)
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = semi()
	t.default_font_size = 30
	t.set_color("font_color", "Label", Palette.INK)
	t.set_color("font_color", "Button", Palette.INK)
	t.set_color("font_hover_color", "Button", Palette.INK)
	t.set_color("font_pressed_color", "Button", Palette.INK)
	t.set_color("font_focus_color", "Button", Palette.INK)
	t.set_color("font_disabled_color", "Button", Palette.INK.lightened(0.35))
	t.set_font("font", "Button", bold())
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_stylebox("panel", "Panel", panel_box())
	return t


static func label(text: String, size: int = 30, color: Color = Palette.INK, use_bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if use_bold:
		l.add_theme_font_override("font", bold())
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l
