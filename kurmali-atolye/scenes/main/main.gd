extends Control
## Ana oyun ekranı. Yerleşimi kodla kurar (sahne dosyası sade kalır, birleştirme çatışması olmaz).
## Kurallar Game autoload'undadır; bu dosya yalnızca gösterir ve aksiyonları iletir.

const VERSION := "0.1.0-prototip"

var workbench: Workbench
var conveyor: Conveyor
var fx: FxLayer
var popup_layer: Control
var buy_button: Button
var turbo_button: Button

var _coins_label: Label
var _income_label: Label
var _coin_icon: DrawBox
var _price_label: Label
var _buy_title: Label
var _box_preview: DrawBox
var _turbo_title: Label
var _turbo_sub: Label
var _goal_title: Label
var _goal_name: Label
var _goal_preview: DrawBox
var _banner: PanelContainer
var _banner_preview: DrawBox
var _banner_name: Label
var _banner_sub: Label
var _offline_popup: Control
var _shown_coins := 0.0


func _ready() -> void:
	theme = ThemeFactory.make_theme()
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build()
	Game.merged.connect(_on_merged)
	Game.offline_ready.connect(_show_offline_popup)
	Game.reset_done.connect(_close_all_modals)
	conveyor.delivered.connect(_on_delivered)
	workbench.fx_request.connect(_on_fx_request)
	_shown_coins = Game.model.coins
	if not Game.pending_offline.is_empty():
		_show_offline_popup.call_deferred(Game.pending_offline)
	_maybe_attach_dev_driver()


# --- Yerleşim -----------------------------------------------------------------------

func _build() -> void:
	var bg := DrawBox.new(_draw_background)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 34)
	add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 16)
	margin.add_child(col)

	col.add_child(_build_hud())
	col.add_child(_build_goal_strip())

	workbench = Workbench.new()
	workbench.size_flags_vertical = Control.SIZE_EXPAND_FILL
	workbench.custom_minimum_size = Vector2(0, 470)
	col.add_child(workbench)

	conveyor = Conveyor.new()
	conveyor.custom_minimum_size = Vector2(0, 150)
	col.add_child(conveyor)

	col.add_child(_build_buttons())

	fx = FxLayer.new()
	add_child(fx)

	_build_banner()

	popup_layer = Control.new()
	popup_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(popup_layer)


func _build_hud() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)

	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(panel)
	var inner := HBoxContainer.new()
	inner.add_theme_constant_override("separation", 16)
	panel.add_child(inner)

	_coin_icon = DrawBox.new(func(ci: Control): DrawBox.draw_coin(ci, ci.size * 0.5, 30), false, Vector2(70, 70))
	_coin_icon.pivot_offset = Vector2(35, 35)
	inner.add_child(_coin_icon)

	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", -6)
	inner.add_child(texts)
	_coins_label = ThemeFactory.label("0", 52, Palette.INK, true)
	texts.add_child(_coins_label)
	_income_label = ThemeFactory.label("+0 / sn", 26, Palette.INK.lightened(0.25))
	texts.add_child(_income_label)

	var settings := Button.new()
	settings.text = "≡"
	settings.custom_minimum_size = Vector2(96, 96)
	settings.add_theme_font_size_override("font_size", 46)
	ThemeFactory.style_button(settings, Palette.PAPER)
	settings.pressed.connect(_show_settings)
	row.add_child(settings)
	return row


func _build_goal_strip() -> Control:
	var panel := PanelContainer.new()
	var sb := ThemeFactory.panel_box(Palette.PAPER, 24)
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	panel.add_child(row)
	_goal_preview = DrawBox.new(_draw_goal_preview, true, Vector2(76, 76))
	row.add_child(_goal_preview)
	var texts := VBoxContainer.new()
	texts.alignment = BoxContainer.ALIGNMENT_CENTER
	texts.add_theme_constant_override("separation", -4)
	row.add_child(texts)
	_goal_title = ThemeFactory.label("Sıradaki oyuncak", 22, Palette.INK.lightened(0.3))
	texts.add_child(_goal_title)
	_goal_name = ThemeFactory.label("", 32, Palette.INK, true)
	texts.add_child(_goal_name)
	return panel


func _build_buttons() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	row.custom_minimum_size = Vector2(0, 150)

	turbo_button = Button.new()
	turbo_button.custom_minimum_size = Vector2(250, 150)
	ThemeFactory.style_button(turbo_button, Palette.MINT)
	turbo_button.pressed.connect(_on_turbo_pressed)
	row.add_child(turbo_button)
	var tv := _button_content(turbo_button)
	_turbo_title = ThemeFactory.label("TURBO ×2", 36, Palette.INK, true)
	_turbo_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_turbo_title)
	_turbo_sub = ThemeFactory.label("", 22, Palette.INK)
	_turbo_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tv.add_child(_turbo_sub)

	buy_button = Button.new()
	buy_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_button(buy_button, Palette.MUSTARD)
	buy_button.pressed.connect(_on_buy_pressed)
	row.add_child(buy_button)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	buy_button.add_child(center)
	var bh := HBoxContainer.new()
	bh.add_theme_constant_override("separation", 10)
	bh.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(bh)
	_box_preview = DrawBox.new(_draw_box_preview, true, Vector2(96, 96))
	bh.add_child(_box_preview)
	var bv := VBoxContainer.new()
	bv.alignment = BoxContainer.ALIGNMENT_CENTER
	bv.add_theme_constant_override("separation", -4)
	bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bh.add_child(bv)
	_buy_title = ThemeFactory.label("KUTU AL", 40, Palette.INK, true)
	bv.add_child(_buy_title)
	var price_row := HBoxContainer.new()
	price_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	price_row.add_theme_constant_override("separation", 6)
	bv.add_child(price_row)
	price_row.add_child(DrawBox.new(func(ci: Control): DrawBox.draw_coin(ci, ci.size * 0.5, 14), false, Vector2(32, 36)))
	_price_label = ThemeFactory.label("15", 32, Palette.INK, true)
	price_row.add_child(_price_label)
	return row


func _button_content(b: Button) -> VBoxContainer:
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(center)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(v)
	return v


func _build_banner() -> void:
	_banner = PanelContainer.new()
	_banner.add_theme_stylebox_override("panel", ThemeFactory.panel_box(Palette.PAPER, 30))
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.position = Vector2(40, -260)
	_banner.custom_minimum_size = Vector2(640, 0)
	add_child(_banner)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	_banner.add_child(row)
	_banner_preview = DrawBox.new(Callable(), true, Vector2(130, 130))
	row.add_child(_banner_preview)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", -2)
	row.add_child(v)
	v.add_child(ThemeFactory.label("YENİ OYUNCAK!", 26, Palette.RED, true))
	_banner_name = ThemeFactory.label("", 40, Palette.INK, true)
	v.add_child(_banner_name)
	_banner_sub = ThemeFactory.label("", 24, Palette.INK.lightened(0.25))
	v.add_child(_banner_sub)


# --- Her kare güncelleme ------------------------------------------------------------

func _process(delta: float) -> void:
	var m := Game.model
	fx.coin_target = _coin_icon.get_global_rect().get_center()
	_shown_coins = lerpf(_shown_coins, m.coins, minf(1.0, delta * 10.0))
	if absf(_shown_coins - m.coins) < 1.0:
		_shown_coins = m.coins
	_coins_label.text = NumberFormat.short(_shown_coins)
	var turbo_txt := "   TURBO ×2" if m.turbo_seconds > 0.0 else ""
	_income_label.text = "+%s / sn%s" % [NumberFormat.short(m.income_per_sec()), turbo_txt]

	var full := m.grid.first_empty() < 0
	buy_button.disabled = not m.can_buy_box()
	_buy_title.text = "TEZGÂH DOLU" if full else "KUTU AL"
	_price_label.text = "Birleştir!" if full else NumberFormat.short(m.box_price())

	_update_turbo_button()
	_update_goal()


func _update_turbo_button() -> void:
	var m := Game.model
	turbo_button.disabled = not Game.turbo_available()
	_turbo_title.text = "TURBO ×2" if m.turbo_seconds <= 0.0 else "×2  " + NumberFormat.clock(m.turbo_seconds)
	var add_min := int(Game.balance.num("turbo_seconds_per_ad", 300.0) / 60.0)
	if not m.turbo_room():
		_turbo_sub.text = "Depo dolu"
	elif m.free_turbo_available:
		_turbo_sub.text = "HEDİYE • %d dk" % add_min
	elif m.ads_left("turbo", AdService.today()) <= 0:
		_turbo_sub.text = "Yarın tekrar"
	elif not AdService.is_loaded():
		_turbo_sub.text = "Reklam yükleniyor"
	else:
		_turbo_sub.text = "Reklam • +%d dk" % add_min


func _update_goal() -> void:
	var m := Game.model
	if m.merges_done == 0:
		_goal_title.text = "Nasıl oynanır?"
		_goal_name.text = "Aynı iki oyuncağı birleştir!"
	elif m.highest_level >= Game.balance.max_level:
		_goal_title.text = "Teneke Atölye tamamlandı!"
		_goal_name.text = "Yeni atölyeler yakında"
	else:
		var next := Game.balance.toy(m.highest_level + 1)
		_goal_title.text = "Sıradaki oyuncak  •  Seviye %d" % (m.highest_level + 1)
		_goal_name.text = str(next["name"])


# --- Çizim yardımcıları --------------------------------------------------------------

func _draw_background(ci: Control) -> void:
	ci.draw_rect(Rect2(Vector2.ZERO, ci.size), Palette.CREAM)
	var dot := Color(Palette.WOOD, 0.12)
	var step := 46.0
	var y := 0.0
	var row := 0
	while y < ci.size.y:
		var x := (step * 0.5) if row % 2 == 1 else 0.0
		while x < ci.size.x:
			ci.draw_circle(Vector2(x, y), 4.0, dot)
			x += step
		y += step
		row += 1


func _draw_goal_preview(ci: DrawBox) -> void:
	var m := Game.model
	var lvl := mini(m.highest_level + 1, Game.balance.max_level)
	if m.merges_done == 0:
		lvl = 2
	var c := ci.size * 0.5
	ci.draw_circle(c, ci.size.x * 0.46, Color(Palette.INK, 0.08))
	ToyArt.draw_toy(ci, c, ci.size.x * 0.95, Game.balance.toy(lvl), ci.time, 1.0, 0.4, false)
	var font := ThemeFactory.bold()
	ci.draw_string_outline(font, c + Vector2(-10, 14), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 8, Palette.PAPER)
	ci.draw_string(font, c + Vector2(-10, 14), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Palette.INK)


func _draw_box_preview(ci: DrawBox) -> void:
	var lvl := Game.model.box_level()
	ToyArt.draw_toy(ci, ci.size * 0.5, ci.size.x * 0.95, Game.balance.toy(lvl), ci.time, 1.0, 1.0, false)


# --- Aksiyonlar ------------------------------------------------------------------

func _on_buy_pressed() -> void:
	if Game.buy_box() < 0:
		return
	_pop(_box_preview)


func _on_turbo_pressed() -> void:
	var was_free := Game.model.free_turbo_available
	Game.request_turbo()
	if was_free:
		fx.float_text(turbo_button.get_global_rect().get_center() + Vector2(0, -90), "Hediye turbo!", Palette.INK, 36)
		fx.burst(turbo_button.get_global_rect().get_center(), true)


func _on_merged(slot: int, level: int, new_toy: bool) -> void:
	if new_toy:
		_show_banner(level)


func _on_delivered(global_pos: Vector2, amount: float) -> void:
	fx.coins_fly(global_pos, 3)
	fx.float_text(global_pos + Vector2(0, -20), "+" + NumberFormat.short(amount), Palette.INK, 30)
	_pop(_coin_icon, 1.18)


func _on_fx_request(kind: String, pos: Vector2, data: Dictionary) -> void:
	fx.coin_target = _coin_icon.get_global_rect().get_center()
	match kind:
		"burst":
			fx.burst(pos, data.get("big", false))
			fx.float_text(pos + Vector2(0, -60), "Seviye %d!" % data.get("level", 0), Palette.INK, 34)
		"puff":
			fx.puff(pos)
		"wind":
			fx.float_text(pos + Vector2(0, -50), "Kuruldu! +%%%d" % int(Game.balance.num("wind_bonus", 0.5) * 100), Palette.INK, 28)
		"text":
			fx.float_text(pos, data.get("text", ""), Palette.RED, 30)


func _pop(node: Control, amount: float = 1.15) -> void:
	node.pivot_offset = node.size * 0.5
	var tw := create_tween()
	tw.tween_property(node, "scale", Vector2.ONE * amount, 0.07)
	tw.tween_property(node, "scale", Vector2.ONE, 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- Afiş ve açılır pencereler ------------------------------------------------------

func _show_banner(level: int) -> void:
	var toy := Game.balance.toy(level)
	_banner_preview.draw_fn = func(ci: DrawBox):
		ToyArt.draw_toy(ci, ci.size * 0.5, ci.size.x * 0.95, toy, ci.time, 2.0)
	_banner_name.text = str(toy["name"])
	_banner_sub.text = "Gelir: %s / sn" % NumberFormat.short(Game.balance.income(level))
	var tw := create_tween()
	tw.tween_property(_banner, "position:y", 40.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.2)
	tw.tween_property(_banner, "position:y", -260.0, 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func _modal(width: float = 600) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(Palette.INK, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(width, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 18)
	panel.add_child(v)
	panel.pivot_offset = Vector2(width * 0.5, 200)
	panel.scale = Vector2(0.85, 0.85)
	create_tween().tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return v


func _close_all_modals() -> void:
	for child in popup_layer.get_children():
		child.queue_free()
	_offline_popup = null


func _close_modal(node: Control) -> void:
	var dim := node
	while dim.get_parent() != popup_layer:
		dim = dim.get_parent()
	dim.queue_free()


func _modal_button(text: String, color: Color, sub: String = "") -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 104 if sub == "" else 120)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ThemeFactory.style_button(b, color)
	if sub == "":
		b.text = text
		b.add_theme_font_size_override("font_size", 34)
	else:
		var v := _button_content(b)
		var t := ThemeFactory.label(text, 34, Palette.INK, true)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		var s := ThemeFactory.label(sub, 22)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	return b


func _show_offline_popup(info: Dictionary) -> void:
	if _offline_popup and is_instance_valid(_offline_popup):
		return
	var v := _modal()
	_offline_popup = v
	var title := ThemeFactory.label("Sen yokken atölye çalıştı!", 36, Palette.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var dur := ThemeFactory.label("%s boyunca%s" % [NumberFormat.duration(info["seconds"]),
		"  (depo doldu)" if info.get("capped", false) else ""], 26, Palette.INK.lightened(0.25))
	dur.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(dur)
	var amount_row := HBoxContainer.new()
	amount_row.alignment = BoxContainer.ALIGNMENT_CENTER
	amount_row.add_theme_constant_override("separation", 12)
	v.add_child(amount_row)
	amount_row.add_child(DrawBox.new(func(ci: Control): DrawBox.draw_coin(ci, ci.size * 0.5, 32), false, Vector2(80, 80)))
	amount_row.add_child(ThemeFactory.label("+" + NumberFormat.short(info["coins"]), 64, Palette.INK, true))
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 16)
	v.add_child(buttons)
	var take := _modal_button("Topla", Palette.PAPER)
	buttons.add_child(take)
	take.pressed.connect(func():
		Game.claim_offline(false)
		_close_modal(v)
		fx.coins_fly(get_viewport_rect().size * 0.5, 8))
	if AdService.can_show("offline_double"):
		var dbl := _modal_button("2× Topla", Palette.MUSTARD, "Reklam izle")
		buttons.add_child(dbl)
		dbl.pressed.connect(func():
			_close_modal(v)
			Game.claim_offline(true)
			await AdService.ad_closed
			if Game.pending_offline.is_empty():
				fx.coins_fly(get_viewport_rect().size * 0.5, 12)
			else:  # reklam yarıda kaldı: ödül kaybolmasın, pencereyi geri aç
				_show_offline_popup(Game.pending_offline))


func _show_settings() -> void:
	var v := _modal(620)
	var title := ThemeFactory.label("Ayarlar (prototip)", 38, Palette.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var m := Game.model
	var info := ThemeFactory.label("Sürüm %s\nReklam: %s\nToplam kazanç: %s\nBirleştirme: %d" % [
		VERSION, AdService.backend, NumberFormat.short(m.total_earned), m.merges_done], 24, Palette.INK.lightened(0.2))
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	var off := _modal_button("Offline'ı test et (2 saat)", Palette.MINT)
	v.add_child(off)
	off.pressed.connect(func():
		_close_modal(v)
		Game.debug_simulate_offline(7200.0))
	var reset := _modal_button("Kaydı sıfırla", Palette.RED.lightened(0.2))
	v.add_child(reset)
	reset.pressed.connect(func():
		_close_modal(v)
		Game.debug_reset()
		_shown_coins = 0.0)
	if AdService.privacy_options_required():
		var privacy := _modal_button("Gizlilik / reklam izinleri", Palette.PAPER)
		v.add_child(privacy)
		privacy.pressed.connect(func():
			_close_modal(v)
			AdService.show_privacy_options())
	var licenses := _modal_button("Lisanslar", Palette.PAPER)
	v.add_child(licenses)
	licenses.pressed.connect(func():
		_close_modal(v)
		_show_licenses())
	var close := _modal_button("Kapat", Palette.PAPER)
	v.add_child(close)
	close.pressed.connect(func(): _close_modal(v))


func _show_licenses() -> void:
	var v := _modal(660)
	var title := ThemeFactory.label("Lisanslar", 36, Palette.INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 700)
	v.add_child(scroll)
	var text := Label.new()
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size = Vector2(600, 0)
	text.add_theme_font_size_override("font_size", 18)
	text.text = "Fredoka yazı tipi — SIL Open Font License 1.1\n" \
		+ "Godot AdMob Plugin — Poing Studios, MIT\n\n" \
		+ "Godot Engine — MIT\n" + Engine.get_license_text()
	scroll.add_child(text)
	var close := _modal_button("Kapat", Palette.PAPER)
	v.add_child(close)
	close.pressed.connect(func(): _close_modal(v))


# --- Geliştirici sürücüsü (ekran görüntüsü / otomatik test) -------------------------

func _maybe_attach_dev_driver() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--capture") or arg == "--selftest" or arg == "--perf":
			var driver: Node = load("res://tools/dev_driver.gd").new()
			add_child(driver)
			return
