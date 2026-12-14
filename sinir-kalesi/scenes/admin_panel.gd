class_name AdminPanel
extends RefCounted
## The admin panel (only for accounts named in the server's ADMINS): every
## player with play time and progress; one player's whole game; and, in red,
## edits to their name, level stars and star upgrades. The player is told on
## their next start ("Yönetici: Komutan adın ... olarak değiştirildi.").

const RED := Color("#e0574a")

var main: Node
var root: Control


func _init(p_main: Node) -> void:
	main = p_main


static func hm(secs: int) -> String:
	var m := secs / 60
	return "%d sa %d dk" % [m / 60, m % 60] if m >= 60 else "%d dk" % m


func _base(title: String, back: Callable) -> VBoxContainer:
	main._clear()
	root = main._ui()
	root.name = "Admin"
	main._top_bar(root, title, back)
	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.offset_left = 30
	sc.offset_right = -30
	sc.offset_top = 96
	sc.offset_bottom = -16
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	sc.add_child(v)
	return v


func show_list() -> void:
	var v := _base("YÖNETİCİ PANELİ", main.show_settings)
	var wait := UiTheme.label("Oyuncular yükleniyor...", 24, UiTheme.TEXT)
	v.add_child(wait)
	Net.admin_players(func(d: Dictionary) -> void:
		if not is_instance_valid(v):
			return
		if not d.get("ok", false):
			wait.text = String(d.get("error", "Sunucuya ulaşılamadı."))
			return
		var ps: Array = d.get("players", [])
		var total := 0
		for p in ps:
			total += int(p.get("play_secs", 0))
		wait.text = "%d oyuncu · toplam %s oynandı. Bir oyuncuya dokun: oyununu gör ve düzenle." % [ps.size(), hm(total)]
		for p in ps:
			var b := Button.new()
			b.name = "AdminRow_" + String(p.get("name", ""))
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.add_theme_font_size_override("font_size", 22)
			b.custom_minimum_size = Vector2(0, 52)
			var online: bool = Time.get_unix_time_from_system() * 1000.0 - float(p.get("seen", 0)) < 75000.0
			b.text = "%s%s   ·   %s   ·   %d. bölüm   ·   %d ★   ·   komutan puanı %d   ·   %s" % [
				String(p.get("name", "?")), "" if int(p.get("account", 0)) else " (hesapsız)", hm(int(p.get("play_secs", 0))),
				int(p.get("level", 0)), int(p.get("stars", 0)), int(p.get("hero_pts", 0)),
				Net.STATE_NAMES.get(String(p.get("state", "")), "Çevrimiçi") if online else "Çevrimdışı"]
			var id := String(p.get("id", ""))
			b.pressed.connect(func():
				Sfx.play("click")
				show_player(id))
			v.add_child(b))


func show_player(id: String) -> void:
	var v := _base("OYUNCU", show_list)
	var wait := UiTheme.label("Yükleniyor...", 24, UiTheme.TEXT)
	v.add_child(wait)
	Net.admin_player(id, func(d: Dictionary) -> void:
		if not is_instance_valid(v):
			return
		if not d.get("ok", false):
			wait.text = String(d.get("error", "Sunucuya ulaşılamadı."))
			return
		wait.queue_free()
		_fill_player(v, d["player"]))


func _fill_player(v: VBoxContainer, p: Dictionary) -> void:
	var save: Dictionary = {}
	var parsed: Variant = JSON.parse_string(String(p.get("save", "")))
	if parsed is Dictionary:
		save = parsed
	var stars: Dictionary = (save.get("stars", {}) as Dictionary).duplicate()
	var owned: Dictionary = (save.get("owned", {}) as Dictionary).duplicate()
	var defs := GameData.defs()
	var head := UiTheme.label("%s   ·   %s oynadı   ·   %d ★   ·   en yüksek bölüm %d   ·   %s" % [String(p["name"]),
			hm(int(p.get("play_secs", 0))), int(p.get("stars", 0)), int(p.get("level", 0)), String(p.get("platform", ""))],
			26, UiTheme.GOLD, UiTheme.bold_font())
	v.add_child(head)
	if save.is_empty():
		v.add_child(UiTheme.label("Bu oyuncunun bulut kaydı yok (hesapsız ya da hiç kaydetmemiş).", 22, UiTheme.MUTED))
	# commanders
	var hx: Dictionary = save.get("hero_xps", {})
	var hl := "Komutanlar:  "
	for hid in defs["heroes"]:
		var xp := int(hx.get(hid, 0))
		var lv := 1
		for need in defs["rules"]["hero_xp"]:
			if xp >= int(need):
				lv += 1
		hl += "%s %d. seviye (%d deneyim)   " % [String(defs["heroes"][hid]["name"]), lv, xp]
	var hlab := UiTheme.label(hl, 20, UiTheme.TEXT)
	hlab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hlab)
	# red: edit their game
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiTheme.box(Color(0.16, 0.05, 0.04, 0.95), RED, 3, 10, 14))
	v.add_child(box)
	var e := VBoxContainer.new()
	e.add_theme_constant_override("separation", 8)
	box.add_child(e)
	e.add_child(UiTheme.label("KULLANICININ OYUNUNU DÜZENLE", 26, RED, UiTheme.bold_font()))
	var nrow := HBoxContainer.new()
	e.add_child(nrow)
	nrow.add_child(UiTheme.label("Komutan adı:", 22, UiTheme.TEXT))
	var name_le := LineEdit.new()
	name_le.name = "AdminName"
	name_le.text = String(p["name"])
	name_le.max_length = 16
	name_le.custom_minimum_size = Vector2(320, 50)
	nrow.add_child(name_le)
	e.add_child(UiTheme.label("Bölüm yıldızları (dokununca 0 → 1 → 2 → 3):", 22, UiTheme.TEXT))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	e.add_child(grid)
	for n in range(1, GameData.LEVEL_COUNT + 1):
		var b := Button.new()
		b.name = "AdminLvl%d" % n
		b.custom_minimum_size = Vector2(300, 46)
		b.add_theme_font_size_override("font_size", 19)
		var upd := func() -> void:
			var s := int(stars.get(str(n), 0))
			b.text = "%d. %s  %s" % [n, String(GameData.level(n).get("name", "")), "★".repeat(s) + "☆".repeat(3 - s)]
		upd.call()
		b.pressed.connect(func():
			stars[str(n)] = (int(stars.get(str(n), 0)) + 1) % 4
			if int(stars[str(n)]) == 0:
				stars.erase(str(n))
			upd.call())
		grid.add_child(b)
	var spent := 0
	var up_names: Array[String] = []
	for br in defs["upgrades"]:
		for t in defs["upgrades"][br]["tiers"]:
			if owned.get(t["id"], false):
				spent += int(t["cost"])
				up_names.append(String(t["name"]))
	var ul := UiTheme.label("Yıldız geliştirmeleri (%d ★ harcanmış): %s" % [spent, ", ".join(up_names) if not up_names.is_empty() else "yok"], 20, UiTheme.TEXT)
	ul.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	e.add_child(ul)
	var reset := [false]
	var rb := Button.new()
	rb.name = "AdminResetUpgrades"
	rb.text = "Yıldız geliştirmelerini sıfırla (yıldızlar geri verilir)"
	rb.add_theme_color_override("font_color", RED)
	rb.pressed.connect(func():
		reset[0] = not reset[0]
		rb.text = "✓ Kaydedince geliştirmeler sıfırlanacak" if reset[0] else "Yıldız geliştirmelerini sıfırla (yıldızlar geri verilir)")
	e.add_child(rb)
	var msg := UiTheme.label("", 22, UiTheme.GOLD)
	var go := Button.new()
	go.name = "AdminSave"
	go.text = "Kaydet ve oyuncuya bildir"
	go.custom_minimum_size = Vector2(360, 60)
	go.add_theme_color_override("font_color", RED)
	go.pressed.connect(func():
		Sfx.play("click")
		var ch := {}
		var notes: Array[String] = []
		var nm := NameRules.clean(name_le.text)
		if nm != String(p["name"]):
			ch["name"] = nm
		if not save.is_empty():
			var ns := save.duplicate(true)
			ns["stars"] = stars
			if reset[0]:
				ns["owned"] = {}
				notes.append("Yıldız geliştirmelerin sıfırlandı, yıldızların geri verildi.")
			if JSON.stringify(stars) != JSON.stringify(save.get("stars", {})):
				notes.append("Bölüm yıldızların düzenlendi.")
			if ch.has("name"):
				ns["player_name"] = nm
			if not notes.is_empty() or ch.has("name"):
				ch["save"] = JSON.stringify(ns)
				var total := 0
				var top := 0
				for k in stars:
					total += int(stars[k])
					top = maxi(top, int(k))
				ch["stars"] = total
				ch["level"] = top
				ch["note"] = " ".join(notes) if not notes.is_empty() else "Oyun kaydın düzenlendi."
		if ch.is_empty():
			msg.text = "Değişiklik yok."
			return
		msg.text = "Kaydediliyor..."
		Net.admin_edit(String(p["id"]), ch, func(d: Dictionary) -> void:
			if not is_instance_valid(msg):
				return
			if d.get("ok", false):
				msg.text = "Kaydedildi. Oyuncu oyunu ilk açışında değişikliği ve bildirimi görecek."
				Sfx.play("star")
			else:
				msg.text = String(d.get("error", "Olmadı."))
				Sfx.play("deny")))
	e.add_child(go)
	e.add_child(msg)
