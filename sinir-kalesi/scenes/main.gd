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

const REGIONS := [["I. Çayır Sınırı", [1, 2, 3]], ["II. Değirmen Nehri", [4, 5, 6]],
		["III. Kara Bataklık", [7, 8, 9]], ["IV. Kuzey Sınırı", [10, 11, 12]]]


func show_campaign() -> void:
	_clear()
	Sfx.music("music_menu")
	var root := _ui()
	var top := HBoxContainer.new()
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 14
	top.offset_bottom = 82
	var back := MedalButton.new().setup("ic_back", 64.0)
	back.tapped.connect(func(_b):
		Sfx.play("click")
		show_menu())
	top.add_child(back)
	var title := UiTheme.outlined(UiTheme.title("SEFER", 48), 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	var st := HBoxContainer.new()
	var si := TextureRect.new()
	si.texture = Atlas.ui("ic_star")
	si.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	si.custom_minimum_size = Vector2(44, 44)
	st.add_child(si)
	st.add_child(UiTheme.outlined(UiTheme.label("%d / %d" % [Profile.total_stars(), GameData.LEVEL_COUNT * 4], 30,
			UiTheme.GOLD, UiTheme.bold_font()), 6))
	top.add_child(st)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 10)
	cols.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cols.offset_left = 14
	cols.offset_right = -14
	cols.offset_top = 90
	cols.offset_bottom = -92
	root.add_child(cols)
	for reg in REGIONS:
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.86), UiTheme.BRONZE, 2, 8, 8))
		cols.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 6)
		p.add_child(v)
		var rt := UiTheme.label(reg[0], 24, UiTheme.GOLD, UiTheme.bold_font())
		rt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(rt)
		for n in reg[1]:
			v.add_child(_level_row(n))
	var bottom := HBoxContainer.new()
	bottom.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom.add_theme_constant_override("separation", 16)
	bottom.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom.offset_top = -84
	bottom.offset_bottom = -12
	root.add_child(bottom)
	_button(bottom, "Kale Geliştirmeleri  (%d★ boşta)" % Profile.free_stars(), show_upgrades, 420)
	var tmp := Battle.new(GameData.defs(), GameData.level(1), {}, 1, {"hero_xp": Profile.hero_xp})
	_button(bottom, "Komutan Alp  ·  %d. seviye" % tmp.hero_level, show_hero, 360)
	var diff: Dictionary = GameData.defs()["rules"]["difficulty"]
	_button(bottom, "Zorluk: %s" % diff[Profile.difficulty]["name"], func():
		var order := ["easy", "normal", "hard"]
		Profile.difficulty = order[(order.find(Profile.difficulty) + 1) % 3]
		Profile.save()
		show_campaign(), 260)
	_fade_in(root)


func _level_row(n: int) -> Control:
	var lv := GameData.level(n)
	var unlocked := Profile.level_unlocked(n)
	var b := Button.new()
	b.name = "Level%d" % n
	b.custom_minimum_size = Vector2(0, 150)
	b.size_flags_vertical = Control.SIZE_EXPAND_FILL
	b.disabled = not unlocked
	b.pressed.connect(func():
		Sfx.play("click")
		show_level(n))
	var h := HBoxContainer.new()
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.offset_right = -8
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(h)
	var thumb := TextureRect.new()
	var at := AtlasTexture.new()
	at.atlas = load("res://assets/art/map_%02d.jpg" % n)
	at.region = Rect2(560, 180, 1280, 720)
	thumb.texture = at
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(118, 0)
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not unlocked:
		thumb.modulate = Color(0.3, 0.28, 0.27)
	h.add_child(thumb)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var name := UiTheme.label("%d. %s" % [n, lv["name"]], 20, UiTheme.GOLD if unlocked else UiTheme.MUTED, UiTheme.bold_font())
	name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(name)
	var stars := HBoxContainer.new()
	stars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for i in 3:
		stars.add_child(_star_icon(i < Profile.level_stars(n), 28))
	if Profile.heroic_won(n):
		var hs := _star_icon(true, 28)
		hs.modulate = Color(1.0, 0.55, 0.5)
		stars.add_child(hs)
	v.add_child(stars)
	var sub := UiTheme.label("%d dalga" % (lv["waves"] as Array).size() if unlocked else "Kilitli", 16, UiTheme.MUTED)
	sub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(sub)
	return b


func _star_icon(full: bool, sz: float) -> TextureRect:
	var s := TextureRect.new()
	s.texture = Atlas.ui("ic_star" if full else "ic_star_empty")
	s.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	s.custom_minimum_size = Vector2(sz, sz)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


## Level card: map, enemies you will meet, campaign or heroic battle.
func show_level(n: int) -> void:
	_clear()
	var root := _ui()
	var lv := GameData.level(n)
	var v := _center_box(root, 900)
	v.add_theme_constant_override("separation", 10)
	var t := UiTheme.outlined(UiTheme.title("%d. %s" % [n, lv["name"]], 46), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 16)
	v.add_child(h)
	var thumb := TextureRect.new()
	thumb.texture = load("res://assets/art/map_%02d.jpg" % n)
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	thumb.custom_minimum_size = Vector2(480, 216)
	h.add_child(thumb)
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(info)
	var defs: Dictionary = GameData.defs()
	var kinds := []
	for w in lv["waves"]:
		for g in w["groups"]:
			if not kinds.has(g["e"]):
				kinds.append(g["e"])
	var names := []
	for k in kinds:
		names.append(String(defs["enemies"][k]["name"]) + (" (BOSS)" if defs["enemies"][k].get("boss", false) else ""))
	var l := UiTheme.label("Düşmanlar: " + ", ".join(names), 20)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 380
	info.add_child(l)
	var l2 := UiTheme.label("%d dalga  ·  başlangıç %d altın  ·  20 can" % [(lv["waves"] as Array).size(), lv["start_gold"]], 20, UiTheme.MUTED)
	info.add_child(l2)
	var diff: Dictionary = defs["rules"]["difficulty"]
	var l3 := UiTheme.label("Zorluk: %s (düşman canı ×%.2f)" % [diff[Profile.difficulty]["name"], diff[Profile.difficulty]["hp"]], 20, UiTheme.MUTED)
	info.add_child(l3)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	var play := _button(row, "Savaş", func(): start_battle(n), 300)
	play.name = "Play%d" % n
	var hr: Dictionary = defs["rules"]["heroic"]
	var hb := _button(row, "Kahramanlık", func(): start_battle(n, true), 300)
	hb.name = "Heroic%d" % n
	hb.disabled = not Profile.heroic_unlocked(n)
	var note := UiTheme.label(("Kahramanlık: en zor %d dalga, tek can, +1 yıldız." % int(hr["waves"])) +
			("" if Profile.heroic_unlocked(n) else " (3 yıldızla açılır)") + (" ✓ Kazanıldı" if Profile.heroic_won(n) else ""),
			18, UiTheme.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	var r2 := HBoxContainer.new()
	r2.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(r2)
	_button(r2, "Geri", show_campaign, 240)
	_fade_in(root)


func show_hero() -> void:
	_clear()
	var root := _ui()
	var v := _center_box(root, 820)
	var defs: Dictionary = GameData.defs()
	var hd: Dictionary = defs["hero"]
	var tmp := Battle.new(defs, GameData.level(1), Profile.mods(), 1, {"hero_xp": Profile.hero_xp})
	var t := UiTheme.outlined(UiTheme.title(String(hd["name"]).to_upper(), 46), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var th: Array = hd["xp"]
	var nxt := "en üst seviye" if tmp.hero_level > th.size() else "sonraki seviye: %d / %d" % [Profile.hero_xp, int(th[tmp.hero_level - 1])]
	var p := PanelContainer.new()
	v.add_child(p)
	var pv := VBoxContainer.new()
	p.add_child(pv)
	pv.add_child(UiTheme.label("Seviye %d  ·  deneyim %s" % [tmp.hero_level, nxt], 24, UiTheme.GOLD, UiTheme.bold_font()))
	pv.add_child(UiTheme.label("Can %d  ·  hasar %d-%d  ·  zırh %%%d" % [int(tmp.hero.max_hp), tmp.hero.dmg.x, tmp.hero.dmg.y,
			int(tmp.hero.armor * 100)], 22))
	for id in hd["skills"]:
		var sk: Dictionary = hd["skills"][id]
		var r := tmp.hero_skill_rank(id)
		var l := UiTheme.label("%s  (%d/3, seviye %s'te gelişir)\n%s" % [sk["name"], r, "/".join(sk["at"].map(func(x): return str(int(x)))), sk["desc"]], 20)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size.x = 760
		pv.add_child(l)
	pv.add_child(UiTheme.label("Komutan savaşarak deneyim kazanır; deneyim savaşlar arasında kalır.", 18, UiTheme.MUTED))
	_button(v, "Geri", show_campaign, 300)
	_fade_in(root)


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
	b.custom_minimum_size = Vector2(272, 54)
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

var current_heroic := false


func start_battle(n: int, heroic := false) -> void:
	_clear()
	current_level = n
	current_heroic = heroic
	var b := BattleScreen.new()
	b.name = "Battle"
	screen = b
	add_child(b)
	b.setup(n, heroic)
	b.exit_requested.connect(_on_battle_exit)


func _on_battle_exit(to: String) -> void:
	match to:
		"retry":
			start_battle(current_level, current_heroic)
		_:
			show_campaign()


func battle() -> BattleScreen:
	return screen as BattleScreen
