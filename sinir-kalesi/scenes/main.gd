extends Node
## Screen manager: title menu, campaign map, upgrades, settings and battles.

var screen: Node
var ui_root: CanvasLayer
var current_level := 1
var _bg: TextureRect


func _ready() -> void:
	Atlas.ensure()
	RenderingServer.set_default_clear_color(Color("#120e0a"))
	Billing.changed.connect(_on_billing_changed)
	Billing.purchase_done.connect(_on_purchase_done)
	Billing.purchase_failed.connect(_on_purchase_failed)
	Online.started.connect(_on_coop_started)
	Online.watch_started.connect(_on_watch_started)
	Online.link_changed.connect(_on_link_changed)
	Online.kicked.connect(_on_kicked)
	_web_touch = str(_web("window.skTouch ? 'y' : 'n'")) == "y"   # a JS true arrives as the number 1
	get_viewport().gui_focus_changed.connect(_web_text_input)
	_first_screen()
	_web_ready()


## The web page's loading screen stays up until the first screen is drawn.
func _web_ready() -> void:
	if OS.has_feature("web"):
		for i in 3:
			await RenderingServer.frame_post_draw
		_web("skReady()")


func _first_screen() -> void:
	var args := OS.get_cmdline_user_args()
	for a in args:
		if a.begins_with("--capture") or a.begins_with("--fxshots") or a == "--selftest" or a == "--perf" or a.begins_with("--buttons") or a.begins_with("--coop="):
			var drv: Node = load("res://tools/dev_driver.gd").new()
			drv.name = "DevDriver"
			add_child(drv)
			show_menu()
			return
	Net.invited.connect(_on_invited)
	Net.notice.connect(_notice_card)
	Net.cloud_loaded.connect(func():
		if find_child("PlayBtn", true, false) != null:
			show_menu()
		_toast("Bulut kaydın yüklendi: diğer cihazda kaldığın yerden devam.", UiTheme.GREEN))
	if not Profile.account:
		show_account(show_menu, true)
	else:
		show_menu()
		Net.cloud_pull()


## On a phone's browser a text box opens a real web input over the game (see
## web/shell.src.html): the game's canvas cannot count on the keyboard there.
## This runs while the finger is still down, so the page can bring the
## keyboard up with the same touch.
var _asking := false
var _web_touch := false

func _web(js: String) -> Variant:
	return JavaScriptBridge.eval(js, true) if OS.has_feature("web") else null


func _web_text_input(c: Control) -> void:
	if not _web_touch or not (c is LineEdit):
		return
	var le := c as LineEdit
	# after the engine is done giving it the focus: letting go any earlier
	# leaves the box half open and taking the keys
	le.release_focus.call_deferred()
	if _asking:
		return
	_asking = true
	var chat := le.has_meta("web_send")
	_web("skAsk(%s, %s, %s, %d, %s)" % [JSON.stringify(le.placeholder_text if le.placeholder_text != "" else "Yaz"),
			JSON.stringify("" if le.secret else le.text), "true" if le.secret else "false", le.max_length,
			JSON.stringify("Gönder" if chat else "Tamam")])
	var res: Variant = null
	while res == null:
		await get_tree().process_frame
		if not is_instance_valid(le) or not le.is_visible_in_tree():
			_web("skAskClose()")   # its screen is gone (the battle ended, say)
			break
		res = _web("window.skAns")
	_asking = false
	if res is String and is_instance_valid(le):
		le.text = String(res)
		le.text_changed.emit(le.text)
		if chat:
			le.text_submitted.emit(le.text)


func _clear() -> void:
	get_tree().paused = false
	_web("skMenu(false)")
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
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE   # it covers the screen, back arrow included
	root.add_child(c)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 16)
	v.custom_minimum_size.x = min_w
	c.add_child(v)
	return v


## A centred column on a dark, bronze-framed board, so text never sits on the map.
func _framed_box(root: Control, min_w := 0.0) -> VBoxContainer:
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE   # it covers the screen, back arrow included
	root.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 10, 18))
	c.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.custom_minimum_size.x = min_w
	p.add_child(v)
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
	_web("skMenu(true)")
	var v := _center_box(root)
	v.add_theme_constant_override("separation", 10)
	var t := UiTheme.outlined(UiTheme.title("SINIR KALESİ", 92), 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UiTheme.outlined(UiTheme.label("Sınır boyu düşmez. Kuleni kur, kaleni koru.", 28, UiTheme.TEXT), 6)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 14)
	v.add_child(gap)
	var bb := VBoxContainer.new()
	bb.alignment = BoxContainer.ALIGNMENT_CENTER
	bb.add_theme_constant_override("separation", 12)
	v.add_child(bb)
	var play := _button(bb, "Sefere Başla", show_campaign)
	play.name = "PlayBtn"
	play.add_theme_font_size_override("font_size", 34)
	play.custom_minimum_size = Vector2(420, 76)
	var onl := _button(bb, "Online Oyna  (2-6 kişi)", show_online, 420)
	onl.name = "OnlineBtn"
	_button(bb, "Komutanlar", func(): show_heroes("", show_menu), 420).name = "HeroesBtn"
	var ubm := _button(bb, "Kule Geliştirmeleri" + ("  (%d★ boşta)" % Profile.free_stars() if Profile.free_stars() > 0 else ""),
			func(): show_upgrades(show_menu), 420)
	ubm.name = "UpgradesBtn"
	_attention(ubm, Profile.any_upgrade_buyable())
	_button(bb, "Ayarlar", show_settings, 420)
	for b in bb.get_children():
		(b as Control).size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if not OS.has_feature("web"):   # the web demo has no store and no real ads
		_adfree_button(root)
		_sub_button(root)
	_name_badge(root)
	_rank_badge(root)
	if not _rank_news.is_empty():
		var news := _rank_news.duplicate()
		_rank_news.clear()
		_on_ranks_changed.call_deferred(news)
	_fade_in(root)
	if not _ranks_checked:
		_ranks_checked = true
		Net.submit()


## Unspent stars: the button glows gold and gently pulses so it is not missed.
func _attention(b: Button, on: bool) -> void:
	if not on:
		return
	b.add_theme_color_override("font_color", Color("#ffe48a"))
	b.add_theme_color_override("font_hover_color", Color("#fff1b8"))
	var sb := UiTheme.box(Color("#5a3f1c"), Color("#ffd75e"), 3, 6, 10)
	sb.shadow_color = Color(1.0, 0.8, 0.25, 0.55)
	sb.shadow_size = 10
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.pivot_offset = b.custom_minimum_size / 2
	var tw := b.create_tween().set_loops()
	tw.tween_property(b, "scale", Vector2.ONE * 1.04, 0.6).set_trans(Tween.TRANS_SINE)
	tw.tween_property(b, "scale", Vector2.ONE, 0.6).set_trans(Tween.TRANS_SINE)
	var glow := create_tween().set_loops()
	glow.bind_node(b)
	glow.tween_property(sb, "shadow_size", 18, 0.6).set_trans(Tween.TRANS_SINE)
	glow.tween_property(sb, "shadow_size", 8, 0.6).set_trans(Tween.TRANS_SINE)


## Before a battle: unspent stars? Offer to spend them first.
func _start_checked(n: int, heroic: bool) -> void:
	var free := Profile.free_stars()
	var any_buyable := false
	for id in Profile.upgrade_tiers():
		if Profile.can_buy_upgrade(id):
			any_buyable = true
	if free <= 0 or not any_buyable:
		start_battle(n, heroic)
		return
	var layer := CanvasLayer.new()
	layer.layer = 40
	layer.name = "StarWarning"
	ui_root.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.theme = UiTheme.make_theme()
	layer.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.09, 0.07, 0.05, 0.97), Color("#ffd75e"), 3, 10, 24))
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(h)
	var si := TextureRect.new()
	si.texture = Atlas.ui("ic_star")
	si.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	si.custom_minimum_size = Vector2(64, 64)
	h.add_child(si)
	h.add_child(UiTheme.title("%d YILDIZIN BOŞTA" % free, 40))
	v.add_child(UiTheme.rich("Kullanabileceğin **%d yıldızın** var. **Kule Geliştirmeleri**'nde harcarsan kulelerin bu savaşta **daha güçlü** olur." % free,
			23, 560.0))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	var spend := _button(row, "Yıldızları Harca", func():
		layer.queue_free()
		show_upgrades(func(): show_level(n)), 280)
	spend.name = "SpendStars"
	_attention(spend, true)
	var go := _button(row, "Yine de Başla", func():
		layer.queue_free()
		start_battle(n, heroic), 280)
	go.name = "StartAnyway"


## Bottom-right: watch six ads in a row for an hour without level-end ads.
func _adfree_button(root: Control) -> void:
	if Profile.sub() >= Profile.SUB_ADFREE:
		return   # subscribers already play without level-end ads
	var b := Button.new()
	b.name = "AdFreeBtn"
	b.add_theme_font_size_override("font_size", 20)
	b.custom_minimum_size = Vector2(330, 74)
	b.icon = Atlas.ui("ic_ad")
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 40)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	b.offset_left = -350
	b.offset_top = -92
	b.offset_right = -20
	b.offset_bottom = -18
	root.add_child(b)
	var upd := func():
		if Profile.is_adfree():
			b.text = "Reklamsız oyun açık\n%d dk kaldı" % ceili(Profile.adfree_left() / 60.0)
			b.add_theme_color_override("font_color", UiTheme.GREEN)
		else:
			var prog := "" if Profile.adfree_progress == 0 else "  (%d/%d)" % [Profile.adfree_progress, Profile.ADFREE_ADS]
			b.text = "Reklam izle\n1 saat reklamsız oyna" + prog
		b.disabled = Profile.ads_left("adfree") <= 0
	upd.call()
	b.pressed.connect(func():
		Sfx.play("click")
		_adfree_chain(upd))


## Bottom-left: the subscriptions. Gold and gently pulsing until one is taken.
func _sub_button(root: Control) -> void:
	var b := Button.new()
	b.name = "SubBtn"
	b.add_theme_font_size_override("font_size", 21)
	b.custom_minimum_size = Vector2(330, 74)
	b.icon = Atlas.ui("ic_star")
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 40)
	b.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	b.offset_left = 20
	b.offset_top = -92
	b.offset_right = 350
	b.offset_bottom = -18
	var t := Profile.sub()
	b.text = ("Abonelik: %s\nAktif" % Billing.NAMES[t - 1]) if t > 0 else "Abonelik\nReklamsız · Yıldızlı komutan"
	root.add_child(b)
	b.custom_minimum_size = Vector2(330, 74)
	_attention(b, t < Profile.SUB_FULL)
	b.pressed.connect(func():
		Sfx.play("click")
		show_subs(show_menu))


## Plays the ad-free series: each ad starts by itself a few seconds after the
## previous one closes; the reward comes on its own after the last. Progress is
## kept if the player stops (or closes an ad early) and continues later.
func _adfree_chain(on_change: Callable) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.theme = UiTheme.make_theme()
	layer.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.add_child(c)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.09, 0.07, 0.05, 0.97), UiTheme.BRONZE_HI, 3, 10, 24))
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var t := UiTheme.title("1 SAAT REKLAMSIZ", 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(UiTheme.rich("Bir bölüm ortalama **5 dakika** sürer; yarım saatte yaklaşık 6 bölüm, yani 6 bölüm sonu reklamı demektir. "
			+ "Şimdi **%d reklamı arka arkaya** izle, **1 saat boyunca bölüm sonu reklamı** görme. Reklamlar **kendiliğinden** sırayla başlar; ödül sonuncudan sonra **otomatik** verilir." % Profile.ADFREE_ADS, 22, 620.0))
	var pips := HBoxContainer.new()
	pips.alignment = BoxContainer.ALIGNMENT_CENTER
	pips.add_theme_constant_override("separation", 10)
	v.add_child(pips)
	var marks: Array[ColorRect] = []
	for i in Profile.ADFREE_ADS:
		var m := ColorRect.new()
		m.custom_minimum_size = Vector2(70, 14)
		pips.add_child(m)
		marks.append(m)
	var status := UiTheme.label("", 24, UiTheme.GOLD, UiTheme.bold_font())
	status.name = "AdFreeStatus"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(status)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var stop := [false]
	var btn := _button(row, "Durdur", func(): stop[0] = true, 300)
	btn.name = "AdFreeStop"
	var paint := func():
		for i in marks.size():
			marks[i].color = UiTheme.GOLD if i < Profile.adfree_progress else Color(0.3, 0.25, 0.2)
	paint.call()
	var done := false
	while not stop[0] and not done:
		# a short count-down before each ad; the first starts right away
		var wait := 0.0 if Profile.adfree_progress == 0 else 3.0
		while wait > 0.0 and not stop[0]:
			status.text = "Reklam %d / %d  ·  %d sn içinde başlıyor" % [Profile.adfree_progress + 1, Profile.ADFREE_ADS, ceili(wait)]
			await get_tree().create_timer(0.25, true, false, true).timeout
			wait -= 0.25
		if stop[0]:
			break
		if Profile.ads_left("adfree") <= 0:
			status.text = "Bugünlük reklamsız saat sınırı doldu."
			break
		var tries := 0
		while not AdService.can_show("adfree") and tries < 40 and not stop[0]:
			status.text = "Reklam yükleniyor…"
			await get_tree().create_timer(0.5, true, false, true).timeout
			tries += 1
		if not AdService.can_show("adfree"):
			status.text = "Şu an reklam yok. İlerlemen kaydedildi, sonra devam edebilirsin."
			break
		status.text = "Reklam %d / %d oynatılıyor" % [Profile.adfree_progress + 1, Profile.ADFREE_ADS]
		var got := [false]
		AdService.show_rewarded("adfree", func(): got[0] = true)
		await AdService.ad_closed
		if not got[0]:
			status.text = "Reklam yarıda kapandı. İlerlemen kaydedildi (%d / %d)." % [Profile.adfree_progress, Profile.ADFREE_ADS]
			break
		done = Profile.add_adfree_ad()
		paint.call()
		on_change.call()
	if done:
		Sfx.play("victory")
		paint.call()
		for m in marks:
			m.color = UiTheme.GREEN
		status.text = "Tamamlandı! 1 saat boyunca bölüm sonu reklamı yok."
		status.add_theme_color_override("font_color", UiTheme.GREEN)
	elif stop[0]:
		layer.queue_free()
		on_change.call()
		return
	btn.text = "Kapat"
	for cn in btn.pressed.get_connections():
		btn.pressed.disconnect(cn["callable"])
	btn.pressed.connect(func():
		Sfx.play("click")
		layer.queue_free()
		on_change.call())


## Top row of a sub-screen: back medal, centred title and an optional right-side control.
func _top_bar(root: Control, title_text: String, back: Callable, right: Control = null) -> HBoxContainer:
	var top := HBoxContainer.new()
	root.add_child(top)
	top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 24
	top.offset_right = -24
	top.offset_top = 14
	top.offset_bottom = 82
	var bk := MedalButton.new().setup("ic_back", 64.0)
	bk.name = "BackBtn"
	bk.tapped.connect(func(_b):
		Sfx.play("click")
		back.call())
	top.add_child(bk)
	var title := UiTheme.outlined(UiTheme.title(title_text, 46), 10)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	top.add_child(title)
	if right != null:
		top.add_child(right)
	else:
		var sp := Control.new()
		sp.custom_minimum_size = Vector2(64, 0)
		top.add_child(sp)
	return top


func _fade_in(root: Control) -> void:
	root.modulate.a = 0.0
	create_tween().tween_property(root, "modulate:a", 1.0, 0.35)


# ---------------------------------------------------------------- player name

var _ranks_checked := false


## The commander's account: a name (checked: no insults, no keyboard mashing)
## and a password. Progress is kept in the cloud under it, so the phone and the
## web version continue from the same place. First launch asks for it; with no
## internet the game can still be played and asks again next time.
func show_account(then: Callable, first := false, login_mode := false) -> void:
	_clear()
	var root := _ui()
	root.name = "Account"
	_web("skMenu(true)")
	var v := _center_box(root, 600)
	v.add_theme_constant_override("separation", 10)
	var t := UiTheme.outlined(UiTheme.title("KOMUTAN HESABI", 50), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UiTheme.outlined(UiTheme.label("İlerlemen hesabına kaydedilir: telefonda ve web'de aynı adla girince kaldığın yerden devam edersin.", 20, UiTheme.TEXT), 5)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size.x = 600
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var tabs := HBoxContainer.new()
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	tabs.add_theme_constant_override("separation", 10)
	v.add_child(tabs)
	var mk := func(ph: String, secret: bool, nm: String) -> LineEdit:
		var le := LineEdit.new()
		le.name = nm
		le.placeholder_text = ph
		le.secret = secret
		le.max_length = 16 if not secret else 64
		le.custom_minimum_size = Vector2(600, 64)
		le.add_theme_font_size_override("font_size", 28)
		le.alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(le)
		return le
	var name_le: LineEdit = mk.call("Komutan adı", false, "NameEdit")
	name_le.text = Profile.player_name if Profile.player_name != "" else ("" if login_mode else _suggest_name())
	var pass_le: LineEdit = mk.call("Şifre (en az 6 karakter)", true, "PassEdit")
	var pass2_le: LineEdit = mk.call("Şifre tekrar", true, "Pass2Edit")
	var hint := UiTheme.label("", 18, UiTheme.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	var err := UiTheme.label("", 20, Color("#ff8a7a"), UiTheme.bold_font())
	err.name = "AccountErr"
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.custom_minimum_size.x = 600
	v.add_child(err)
	var mode := ["login" if login_mode else "new"]
	var new_b := Button.new()
	var log_b := Button.new()
	var go := Button.new()
	# a suggested name helps a new account; logging in starts from an empty box
	var suggested := name_le.text if not Profile.account else ""
	var set_mode := func(m: String) -> void:
		mode[0] = m
		if suggested != "":
			if m == "login" and name_le.text == suggested:
				name_le.text = ""
			elif m == "new" and name_le.text == "":
				name_le.text = suggested
		pass2_le.visible = m == "new"
		new_b.disabled = m == "new"
		log_b.disabled = m == "login"
		# the chosen tab is the bright one; the other is dimmed
		new_b.modulate = Color.WHITE if m == "new" else Color(0.62, 0.62, 0.62)
		log_b.modulate = Color.WHITE if m == "login" else Color(0.62, 0.62, 0.62)
		go.text = "Hesap Oluştur" if m == "new" else "Giriş Yap"
		hint.text = "Ad 3-16 karakter: harf, rakam, boşluk. Uygunsuz ve anlamsız adlar kabul edilmez." if m == "new" \
				else "Telefonda ya da web'de oluşturduğun ad ve şifre."
		err.text = ""
	for pair in [[new_b, "Yeni Hesap", "new", "TabNew"], [log_b, "Giriş Yap", "login", "TabLogin"]]:
		var b: Button = pair[0]
		b.text = pair[1]
		b.name = pair[3]
		b.custom_minimum_size = Vector2(240, 54)
		b.add_theme_stylebox_override("disabled", UiTheme.box(Color(0.36, 0.23, 0.11, 1.0), UiTheme.GOLD, 3, 8, 8))
		b.add_theme_color_override("font_disabled_color", UiTheme.GOLD)
		var m: String = pair[2]
		b.pressed.connect(func():
			Sfx.play("click")
			set_mode.call(m))
		tabs.add_child(b)
	name_le.text_changed.connect(func(tx: String):
		if mode[0] == "new":
			err.text = NameRules.problem(tx) if tx.strip_edges().length() >= 3 else "")
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	go.name = "AccountGo"
	go.custom_minimum_size = Vector2(300, 66)
	go.add_theme_font_size_override("font_size", 28)
	row.add_child(go)
	var offline := Button.new()
	offline.name = "PlayOffline"
	offline.text = "Çevrimdışı Oyna"
	offline.custom_minimum_size = Vector2(240, 66)
	offline.visible = false
	row.add_child(offline)
	if not first:
		_button(row, "Vazgeç", then, 180)
	var busy := [false]
	var finish := func(d: Dictionary) -> void:
		busy[0] = false
		go.disabled = false
		if not is_instance_valid(err):
			return
		if not d.get("ok", false):
			err.text = String(d.get("error", "Olmadı, tekrar dene."))
			Sfx.play("deny")
			offline.visible = first and bool(d.get("offline", false))
			return
		Sfx.play("star")
		then.call()
		if mode[0] == "login":
			_toast("Hoş geldin %s!%s" % [Profile.player_name, "  Bulut kaydın yüklendi." if d.get("took_cloud", false) else ""], UiTheme.GREEN)
		else:
			_toast("Hesabın hazır, %s! İlerlemen artık bulutta." % Profile.player_name, UiTheme.GREEN)
	var submit := func() -> void:
		if busy[0]:
			return
		var n := NameRules.clean(name_le.text)
		if mode[0] == "new":
			var prob := NameRules.problem(n)
			if prob != "":
				err.text = prob
				Sfx.play("deny")
				return
			if pass_le.text.length() < 6:
				err.text = "Şifre en az 6 karakter olmalı."
				Sfx.play("deny")
				return
			if pass_le.text != pass2_le.text:
				err.text = "Şifreler aynı değil."
				Sfx.play("deny")
				return
		elif n.length() < 3 or pass_le.text == "":
			err.text = "Adını ve şifreni yaz."
			Sfx.play("deny")
			return
		busy[0] = true
		go.disabled = true
		err.text = "Bağlanılıyor..."
		if mode[0] == "new":
			Net.register(n, pass_le.text, finish)
		else:
			Net.login(n, pass_le.text, finish)
	go.pressed.connect(func():
		Sfx.play("click")
		submit.call())
	pass_le.text_submitted.connect(func(_t): submit.call())
	pass2_le.text_submitted.connect(func(_t): submit.call())
	offline.pressed.connect(func():
		Sfx.play("click")
		var n := NameRules.clean(name_le.text)
		if NameRules.problem(n) != "":
			n = _suggest_name()
		Profile.set_player_name(n)
		then.call())
	set_mode.call(mode[0])
	_fade_in(root)


## Changing the name: an account renames on the server (the name must be free).
func show_rename(then: Callable) -> void:
	_clear()
	var root := _ui()
	root.name = "NamePrompt"
	var v := _center_box(root, 560)
	var t := UiTheme.outlined(UiTheme.title("KOMUTAN ADIN", 52), 10)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var le := LineEdit.new()
	le.name = "NameEdit"
	le.max_length = 16
	le.custom_minimum_size = Vector2(560, 72)
	le.add_theme_font_size_override("font_size", 34)
	le.alignment = HORIZONTAL_ALIGNMENT_CENTER
	le.text = Profile.player_name
	le.select_all_on_focus = true
	v.add_child(le)
	var err := UiTheme.label("", 20, Color("#ff8a7a"), UiTheme.bold_font())
	err.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	err.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	err.custom_minimum_size.x = 560
	v.add_child(err)
	var ok := func() -> void:
		var n := NameRules.clean(le.text)
		var prob := NameRules.problem(n)
		if prob != "":
			err.text = prob
			Sfx.play("deny")
			return
		if not Profile.account:
			Profile.set_player_name(n)
			Net.submit()
			then.call()
			return
		err.text = "Kaydediliyor..."
		Net.rename(n, func(d: Dictionary):
			if d.get("ok", false):
				Net.submit()
				then.call()
			elif is_instance_valid(err):
				err.text = String(d.get("error", "Olmadı."))
				Sfx.play("deny"))
	le.text_submitted.connect(func(_t): ok.call())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	v.add_child(row)
	_button(row, "Tamam", ok, 260).name = "NameOk"
	_button(row, "Vazgeç", then, 200)
	_fade_in(root)


func _suggest_name() -> String:
	var a := ["Sınır", "Demir", "Kuzey", "Bozkır", "Kartal", "Çelik", "Ateş", "Yıldız"]
	return "%s%d" % [a[randi() % a.size()], 10 + randi() % 90]


func _name_badge(root: Control) -> void:
	var b := Button.new()
	b.name = "NameBadge"
	b.text = "  " + Profile.player_name
	b.icon = Atlas.ui("ic_hero")
	b.expand_icon = false
	b.add_theme_font_size_override("font_size", 22)
	b.add_theme_constant_override("icon_max_width", 36)
	b.position = Vector2(18, 14)
	b.custom_minimum_size = Vector2(0, 56)
	if Profile.account:
		b.text += "  ·  bulut kayıtlı"
	b.pressed.connect(func():
		Sfx.play("click")
		if Profile.account:
			show_rename(show_menu)
		else:
			show_account(show_menu))
	root.add_child(b)


## Top right: my best place on the global boards; opens the leaderboard.
func _rank_badge(root: Control) -> void:
	var b := Button.new()
	b.name = "RankBadge"
	b.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	b.custom_minimum_size = Vector2(300, 64)
	b.position = Vector2(-318, 14)
	b.add_theme_font_size_override("font_size", 20)
	b.icon = Atlas.ui("ic_star")
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 36)
	var upd := func() -> void:
		var br: Array = Net.best_rank()
		if int(br[1]) > 0:
			b.text = " GLOBAL SIRALAMA\n %s: %d." % [Net.BOARD_NAMES[br[0]], int(br[1])]
		else:
			b.text = " GLOBAL SIRALAMA"
	upd.call()
	b.pressed.connect(func():
		Sfx.play("click")
		show_board(show_menu))
	root.add_child(b)
	_on_board(b, func(_d): upd.call())
	if not Net.ranks_changed.is_connected(_on_ranks_changed):
		Net.ranks_changed.connect(_on_ranks_changed)
	if Net.ranks.is_empty():
		Net.load_board()


var _rank_news: Array = []

## Places that changed since last time: a green arrow up or a red arrow down.
## Shown on the main menu; news that comes in a battle or lobby waits for it.
func _on_ranks_changed(changes: Array) -> void:
	if find_child("PlayBtn", true, false) == null:
		_rank_news.append_array(changes)
		return
	var i := 0
	for c in changes:
		var up := int(c[2]) < int(c[1])
		var txt := "%s %s sıralaman: %d. → %d." % ["▲" if up else "▼", Net.BOARD_NAMES[c[0]], int(c[1]), int(c[2])]
		_toast(txt, Color("#6fe07a") if up else Color("#ff6a5a"), i * 0.6)
		i += 1


## A message the server kept for me (an admin's change): a card to read and close.
func _notice_card(text: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 70
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var c := CenterContainer.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(c)
	var p := PanelContainer.new()
	p.name = "NoticeCard"
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.07, 0.05, 0.97), UiTheme.GOLD, 3, 12, 22))
	c.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	v.add_child(UiTheme.label("BİLDİRİM", 30, UiTheme.GOLD, UiTheme.title_font()))
	var l := UiTheme.label(text, 24, UiTheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 560
	v.add_child(l)
	var ok := Button.new()
	ok.text = "Tamam"
	ok.custom_minimum_size = Vector2(220, 58)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(func():
		Sfx.play("click")
		layer.queue_free()
		if find_child("PlayBtn", true, false) != null:
			show_menu())
	v.add_child(ok)
	Sfx.play("star")


func _toast(text: String, col: Color, delay := 0.0) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	var p := PanelContainer.new()
	p.name = "Toast"
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.94), col, 3, 10, 14))
	var l := UiTheme.label(text, 26, col, UiTheme.bold_font())
	p.add_child(l)
	layer.add_child(p)
	p.modulate.a = 0.0
	await get_tree().process_frame
	var vs := get_viewport().get_visible_rect().size
	p.position = Vector2((vs.x - p.size.x) / 2.0, 96.0 + 0.0)
	var tw := p.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.parallel().tween_property(p, "position:y", 110.0, 0.25).from(70.0)
	tw.tween_interval(3.2)
	tw.tween_property(p, "modulate:a", 0.0, 0.4)
	tw.tween_callback(layer.queue_free)


# ---------------------------------------------------------------- leaderboard

func show_board(back: Callable = show_menu) -> void:
	_clear()
	var root := _ui()
	root.name = "Board"
	_bg.modulate = Color(0.3, 0.28, 0.27)
	_top_bar(root, "GLOBAL SIRALAMA", back)
	var body := HBoxContainer.new()
	body.name = "BoardBody"
	body.add_theme_constant_override("separation", 16)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 24
	body.offset_right = -24
	body.offset_top = 96
	body.offset_bottom = -20
	root.add_child(body)
	var wait := UiTheme.outlined(UiTheme.label("Sıralama yükleniyor...", 26, UiTheme.TEXT), 5)
	body.add_child(wait)
	var fill := func(d: Dictionary) -> void:
		if not is_instance_valid(body):
			return
		for c in body.get_children():
			c.queue_free()
		for k in Net.BOARDS:
			body.add_child(_board_card(k, d))
	_on_board(body, fill)
	Net.submit()
	Net.load_board()
	var late := wait.create_tween()   # ends with the label, so it never outlives the screen
	late.tween_interval(9.0)
	late.tween_callback(wait.set_text.bind("Sunucuya ulaşılamadı. İnternet bağlantını kontrol et."))


## Calls `cb` with the next leaderboard, unless `node` has left the screen by then.
func _on_board(node: Node, cb: Callable) -> void:
	Net.board_loaded.connect(cb, CONNECT_ONE_SHOT)
	node.tree_exiting.connect(func():
		if Net.board_loaded.is_connected(cb):
			Net.board_loaded.disconnect(cb))


func _board_card(k: String, d: Dictionary) -> Control:
	var p := PanelContainer.new()
	p.name = "Board_" + k
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 8, 14))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var t := UiTheme.title(UiTheme.upper(Net.BOARD_NAMES[k]), 28)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var sub := UiTheme.label({"stars": "eşitlikte daha kısa sürede alan önde", "level": "eşitlikte daha kısa sürede geçen önde",
			"hero": "tüm komutanlar arasında en yüksek"}[k], 16, UiTheme.MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	var rows: Array = d.get("top", {}).get(k, [])
	var heroes: Dictionary = GameData.defs()["heroes"]
	if rows.is_empty():
		v.add_child(UiTheme.label("Henüz kimse yok. İlk sen ol!", 20, UiTheme.TEXT))
	for r in rows:
		var rank := int(r["rank"])
		var col: Color = [UiTheme.GOLD, Color("#d8dde3"), Color("#d79a5c"), UiTheme.TEXT, UiTheme.TEXT][rank - 1]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var rl := UiTheme.label("%d." % rank, 26, col, UiTheme.bold_font())
		rl.custom_minimum_size.x = 40
		row.add_child(rl)
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_theme_constant_override("separation", -4)
		var nm := UiTheme.label(String(r["name"]) + ("  (sen)" if bool(r.get("me", false)) else ""), 22,
				Color("#9fe6ff") if bool(r.get("me", false)) else col, UiTheme.bold_font())
		nm.clip_text = true
		nv.add_child(nm)
		var extra := _fmt_secs(int(r["secs"]))
		if k == "hero" and heroes.has(String(r.get("hero", ""))):
			extra = String(heroes[String(r["hero"])]["name"]) + " · " + extra
		nv.add_child(UiTheme.label(extra, 16, UiTheme.MUTED))
		row.add_child(nv)
		var val: String = String({"stars": "%d★", "level": "%d. bölüm", "hero": "%d"}[k]) % int(r["v"])
		row.add_child(UiTheme.label(val, 24, col, UiTheme.bold_font()))
		v.add_child(row)
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var mine := int(d.get("ranks", {}).get(k, 0))
	var me := UiTheme.label("Senin sıran: %s" % ("%d." % mine if mine > 0 else "henüz yok"), 22, Color("#9fe6ff"), UiTheme.bold_font())
	me.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(me)
	return p


static func _fmt_secs(s: int) -> String:
	if s < 60:
		return "%d sn" % s
	if s < 3600:
		return "%d dk" % (s / 60)
	return "%d sa %d dk" % [s / 3600, (s % 3600) / 60]


# ---------------------------------------------------------------- online co-op

var _online_msg := ""
var _follow := ""              # whose map to follow when watching


func _need_account(back: Callable) -> bool:
	if Profile.account:
		return false
	show_account(back)
	_toast("Online oyun için önce hesabını oluştur ya da giriş yap.", UiTheme.GOLD)
	return true


## Online play needs 2 stars on level 1, or 1 star and the whole tutorial.
## Shows what is missing and leads there; true when the way is shut.
func _online_gate(back: Callable) -> bool:
	var why := Profile.online_block()
	if why == "":
		return false
	_clear()
	var root := _ui()
	root.name = "OnlineGate"
	_top_bar(root, "ONLINE OYUN", back)
	var v := _center_box(root, 680)
	var t := UiTheme.title("ÖNCE HAZIRLIK", 44)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var text := ("Online savaşa katılmak için 1. bölümü en az 2 yıldızla bitir, ya da 1 yıldızla bitirip "
			+ "eğitimi baştan sona tamamla.")
	if why == "tutorial":
		text += "\n\n1. bölümü 1 yıldızla bitirdin ama eğitimi geçmiştin. Eğitimi tamamla (bu sefer atlanamaz) ya da 2 yıldız al."
	var l := UiTheme.outlined(UiTheme.label(text, 24, UiTheme.TEXT), 5)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = 680
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var go := _button(v, "Eğitimle 1. Bölümü Oyna" if not Profile.tutorial_full else "1. Bölümü Oyna", func():
		if not Profile.tutorial_full:
			Profile.tutorial_forced = true
			Profile.save()
		start_battle(1), 680)
	go.name = "GateGo"
	go.add_theme_font_size_override("font_size", 28)
	var st := UiTheme.label("1. bölüm: %d / 3 yıldız  ·  Eğitim: %s" % [Profile.level_stars(1), "tamamlandı" if Profile.tutorial_full else "tamamlanmadı"],
			20, UiTheme.MUTED)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(st)
	_fade_in(root)
	return true


func show_online() -> void:
	if Online.in_room():
		show_lobby()
		return
	if _need_account(show_menu):
		return
	if _online_gate(show_menu):
		return
	_clear()
	var root := _ui()
	root.name = "OnlineMenu"
	_top_bar(root, "ONLINE OYUN", func():
		Online.leave()   # also a room that is still being made or joined
		_online_msg = ""
		show_menu())
	var v := _center_box(root, 640)
	var info := UiTheme.outlined(UiTheme.label("2-6 kişi aynı anda. Herkes kendi haritasını savunur, kale ortaktır: "
			+ "her oyuncuya bir kapı. Dalgalar herkese aynı anda gelir. Altın gönderip isteyebilir, "
			+ "altın büyülerini birbirinize hediye edebilirsiniz.", 21, UiTheme.TEXT), 5)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 640
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	var mk := _button(v, "Oda Oluştur", func():
		_online_msg = "Oda kuruluyor..."
		_set_online_status()
		Online.create_room(), 640)
	mk.name = "CreateRoom"
	mk.add_theme_font_size_override("font_size", 30)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var le := LineEdit.new()
	le.name = "RoomCode"
	le.max_length = 4
	le.placeholder_text = "ODA KODU"
	le.custom_minimum_size = Vector2(300, 68)
	le.add_theme_font_size_override("font_size", 32)
	le.alignment = HORIZONTAL_ALIGNMENT_CENTER
	le.text_changed.connect(func(t: String):
		var c := le.caret_column
		le.text = t.to_upper()
		le.caret_column = c)
	row.add_child(le)
	var join := func() -> void:
		_online_msg = "Bağlanılıyor..."
		_set_online_status()
		Online.join(le.text)
	le.text_submitted.connect(func(_t): join.call())
	_button(row, "Odaya Katıl", join, 328).name = "JoinRoom"
	_button(v, "Arkadaşlar", func(): show_friends(show_online), 640).name = "FriendsBtn"
	var st := UiTheme.outlined(UiTheme.label(_online_msg, 22, UiTheme.GOLD, UiTheme.bold_font()), 5)
	st.name = "OnlineStatus"
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(st)
	_hook_online()
	_fade_in(root)


func _set_online_status() -> void:
	var st: Label = find_child("OnlineStatus", true, false)
	if st != null:
		st.text = _online_msg


func _hook_online() -> void:
	if not Online.room_changed.is_connected(_on_room_changed):
		Online.room_changed.connect(_on_room_changed)
		Online.failed.connect(_on_online_failed)
		Online.closed.connect(_on_online_closed)


func _on_room_changed() -> void:
	if screen != null and (screen is BattleScreen):
		return
	if find_child("Lobby", true, false) != null:
		_fill_lobby()
	elif find_child("OnlineMenu", true, false) != null or find_child("Friends", true, false) != null and _joining:
		_joining = false
		show_lobby()


var _joining := false


func _on_online_failed(text: String) -> void:
	_online_msg = text
	if screen != null and (screen is BattleScreen):
		return
	if find_child("Lobby", true, false) != null and not Online.in_room():
		show_online()
	_set_online_status()
	if find_child("Friends", true, false) != null:
		_toast(text, Color("#ff8a7a"))


## Outside a battle: a strip at the top while the room connection is being
## tried again (the battle screen has its own pause card).
var _link_layer: CanvasLayer
var _link_lbl: Label


func _on_link_changed(up: bool) -> void:
	if _link_layer != null:
		_link_layer.queue_free()
		_link_layer = null
		_link_lbl = null
	if screen != null and (screen is BattleScreen):
		return
	if up:
		_toast("Odaya yeniden bağlandın.", UiTheme.GREEN)
		return
	_link_layer = CanvasLayer.new()
	_link_layer.layer = 61
	add_child(_link_layer)
	_link_lbl = UiTheme.label("", 24, Color("#ffcf6a"), UiTheme.bold_font())
	_link_lbl.name = "LinkBanner"
	_link_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_link_lbl.add_theme_stylebox_override("normal", UiTheme.box(Color(0.1, 0.05, 0.04, 0.95), Color("#e0554a"), 3, 10, 10))
	_link_lbl.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_link_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_link_lbl.position.y = 8
	_link_layer.add_child(_link_lbl)


func _process(_delta: float) -> void:
	if _link_lbl != null:
		_link_lbl.text = "  Bağlantı koptu — yeniden bağlanılıyor…  %d. deneme · %d sn  " % [maxi(1, Online.tries), int(Online.lost_secs)]


func _on_kicked() -> void:
	if screen != null and (screen is BattleScreen):
		return
	_online_msg = "Odadan ayrıldın: bağlantın uzun süre gelmedi."
	_toast("Odadan ayrıldın: bağlantın uzun süre gelmedi.", Color("#ff8a7a"))
	if find_child("Lobby", true, false) != null:
		show_online()


func _on_online_closed() -> void:
	if _link_layer != null:
		_link_layer.queue_free()
		_link_layer = null
		_link_lbl = null
	if screen != null and (screen is BattleScreen):
		return
	if find_child("Lobby", true, false) != null:
		if _online_msg == "":
			_online_msg = "Bağlantı koptu."
		show_online()


const ST_NAMES := {"lobby": "Lobide", "match": "Maçta", "result": "Sonuç ekranında", "watch": "Maçı izliyor"}
const ST_COLORS := {"lobby": Color("#6fe07a"), "match": Color("#ffb44a"), "result": Color("#b9a98e"), "watch": Color("#7fc8ff")}


func show_lobby() -> void:
	_hook_online()
	_clear()
	var root := _ui()
	root.name = "Lobby"
	_bg.modulate = Color(0.34, 0.31, 0.3)
	var inv := Button.new()
	inv.name = "InviteFriends"
	inv.text = "Arkadaş Davet Et"
	inv.custom_minimum_size = Vector2(260, 60)
	inv.add_theme_font_size_override("font_size", 22)
	inv.pressed.connect(func():
		Sfx.play("click")
		show_friends(show_lobby))
	_top_bar(root, "ODA  %s" % Online.code, func():
		Online.leave()
		_online_msg = ""
		show_online(), inv)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 20
	body.offset_right = -20
	body.offset_top = 92
	body.offset_bottom = -16
	root.add_child(body)
	var lp := PanelContainer.new()
	lp.name = "LobbyLeft"
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 8, 14))
	body.add_child(lp)
	var rp := PanelContainer.new()
	rp.name = "LobbyMid"
	rp.custom_minimum_size.x = 400
	rp.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 8, 14))
	body.add_child(rp)
	var chat := ChatBox.new().setup(false, 380, 440)
	chat.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(chat)
	_fill_lobby()


## Refills the players and battle panels (the chat stays as it is).
func _fill_lobby() -> void:
	var lp: PanelContainer = find_child("LobbyLeft", true, false)
	var rp: PanelContainer = find_child("LobbyMid", true, false)
	if lp == null or rp == null:
		return
	for c in lp.get_children() + rp.get_children():
		c.queue_free()
	var heroes: Dictionary = GameData.defs()["heroes"]
	var lv := VBoxContainer.new()
	lv.name = "LobbyPlayers"
	lv.add_theme_constant_override("separation", 6)
	lp.add_child(lv)
	lv.add_child(UiTheme.title("OYUNCULAR  %d/%d" % [Online.players.size(), Online.MAX_MEMBERS], 26))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lv.add_child(sc)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	sc.add_child(list)
	for p in Online.players:
		var slot := int(p["s"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var hid := String(p.get("hero", "alp"))
		var ic := TextureRect.new()
		ic.texture = load("res://assets/art/portrait_%s.png" % (hid if heroes.has(hid) else "alp"))
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(40, 48)
		row.add_child(ic)
		var nv := VBoxContainer.new()
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		nv.add_theme_constant_override("separation", -4)
		var me := slot == Online.me
		var nm := UiTheme.label(String(p["name"]) + ("  (sen)" if me else "") + ("  ♛" if slot == Online.host else ""), 22,
				Color("#9fe6ff") if me else UiTheme.TEXT, UiTheme.bold_font())
		nm.clip_text = true
		nv.add_child(nm)
		nv.add_child(UiTheme.label(String(heroes[hid]["name"] if heroes.has(hid) else hid), 16, UiTheme.MUTED))
		row.add_child(nv)
		var st := String(p.get("st", "lobby"))
		var sl := UiTheme.label(ST_NAMES.get(st, st), 18, ST_COLORS.get(st, UiTheme.TEXT), UiTheme.bold_font())
		row.add_child(sl)
		list.add_child(row)
	var code := UiTheme.label("Oda kodu: %s  ·  arkadaşına gönder" % Online.code, 18, UiTheme.GOLD, UiTheme.bold_font())
	lv.add_child(code)
	# ---- the battle: level, commander, start / watch
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 10)
	rp.add_child(rv)
	rv.add_child(UiTheme.title("SAVAŞ", 26))
	var mine := Online.my_state()
	if Online.started_flag:
		var live := UiTheme.label("Maç sürüyor  ·  dalga %d" % Online.wave, 22, ST_COLORS["match"], UiTheme.bold_font())
		live.name = "LiveMatch"
		rv.add_child(live)
		if mine == "lobby":
			var w := _button(rv, "Maçı İzle", func(): Online.watch(true), 372)
			w.name = "WatchMatch"
			w.add_theme_font_size_override("font_size", 28)
			var nt := UiTheme.label("Maç bitince sonraki savaşa katılırsın.", 17, UiTheme.MUTED)
			nt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			nt.custom_minimum_size.x = 372
			rv.add_child(nt)
	if Online.of > 0 and not Online.started_flag:
		var bk := UiTheme.label("Lobiye dönen: %d / %d" % [Online.back, Online.of], 20, UiTheme.GREEN, UiTheme.bold_font())
		bk.name = "BackCount"
		rv.add_child(bk)
	var lvl := Online.level
	var ln := UiTheme.label("%d. Bölüm: %s" % [lvl, GameData.level(lvl).get("name", "")], 22, UiTheme.TEXT, UiTheme.bold_font())
	ln.name = "LobbyLevel"
	ln.clip_text = true
	ln.custom_minimum_size.x = 220
	if Online.is_host() and not Online.started_flag:
		var lrow := HBoxContainer.new()
		lrow.add_theme_constant_override("separation", 6)
		_button(lrow, "<", func(): Online.set_level(maxi(1, lvl - 1)), 60)
		ln.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ln.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lrow.add_child(ln)
		_button(lrow, ">", func(): Online.set_level(mini(Profile.reached_level(), lvl + 1)), 60)
		rv.add_child(lrow)
	else:
		rv.add_child(ln)
	var ready := mini(Online.count("lobby"), Online.MAX_PLAYERS)
	var lives := int(GameData.level(lvl).get("lives", 20))
	var desc := UiTheme.label("%d oyuncu hazır · %d harita\nOrtak kale: %d kapı, %d can" % [ready, ready, ready, lives * ready], 19, UiTheme.TEXT)
	rv.add_child(desc)
	var hb := _button(rv, "Komutan: " + String(heroes[Profile.hero]["name"]), func():
		var ids: Array = []
		for h in heroes:
			if Profile.hero_unlocked(h):
				ids.append(h)
		var i := ids.find(Profile.hero)
		Profile.choose_hero(ids[(i + 1) % ids.size()])
		Online.set_hero(Profile.hero)
		_fill_lobby(), 372)
	hb.name = "LobbyHero"
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rv.add_child(sp)
	if mine == "result" or mine == "watch":
		_button(rv, "Lobiye Dön", func(): Online.go_back(), 372).name = "BackToLobby"
	elif Online.started_flag:
		pass
	elif Online.is_host():
		var go := _button(rv, "Savaşı Başlat", func():
			if Online.count("lobby") >= 2:
				Online.start(Online.level, lives), 372)
		go.name = "LobbyStart"
		go.disabled = ready < 2
		go.add_theme_font_size_override("font_size", 30)
		var waiting := Online.count("result")
		if ready < 2:
			rv.add_child(UiTheme.label("Lobide en az 2 oyuncu gerekli.", 17, UiTheme.MUTED))
		elif waiting > 0:
			rv.add_child(UiTheme.label("%d kişi hâlâ sonuç ekranında." % waiting, 17, UiTheme.MUTED))
	else:
		var wl := UiTheme.label("Oda kurucusunun başlatması bekleniyor...", 19, UiTheme.GOLD, UiTheme.bold_font())
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		wl.custom_minimum_size.x = 372
		rv.add_child(wl)


func _on_coop_started(info: Dictionary) -> void:
	start_coop_battle(info)


func start_coop_battle(info: Dictionary, watch := false) -> void:
	_clear()
	current_level = int(info["level"])
	current_heroic = false
	var b := BattleScreen.new()
	b.name = "Battle"
	screen = b
	add_child(b)
	b.setup(current_level, false, info, watch)
	b.exit_requested.connect(_on_coop_exit)


func _on_watch_started(info: Dictionary) -> void:
	var d := info.duplicate()
	d["follow"] = 1
	for p in info.get("players", []):
		if _follow != "" and String(p.get("name", "")) == _follow:
			d["follow"] = int(p["s"])
	_follow = ""
	start_coop_battle(d, true)


func _on_coop_exit(to: String) -> void:
	if to == "lobby" and Online.in_room():
		show_lobby()
	else:
		Online.leave()
		show_menu()


## A friend calls me to their room.
func _on_invited(from: String, room: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 70
	add_child(layer)
	var p := PanelContainer.new()
	p.name = "InviteCard"
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.96), UiTheme.GOLD, 3, 10, 14))
	p.theme = UiTheme.make_theme()
	layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var l := UiTheme.label("%s seni odasına çağırıyor  (oda %s)" % [from, room], 24, UiTheme.GOLD, UiTheme.bold_font())
	v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var yes := Button.new()
	yes.name = "InviteJoin"
	yes.text = "Katıl"
	yes.custom_minimum_size = Vector2(200, 56)
	yes.pressed.connect(func():
		Sfx.play("click")
		layer.queue_free()
		if _online_gate(show_menu):
			return
		_hook_online()
		_joining = true
		show_friends(show_online)
		Online.join(room))
	row.add_child(yes)
	var no := Button.new()
	no.text = "Kapat"
	no.custom_minimum_size = Vector2(160, 56)
	no.pressed.connect(layer.queue_free)
	row.add_child(no)
	Sfx.play("star")
	await get_tree().process_frame
	var vs := get_viewport().get_visible_rect().size
	p.position = Vector2((vs.x - p.size.x) / 2.0, 20.0)
	get_tree().create_timer(30.0).timeout.connect(func():
		if is_instance_valid(layer):
			layer.queue_free())


# ---------------------------------------------------------------- friends

func show_friends(back: Callable = show_online) -> void:
	if _need_account(back):
		return
	_hook_online()
	_clear()
	var root := _ui()
	root.name = "Friends"
	_bg.modulate = Color(0.34, 0.31, 0.3)
	_top_bar(root, "ARKADAŞLAR", back)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 24
	body.offset_right = -24
	body.offset_top = 96
	body.offset_bottom = -20
	root.add_child(body)
	var lp := PanelContainer.new()
	lp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lp.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 8, 14))
	body.add_child(lp)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lp.add_child(sc)
	var list := VBoxContainer.new()
	list.name = "FriendList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 8)
	sc.add_child(list)
	list.add_child(UiTheme.label("Yükleniyor...", 22, UiTheme.MUTED))
	var rp := PanelContainer.new()
	rp.custom_minimum_size.x = 420
	rp.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 8, 14))
	body.add_child(rp)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 12)
	rp.add_child(rv)
	rv.add_child(UiTheme.title("ARKADAŞ EKLE", 26))
	var mine := UiTheme.label("Senin adın: %s\nArkadaşların seni bu adla ekler." % Profile.player_name, 19, UiTheme.TEXT)
	rv.add_child(mine)
	var le := LineEdit.new()
	le.name = "FriendName"
	le.placeholder_text = "Komutan adı"
	le.max_length = 16
	le.custom_minimum_size = Vector2(380, 60)
	le.add_theme_font_size_override("font_size", 26)
	rv.add_child(le)
	var msg := UiTheme.label("", 19, UiTheme.GOLD, UiTheme.bold_font())
	msg.name = "FriendMsg"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size.x = 380
	var refresh := func() -> void: pass
	var add := func() -> void:
		var n := NameRules.clean(le.text)
		if n.length() < 3:
			return
		msg.text = "Ekleniyor..."
		Net.friend_add(n, func(d: Dictionary):
			if not is_instance_valid(msg):
				return
			if d.get("ok", false):
				msg.text = "%s arkadaşın oldu." % String(d["name"])
				le.text = ""
				_fill_friends(list, msg)
			else:
				msg.text = String(d.get("error", "Olmadı."))
				Sfx.play("deny"))
	le.text_submitted.connect(func(_t): add.call())
	_button(rv, "Ekle", add, 380).name = "FriendAdd"
	rv.add_child(msg)
	if Online.in_room():
		rv.add_child(UiTheme.label("Odan: %s — arkadaşını \"Davet Et\" ile çağır." % Online.code, 18, UiTheme.GREEN))
	_fill_friends(list, msg)
	# keep the statuses fresh while the screen is open
	var timer := Timer.new()
	timer.wait_time = 10.0
	timer.autostart = true
	timer.timeout.connect(func(): _fill_friends(list, msg))
	root.add_child(timer)
	_fade_in(root)


func _fill_friends(list: VBoxContainer, msg: Label) -> void:
	Net.friends(func(d: Dictionary):
		if not is_instance_valid(list):
			return
		for c in list.get_children():
			c.queue_free()
		if not d.get("ok", false):
			list.add_child(UiTheme.label(String(d.get("error", "Sunucuya ulaşılamadı.")), 20, Color("#ff8a7a")))
			return
		var fs: Array = d.get("friends", [])
		if fs.is_empty():
			var e := UiTheme.label("Henüz arkadaşın yok. Sağdan adıyla ekle.", 22, UiTheme.MUTED)
			list.add_child(e)
		var heroes: Dictionary = GameData.defs()["heroes"]
		for f in fs:
			var row := HBoxContainer.new()
			row.name = "F_" + String(f["name"])
			row.add_theme_constant_override("separation", 8)
			var dot := UiTheme.label("●", 22, Color("#6fe07a") if bool(f["online"]) else Color("#6a6258"))
			row.add_child(dot)
			var nv := VBoxContainer.new()
			nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			nv.add_theme_constant_override("separation", -4)
			var nm := UiTheme.label(String(f["name"]), 22, UiTheme.TEXT, UiTheme.bold_font())
			nm.clip_text = true
			nv.add_child(nm)
			var st := String(f.get("state", "off"))
			var stxt: String = Net.STATE_NAMES.get(st, st)
			if st == "off":
				var ago := int(f.get("ago", 0))
				stxt += "  ·  " + ("hiç girmedi" if ago > 3600 * 24 * 365 * 10 else _fmt_secs(ago) + " önce")
			elif String(f.get("room", "")) != "":
				stxt += "  ·  oda " + String(f["room"])
			var hid := String(f.get("hero", ""))
			if heroes.has(hid):
				stxt += "  ·  " + String(heroes[hid]["name"])
			nv.add_child(UiTheme.label(stxt, 16, ST_COLORS.get(st, UiTheme.MUTED) if st != "menu" else UiTheme.GREEN))
			row.add_child(nv)
			var room := String(f.get("room", ""))
			var fname := String(f["name"])
			if st == "match" and room != "" and room != Online.code:
				var w := _button(row, "Maçını İzle", func():
					_follow = fname
					_hook_online()
					Online.join(room, true), 190)
				w.name = "Watch_" + fname
			elif st == "match" and room != "" and room == Online.code and Online.my_state() == "lobby":
				var w2 := _button(row, "Maçını İzle", func():
					_follow = fname
					Online.watch(true), 190)
				w2.name = "Watch_" + fname
			if st == "lobby" and room != "" and room != Online.code:
				_button(row, "Katıl", func():
					if _online_gate(show_menu):
						return
					_hook_online()
					_joining = true
					Online.join(room), 120).name = "Join_" + fname
			if Online.in_room() and bool(f["online"]) and room != Online.code:
				_button(row, "Davet Et", func():
					Net.invite(fname, func(r: Dictionary):
						if is_instance_valid(msg):
							msg.text = ("%s davet edildi." % fname) if r.get("ok", false) else String(r.get("error", "")))
					, 150).name = "Invite_" + fname
			var rm := _button(row, "Sil", func():
				Net.friend_remove(fname, func(_r): _fill_friends(list, msg)), 80)
			rm.name = "Remove_" + fname
			rm.add_theme_color_override("font_color", Color("#e0554a"))
			list.add_child(row))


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
	var ub := _button(bottom, "Kule Geliştirmeleri  (%d★ boşta)" % Profile.free_stars(), func(): show_upgrades(show_campaign), 420)
	_attention(ub, Profile.any_upgrade_buyable())
	var tmp := Battle.new(GameData.defs(), GameData.level(1), {}, 1, {"hero_xp": Profile.hero_xp, "hero": Profile.hero})
	_button(bottom, "%s  ·  %d. seviye" % [tmp.hd["name"], tmp.hero_level], func(): show_heroes(Profile.hero, show_campaign), 360)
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
		var st := _star_icon(i < Profile.level_stars(n), 28)
		if not unlocked:
			st.modulate = Color(1, 1, 1, 0.45)
		stars.add_child(st)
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
	var v := _framed_box(root, 1000)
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
	var l2 := UiTheme.label("%d dalga  ·  başlangıç %d altın  ·  20 can" % [(lv["waves"] as Array).size(), lv["start_gold"]], 20, UiTheme.MUTED)
	info.add_child(l2)
	var al := Battle.unlocks_for(defs, n)
	var tn := []
	for k in ["barracks", "archer", "catapult", "mage"]:
		if (al["towers"] as Array).has(k):
			tn.append("%s %s" % [defs["towers"][k]["name"], ["I", "II", "III"][int(al["caps"][k]) - 1]])
	var extra := ""
	if al["skills"]:
		extra = "  (uzmanlaşma + yetenekler)"
	elif al["evolve"]:
		extra = "  (uzmanlaşma)"
	var lt := UiTheme.rich("Kuleler: **%s**%s" % [", ".join(tn), extra], 20, 380.0)
	lt.name = "LevelTowers"
	info.add_child(lt)
	var diff: Dictionary = defs["rules"]["difficulty"]
	var l3 := UiTheme.label("Zorluk: %s (düşman canı ×%.2f)" % [diff[Profile.difficulty]["name"], diff[Profile.difficulty]["hp"]], 20, UiTheme.MUTED)
	info.add_child(l3)
	v.add_child(_enemy_strip(kinds, defs))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	v.add_child(row)
	_button(row, "Geri", show_campaign, 200)
	var play := _button(row, "Savaş", func(): _start_checked(n, false), 320)
	play.name = "Play%d" % n
	var hr: Dictionary = defs["rules"]["heroic"]
	var hb := _button(row, "Kahramanlık", func(): _start_checked(n, true), 300)
	hb.name = "Heroic%d" % n
	hb.disabled = not Profile.heroic_unlocked(n)
	var note := UiTheme.label(("Kahramanlık: en zor %d dalga, tek can, +1 yıldız." % int(hr["waves"])) +
			("" if Profile.heroic_unlocked(n) else " (3 yıldızla açılır)") + (" ✓ Kazanıldı" if Profile.heroic_won(n) else ""),
			18, UiTheme.MUTED)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(note)
	_fade_in(root)


## The enemies of a level as portraits with their names; bosses stand in red.
func _enemy_strip(kinds: Array, defs: Dictionary) -> Control:
	var strip := GridContainer.new()
	strip.name = "EnemyStrip"
	strip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	strip.add_theme_constant_override("h_separation", 6)
	strip.add_theme_constant_override("v_separation", 6)
	strip.columns = kinds.size() if kinds.size() <= 10 else (kinds.size() + 1) / 2
	var w := 94.0
	for k in kinds:
		var boss: bool = defs["enemies"][k].get("boss", false)
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(w, 0)
		card.add_theme_stylebox_override("panel", UiTheme.box(Color("#3a1712") if boss else Color("#221a14"),
				Color("#d8402e") if boss else UiTheme.BRONZE, 2, 5, 4))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		card.add_child(cv)
		var pic := TextureRect.new()
		pic.texture = Atlas.ui(k + "_i0")
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		pic.custom_minimum_size = Vector2(0, 60 if kinds.size() <= 10 else 46)
		cv.add_child(pic)
		var nm := UiTheme.label(String(defs["enemies"][k]["name"]), 13, Color("#ffb0a0") if boss else UiTheme.TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.custom_minimum_size = Vector2(w - 12.0, 34)
		cv.add_child(nm)
		strip.add_child(card)
	return strip


func show_hero() -> void:
	show_heroes()


var hero_view := ""          # commander shown on the Komutanlar screen
var _hero_back: Callable


func show_heroes(id := "", back: Callable = Callable()) -> void:
	if back.is_valid():
		_hero_back = back
	elif id == "":
		_hero_back = show_menu
	hero_view = id if id != "" else (hero_view if hero_view != "" else Profile.hero)
	_clear()
	Sfx.music("music_menu")
	var root := _ui()
	_bg.modulate = Color(0.32, 0.3, 0.3)
	_top_bar(root, "KOMUTANLAR", _hero_back)
	var defs: Dictionary = GameData.defs()
	var heroes: Dictionary = defs["heroes"]
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 18)
	body.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	body.offset_left = 24
	body.offset_right = -24
	body.offset_top = 92
	body.offset_bottom = -16
	root.add_child(body)
	# ---- left: the four commanders
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	body.add_child(list)
	for hid in heroes:
		list.add_child(_hero_tab(hid))
	# ---- middle: big portrait on its pedestal, gently breathing
	var hd: Dictionary = heroes[hero_view]
	var col := Color(String(hd.get("color", "#e0bb57")))
	var mid := Control.new()
	mid.custom_minimum_size = Vector2(330, 0)
	body.add_child(mid)
	var glow := TextureRect.new()
	glow.texture = Atlas.ui("glow")
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.size = Vector2(330, 330)
	glow.position = Vector2(0, 100)
	glow.modulate = Color(col, 0.45)
	glow.pivot_offset = glow.size / 2
	mid.add_child(glow)
	var por := TextureRect.new()
	por.name = "Portrait"
	por.texture = load("res://assets/art/portrait_%s.png" % hero_view)
	por.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	por.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	por.size = Vector2(330, 404)
	por.position = Vector2(0, 80)
	mid.add_child(por)
	var unlocked := Profile.hero_unlocked(hero_view)
	if not unlocked:
		por.modulate = Color(0.25, 0.25, 0.28)
	var bob := por.create_tween().set_loops()
	bob.tween_property(por, "position:y", 72.0, 1.6).set_trans(Tween.TRANS_SINE)
	bob.tween_property(por, "position:y", 80.0, 1.6).set_trans(Tween.TRANS_SINE)
	var pulse := glow.create_tween().set_loops()
	pulse.tween_property(glow, "scale", Vector2.ONE * 1.08, 1.6).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(glow, "scale", Vector2.ONE * 0.95, 1.6).set_trans(Tween.TRANS_SINE)
	por.modulate.a = 0.0
	por.create_tween().tween_property(por, "modulate:a", 1.0, 0.3)
	# ---- right: details
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.08, 0.06, 0.05, 0.9), UiTheme.BRONZE, 2, 8, 16))
	body.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var starred := Profile.star_heroes()
	var tmp := Battle.new(defs, GameData.level(1), Profile.mods(), 1, {"hero": hero_view, "hero_xp": Profile.xp_of(hero_view), "hero_star": starred})
	var nm := UiTheme.title(("★ " if starred else "") + UiTheme.upper(String(hd["name"])), 36, col.lerp(UiTheme.GOLD, 0.35))
	v.add_child(nm)
	v.add_child(UiTheme.label("%s  ·  %s" % [hd["title"], "  ·  ".join(hd.get("tags", []))], 19, UiTheme.MUTED, UiTheme.bold_font()))
	var story := UiTheme.label(String(hd.get("story", "")), 19, UiTheme.TEXT)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size.x = 380
	v.add_child(story)
	# level and experience bar
	var th: Array = defs["rules"]["hero_xp"]
	var xp := Profile.xp_of(hero_view)
	var lv := tmp.hero_level
	var lo := 0 if lv <= 1 else int(th[lv - 2])
	var hi := int(th[lv - 1]) if lv - 1 < th.size() else lo
	var xl := UiTheme.label("Seviye %d / 10   ·   %s" % [lv, "en üst seviye" if hi == lo else "%d / %d deneyim" % [xp, hi]], 21,
			UiTheme.GOLD, UiTheme.bold_font())
	v.add_child(xl)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 14)
	bar.value = 100.0 if hi == lo else 100.0 * float(xp - lo) / float(hi - lo)
	var fill := StyleBoxFlat.new()
	fill.bg_color = col.lerp(UiTheme.GOLD, 0.4)
	fill.set_corner_radius_all(4)
	var bgsb := StyleBoxFlat.new()
	bgsb.bg_color = Color(0.2, 0.16, 0.12)
	bgsb.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", bgsb)
	v.add_child(bar)
	var h := tmp.hero
	var reach := "yakın dövüş" if String(hd["role"]) == "melee" else "menzil %d" % int(hd["range"])
	var dtype: String = {"phys": "fiziksel", "magic": "büyü"}.get(String(hd.get("dtype", "phys")), "fiziksel")
	v.add_child(UiTheme.rich("Can **%d**  ·  Hasar **%d-%d** (%s)  ·  Zırh **%%%d**  ·  %s" % [int(h.max_hp * Battle.SHOW), int(h.dmg.x * Battle.SHOW), int(h.dmg.y * Battle.SHOW),
			dtype, int(h.armor * 100), reach], 19, 470.0))
	if hd.has("heal"):
		var hl: Dictionary = hd["heal"]
		v.add_child(UiTheme.rich("Yakındaki yaralı dosta her %.1f sn'de **%d can** basar; iyileştireceği kimse yoksa **saldırır**." % [
				float(hl["every"]), int((float(hl["amt"]) + float(hl["grow"]) * (lv - 1)) * Battle.SHOW)], 18, 470.0, UiTheme.MUTED))
	for sid in hd["skills"]:
		var sk: Dictionary = hd["skills"][sid]
		var r := tmp.hero_skill_rank(sid)
		var pips := "●".repeat(r) + "○".repeat(3 - r)
		var at: Array = sk["at"]
		var when := "seviye %s" % "/".join(at.map(func(x): return str(int(x))))
		var line := "**%s**  %s   (%s · %d güç)\n%s" % [sk["name"], pips, when, int(tmp.hero_skill_cost(sid)), sk["desc"]]
		var rt := UiTheme.rich(line, 18, 470.0, UiTheme.TEXT if r > 0 else UiTheme.MUTED)
		v.add_child(rt)
	if starred:
		v.add_child(UiTheme.rich("**★ Yıldızlı komutan:** yetenekler yarı güçle dolar, **%d sn**'de doğar, altın efektler." % int(tmp.hero_respawn()), 17, 470.0, UiTheme.GREEN))
	else:
		v.add_child(UiTheme.rich("Yeniden doğma **%d sn**. **★ Yıldızlı** komutan (abonelik): yetenekler yarı güçle dolar, yarı sürede doğar." % int(tmp.hero_respawn()), 17, 470.0, UiTheme.MUTED))
	var sp := Control.new()
	sp.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sp)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	if not unlocked:
		var need := int(hd.get("unlock", 0))
		var lk := _button(row, "%d. bölümü kazan" % need, func(): pass, 245)
		lk.disabled = true
	elif Profile.hero == hero_view:
		var sel := _button(row, "✓ Seçili komutan", func(): pass, 245)
		sel.disabled = true
		sel.add_theme_color_override("font_disabled_color", UiTheme.GREEN)
	else:
		var choose := _button(row, "Bu komutanı seç", func():
			Profile.choose_hero(hero_view)
			Sfx.play("upgrade")
			Sfx.voice(hero_view, "hi")
			show_heroes(hero_view), 245)
		choose.name = "ChooseHero"
		choose.add_theme_color_override("font_color", UiTheme.GOLD)
	if unlocked and lv < 10:
		var left := Profile.ads_left("train")
		var tr := _button(row, "Reklamla eğit: +%d deneyim\n(bugün %d hak)" % [Profile.TRAIN_XP, left], func():
			var who := hero_view
			AdService.show_rewarded("train", func():
				Profile.train_hero(who, Profile.TRAIN_XP)
				Sfx.play("level_up")
				show_heroes(who)), 245)
		tr.name = "TrainHero"
		tr.add_theme_font_size_override("font_size", 17)
		tr.disabled = left <= 0 or not AdService.can_show("train")
	_fade_in(root)


func _hero_tab(hid: String) -> Control:
	var hd: Dictionary = GameData.defs()["heroes"][hid]
	var b := Button.new()
	b.name = "Hero_" + hid
	b.custom_minimum_size = Vector2(250, 128)
	b.toggle_mode = true
	b.button_pressed = hid == hero_view
	var h := HBoxContainer.new()
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 8
	h.add_theme_constant_override("separation", 8)
	b.add_child(h)
	var pic := TextureRect.new()
	pic.texture = load("res://assets/art/portrait_%s.png" % hid)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(92, 112)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pic)
	var tv := VBoxContainer.new()
	tv.alignment = BoxContainer.ALIGNMENT_CENTER
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tv)
	var col := Color(String(hd.get("color", "#e0bb57"))).lerp(UiTheme.GOLD, 0.35)
	tv.add_child(UiTheme.label(String(hd["name"]), 22, col, UiTheme.bold_font()))
	var tmp := Battle.new(GameData.defs(), GameData.level(1), {}, 1, {"hero": hid, "hero_xp": Profile.xp_of(hid)})
	var sub := "%s  ·  Sv. %d" % [hd["title"], tmp.hero_level]
	if not Profile.hero_unlocked(hid):
		sub = "Kilitli: %d. bölüm" % int(hd.get("unlock", 0))
		pic.modulate = Color(0.3, 0.3, 0.32)
	elif Profile.hero == hid:
		sub += "  ✓"
	tv.add_child(UiTheme.label(sub, 18, UiTheme.MUTED))
	for c in tv.get_children():
		(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.pressed.connect(func():
		Sfx.play("click")
		show_heroes(hid))
	return b


# ---------------------------------------------------------------- upgrades

var _up_back: Callable


func show_upgrades(back: Callable = Callable()) -> void:
	if back.is_valid():
		_up_back = back
	elif not _up_back.is_valid():
		_up_back = show_menu
	_clear()
	var root := _ui()
	var free := HBoxContainer.new()
	var si := TextureRect.new()
	si.texture = Atlas.ui("ic_star")
	si.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	si.custom_minimum_size = Vector2(40, 40)
	free.add_child(si)
	free.add_child(UiTheme.outlined(UiTheme.label("%d boşta" % Profile.free_stars(), 28, UiTheme.GOLD, UiTheme.bold_font()), 6))
	_top_bar(root, "KULE GELİŞTİRMELERİ", func():
		var b := _up_back
		_up_back = Callable()
		b.call(), free)
	var hint := UiTheme.outlined(UiTheme.label("Yıldızlarını harca: kademeler bölüm ilerledikçe açılır, istediğin sırayla alınır; her bölümde geçerli.", 20, UiTheme.TEXT), 5)
	hint.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	hint.offset_top = 84
	hint.offset_bottom = 112
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(hint)
	var sc := ScrollContainer.new()
	sc.name = "UpgradeScroll"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.scroll_deadzone = 12
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.offset_left = 24
	sc.offset_right = -24
	sc.offset_top = 112
	sc.offset_bottom = -80
	root.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	sc.add_child(v)
	var ups: Dictionary = GameData.defs()["upgrades"]
	for line in ups:
		var u: Dictionary = ups[line]
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.06, 0.92), UiTheme.BRONZE, 2, 6, 4))
		p.mouse_filter = Control.MOUSE_FILTER_PASS
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 8)
		p.add_child(h)
		var ic := TextureRect.new()
		ic.texture = Atlas.ui(u.get("icon", "ic_star"))
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(38, 38)
		h.add_child(ic)
		var nm := UiTheme.label(u["name"], 22, UiTheme.GOLD, UiTheme.bold_font())
		nm.custom_minimum_size = Vector2(150, 0)
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(nm)
		for tier in u["tiers"]:
			var tc := _tier_card(tier)
			tc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			h.add_child(tc)
		v.add_child(p)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	row.offset_top = -74
	row.offset_bottom = -10
	root.add_child(row)
	_button(row, "Kapat", func():
		var b := _up_back
		_up_back = Callable()
		b.call(), 240).name = "UpgradesClose"
	_button(row, "Sıfırla (yıldızları geri al)", func():
		Profile.reset_upgrades()
		show_upgrades(), 380)


var _card_styles := {}


func _tier_card(tier: Dictionary) -> Control:
	var id: String = tier["id"]
	var have: bool = Profile.owned.get(id, false)
	var b := Button.new()
	b.custom_minimum_size = Vector2(250, 42)
	b.clip_text = true
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_constant_override("line_spacing", -3)
	b.mouse_filter = Control.MOUSE_FILTER_PASS   # a drag on a card scrolls the list
	if _card_styles.is_empty():
		var th := UiTheme.make_theme()
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb := (th.get_stylebox(st, "Button") as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			sb.content_margin_left = 10
			sb.content_margin_right = 10
			_card_styles[st] = sb
	for st in _card_styles:
		b.add_theme_stylebox_override(st, _card_styles[st])
	var stars := "★".repeat(int(tier["cost"]))
	if have:
		b.text = "✓ %s\n%s" % [tier["name"], tier["desc"]]
		b.disabled = true
		b.add_theme_color_override("font_disabled_color", Color("#9be07a"))
	elif Battle.upgrade_need(GameData.defs(), String(Profile.upgrade_tiers()[id]["line"]), int(Profile.upgrade_tiers()[id]["i"])) > Profile.reached_level():
		var need := Battle.upgrade_need(GameData.defs(), String(Profile.upgrade_tiers()[id]["line"]), int(Profile.upgrade_tiers()[id]["i"]))
		b.text = "%s %s\n%d. bölümde açılır" % [stars, tier["name"], need]
		b.icon = Atlas.ui("ic_lock")
		b.expand_icon = false
		b.add_theme_constant_override("icon_max_width", 22)
		b.disabled = true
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
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	for it in [["Müzik", "music_on"], ["Ses efektleri", "sfx_on"], ["Komutan sesleri", "voice_on"]]:
		var b := _button(row, "", func(): pass, 256)
		b.name = "Toggle_" + it[1]
		b.add_theme_font_size_override("font_size", 22)
		var upd := func(): b.text = "%s: %s" % [it[0], "Açık" if Profile.get(it[1]) else "Kapalı"]
		upd.call()
		b.pressed.connect(func():
			Profile.set(it[1], not Profile.get(it[1]))
			Profile.save()
			Sfx.refresh_music()
			upd.call())
	_button(v, "Komutan adı: " + Profile.player_name, func(): show_rename(show_settings), 520).name = "RenameBtn"
	if Profile.account:
		_button(v, "Başka hesapla giriş yap", func(): show_account(show_settings, false, true), 520).name = "SwitchAccount"
		if Net.is_admin:
			var ab := _button(v, "Yönetici Paneli", func(): AdminPanel.new(self).show_list(), 520)
			ab.name = "AdminBtn"
			ab.add_theme_color_override("font_color", AdminPanel.RED)
	else:
		_button(v, "Hesap oluştur / giriş yap (bulut kayıt)", func(): show_account(show_settings), 520).name = "AccountBtn"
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
	var l := UiTheme.label("Oyun, harita ve karakter çizimleri bu proje için özgün olarak üretildi.\n\n"
			+ "Ses efektleri, komutan sesleri ve savaş müziği: ElevenLabs ile üretildi\n"
			+ "Menü müziği (CC0): RandomMind - The Bard's Tale\n"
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
	var fresh := fresh_hero()
	if fresh != "":
		show_hero_unlock(fresh, func(): _go_after_battle(to))
		return
	_go_after_battle(to)


## A commander that the battle just won has unlocked and that has not been shown yet.
func fresh_hero() -> String:
	var heroes: Dictionary = GameData.defs()["heroes"]
	for hid in heroes:
		var need := int(heroes[hid].get("unlock", 0))
		if need > 0 and need == current_level and Profile.hero_unlocked(hid) and not Profile.seen.has("hero:" + hid):
			return hid
	return ""


func _go_after_battle(to: String) -> void:
	match to:
		"retry":
			start_battle(current_level, current_heroic)
		"home":
			show_menu()
		_:
			show_campaign()


func battle() -> BattleScreen:
	return screen as BattleScreen


# ---------------------------------------------------------------- new commander

## Full-screen reveal after the level-end ad: a flash, light rays, the portrait
## rising out of shadow, the name and skills, and a war-horn fanfare.
func show_hero_unlock(hid: String, then: Callable) -> void:
	Profile.seen["hero:" + hid] = true
	Profile.save()
	_clear()
	Sfx.music("music_menu")
	Sfx.play("hero_unlock", 0.0)
	var hd: Dictionary = GameData.defs()["heroes"][hid]
	var col := Color(String(hd.get("color", "#e0bb57")))
	var root := _ui()
	root.name = "HeroUnlock"
	var line := root.create_tween()
	line.tween_interval(2.0)   # after the fanfare's first hit
	line.tween_callback(Sfx.voice.bind(hid, "hi"))
	_bg.modulate = Color(0.16, 0.14, 0.13)
	var stage := Control.new()
	stage.set_anchors_preset(Control.PRESET_CENTER)
	root.add_child(stage)
	var pc := Vector2(-300, 10)   # portrait centre, relative to the screen centre
	# light rays turning slowly behind the portrait
	var rays := Control.new()
	rays.size = Vector2(1400, 1400)
	rays.position = pc - rays.size / 2
	rays.pivot_offset = rays.size / 2
	rays.draw.connect(func():
		var c := rays.size / 2
		for i in 16:
			var a0 := TAU * i / 16.0
			var a1 := a0 + TAU / 40.0
			rays.draw_colored_polygon(PackedVector2Array([c, c + Vector2(cos(a0), sin(a0)) * 700.0,
					c + Vector2(cos(a1), sin(a1)) * 700.0]), Color(col.lerp(Color.WHITE, 0.3), 0.10)))
	rays.modulate.a = 0.0
	stage.add_child(rays)
	var spin := rays.create_tween().set_loops()
	spin.tween_property(rays, "rotation", TAU, 40.0).from(0.0)
	var glow := TextureRect.new()
	glow.texture = Atlas.ui("glow")
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.size = Vector2(520, 520)
	glow.position = pc - glow.size / 2
	glow.pivot_offset = glow.size / 2
	glow.modulate = Color(col, 0.0)
	stage.add_child(glow)
	var por := TextureRect.new()
	por.name = "Portrait"
	por.texture = load("res://assets/art/portrait_%s.png" % hid)
	por.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	por.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	por.size = Vector2(360, 440)
	por.position = pc - por.size / 2
	por.pivot_offset = por.size / 2
	por.scale = Vector2.ONE * 0.55
	por.modulate = Color(0, 0, 0, 0)
	stage.add_child(por)
	# glints drifting up around the portrait
	for i in 12:
		var g := TextureRect.new()
		g.texture = Atlas.ui("glow")
		g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		g.size = Vector2(22, 22)
		g.pivot_offset = g.size / 2
		g.position = pc + Vector2(randf_range(-200, 200), randf_range(-60, 230))
		g.modulate = Color(col.lerp(Color.WHITE, 0.6), 0.0)
		stage.add_child(g)
		var gt := g.create_tween().set_loops()
		gt.tween_interval(randf_range(0.2, 1.6))
		gt.tween_property(g, "modulate:a", 0.9, 0.4)
		gt.parallel().tween_property(g, "position:y", g.position.y - 120.0, 1.6)
		gt.tween_property(g, "modulate:a", 0.0, 0.5)
		gt.tween_property(g, "position:y", g.position.y, 0.01)
	# text block
	var v := VBoxContainer.new()
	v.position = Vector2(-40, -230)
	v.custom_minimum_size = Vector2(560, 0)
	v.add_theme_constant_override("separation", 10)
	stage.add_child(v)
	var kick := UiTheme.outlined(UiTheme.label("YENİ KOMUTAN SANCAĞINA KATILDI", 24, UiTheme.GOLD, UiTheme.bold_font()), 5)
	v.add_child(kick)
	var nm := UiTheme.outlined(UiTheme.title(UiTheme.upper(String(hd["name"])), 64, col.lerp(UiTheme.GOLD, 0.35)), 10)
	nm.name = "HeroName"
	v.add_child(nm)
	v.add_child(UiTheme.outlined(UiTheme.label("%s  ·  %s" % [hd["title"], "  ·  ".join(hd.get("tags", []))], 21,
			UiTheme.TEXT, UiTheme.bold_font()), 4))
	var story := UiTheme.outlined(UiTheme.label(String(hd.get("story", "")), 20, UiTheme.TEXT), 4)
	story.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story.custom_minimum_size.x = 540
	v.add_child(story)
	for sk in hd["skills"]:
		var sd: Dictionary = hd["skills"][sk]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var ic := TextureRect.new()
		ic.texture = Atlas.ui(String(sd.get("icon", "ic_hero")))
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.custom_minimum_size = Vector2(44, 44)
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(ic)
		row.add_child(UiTheme.outlined(UiTheme.label(String(sd.get("name", sk)), 24, col.lerp(Color.WHITE, 0.5), UiTheme.bold_font()), 4))
		v.add_child(row)
	var bb := HBoxContainer.new()
	bb.add_theme_constant_override("separation", 14)
	v.add_child(bb)
	_button(bb, "Komutanlara Bak", func():
		Profile.choose_hero(hid)
		show_heroes(hid, then), 260).name = "SeeHero"
	_button(bb, "Devam", then, 220).name = "HeroUnlockOk"
	var parts: Array = v.get_children()
	for c in parts:
		(c as Control).modulate.a = 0.0
	# white flash
	var flash := ColorRect.new()
	flash.color = Color(1, 0.97, 0.88, 1.0)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)
	var tw := create_tween()
	tw.tween_property(flash, "color:a", 0.0, 0.55)
	tw.parallel().tween_property(rays, "modulate:a", 1.0, 0.8)
	tw.parallel().tween_property(glow, "modulate:a", 0.55, 0.8)
	tw.parallel().tween_property(por, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(por, "modulate", Color(0.15, 0.15, 0.18, 1.0), 0.35)
	tw.tween_property(por, "modulate", Color.WHITE, 0.6)
	for i in parts.size():
		tw.parallel().tween_property(parts[i], "modulate:a", 1.0, 0.35).set_delay(0.12 * i)
	var pulse := glow.create_tween().set_loops()
	pulse.tween_property(glow, "scale", Vector2.ONE * 1.1, 1.4).set_trans(Tween.TRANS_SINE)
	pulse.tween_property(glow, "scale", Vector2.ONE * 0.94, 1.4).set_trans(Tween.TRANS_SINE)


# ---------------------------------------------------------------- subscriptions

const SUB_PERKS := [
	["Reklamsız oyun: bölüm sonu reklamı yok", "**2× hız** reklamsız, sınırsız", "Abonelik süresince geçerli"],
	["Reklamsız'ın hepsi", "**Yıldızlı komutanlar**: yetenekler yarı güçle dolar (**50 / 75**)",
		"Komutan **yarı sürede** doğar (20 sn → 10 sn)", "Altın aura, altın iz ve daha büyük yetenek efektleri"],
	["Yıldızlı Komutan'ın hepsi", "**GÜÇ** (alevli Ok Yağmuru / 4 kişilik Destek) **reklamsız**",
		"Savaş başına 3 güçlendirme, hiç reklam yok"],
]

var _subs_back := Callable()
var _subs_msg := ""


func show_subs(back: Callable = Callable()) -> void:
	if back.is_valid():
		_subs_back = back
	elif not _subs_back.is_valid():
		_subs_back = show_menu
	_clear()
	var root := _ui()
	root.name = "SubsScreen"
	_top_bar(root, "ABONELİK", func():
		var b := _subs_back
		_subs_back = Callable()
		b.call())
	var row := HBoxContainer.new()
	row.name = "SubCards"
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 16)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 20
	row.offset_right = -20
	row.offset_top = 96
	row.offset_bottom = -150
	root.add_child(row)
	var cur := Profile.sub()
	for t in [1, 2, 3]:
		row.add_child(_sub_card(t, cur))
	var foot := VBoxContainer.new()
	foot.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	foot.offset_top = -144
	foot.offset_bottom = -10
	foot.offset_left = 30
	foot.offset_right = -30
	foot.add_theme_constant_override("separation", 6)
	root.add_child(foot)
	var msg := UiTheme.outlined(UiTheme.label(_subs_msg, 20, UiTheme.GREEN if _subs_msg.begins_with("Teşekkür") else UiTheme.GOLD, UiTheme.bold_font()), 5)
	msg.name = "SubMsg"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(msg)
	var legal := UiTheme.label("Abonelik her ay otomatik yenilenir ve Google Play hesabından ödenir. İstediğin zaman Google Play → Ödemeler ve abonelikler'den iptal edebilirsin; ödenen ay sonuna kadar avantajlar sürer. Ödüllü reklamlar (Dondur, İkinci Şans, Eğitim) isteğe bağlı kalır.", 16, UiTheme.MUTED)
	legal.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	legal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foot.add_child(legal)
	var bs := HBoxContainer.new()
	bs.alignment = BoxContainer.ALIGNMENT_CENTER
	bs.add_theme_constant_override("separation", 14)
	foot.add_child(bs)
	var rs := _button(bs, "Satın alımları geri yükle", func():
		_subs_msg = "Google Play'den kontrol ediliyor…"
		Billing.refresh()
		show_subs(), 330)
	rs.name = "SubRestore"
	rs.custom_minimum_size.y = 52
	var mg := _button(bs, "Aboneliği yönet / iptal et", func(): Billing.manage(), 330)
	mg.name = "SubManage"
	mg.custom_minimum_size.y = 52
	mg.disabled = cur <= 0
	_fade_in(root)


func _sub_card(t: int, cur: int) -> Control:
	var pc := PanelContainer.new()
	pc.name = "SubCard%d" % t
	pc.custom_minimum_size = Vector2(380, 0)
	var best := t == Profile.SUB_FULL
	var active := t == cur
	var border := UiTheme.GREEN if active else (Color("#ffd75e") if best else UiTheme.BRONZE)
	var sb := UiTheme.box(Color("#2a1d12") if not best else Color("#3a2914"), border, 3 if (active or best) else 2, 8, 14)
	if best:
		sb.shadow_color = Color(1.0, 0.8, 0.25, 0.35)
		sb.shadow_size = 10
	pc.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	pc.add_child(v)
	var hd := HBoxContainer.new()
	hd.add_theme_constant_override("separation", 4)
	v.add_child(hd)
	for i in t:
		var st := TextureRect.new()
		st.texture = Atlas.ui("ic_star")
		st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st.custom_minimum_size = Vector2(26, 26)
		hd.add_child(st)
	var nm := UiTheme.label(" " + UiTheme.upper(String(Billing.NAMES[t - 1])), 24, UiTheme.GOLD, UiTheme.bold_font())
	hd.add_child(nm)
	if best:
		var tag := UiTheme.label("  EN İYİ", 16, Color("#ffe48a"), UiTheme.bold_font())
		hd.add_child(tag)
	var pr := UiTheme.outlined(UiTheme.title(Billing.price(t), 34, UiTheme.TEXT), 6)
	pr.name = "SubPrice%d" % t
	v.add_child(pr)
	var lines := ""
	for f in SUB_PERKS[t - 1]:
		lines += "• %s\n" % f
	var rt := UiTheme.rich(lines.strip_edges(), 20, 350.0)
	rt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(rt)
	var b := Button.new()
	b.name = "SubBuy%d" % t
	b.custom_minimum_size = Vector2(0, 58)
	b.add_theme_font_size_override("font_size", 22)
	if active:
		b.text = "✓  Aktif plan"
		b.disabled = true
	elif cur > 0:
		b.text = "Bu plana geç" + ("  ↑" if t > cur else "  ↓")
	else:
		b.text = "Abone ol"
	if best and not active:
		_attention(b, true)
	b.pressed.connect(func():
		Sfx.play("click")
		_subs_msg = ""
		Billing.subscribe(t))
	v.add_child(b)
	return pc


func _on_billing_changed() -> void:
	if ui_root != null and ui_root.find_child("SubsScreen", true, false) != null:
		show_subs()


func _on_purchase_done(tier: int) -> void:
	_subs_msg = "Teşekkürler! %s aboneliğin aktif." % Billing.NAMES[tier - 1]
	Sfx.play("victory")


func _on_purchase_failed(msg: String) -> void:
	_subs_msg = msg
	_on_billing_changed()
