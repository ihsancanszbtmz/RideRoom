extends Node
## Screen manager: title menu, campaign map, upgrades, settings and battles.

var screen: Node
var ui_root: CanvasLayer
var current_level := 1
var _bg: TextureRect


func _ready() -> void:
	Atlas.ensure()
	RenderingServer.set_default_clear_color(Color("#120e0a"))
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--capture") or a.begins_with("--fxshots") or a == "--selftest" or a == "--perf":
			var drv: Node = load("res://tools/dev_driver.gd").new()
			drv.name = "DevDriver"
			add_child(drv)
	show_menu()


func _clear() -> void:
	get_tree().paused = false
	if screen != null:
		screen.queue_free()
		screen = null
	if ui_root != null:
		ui_root.queue_free()
		ui_root = null


func _ui() -> Control:
	ui_root = CanvasLayer.new()
	add_child(ui_root)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.make_theme()
	ui_root.add_child(root)
	screen = ui_root
	_bg = TextureRect.new()
	_bg.texture = load("res://assets/art/map_02.jpg")
	_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.modulate = Color(0.55, 0.52, 0.5)
	root.add_child(_bg)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.05, 0.03, 0.02, 0.35)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	return root


func _center_box(root: Control, min_w := 0.0) -> VBoxContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(c)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.custom_minimum_size.x = min_w
	c.add_child(v)
	return v


func _button(parent: Control, text: String, cb: Callable, w := 380.0) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 68)
	b.pressed.connect(func():
		Sfx.play("click")
		cb.call())
	parent.add_child(b)
	return b


# ---------------------------------------------------------------- title

func show_menu() -> void:
	_clear()
	Sfx.music("music_menu")
	var root := _ui()
	var v := _center_box(root)
	var t := UiTheme.outlined(UiTheme.title("SINIR KALESİ", 92), 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UiTheme.outlined(UiTheme.label("Sınır boyu düşmez. Kuleni kur, kaleni koru.", 28, UiTheme.TEXT), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 24)
	v.add_child(gap)
	var bb := VBoxContainer.new()
	bb.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(bb)
	var play := _button(bb, "Sefere Başla", show_campaign)
	play.add_theme_font_size_override("font_size", 34)
	play.custom_minimum_size = Vector2(420, 80)
	_button(bb, "Kale Geliştirmeleri", show_upgrades, 420)
	_button(bb, "Ayarlar", show_settings, 420)
	for b in bb.get_children():
		(b as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fade_in(root)


func _fade_in(root: Control) -> void:
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, 0.35)


# ---------------------------------------------------------------- campaign

func show_campaign() -> void:
	_clear()
	Sfx.music("music_menu")
	var root := _ui()
	var top := HBoxContainer.new()
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 18
	top.offset_bottom = 90
	var back := MedalButton.new().setup("ic_back", 64.0)
	back.tapped.connect(func(_b):
		Sfx.play("click")
		show_menu())
	top.add_child(back)
	var title := UiTheme.outlined(UiTheme.title("SEFER", 52), 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	var st := HBoxContainer.new()
	var si := TextureRect.new()
	si.texture = Atlas.ui("ic_star")
	si.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	si.custom_minimum_size = Vector2(44, 44)
	st.add_child(si)
	st.add_child(UiTheme.outlined(UiTheme.label("%d / %d" % [Profile.total_stars(), GameData.LEVEL_COUNT * 3], 30,
			UiTheme.GOLD, UiTheme.bold_font()), 6))
	top.add_child(st)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(c)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	c.add_child(row)
	for n in range(1, GameData.LEVEL_COUNT + 1):
		row.add_child(_level_card(n))
	var bottom := HBoxContainer.new()
	bottom.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bottom.position = Vector2(-220, -96)
	root.add_child(bottom)
	_button(bottom, "Kale Geliştirmeleri  (%d★ boşta)" % Profile.free_stars(), show_upgrades, 440)
	_fade_in(root)


func _level_card(n: int) -> Control:
	var lv := GameData.level(n)
	var unlocked := Profile.level_unlocked(n)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(340, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var thumb := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = load("res://assets/art/map_%02d.jpg" % n)
	at.region = Rect2(500, 150, 1400, 780)
	thumb.texture = at
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.custom_minimum_size = Vector2(300, 168)
	if not unlocked:
		thumb.modulate = Color(0.35, 0.33, 0.32)
	v.add_child(thumb)
	var name := UiTheme.label("%d. %s" % [n, lv["name"]], 28, UiTheme.GOLD, UiTheme.bold_font())
	name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name)
	var waves := UiTheme.label("%d dalga" % (lv["waves"] as Array).size(), 20, UiTheme.MUTED)
	waves.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(waves)
	var stars := HBoxContainer.new()
	stars.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in 3:
		var s := TextureRect.new()
		s.texture = Atlas.ui("ic_star" if i < Profile.level_stars(n) else "ic_star_empty")
		s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		s.custom_minimum_size = Vector2(40, 40)
		stars.add_child(s)
	v.add_child(stars)
	if unlocked:
		var b := _button(v, "Savaş", func(): start_battle(n), 300)
		b.name = "Play%d" % n
	else:
		var l := UiTheme.label("Önceki savaşı kazan", 22, UiTheme.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.custom_minimum_size.y = 68
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(l)
	return p


# ---------------------------------------------------------------- upgrades

func show_upgrades() -> void:
	_clear()
	var root := _ui()
	var v := _center_box(root, 1040)
	v.add_theme_constant_override("separation", 8)
	var t := UiTheme.outlined(UiTheme.title("KALE GELİŞTİRMELERİ", 44), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var free := UiTheme.outlined(UiTheme.label("Boştaki yıldız: %d ★   ·   Kademeler sırayla açılır: 1★ → 2★ → 3★. Her bölümde geçerli." % Profile.free_stars(), 22,
			UiTheme.GOLD), 6)
	free.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(free)
	var ups: Dictionary = GameData.defs()["upgrades"]
	for line in ups:
		var u: Dictionary = ups[line]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.06, 0.92), UiTheme.BRONZE, 2, 6, 8))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		p.add_child(h)
		var ic := TextureRect.new()
		ic.texture = Atlas.ui(u.get("icon", "ic_star"))
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(52, 52)
		h.add_child(ic)
		var nm := UiTheme.label(u["name"], 24, UiTheme.GOLD, UiTheme.bold_font())
		nm.custom_minimum_size = Vector2(130, 0)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(nm)
		for tier in u["tiers"]:
			h.add_child(_tier_card(tier))
		v.add_child(p)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	_button(row, "Geri", show_campaign, 240)
	_button(row, "Sıfırla (yıldızları geri al)", func():
		Profile.reset_upgrades()
		show_upgrades(), 380)


func _tier_card(tier: Dictionary) -> Control:
	var id: String = tier["id"]
	var have: bool = Profile.owned.get(id, false)
	var b := Button.new()
	b.custom_minimum_size = Vector2(272, 66)
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 18)
	var stars := "★".repeat(int(tier["cost"]))
	if have:
		b.text = "✓ %s\n%s" % [tier["name"], tier["desc"]]
		b.disabled = true
		b.add_theme_color_override("font_disabled_color", Color("#9be07a"))
	else:
		b.text = "%s %s\n%s" % [stars, tier["name"], tier["desc"]]
		b.disabled = not Profile.can_buy_upgrade(id)
		b.pressed.connect(func():
			if Profile.buy_upgrade(id):
				Sfx.play("upgrade")
				show_upgrades())
	return b


# ---------------------------------------------------------------- settings

func show_settings() -> void:
	_clear()
	var root := _ui()
	var v := _center_box(root, 520)
	var t := UiTheme.outlined(UiTheme.title("AYARLAR", 54), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var mus := _button(v, "", func(): pass, 520)
	var snd := _button(v, "", func(): pass, 520)
	var upd := func():
		mus.text = "Müzik: " + ("Açık" if Profile.music_on else "Kapalı")
		snd.text = "Ses efektleri: " + ("Açık" if Profile.sfx_on else "Kapalı")
	upd.call()
	mus.pressed.connect(func():
		Profile.music_on = not Profile.music_on
		Profile.save()
		Sfx.refresh_music()
		upd.call())
	snd.pressed.connect(func():
		Profile.sfx_on = not Profile.sfx_on
		Profile.save()
		upd.call())
	if AdService.privacy_options_required():
		_button(v, "Reklam gizlilik seçenekleri", func(): AdService.show_privacy_options(), 520)
	_button(v, "Lisanslar ve emeği geçenler", show_credits, 520)
	_button(v, "Geri", show_menu, 520)


func show_credits() -> void:
	_clear()
	var root := _ui()
	var v := _center_box(root, 820)
	var t := UiTheme.outlined(UiTheme.title("EMEĞİ GEÇENLER", 46), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var p := PanelContainer.new()
	var l := UiTheme.label("Oyun, harita, karakter çizimleri, ses efektleri ve müzik bu proje için özgün olarak üretildi.\n\n"
			+ "Motor: Godot Engine (MIT lisansı) - godotengine.org\n"
			+ "Yazı tipleri: Cinzel ve Alegreya Sans (SIL Open Font License 1.1)\n"
			+ "Reklam eklentisi: Poing Studios Godot AdMob (MIT lisansı)", 22)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 760
	p.add_child(l)
	v.add_child(p)
	_button(v, "Geri", show_settings, 300)


# ---------------------------------------------------------------- battle

func start_battle(n: int) -> void:
	_clear()
	current_level = n
	var b := BattleScreen.new()
	b.name = "Battle"
	screen = b
	add_child(b)
	b.setup(n)
	b.exit_requested.connect(_on_battle_exit)


func _on_battle_exit(to: String) -> void:
	match to:
		"retry":
			start_battle(current_level)
		_:
			show_campaign()


func battle() -> BattleScreen:
	return screen as BattleScreen
