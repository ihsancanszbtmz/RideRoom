class_name UiTheme
extends RefCounted
## One serious, dark UI theme: Cinzel titles, Alegreya Sans text,
## dark leather panels with bronze borders.

const INK := Color("#14100c")
const PANEL := Color("#1d1813")
const PANEL2 := Color("#2a2219")
const BRONZE := Color("#8d7442")
const BRONZE_HI := Color("#c3a35e")
const TEXT := Color("#e9dcc0")
const MUTED := Color("#9c8f78")
const GOLD := Color("#e0bb57")
const RED := Color("#a3352b")
const GREEN := Color("#7fa35a")

static var _title: Font
static var _bold: Font
static var _body: Font


static func title_font() -> Font:
	if _title == null:
		_title = _with_ext("res://assets/fonts/cinzel-latin-900-normal.woff2", "res://assets/fonts/cinzel-latin-ext-900-normal.woff2")
	return _title


static func bold_font() -> Font:
	if _bold == null:
		_bold = _with_ext("res://assets/fonts/alegreya-sans-latin-800-normal.woff2", "res://assets/fonts/alegreya-sans-latin-ext-800-normal.woff2")
	return _bold


static func body_font() -> Font:
	if _body == null:
		_body = _with_ext("res://assets/fonts/alegreya-sans-latin-500-normal.woff2", "res://assets/fonts/alegreya-sans-latin-ext-500-normal.woff2")
	return _body


static func _with_ext(main_path: String, ext_path: String) -> Font:
	var f := FontVariation.new()
	f.base_font = load(main_path)
	# Turkish ğ ş ı İ live in latin-ext; ★ → ✓ ▲ ▼ ⅓ and the like come from a
	# small DejaVu subset, so they look the same on the web (where the browser
	# lends no system fonts) as on a phone.
	var sym := "res://assets/fonts/dejavu-symbols-bold.ttf" if main_path.contains("800") or main_path.contains("900") \
			else "res://assets/fonts/dejavu-symbols.ttf"
	f.fallbacks = [load(ext_path), load(sym)]
	return f


static func box(bg := PANEL, border := BRONZE, bw := 2, radius := 6, margin := 14) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(bw)
	sb.set_corner_radius_all(radius)
	sb.set_content_margin_all(margin)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 6
	sb.anti_aliasing = true
	return sb


static func make_theme() -> Theme:
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 26
	t.set_color("font_color", "Label", TEXT)
	t.set_constant("outline_size", "Label", 0)
	var normal := box(Color("#5a3920"), GOLD, 3, 8, 12)
	normal.content_margin_left = 22
	normal.content_margin_right = 22
	var hover := box(Color("#6b4527"), Color("#f3d47a"), 3, 8, 12)
	hover.content_margin_left = 22
	hover.content_margin_right = 22
	var pressed := box(Color("#432916"), GOLD, 3, 8, 12)
	pressed.content_margin_left = 22
	pressed.content_margin_right = 22
	pressed.content_margin_top = 14
	pressed.content_margin_bottom = 10
	var disabled := box(Color("#2e241c"), Color("#5e5244"), 3, 8, 12)
	disabled.content_margin_left = 22
	disabled.content_margin_right = 22
	t.set_stylebox("normal", "Button", normal)
	t.set_stylebox("hover", "Button", hover)
	t.set_stylebox("pressed", "Button", pressed)
	t.set_stylebox("hover_pressed", "Button", pressed)
	t.set_stylebox("disabled", "Button", disabled)
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_font("font", "Button", bold_font())
	t.set_font_size("font_size", "Button", 28)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color("#6d6457"))
	t.set_stylebox("panel", "PanelContainer", box(Color(0.17, 0.11, 0.07, 0.95), GOLD, 3, 10, 20))
	t.set_stylebox("panel", "Panel", box(Color(0.17, 0.11, 0.07, 0.95), GOLD, 3, 10, 20))
	t.set_constant("separation", "VBoxContainer", 12)
	t.set_constant("separation", "HBoxContainer", 12)
	return t


static func label(text: String, size := 26, color := TEXT, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font != null:
		l.add_theme_font_override("font", font)
	return l


static func title(text: String, size := 48, color := GOLD) -> Label:
	var l := label(text, size, color, title_font())
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", 3)
	return l


static func outlined(l: Label, size := 6) -> Label:
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.04, 0.03, 0.95))
	l.add_theme_constant_override("outline_size", size)
	return l


## **kalın** işaretli metni BBCode'a çevirir: kalın ve altın renkli.
static func md(text: String, accent := GOLD) -> String:
	var out := ""
	var parts := text.split("**")
	for i in parts.size():
		var seg := parts[i].replace("[", "[lb]")
		out += ("[b][color=#%s]%s[/color][/b]" % [accent.to_html(false), seg]) if i % 2 == 1 else seg
	return out


## Kalın kısımları vurgulu, satır kaydıran zengin metin.
static func rich(text: String, size := 22, width := 520.0, color := TEXT) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.custom_minimum_size.x = width
	r.add_theme_font_override("normal_font", body_font())
	r.add_theme_font_override("bold_font", bold_font())
	for k in ["normal_font_size", "bold_font_size"]:
		r.add_theme_font_size_override(k, size)
	r.add_theme_color_override("default_color", color)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.text = md(text)
	return r


## Turkish upper case: i -> İ and ı -> I (String.to_upper would give "ŞIFACI ELIF").
static func upper(text: String) -> String:
	return text.replace("i", "İ").replace("ı", "I").to_upper()
