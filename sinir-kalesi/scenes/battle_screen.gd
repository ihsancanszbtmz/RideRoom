class_name BattleScreen
extends Node2D
## One battle: map, renderer, in-world menus, HUD and result screens.

signal exit_requested(to: String)          # "map" | "retry" | "next"

const ROMAN := ["I", "II", "III"]
const KINDS := ["archer", "barracks", "mage", "catapult"]
const KIND_ICON := {"archer": "ic_archer", "barracks": "ic_barracks", "mage": "ic_mage", "catapult": "ic_catapult", "wall": "ic_archer"}
const RING_R := 64.0
const WORLD := Vector2(1280, 720)
const MAX_STEPS := 10
const FUNDS := 100

var level_n := 1
var heroic := false
var battle: Battle
var view: BattleView
var world: Node2D
var world_ui: Control
var hud: CanvasLayer
var speed := 1
static var ungated := false   # dev tools: every tower and level open
var speed_unlocked := false   # the 2x ad was watched in this battle
var bot: BattleBot = null
var finished := false

var _acc := 0.0
var _ring: Control
var _ring_btns: Array[MedalButton] = []
var _sel_spot := -1
var _preview := ""
var _hero_sel := false
var _hero_up := true             # was my commander standing last frame
var _aim := ""
var _rally_tower: Battle.Tower = null
var _wave_btns: Array[MedalButton] = []
var _shake := 0.0
var _offset := Vector2.ZERO      # camera: world origin on screen (pan)
var _zoom := 1.0
var _touches := {}                 # finger index -> screen position
var _pinch_d := 0.0
var _pinch_c := Vector2.ZERO
var _press_pos := Vector2.ZERO
var _pressing := false
var _dragged := false
var _pinched := false
var _frost: ColorRect
var btn_boost: MedalButton
var btn_freeze: MedalButton
var btn_gold: MedalButton        # opens the gold-spell tray
var gs_tray: HBoxContainer
var gs_btns := {}                # gold spell id -> MedalButton
var btn_gs_ad: MedalButton       # rewarded ad: faster gold spells this battle
const ZOOM_MIN := 1.0
const ZOOM_MAX := 2.0
const MAP_RECT := Rect2(-160, 0, 1600, 720)   # what the painted map covers, in world units
const DRAG_START := 14.0
var _hint_step := 0

var lbl_lives: Label
var lbl_gold: Label
var lbl_wave: Label
var btn_speed: MedalButton
var btn_pause: MedalButton
var btn_hero: MedalButton
var btn_rain: MedalButton
var btn_reinf: MedalButton
var info_panel: PanelContainer
var info_title: Label
var info_body: Label
var _info_tower: Battle.Tower = null   # the tower whose record the info box shows (kept live)
var _info_tick := 0.0
var announce: Label
var funds_btn: Button
var rank_banner: PanelContainer
var overlay: Control

# ---- co-op (2-4 players): every map stacked top to bottom, mine in my slot
const STRIDE := 800.0            # world units from one player's map to the next
const IDLE_HOME := 12.0          # seconds without touching before the camera returns home
var coop := {}                   # the room's start message; empty in a solo battle
var me := 1                      # my slot (1..4)
var n_players := 1
var own_root: Node2D             # my map: background, renderer, in-world menus
var mirrors := {}                # slot -> CoopSync.Mirror
var mirror_views := {}           # slot -> BattleView
var mirror_roots := {}           # slot -> Node2D
var strip_lbls := {}             # slot -> Label over that map
var coop_cleared := false        # my map is clean, waiting for the others
var coop_hold := false           # someone's connection is gone: every map waits
var _hold_info: Array = []       # [{s, name, ms, vote, yes, need, by}] from the room
var _hold_at := 0                # ticks when _hold_info arrived
var _hold_box: Control
var _hold_key := ""              # what the box shows, to rebuild only on change
var _hold_time: Label
var _coop_gone := {}             # battle slot -> true: voted out of the battle
var _exit_shown := false
var coop_gates: Array = []       # leaks per gate (one gate per player)
var coop_down: Array = []        # walls that fell
var lbl_gates: Label
var btn_home: MedalButton        # back to my own map
var view_slot := 1                 # online: whose map fills the screen (1 = top)
var _gliding := false
var btn_up: Button
var btn_down: Button
var view_lbl: Label
var btn_trade: MedalButton       # gold to / from the others
var _snap_t := 0.0
var _idle_t := 0.0
var _cam_tw: Tween
var spectating := false          # watching a friend's battle: every map is a mirror
var chat: ChatBox
var _wave_pending := false       # asked the room for a wave, waiting for it
var _frames: MapFrames
var _back_lbl: Label             # end screen: "4/6 back in the lobby"
const COOP_PREP := 45.0          # seconds before the first wave starts by itself


func setup(n: int, p_heroic := false, p_coop := {}, p_watch := false) -> void:
	level_n = n
	heroic = p_heroic
	coop = p_coop
	spectating = p_watch and is_coop()
	if spectating:
		_setup_watch(n)
		return
	var hero_id := Profile.hero
	var seed := randi()
	if is_coop():
		heroic = false
		n_players = clampi((coop.get("players", []) as Array).size(), 1, Online.MAX_PLAYERS)
		me = clampi(Online.battle_slot(), 1, n_players)
		var mine := _coop_player(me)
		if Profile.hero_unlocked(String(mine.get("hero", ""))):
			hero_id = String(mine["hero"])
		seed = int(coop.get("seed", 1)) + me * 7919
	battle = Battle.new(GameData.defs(), GameData.level(n), Profile.mods(), seed,
			{"difficulty": Profile.difficulty, "heroic": heroic, "hero_xp": Profile.hero_xp, "hero": hero_id,
			"hero_star": Profile.star_heroes(), "gated": not ungated})
	if is_coop():
		battle.coop = true
		battle.wave_hold = true
		battle.prep_auto = COOP_PREP
		battle.max_lives = maxi(1, int(coop.get("max", battle.lives * n_players)))
		battle.lives = int(coop.get("lives", battle.max_lives))
		_init_gates()
	Atlas.ensure()
	world = Node2D.new()
	add_child(world)
	own_root = Node2D.new()
	own_root.position = Vector2(0, (me - 1) * STRIDE)
	world.add_child(own_root)
	own_root.add_child(_map_bg(n))
	view = BattleView.new()
	view.battle = battle
	own_root.add_child(view)
	world_ui = Control.new()
	world_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_ui.size = WORLD
	own_root.add_child(world_ui)
	if is_coop():
		_build_mirrors(n)
	_build_wave_buttons()
	_build_hud()
	if is_coop():
		_build_coop_hud()
		Online.message.connect(_on_coop_msg)
		Online.closed.connect(_on_coop_closed)
		Online.link_changed.connect(_on_link_changed)
		Online.kicked.connect(_on_kicked)
		Online.note("Savaş başladı: %d harita, ortak kale %d can. İlk dalga %d sn sonra ya da biri BAŞLAT deyince." % [n_players, battle.max_lives, int(COOP_PREP)])
	get_viewport().size_changed.connect(_layout)
	_layout()
	Sfx.music("music_battle")
	Sfx.ambience(String(battle.level.get("theme", "")))
	Analytics.log_event("battle_start", {"level": n})
	_refresh_hud()
	if is_coop():
		_flash_announce.call_deferred("ORTAK SAVUNMA — %d OYUNCU" % n_players, UiTheme.GOLD, 2.2)
		return
	_start_tutorial.call_deferred()
	_announce_unlocks.call_deferred()


func is_coop() -> bool:
	return not coop.is_empty()


func _map_bg(n: int) -> Sprite2D:
	var bg := Sprite2D.new()
	bg.texture = load("res://assets/art/map_%02d.jpg" % n)
	bg.centered = false
	bg.position = Vector2(-160, 0)
	bg.scale = Vector2.ONE / 1.5
	return bg


func _layout() -> void:
	_offset = _home_offset()
	_clamp_camera()


## The camera offset that centres my own map on the screen.
func _home_offset() -> Vector2:
	var vs := get_viewport_rect().size
	return ((vs - WORLD * _zoom) / 2.0).floor() - own_root.position * _zoom


## What the camera may show: the painted map, or in co-op every map stacked.
func _map_rect() -> Rect2:
	if not is_coop():
		return MAP_RECT
	if _gliding:   # on the way from one map to the next
		return Rect2(MAP_RECT.position, Vector2(MAP_RECT.size.x, STRIDE * (n_players - 1) + MAP_RECT.size.y))
	# one map fills the screen, as in a solo battle; the arrows change it
	return Rect2(MAP_RECT.position + Vector2(0, STRIDE * (view_slot - 1)), MAP_RECT.size)


## Keep the painted map covering the whole screen at any zoom/pan.
func _clamp_camera() -> void:
	var vs := get_viewport_rect().size
	var mr := _map_rect()
	var lo := vs - mr.end * _zoom
	var hi := -mr.position * _zoom
	_offset.x = (lo.x + hi.x) / 2.0 if lo.x > hi.x else clampf(_offset.x, lo.x, hi.x)
	_offset.y = (lo.y + hi.y) / 2.0 if lo.y > hi.y else clampf(_offset.y, lo.y, hi.y)
	world.position = _offset
	world.scale = Vector2.ONE * _zoom


func _zoom_at(screen_p: Vector2, z: float) -> void:
	var nz := clampf(z, ZOOM_MIN, ZOOM_MAX)
	var wp := _stack_pos(screen_p)
	_zoom = nz
	_offset = screen_p - wp * _zoom
	_clamp_camera()


## Screen point -> stacked world (all maps; my map starts at own_root.position).
func _stack_pos(screen_p: Vector2) -> Vector2:
	return (screen_p - _offset) / _zoom


## Screen point -> my own map's world space.
func to_world(screen_p: Vector2) -> Vector2:
	return _stack_pos(screen_p) - own_root.position


## Which player's map is under a screen point (1..n).
func _slot_at(screen_p: Vector2) -> int:
	if not is_coop():
		return 1
	return clampi(int(floor(_stack_pos(screen_p).y / STRIDE)) + 1, 1, n_players)


# ---------------------------------------------------------------- loop

func _process(delta: float) -> void:
	if battle == null:
		return
	if AdService.showing:
		return   # the world holds still while a rewarded ad is on screen
	var hold := _holding()
	if hold:
		_refresh_hold()
	if not finished and not spectating and not hold and battle.state == Battle.State.RUNNING:
		Profile.play_secs += delta
	if not finished and not spectating and not hold:
		_acc += minf(delta, 0.1) * speed
		var steps := 0
		while _acc >= Battle.DT and steps < MAX_STEPS:
			if bot != null:
				bot.update(Battle.DT)
			battle.step()
			_acc -= Battle.DT
			steps += 1
			_handle_events()
			if finished:
				break
	view.step_visuals(0.0 if hold else delta * (speed if not finished else 1))
	if view.shake_request > 0.0:
		_shake = maxf(_shake, view.shake_request)
		view.shake_request = 0.0
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 18.0)
		world.position = _offset + Vector2(randf_range(-_shake, _shake), randf_range(-_shake, _shake))
	else:
		world.position = _offset
	if is_coop():
		_coop_process(delta)
	if view.freeze_flash > 0.0:
		view.freeze_flash = maxf(0.0, view.freeze_flash - delta * 0.9)
	_frost.color.a = 0.32 * view.freeze_flash
	_frost.visible = _frost.color.a > 0.005
	_refresh_hud()
	if _info_tower != null and info_panel.visible:
		_info_tick += delta
		if _info_tick >= 0.5:
			_info_tick = 0.0
			if battle.towers.has(_info_tower):
				_show_tower_info(_info_tower, false)
			else:
				_info_tower = null


func _handle_events() -> void:
	for e in battle.events:
		view.on_event(e)
		match e["t"]:
			"sfx":
				Sfx.play(e["n"])
			"gold":
				Sfx.play("coin")
			"hit":
				if e.get("m", "") == "flesh" and randf() < 0.18:
					Sfx.play("hurt")
			"leak":
				_shake = maxf(_shake, 5.0)
				Sfx.play("fire_hit", 0.1, -3.0)   # the village catches fire
				if is_coop():
					Online.send({"t": "leak", "a": int(e.get("a", 1))})
			"wave":
				_on_wave(e["n"], e["boss"])
			"new_enemy":
				_introduce(e["k"])
			"level_up":
				_flash_announce("KOMUTAN %d. SEVİYE!" % e["n"], Color("#c9a0ff"))
			"hero_skill":
				_speak("s%d" % maxi(0, (battle.hd["skills"] as Dictionary).keys().find(e["id"])))
			"want_wave":
				if is_coop():
					Online.send({"t": "wave", "n": int(e["n"]), "early": bool(e.get("early", false))})
			"won":
				if is_coop():
					_on_coop_cleared()
				else:
					_on_won()
			"lost":
				_on_lost()
	battle.events.clear()


# ---------------------------------------------------------------- input

## One finger: tap (on release) or drag to pan. Two fingers: pinch to zoom.
## Mouse: wheel zooms, left-drag pans. Taps are converted to world space.
func _unhandled_input(ev: InputEvent) -> void:
	if finished or get_tree().paused:
		return
	_idle_t = 0.0
	if _cam_tw != null and _cam_tw.is_valid() and (ev is InputEventScreenTouch or ev is InputEventMouseButton):
		_cam_tw.kill()
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_touches[ev.index] = ev.position
		else:
			_touches.erase(ev.index)
		if _touches.size() >= 2:
			_pinched = true
			_pinch_start()
		return
	if ev is InputEventScreenDrag:
		_touches[ev.index] = ev.position
		if _touches.size() >= 2:
			var ps: Array = _touches.values()
			var c: Vector2 = (ps[0] + ps[1]) / 2.0
			var d: float = (ps[0] as Vector2).distance_to(ps[1])
			if _pinch_d > 1.0:
				_zoom_at(_pinch_c, _zoom * d / _pinch_d)
				_offset += c - _pinch_c
				_clamp_camera()
			_pinch_d = d
			_pinch_c = c
			get_viewport().set_input_as_handled()
		return
	if ev is InputEventMouseButton:
		match ev.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if ev.pressed:
					_zoom_at(ev.position, _zoom * 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if ev.pressed:
					_zoom_at(ev.position, _zoom / 1.12)
			MOUSE_BUTTON_LEFT:
				if ev.pressed:
					_pressing = true
					_dragged = false
					_pinched = _touches.size() >= 2
					_press_pos = ev.position
				elif _pressing:
					_pressing = false
					if not _dragged and not _pinched:
						_tap_screen(ev.position)
		get_viewport().set_input_as_handled()
	elif ev is InputEventMouseMotion:
		if _pressing and not _pinched and _touches.size() < 2:
			if not _dragged and ev.position.distance_to(_press_pos) > DRAG_START:
				_dragged = true
			if _dragged:
				_offset += ev.relative
				_clamp_camera()
		if _aim != "":
			view.aim_pos = to_world(ev.position)


func _pinch_start() -> void:
	var ps: Array = _touches.values()
	_pinch_c = (ps[0] + ps[1]) / 2.0
	_pinch_d = (ps[0] as Vector2).distance_to(ps[1])


func tap_world(p: Vector2) -> void:
	_tap(p)


## A tap: on my map it is a command; on another player's map only a gold
## spell may land there.
func _tap_screen(sp: Vector2) -> void:
	if spectating:
		_show_info("İzleme modu", "Haritaları parmağınla kaydırarak gez. ★ izlediğin haritaya döner.")
		return
	var slot := _slot_at(sp)
	if slot == me:
		_tap(to_world(sp))
		return
	_tap_other(slot, _stack_pos(sp) - Vector2(0, (slot - 1) * STRIDE))


func _tap(p: Vector2) -> void:
	if _aim.begins_with("gs:"):
		var gid := _aim.substr(3)
		var price := battle.gold_spell_price()
		_set_aim("")
		if battle.cast_gold_spell(gid, p):
			Analytics.log_event("gold_spell", {"id": gid, "price": price})
			_show_info(String(battle.gs_def(gid)["name"]) + "!", "-%d altın. Sıradaki fiyat: %d altın." % [price, battle.gold_spell_price()])
		else:
			Sfx.play("deny")
		return
	match _aim:
		"rain":
			_set_aim("")
			if battle.cast_rain(p):
				Analytics.log_event("ability", {"id": "rain"})
			else:
				Sfx.play("deny")
			return
		"reinforce":
			_set_aim("")
			if not battle.cast_reinforce(p):
				Sfx.play("deny")
			return
		"rally":
			var t := _rally_tower
			_set_aim("")
			if t != null and battle.towers.has(t) and battle.set_rally(t, p):
				_close_menus()
			else:
				Sfx.play("deny")
				_show_info("Toplanma yeri", "Bu kışlanın menzilinde yol yok.")
			return
	# a selected hero goes wherever you tap: road, grass, a tower or an empty plot
	if _hero_sel:
		if battle.hero.alive and p.distance_to(battle.hero.pos + Vector2(0, -20)) < 30.0:
			_select_hero(false)
			return
		var dest := Vector2(clampf(p.x, 20, WORLD.x - 20), clampf(p.y, 90, WORLD.y - 20))
		battle.move_hero(dest)
		_select_hero(false)
		return
	var si := _spot_at(p)
	if si >= 0:
		if si == _sel_spot:
			_close_menus()
		else:
			_open_spot(si)
		return
	if battle.hero.alive and p.distance_to(battle.hero.pos + Vector2(0, -20)) < 30.0:
		_select_hero(true)
		return
	var en := _enemy_at(p)
	_close_menus()
	if en != null:
		_show_enemy(en.kind, en)


func _enemy_at(p: Vector2) -> Battle.Enemy:
	var best: Battle.Enemy = null
	var bd := 36.0
	for e in battle.enemies:
		if not e.alive or e.under:
			continue
		var c := e.pos + Vector2(0, -26.0 if e.flying else -18.0) * float(e.def["size"])
		var d := c.distance_to(p) / sqrt(float(e.def["size"]))
		if d < bd:
			bd = d
			best = e
	return best


static func armor_word(v: float) -> String:
	if v <= 0.0:
		return "yok"
	if v <= 0.3:
		return "düşük"
	if v <= 0.6:
		return "orta"
	return "yüksek"


func _enemy_text(kind: String, e: Battle.Enemy = null) -> String:
	var d: Dictionary = battle.defs["enemies"][kind]
	var hp := "%d" % int(round(float(d["hp"]) * battle.hp_mul * Battle.SHOW))
	if e != null:
		hp = "%d / %d" % [int(ceil(e.hp * Battle.SHOW)), int(round(e.max_hp * Battle.SHOW))]
	return "%s\nCan %s  ·  Zırh: %s  ·  Büyü direnci: %s  ·  Kapıda %d can" % [d.get("desc", ""), hp,
			armor_word(float(d["armor"])), armor_word(float(d["mres"])), int(d["lives"])]


func _show_enemy(kind: String, e: Battle.Enemy = null) -> void:
	var d: Dictionary = battle.defs["enemies"][kind]
	_show_info(d["name"], _enemy_text(kind, e))
	Sfx.play("click")


## First meeting with an enemy kind: the battle stops and a card explains it.
func _introduce(kind: String) -> void:
	if Profile.seen.get(kind, false) or bot != null:
		return
	Profile.seen[kind] = true
	Profile.save()
	var d: Dictionary = battle.defs["enemies"][kind]
	var hp := int(round(float(d["hp"]) * battle.hp_mul * Battle.SHOW))
	var stats := "Can **%d**  ·  Zırh **%s**  ·  Büyü direnci **%s**  ·  Kapıda **%d** can" % [hp,
			armor_word(float(d["armor"])), armor_word(float(d["mres"])), int(d["lives"])]
	if d.get("flying", false):
		stats += "  ·  **Uçan**"
	var boss: bool = d.get("boss", false)
	_queue_card({"kicker": "BOSS GELİYOR" if boss else "YENİ DÜŞMAN", "title": d["name"], "sprite": kind + "_i0",
			"body": String(d.get("tip", d.get("desc", ""))), "stats": stats, "button": "Tamam",
			"color": Color("#e0554a") if boss else UiTheme.GOLD})


const TUTORIAL := [
	["ic_lives", "SINIR KALESİ'NE HOŞ GELDİN", "Düşmanlar **yol boyunca** kalene yürür. Kapıdan geçen her düşman **can** götürür; canların biterse **kale düşer**. Görevin onları yolda durdurmak."],
	["ic_barracks", "KULE KUR", "Yol kenarındaki **boş kule yerlerine** dokun ve bir kule seç (seçtiğin kuleye **bir kez daha dokununca** kurulur).\nİlk bölümde **Kışla** (asker çıkarıp **yolu keser**, II. seviyeye çıkar) ve **Okçu** var. **Mancınık** 2., **Büyücü** 3. bölümde açılır. Kapının iki kulesine **Sur Okçuları** kurulur."],
	["ic_gold", "ALTIN VE YÜKSELTME", "Kule kurmak **altın** ister; her düşman öldükçe altın kazanırsın. Kurduğun kuleye dokunarak onu **yükseltebilirsin**. Artan altını **Altın Büyüleri**ne harca (sağ alt). Kule seviyeleri, **uzmanlaşma** ve uzman yetenekleri bölüm bölüm açılır; kilitli düğmede kaçıncı bölümde açılacağı yazar."],
	["hero_i0", "KOMUTANIN", "Komutanına dokun, sonra **gitmesini istediğin yere** dokun. Komutan **kendiliğinden savaşır**, deneyim kazanıp **seviye atlar** ve yeteneklerini **kendiliğinden** kullanır. Ana sayfadaki **Komutanlar** bölümünden başka komutan seçebilirsin."],
	["ic_reinforce", "BÜYÜLER", "Alttaki **Takviye** düğmesine dokun, sonra haritada **hedefe** dokun: iki köylü yolu tutar. Kullandıktan sonra **dolmasını** beklersin. **Ok Yağmuru** 2. bölümde açılır."],
	["ic_wave", "SAVAŞ BAŞLASIN", "Hazır olunca yolun başındaki **boru simgesine** dokun. Dalgayı **erken çağırırsan** fazladan altın kazanırsın.\nİlk kez gördüğün her düşman için **bilgi kartı** çıkar. İyi savaşlar, komutan!"],
]


func _start_tutorial() -> void:
	if bot != null or level_n != 1 or heroic or (Profile.tutorial_done and not Profile.tutorial_forced):
		return
	var forced := Profile.tutorial_forced   # needed for online play: no skipping this time
	for i in TUTORIAL.size():
		var st: Array = TUTORIAL[i]
		_queue_card({"kicker": "EĞİTİM  %d / %d" % [i + 1, TUTORIAL.size()], "title": st[1], "sprite": st[0],
				"body": st[2], "button": "Başla" if i == TUTORIAL.size() - 1 else "İleri",
				"skip": i < TUTORIAL.size() - 1 and not forced, "tutorial": true})


## A level that opens something new says so once, with a card per unlock.
func _announce_unlocks() -> void:
	if bot != null or not battle.gated or heroic or Profile.seen.get("unlock:%d" % level_n, false):
		return
	Profile.seen["unlock:%d" % level_n] = true
	Profile.save()
	for u in battle.defs["rules"]["unlocks"]:
		if int(u["level"]) != level_n or level_n == 1:
			continue
		var before: Dictionary = Battle.unlocks_for(battle.defs, level_n - 1)["caps"]
		var raised := []
		var caps: Dictionary = u.get("caps", {})
		for k in caps:
			var td: Dictionary = battle.defs["towers"][k]
			if not before.has(k):
				_queue_card({"kicker": "YENİ KULE", "title": td["name"], "sprite": KIND_ICON[k], "body": String(td["desc"]),
						"button": "Tamam", "color": UiTheme.GREEN})
			else:
				raised.append("**%s %s**" % [td["name"], ROMAN[int(caps[k]) - 1]])
		for k in u.get("spells", []):
			var ad: Dictionary = battle.defs["abilities"][k]
			_queue_card({"kicker": "YENİ BÜYÜ", "title": ad["name"], "sprite": "ic_" + k,
					"body": "Alttaki **%s** düğmesine dokun, sonra haritada hedefe dokun." % ad["name"], "button": "Tamam", "color": UiTheme.GREEN})
		for k in u.get("gold", []):
			var gd: Dictionary = battle.defs["gold_spells"]["list"][k]
			_queue_card({"kicker": "YENİ ALTIN BÜYÜSÜ", "title": gd["name"], "sprite": gd["icon"],
					"body": "%s\nAlttaki **altın** düğmesine dokun, büyüyü seç. Bütün altın büyüleri aynı fiyattır; her kullanımda hepsi **%%10 pahalanır**." % gd["desc"],
					"button": "Tamam", "color": UiTheme.GREEN})
		if not raised.is_empty():
			_queue_card({"kicker": "YENİ SEVİYE", "title": "Kule seviyeleri yükseldi", "sprite": "ic_upgrade",
					"body": "Artık yükseltilebilir: %s. Her seviye daha çok asker, okçu ya da gülle demek." % ", ".join(raised),
					"button": "Tamam", "color": UiTheme.GREEN})
		if u.get("evolve", false):
			_queue_card({"kicker": "UZMANLAŞMA AÇILDI", "title": "Kule evrimleri", "sprite": "ic_upgrade",
					"body": "III. seviye bir kuleye dokun: **iki uzmanlıktan birini** seç (ör. Alev ya da Ayaz okçuları). Seçim kalıcıdır.", "button": "Tamam", "color": UiTheme.GREEN})
		if u.get("skills", false):
			_queue_card({"kicker": "UZMAN YETENEKLERİ", "title": "Kule yetenekleri", "sprite": "ic_star",
					"body": "Uzmanlaşmış kulelerin **iki yeteneği** var; altınla **üç kademeye** kadar yükselt.", "button": "Tamam", "color": UiTheme.GREEN})


var _cards: Array = []
var card_open := false


func _queue_card(c: Dictionary) -> void:
	_cards.append(c)
	if not card_open:
		_next_card()


func _next_card() -> void:
	for ch in overlay.get_children():
		ch.queue_free()
	if _cards.is_empty() or finished:
		_cards.clear()
		card_open = false
		get_tree().paused = false
		return
	card_open = true
	get_tree().paused = true
	_close_menus()
	var c: Dictionary = _cards.pop_front()
	var d := ColorRect.new()
	d.color = Color(0, 0, 0, 0.6)
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(d)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.09, 0.07, 0.05, 0.97), UiTheme.BRONZE_HI, 3, 10, 22))
	d.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var col: Color = c.get("color", UiTheme.GOLD)
	v.add_child(UiTheme.label(c["kicker"], 20, col, UiTheme.bold_font()))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 22)
	v.add_child(h)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", UiTheme.box(Color(0.16, 0.13, 0.1), col.darkened(0.3), 2, 8, 6))
	frame.custom_minimum_size = Vector2(190, 190)
	h.add_child(frame)
	var pic := TextureRect.new()
	pic.texture = Atlas.ui(c["sprite"])
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(176, 176)
	frame.add_child(pic)
	var r := VBoxContainer.new()
	r.add_theme_constant_override("separation", 10)
	h.add_child(r)
	r.add_child(UiTheme.title(String(c["title"]), 36, col))
	r.add_child(UiTheme.rich(c["body"], 23, 500.0))
	if c.has("stats"):
		r.add_child(UiTheme.rich(c["stats"], 19, 500.0, UiTheme.MUTED))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(row)
	if c.get("skip", false):
		var sk := _btn(row, "Eğitimi geç", func():
			_cards = _cards.filter(func(x): return not x.get("tutorial", false))
			_finish_card(c, true))
		sk.custom_minimum_size = Vector2(220, 58)
	var ok := _btn(row, c["button"], func(): _finish_card(c))
	ok.name = "CardOk"
	ok.custom_minimum_size = Vector2(220, 58)
	ok.add_theme_color_override("font_color", UiTheme.GOLD)
	p.resized.connect(func(): p.position = (get_viewport_rect().size - p.size) / 2)
	p.pivot_offset = Vector2(380, 160)
	p.scale = Vector2.ONE * 0.92
	p.modulate.a = 0.0
	var tw := p.create_tween().set_parallel()
	tw.tween_property(p, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(p, "modulate:a", 1.0, 0.18)
	Sfx.play("horn" if c.get("kicker", "") == "BOSS GELİYOR" else "click")


func _finish_card(c: Dictionary, skipped := false) -> void:
	if c.get("tutorial", false) and (skipped or c.get("button", "") == "Başla"):
		Profile.tutorial_done = true
		if not skipped:
			Profile.tutorial_full = true
			Profile.tutorial_forced = false
		Profile.save()
	_next_card()


func _spot_at(p: Vector2) -> int:
	for i in battle.spots.size():
		var s := battle.spots[i]
		if battle.spot_tower[i] == null:
			if p.distance_to(s) < 38.0:
				return i
		elif absf(p.x - s.x) < 36.0 and p.y > s.y - 88.0 and p.y < s.y + 18.0:
			return i
	return -1


# ---------------------------------------------------------------- menus

func _close_menus() -> void:
	if _ring != null:
		_ring.queue_free()
		_ring = null
	_ring_btns.clear()
	_sel_spot = -1
	_preview = ""
	view.selected_spot = -1
	view.preview_kind = ""
	view.show_rally_for = null
	_hide_info()


func _open_spot(si: int) -> void:
	_close_menus()
	_select_hero(false)
	_set_aim("")
	_sel_spot = si
	view.selected_spot = si
	Sfx.play("open")
	var c := battle.spots[si] + Vector2(0, -14)
	c.x = clampf(c.x, 130, WORLD.x - 96)
	c.y = clampf(c.y, 150, WORLD.y - 90)
	_ring = Control.new()
	_ring.position = c
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_ui.add_child(_ring)
	var t: Battle.Tower = battle.spot_tower[si]
	if t == null and battle.is_gate_spot(si):
		# a gatehouse tower: wall archers only
		if not battle.tower_allowed("wall"):
			var lw := _locked_button("ic_archer", "tower:wall", Vector2(0, -RING_R * 0.9))
			lw.tapped.connect(_on_locked_btn)
		else:
			var wb := _ring_button("ic_archer", str(battle.tower_cost("wall", 0)), "wall", Vector2(0, -RING_R * 0.9))
			wb.tapped.connect(_on_build_btn)
		_show_info("Kapı kulesi", "Sur okçuları yerleştir: normal okçunun üçte biri gücünde başlar, Kule Geliştirmeleri ile tam güce çıkar.")
	elif t == null:
		var offs := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]
		for i in KINDS.size():
			var k: String = KINDS[i]
			if not battle.tower_allowed(k):
				var lb := _locked_button(KIND_ICON[k], "tower:" + k, offs[i] * RING_R * 0.78)
				lb.tapped.connect(_on_locked_btn)
				continue
			var b := _ring_button(KIND_ICON[k], str(battle.tower_cost(k, 0)), k, offs[i] * RING_R * 0.78)
			b.tapped.connect(_on_build_btn)
		_show_info("İnşa alanı", "Bir kule seç, onaylamak için tekrar dokun.")
	elif t.kind == "wall" and t.level >= 2:
		var sellw := _ring_button("ic_sell", "+%d" % battle.sell_value(t), "sell", Vector2(0, RING_R))
		sellw.tapped.connect(_on_tower_btn)
		_show_tower_info(t, false)
	elif t.level == 2 and not battle.evolve_allowed():
		var le := _locked_button("ic_upgrade", "evolve", Vector2(0, -RING_R))
		le.tapped.connect(_on_locked_btn)
		var sell1 := _ring_button("ic_sell", "+%d" % battle.sell_value(t), "sell", Vector2(0, RING_R))
		sell1.tapped.connect(_on_tower_btn)
		if t.kind == "barracks":
			var rally1 := _ring_button("ic_rally", "", "rally", Vector2(-RING_R, 0))
			rally1.tapped.connect(_on_tower_btn)
		_show_tower_info(t, false)
	elif t.level == 2:
		# evolution: two distinct specialisations
		var names: Array = battle.defs["towers"][t.kind]["branches"].keys()
		for i in names.size():
			var br: String = names[i]
			var eb := _ring_button("ic_" + br, str(battle.evolve_cost(t.kind, br)), "evo:" + br,
					Vector2((-1 if i == 0 else 1) * RING_R * 0.72, -RING_R * 0.72))
			eb.tapped.connect(_on_tower_btn)
		var sell0 := _ring_button("ic_sell", "+%d" % battle.sell_value(t), "sell", Vector2(0, RING_R))
		sell0.tapped.connect(_on_tower_btn)
		if t.kind == "barracks":
			var rally0 := _ring_button("ic_rally", "", "rally", Vector2(-RING_R, 0))
			rally0.tapped.connect(_on_tower_btn)
		_show_info("%s III  ·  Uzmanlaşma" % battle.defs["towers"][t.kind]["name"],
				"İki yoldan birini seç. Seçim kalıcıdır; onaylamak için tekrar dokun.")
	else:
		if t.level >= 3:
			# specialised: two skills, each with three ranks bought with gold
			var sk := battle.skill_defs(t)
			for i in sk.size():
				if not battle.skills_allowed():
					var ls := _locked_button("ic_" + String(sk[i]["id"]), "skills",
							Vector2((-1 if i == 0 else 1) * RING_R * 0.72, -RING_R * 0.72))
					ls.tapped.connect(_on_locked_btn)
					continue
				var sb := _ring_button("ic_" + String(sk[i]["id"]), _skill_cap(t, i), "skill:%d" % i,
						Vector2((-1 if i == 0 else 1) * RING_R * 0.72, -RING_R * 0.72))
				sb.tapped.connect(_on_tower_btn)
		elif t.level >= battle.level_cap(t.kind):
			var lu := _locked_button("ic_upgrade", "cap:%s:%d" % [t.kind, t.level + 2], Vector2(0, -RING_R))
			lu.tapped.connect(_on_locked_btn)
		else:
			var up := _ring_button("ic_upgrade", str(battle.upgrade_cost(t)), "upgrade", Vector2(0, -RING_R))
			up.tapped.connect(_on_tower_btn)
		var sell := _ring_button("ic_sell", "+%d" % battle.sell_value(t), "sell", Vector2(0, RING_R))
		sell.tapped.connect(_on_tower_btn)
		if t.kind == "barracks":
			var rally := _ring_button("ic_rally", "", "rally", Vector2(-RING_R, 0))
			rally.tapped.connect(_on_tower_btn)
		_show_tower_info(t, false)
	var close := MedalButton.new().setup("ic_cross", 44.0, "", "close")
	close.name = "RingClose"
	close.position = Vector2(-RING_R * 1.25, -RING_R * 1.2) - Vector2(22, 22)
	close.tapped.connect(func(_b):
		Sfx.play("click")
		_close_menus())
	_ring.add_child(close)
	_update_ring()


## A choice is armed (green tick): a small red X beside it takes the tap back.
func _arm_undo(b: MedalButton) -> void:
	var old := _ring.get_node_or_null("RingUndo") if _ring != null else null
	if old != null:
		old.queue_free()
		old.name = "RingUndoOld"
	if _ring == null:
		return
	var u := MedalButton.new().setup("ic_cross", 40.0, "", "undo")
	u.name = "RingUndo"
	var rc := _ring.get_node_or_null("RingClose") as Control
	if rc != null:
		rc.visible = false   # one red X at a time: while a choice is armed it means "take it back"
	u.position = b.position + Vector2(48, -18)
	u.scale = Vector2.ONE * 0.3
	u.tapped.connect(func(_b): _undo_preview())
	_ring.add_child(u)
	u.create_tween().tween_property(u, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK)


func _undo_preview() -> void:
	if _sel_spot < 0:
		return
	Sfx.play("click")
	var si := _sel_spot
	_open_spot(si)


## Something this level does not allow yet: dimmed, with a lock and the level it opens at.
func _locked_button(icon: String, what: String, off: Vector2) -> MedalButton:
	var n := Battle.unlock_level(battle.defs, what)
	var b := _ring_button(icon, "%d. bölüm" % n, "lock:" + what, off)
	b.set_usable(false)
	var lk := TextureRect.new()
	lk.texture = Atlas.ui("ic_lock")
	lk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lk.size = Vector2(30, 30)
	lk.position = Vector2(36, -4)
	b.add_child(lk)
	return b


func _on_locked_btn(b: MedalButton) -> void:
	var what := b.key.substr(5)
	var n := Battle.unlock_level(battle.defs, what)
	var title := "Kilitli"
	var body := ""
	if what.begins_with("tower:"):
		var td: Dictionary = battle.defs["towers"][what.substr(6)]
		title = "%s  ·  kilitli" % td["name"]
		body = "%s\n%d. bölümde açılır." % [td["desc"], n]
	elif what.begins_with("cap:"):
		var parts := what.split(":")
		var tname := String(battle.defs["towers"][parts[1]]["name"])
		title = "%s %s  ·  kilitli" % [tname, ROMAN[clampi(int(parts[2]) - 1, 0, 2)]]
		body = "%s, %d. bölümden itibaren %s. seviyeye yükseltilebilir." % [tname, n, ROMAN[clampi(int(parts[2]) - 1, 0, 2)]]
	elif what == "evolve":
		title = "Uzmanlaşma kilitli"
		body = "III. seviye kuleler %d. bölümden itibaren iki uzmanlıktan birine evrilir." % n
	elif what == "skills":
		title = "Uzman yetenekleri kilitli"
		body = "Uzmanlaşmış kulelerin yetenekleri %d. bölümde açılır." % n
	Sfx.play("deny")
	_show_info(title, body)


func _ring_button(icon: String, cap: String, key: String, off: Vector2) -> MedalButton:
	var b := MedalButton.new().setup(icon, 62.0, cap, key)
	b.position = off - Vector2(31, 31)
	b.scale = Vector2.ONE * 0.2
	_ring.add_child(b)
	_ring_btns.append(b)
	var tw := b.create_tween()
	tw.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return b


func _update_ring() -> void:
	if _ring == null:
		return
	var t: Battle.Tower = battle.spot_tower[_sel_spot] if _sel_spot >= 0 else null
	for b in _ring_btns:
		match b.key:
			"upgrade":
				b.set_usable(t != null and battle.can_upgrade(t))
			"sell", "rally":
				b.set_usable(true)
			var k when k.begins_with("lock:"):
				b.set_usable(false)
			var k when k.begins_with("evo:"):
				b.set_usable(t != null and battle.can_evolve(t, k.substr(4)))
			var k when k.begins_with("skill:"):
				var i := int(k.substr(6))
				b.set_usable(t != null and battle.can_buy_skill(t, i))
				if t != null and _preview != k:
					b.caption.text = _skill_cap(t, i)
			_:
				b.set_usable(battle.gold >= battle.tower_cost(b.key, 0))


func _on_build_btn(b: MedalButton) -> void:
	var kind := b.key
	if _preview != kind:
		_preview = kind
		view.preview_kind = kind
		for o in _ring_btns:
			o.set_selected(o == b)
			if KIND_ICON.has(o.key):
				o.icon_rect.texture = Atlas.ui(KIND_ICON[o.key] if o != b else "ic_check")
		Sfx.play("click")
		_arm_undo(b)
		var td: Dictionary = battle.defs["towers"][kind]
		_show_info("%s  ·  %d altın" % [td["name"], td["cost"][0]], "%s\n%s" % [td["desc"], _stats_line(kind, 0)])
		return
	if battle.build(_sel_spot, kind) != null:
		Analytics.log_event("build", {"kind": kind, "level": level_n})
		_close_menus()
		if _hint_step == 0:
			_hint_step = 1
	else:
		Sfx.play("deny")
		_show_info("Yetersiz altın", "Düşman öldürerek ya da dalgayı erken çağırarak altın kazan.")


func _on_tower_btn(b: MedalButton) -> void:
	var t: Battle.Tower = battle.spot_tower[_sel_spot]
	if t == null:
		return
	match b.key:
		"rally":
			_rally_tower = t
			_set_aim("rally")
			view.show_rally_for = t
			Sfx.play("click")
			_show_info("Toplanma yeri", "Askerlerin bekleyeceği yere dokun.")
			if _ring != null:
				_ring.visible = false
		"upgrade":
			if t.level >= 2:
				Sfx.play("deny")
				return
			if _preview != "upgrade":
				_preview = "upgrade"
				_mark(b)
				_arm_undo(b)
				_show_tower_info(t, true)
				Sfx.play("click")
				return
			if battle.upgrade(t):
				_close_menus()
			else:
				Sfx.play("deny")
				_show_info("Yetersiz altın", "Bu geliştirme için %d altın gerekiyor." % battle.upgrade_cost(t))
		var k when k.begins_with("evo:"):
			var br := k.substr(4)
			if _preview != k:
				_preview = k
				for o in _ring_btns:
					o.set_selected(o == b)
					if o.key.begins_with("evo:"):
						o.icon_rect.texture = Atlas.ui("ic_check" if o == b else "ic_" + o.key.substr(4))
				Sfx.play("click")
				_arm_undo(b)
				var bd: Dictionary = battle.defs["towers"][t.kind]["branches"][br]
				_show_info("%s  ·  %d altın" % [bd["name"], bd["cost"]], "%s\n%s" % [bd["desc"], _branch_line(t.kind, bd)])
				return
			if battle.evolve(t, br):
				Analytics.log_event("evolve", {"kind": t.kind, "branch": br, "level": level_n})
				_close_menus()
			else:
				Sfx.play("deny")
				_show_info("Yetersiz altın", "Bu uzmanlaşma için %d altın gerekiyor." % battle.evolve_cost(t.kind, br))
		var k when k.begins_with("skill:"):
			var i := int(k.substr(6))
			var sd: Dictionary = battle.skill_defs(t)[i]
			if battle.skill_cost(t, i) < 0:
				Sfx.play("deny")
				_show_info(sd["name"] + "  ·  EN ÜST", sd["desc"])
				return
			if _preview != k:
				_preview = k
				for o in _ring_btns:
					o.set_selected(o == b)
					if o.key.begins_with("skill:"):
						var oi := int(o.key.substr(6))
						o.icon_rect.texture = Atlas.ui("ic_check" if o == b else "ic_" + String(battle.skill_defs(t)[oi]["id"]))
				Sfx.play("click")
				_arm_undo(b)
				var rk := battle.skill_rank(t, sd["id"])
				_show_info("%s %s  ·  %d altın" % [sd["name"], ["I", "II", "III"][rk], battle.skill_cost(t, i)],
						"%s\nŞu an: %d / 3. Onaylamak için tekrar dokun." % [sd["desc"], rk])
				return
			if battle.buy_skill(t, i):
				Analytics.log_event("skill", {"id": sd["id"], "rank": battle.skill_rank(t, sd["id"]), "level": level_n})
				_close_menus()
			else:
				Sfx.play("deny")
				_show_info("Yetersiz altın", "Bu yetenek için %d altın gerekiyor." % battle.skill_cost(t, i))
		"sell":
			if _preview != "sell":
				_preview = "sell"
				_mark(b)
				_arm_undo(b)
				Sfx.play("click")
				_show_info("Kuleyi sat", "Onaylamak için tekrar dokun: +%d altın." % battle.sell_value(t))
				return
			battle.sell(t)
			_close_menus()


func _skill_cap(t: Battle.Tower, i: int) -> String:
	var c := battle.skill_cost(t, i)
	var rk := battle.skill_rank(t, battle.skill_defs(t)[i]["id"])
	return "%s %d" % ["●".repeat(rk) + "○".repeat(3 - rk), c] if c > 0 else "●●●"


func _mark(b: MedalButton) -> void:
	for o in _ring_btns:
		o.set_selected(o == b)
		if o.key in ["upgrade", "sell"]:
			var ico := "ic_upgrade" if o.key == "upgrade" else "ic_sell"
			if o.key == "upgrade" and battle.upgrade_cost(battle.spot_tower[_sel_spot]) < 0:
				ico = "ic_lock"
			o.icon_rect.texture = Atlas.ui("ic_check" if o == b else ico)


func _stats_line(kind: String, lvl: int) -> String:
	var td: Dictionary = battle.defs["towers"][kind]
	match kind:
		"barracks":
			return "Asker canı %d  ·  hasar %d-%d  ·  menzil %d" % [_x(td["soldier_hp"][lvl]), _x(td["soldier_dmg"][lvl][0]),
					_x(td["soldier_dmg"][lvl][1]), td["range"][lvl]]
		_:
			var n := 1
			if td.has("archers"):
				n = int(td["archers"][lvl])
			elif td.has("shots"):
				n = int(td["shots"][lvl])
			var dps := (float(td["dmg"][lvl][0]) + float(td["dmg"][lvl][1])) / 2.0 / float(td["rate"][lvl]) * n
			var who := (" × %d okçu" % n) if td.has("archers") and n > 1 else ((" × %d gülle" % n) if n > 1 else "")
			if kind == "wall":
				var wp := battle.wall_power()
				dps *= wp
				return "Hasar %d-%d%s (gücü %s)  ·  saniyede %d hasar  ·  menzil %d" % [_x(td["dmg"][lvl][0] * wp), _x(td["dmg"][lvl][1] * wp),
						who, ["⅓", "⅔", "tam"][clampi(int(round(wp * 3.0)) - 1, 0, 2)], _x(dps), td["range"][lvl]]
			return "Hasar %d-%d%s  ·  saniyede %d hasar  ·  menzil %d" % [_x(td["dmg"][lvl][0]), _x(td["dmg"][lvl][1]), who,
					_x(dps), td["range"][lvl]]


func _branch_line(kind: String, bd: Dictionary) -> String:
	if kind == "barracks":
		return "Asker canı %d  ·  hasar %d-%d  ·  zırh %%%d" % [_x(bd["soldier_hp"]), _x(bd["soldier_dmg"][0]),
				_x(bd["soldier_dmg"][1]), int(bd["soldier_armor"] * 100)]
	var dps := (float(bd["dmg"][0]) + float(bd["dmg"][1])) / 2.0 / float(bd["rate"])
	return "Hasar %d-%d  ·  saniyede %d  ·  menzil %d" % [_x(bd["dmg"][0]), _x(bd["dmg"][1]), _x(dps), bd["range"]]


## A health or damage value from the data, in shown units (×10).
static func _x(v: Variant) -> int:
	return int(round(float(v) * Battle.SHOW))


func _show_tower_info(t: Battle.Tower, next: bool) -> void:
	var td: Dictionary = battle.defs["towers"][t.kind]
	var roman := ["I", "II", "III"]
	if t.level >= 3:
		var bd := battle.branch_def(t)
		var lines := "%s\n%s" % [bd["desc"], _branch_line(t.kind, bd)]
		for sd in battle.skill_defs(t):
			lines += "\n%s %d/3" % [sd["name"], battle.skill_rank(t, sd["id"])]
		if t.stun_t > 0.0:
			lines += "\nKaya darbesiyle sustu: %d sn" % ceili(t.stun_t)
		_show_info(bd["name"], lines + "\n" + record_text(battle, t))
		_info_tower = t
		return
	if next and t.level < 2:
		_show_info("%s %s  ·  %d altın" % [td["name"], roman[t.level + 1], battle.upgrade_cost(t)],
				"Geliştir: " + _stats_line(t.kind, t.level + 1))
	else:
		_show_info("%s %s" % [td["name"], roman[t.level]], _stats_line(t.kind, t.level) + "\n" + record_text(battle, t))
		_info_tower = t


## "1.240" style: thousands split with dots, as Turkish writes them.
static func num(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out


## What a tower (or with null, the commander) has done this battle.
static func record_text(b: Battle, t: Battle.Tower) -> String:
	var st := b.stats_of(t)
	if st.is_empty():
		return "Bu savaşta: henüz vuruş yok."
	var a := ["Bu savaşta: %s hasar" % num(int(st.get("dmg", 0)))]
	if int(st.get("kills", 0)) > 0:
		a.append("%d öldürme" % int(st["kills"]))
	if int(st.get("crit", 0)) > 0:
		a.append("%d kritik" % int(st["crit"]))
	var c := []
	for k in RECORD_KEYS:
		if int(st.get(k, 0)) > 0:
			c.append(String(RECORD_KEYS[k]) % (num(int(st[k])) if not (k == "slowed" or k == "stunned") else str(int(st[k]))))
	return "  ·  ".join(a) + ("" if c.is_empty() else "\n" + "  ·  ".join(c))


const RECORD_KEYS := {"burn": "yakma %s", "poison": "zehir %s", "bleed": "kanama %s", "zone": "yanan zemin %s",
		"chain": "sekme hasarı %s", "slowed": "%s düşman yavaşlatıldı", "stunned": "%s düşman sersemletildi",
		"taken": "askerlerin aldığı hasar %s", "healed": "%s can iyileştirildi",
		"casts": "%s kez kullanıldı", "spent": "%s altın harcandı"}


## My commander says a line; a watched battle stays silent.
func _speak(key: String) -> void:
	if not spectating:
		Sfx.voice(battle.hero_id, key)


func _select_hero(on: bool) -> void:
	_hero_sel = on and battle.hero.alive
	view.hero_selected = _hero_sel
	if _hero_sel:
		_close_menus()
		Sfx.play("click")
		_speak("sel")
		var hd: Dictionary = battle.hd
		var txt := "Seviye %d  ·  can %d  ·  hasar %d-%d. Gitmesini istediğin yere dokun." % [battle.hero_level,
				_x(battle.hero.max_hp), _x(battle.hero.dmg.x), _x(battle.hero.dmg.y)]
		for id in hd["skills"]:
			var r := battle.hero_skill_rank(id)
			txt += "\n%s: %s" % [hd["skills"][id]["name"], ("%d/3" % r) if r > 0 else "%d. seviyede açılır" % int(hd["skills"][id]["at"][0])]
		_show_info(hd["name"], txt + "\n" + record_text(battle, null).replace("askerlerin aldığı", "aldığı"))
	elif _sel_spot < 0 and _aim == "":
		_hide_info()


func _set_aim(mode: String) -> void:
	_aim = mode
	view.aim_mode = mode if mode != "rally" else ""
	if mode == "rally":
		view.aim_mode = "rally"
	if mode == "":
		view.aim_pos = Vector2(-999, -999)
		view.show_rally_for = null
		if _sel_spot < 0 and not _hero_sel:
			_hide_info()
	btn_rain.set_selected(mode == "rain")
	btn_reinf.set_selected(mode == "reinforce")


# ---------------------------------------------------------------- HUD

func _build_hud() -> void:
	hud = CanvasLayer.new()
	hud.layer = 5
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.make_theme()
	hud.add_child(root)
	_build_rank_banner(root)
	# top-left resources
	var top := PanelContainer.new()
	top.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.06, 0.88), UiTheme.BRONZE, 2, 8, 8))
	top.position = Vector2(12, 10)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	top.add_child(row)
	lbl_lives = _res(row, "ic_lives")
	lbl_gold = _res(row, "ic_gold")
	lbl_wave = _res(row, "ic_wave")
	# top-right
	btn_pause = MedalButton.new().setup("ic_pause", 64.0)
	btn_pause.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_pause.position = Vector2(-76, 8)
	btn_pause.tapped.connect(func(_b): _open_pause())
	root.add_child(btn_pause)
	btn_speed = MedalButton.new().setup("ic_speed1", 64.0)
	btn_speed.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_speed.position = Vector2(-148, 8)
	btn_speed.tapped.connect(func(_b): _toggle_speed())
	root.add_child(btn_speed)
	# bottom-left: hero and abilities
	var bl := HBoxContainer.new()
	bl.add_theme_constant_override("separation", 14)
	bl.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	bl.position = Vector2(14, -98)
	bl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bl)
	btn_hero = MedalButton.new().setup("ic_hero", 76.0, "")
	btn_hero.tapped.connect(func(_b): _select_hero(not _hero_sel))
	bl.add_child(btn_hero)
	btn_rain = MedalButton.new().setup("ic_rain", 76.0, "")
	btn_rain.tapped.connect(func(_b): _ability("rain"))
	bl.add_child(btn_rain)
	btn_reinf = MedalButton.new().setup("ic_reinforce", 76.0, "")
	btn_reinf.tapped.connect(func(_b): _ability("reinforce"))
	bl.add_child(btn_reinf)
	# rewarded-ad powers, set apart with a gap
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(6, 0)
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(gap)
	btn_boost = MedalButton.new().setup("ic_rain" if Profile.free_boost() else "ic_ad", 66.0, "GÜÇ")
	btn_boost.tapped.connect(func(_b): _on_boost())
	bl.add_child(btn_boost)
	btn_freeze = MedalButton.new().setup("ic_frost", 66.0, "DONDUR")
	btn_freeze.tapped.connect(func(_b): _on_freeze())
	bl.add_child(btn_freeze)
	# gold spells: one button opens a tray of five, all at the same rising price
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(6, 0)
	gap2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bl.add_child(gap2)
	btn_gold = MedalButton.new().setup("ic_gold", 66.0, "BÜYÜ")
	btn_gold.name = "GoldSpells"
	btn_gold.tapped.connect(func(_b): _toggle_gs_tray())
	bl.add_child(btn_gold)
	gs_tray = HBoxContainer.new()
	gs_tray.name = "GoldTray"
	gs_tray.add_theme_constant_override("separation", 12)
	gs_tray.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	gs_tray.position = Vector2(14, -200)
	gs_tray.visible = false
	root.add_child(gs_tray)
	for id in battle.gold_spell_ids():
		var gb := MedalButton.new().setup(String(battle.gs_def(id)["icon"]), 66.0, "")
		gb.name = "GS_" + id
		gb.tapped.connect(func(_b): _gold_spell(id))
		gs_tray.add_child(gb)
		gs_btns[id] = gb
	# rewarded ad: all gold-spell waits -80% for this battle
	var sep := Control.new()
	sep.custom_minimum_size = Vector2(4, 0)
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gs_tray.add_child(sep)
	btn_gs_ad = MedalButton.new().setup("ic_ad", 66.0, "-%80")
	btn_gs_ad.name = "GS_ad"
	btn_gs_ad.tapped.connect(func(_b): _on_gs_ad())
	gs_tray.add_child(btn_gs_ad)
	_frost = ColorRect.new()
	_frost.color = Color(0.6, 0.85, 1.0, 0.0)
	_frost.set_anchors_preset(Control.PRESET_FULL_RECT)
	_frost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frost.visible = false
	root.add_child(_frost)
	# info panel
	info_panel = PanelContainer.new()
	info_panel.add_theme_stylebox_override("panel", UiTheme.box(Color(0.1, 0.08, 0.06, 0.9), UiTheme.BRONZE, 2, 8, 12))
	info_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_panel.custom_minimum_size = Vector2(560, 0)
	info_panel.visible = false
	root.add_child(info_panel)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 2)
	iv.mouse_filter = Control.MOUSE_FILTER_IGNORE   # never swallow taps meant for the buttons below
	info_panel.add_child(iv)
	info_title = UiTheme.label("", 24, UiTheme.GOLD, UiTheme.bold_font())
	info_body = UiTheme.label("", 20, UiTheme.TEXT)
	info_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_body.custom_minimum_size = Vector2(532, 0)
	iv.add_child(info_title)
	iv.add_child(info_body)
	# announcements
	announce = UiTheme.outlined(UiTheme.title("", 46), 10)
	announce.set_anchors_preset(Control.PRESET_CENTER_TOP)
	announce.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	announce.position = Vector2(-400, 92)
	announce.size = Vector2(800, 70)
	announce.modulate.a = 0.0
	announce.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(announce)
	# rewarded ad: war funds before the first wave
	funds_btn = Button.new()
	funds_btn.text = "Savaş Hazinesi: +%d altın  (reklam)" % FUNDS
	funds_btn.add_theme_font_size_override("font_size", 22)
	funds_btn.position = Vector2(FUNDS_X, 12)
	funds_btn.size = Vector2(360, 52)
	funds_btn.pressed.connect(_on_funds)
	funds_btn.visible = AdService.can_show("war_funds")
	root.add_child(funds_btn)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	root.add_child(overlay)
	if level_n == 1 and Profile.battles == 0 and not spectating:
		_show_info("Sınır boyu tehlikede!", "Boş bir inşa alanına dokunup ilk kuleni kur.")


func _res(row: HBoxContainer, icon: String) -> Label:
	var ic := TextureRect.new()
	ic.texture = Atlas.ui(icon)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(36, 36)
	row.add_child(ic)
	var l := UiTheme.label("0", 28, UiTheme.TEXT, UiTheme.bold_font())
	l.custom_minimum_size = Vector2(58, 0)
	row.add_child(l)
	return l


func _refresh_hud() -> void:
	if lbl_lives == null:
		return
	lbl_lives.text = str(battle.lives)
	lbl_gold.text = str(battle.gold)
	lbl_wave.text = "%d/%d" % [battle.wave, battle.total_waves()]
	var ab: Dictionary = battle.defs["abilities"]
	btn_rain.cooldown.value = battle.rain_cd / float(ab["rain"]["cooldown"]) if battle.rain_cd > 0 else 0.0
	btn_reinf.cooldown.value = battle.reinforce_cd / float(ab["reinforce"]["cooldown"]) if battle.reinforce_cd > 0 else 0.0
	var boosted := battle.boosts > 0
	btn_rain.caption.text = str(ceili(battle.rain_cd)) if battle.rain_cd > 0 else ("ALEV" if boosted else "")
	if not battle.spell_allowed("rain"):
		btn_rain.caption.text = "%d. bölüm" % Battle.unlock_level(battle.defs, "spell:rain")
		btn_rain.set_usable(false)
	btn_reinf.caption.text = str(ceili(battle.reinforce_cd)) if battle.reinforce_cd > 0 else ("×4" if boosted else "")
	var glow := Color(1.35, 0.95, 0.6) if boosted and fmod(view.time, 1.0) < 0.6 else Color.WHITE
	btn_rain.icon_rect.self_modulate = glow
	btn_reinf.icon_rect.self_modulate = glow
	btn_boost.set_usable(battle.can_add_boost() and (Profile.free_boost() or AdService.can_show("boost")))
	btn_boost.caption.text = "HAZIR" if boosted else "GÜÇ"
	btn_freeze.set_usable(battle.can_freeze() and AdService.can_show("freeze"))
	_refresh_gold_spells()
	var h := battle.hero
	if h.alive != _hero_up:
		_hero_up = h.alive
		if not h.alive and not finished:
			_speak("die")
	if h.alive:
		btn_hero.cooldown.value = 0.0
		btn_hero.caption.text = "Sv. %d" % battle.hero_level
	else:
		btn_hero.cooldown.value = h.respawn_t / battle.hero_respawn()
		btn_hero.caption.text = str(ceili(h.respawn_t))
	btn_hero.set_selected(_hero_sel)
	if is_coop() and coop_cleared and not finished and not spectating:
		# my map is clear: the horn becomes a door out, with my stars
		for b in _wave_btns:
			b.visible = true
			if not _exit_shown:
				b.icon_rect.texture = Atlas.ui("ic_exit")
				b.caption.text = "ÇIK"
			b.scale = Vector2.ONE * (1.0 + 0.06 * sin(view.time * 4.0))
		_exit_shown = true
	var can := battle.can_call_wave() and not finished and not spectating and not _wave_pending
	for b in _wave_btns:
		if _exit_shown:
			break
		b.visible = can
		if can:
			b.caption.text = "BAŞLAT" if battle.state == Battle.State.PREP else "+%d" % battle.early_bonus()
			if is_coop() and battle.state == Battle.State.PREP:
				b.caption.text = "BAŞLAT %d" % ceili(battle.prep_auto)
			b.scale = Vector2.ONE * (1.0 + 0.06 * sin(view.time * 5.0))
	if funds_btn.visible and battle.state != Battle.State.PREP:
		funds_btn.visible = false
	if rank_banner != null and rank_banner.visible and battle.state != Battle.State.PREP and rank_banner.modulate.a >= 1.0:
		var tw := rank_banner.create_tween()
		tw.tween_property(rank_banner, "modulate:a", 0.0, 0.6)
		tw.tween_callback(rank_banner.hide)
	_update_ring()
	var vs := get_viewport_rect().size
	# right of the ability buttons so it never covers them
	var ix := maxf(vs.x / 2 - info_panel.size.x / 2 + 90, btn_gold.get_global_rect().end.x + 12.0)
	info_panel.position = Vector2(minf(ix, vs.x - info_panel.size.x - 8), vs.y - info_panel.size.y - 10)


func _refresh_gold_spells() -> void:
	var price := battle.gold_spell_price()
	var any := false
	for id in gs_btns:
		var gb: MedalButton = gs_btns[id]
		if not battle.gold_spell_allowed(id):
			gb.caption.text = "%d. bölüm" % Battle.unlock_level(battle.defs, "gold:" + id)
			gb.set_usable(false)
			gb.cooldown.value = 0.0
			continue
		any = true
		var cd := float(battle.gs_cd.get(id, 0.0))
		gb.cooldown.value = cd / float(battle.gs_cd_max.get(id, 1.0)) if cd > 0.0 else 0.0
		if id == "horn" and battle.horn_t > 0.0:
			gb.caption.text = str(ceili(battle.horn_t))
		else:
			gb.caption.text = str(ceili(cd)) if cd > 0.0 else str(price)
		gb.set_usable(battle.can_gold_spell(id))
		gb.set_selected(_aim == "gs:" + id)
	btn_gold.caption.text = str(price)
	btn_gs_ad.set_usable(battle.can_speed_gold_spells() and AdService.can_show("gs_fast"))
	btn_gs_ad.caption.text = "HIZLI" if battle.gs_fast else "-%80"
	if gs_tray.visible and info_title.text == "Altın Büyüleri":
		info_body.text = _gs_intro()
	btn_gold.set_usable(any)
	btn_gold.set_selected(gs_tray.visible)
	# spare gold and a spell to spend it on: the button glows gold
	var rich := any and battle.state == Battle.State.RUNNING and battle.gold >= price
	btn_gold.icon_rect.self_modulate = Color(1.4, 1.15, 0.6) if rich and fmod(view.time, 1.0) < 0.55 else Color.WHITE


func _toggle_gs_tray() -> void:
	_close_menus()
	_select_hero(false)
	gs_tray.visible = not gs_tray.visible
	Sfx.play("open" if gs_tray.visible else "click")
	if gs_tray.visible:
		_show_info("Altın Büyüleri", _gs_intro())
	elif _aim.begins_with("gs:"):
		_set_aim("")


func _gs_intro() -> String:
	var gsd: Dictionary = battle.defs["gold_spells"]
	return ("Hepsi aynı fiyat: %d altın; her kullanımda hepsi %%%d pahalanır (yeni savaşta sıfırlanır). Kullanılan büyü %d sn, "
			+ "diğerleri %d sn bekler. Reklam izlersen bu savaş boyunca bekleme süreleri %%%d kısalır.") % [battle.gold_spell_price(),
			roundi(float(gsd["price_up"]) * 100.0), roundi(battle.gs_wait("cooldown")), roundi(battle.gs_wait("lock")),
			roundi(float(gsd["ad_cut"]) * 100.0)]


## Rewarded ad: gold-spell waits -80% for the rest of this battle.
func _on_gs_ad() -> void:
	if not battle.can_speed_gold_spells():
		Sfx.play("deny")
		if battle.gs_fast:
			_show_info("Hızlı büyüler açık", "Bu savaş boyunca altın büyülerinin bekleme süreleri %80 kısa.")
		else:
			_show_info("Henüz değil", "Savaş başlayınca kullanılır.")
		return
	if not AdService.can_show("gs_fast"):
		Sfx.play("deny")
		_show_info("Hızlı büyüler", "Şu an reklam yok, biraz sonra tekrar dene.")
		return
	AdService.show_rewarded("gs_fast", func():
		if battle.speed_gold_spells():
			Analytics.log_event("ability", {"id": "gs_fast"})
			_show_info("Hızlı büyüler!", "Bu savaş boyunca: kullanılan büyü %d sn, diğerleri %d sn bekler." % [
					roundi(battle.gs_wait("cooldown")), roundi(battle.gs_wait("lock"))])
			_handle_events())


func _gold_spell(id: String) -> void:
	var gd := battle.gs_def(id)
	if not battle.gold_spell_allowed(id):
		Sfx.play("deny")
		_show_info(String(gd["name"]) + "  ·  kilitli", "%d. bölümde açılır.\n%s" % [Battle.unlock_level(battle.defs, "gold:" + id), gd["desc"]])
		return
	if _aim == "gs:" + id:
		_set_aim("")
		return
	var price := battle.gold_spell_price()
	if not battle.can_gold_spell(id):
		Sfx.play("deny")
		var why := "Savaş başlayınca kullanılır." if battle.state != Battle.State.RUNNING else (
				"Yeterli altın yok: %d gerekli." % price if battle.gold < price else "Biraz bekle.")
		_show_info(String(gd["name"]) + "  ·  %d altın" % price, "%s\n%s" % [gd["desc"], why])
		return
	if not bool(gd["aim"]):
		_set_aim("")
		if battle.cast_gold_spell(id, Vector2.ZERO):
			Analytics.log_event("gold_spell", {"id": id, "price": price})
			_show_info(String(gd["name"]) + "!", "%s\nSıradaki fiyat: %d altın." % [gd["desc"], battle.gold_spell_price()])
		return
	_set_aim("gs:" + id)
	Sfx.play("click")
	_show_info(String(gd["name"]) + "  ·  %d altın" % price, "%s\nHedefe dokun." % gd["desc"])


func _show_info(title_text: String, body: String) -> void:
	_info_tower = null
	info_title.text = title_text
	info_body.text = body
	info_panel.visible = true
	info_panel.size = Vector2(560, 0)
	info_panel.reset_size()


func _hide_info() -> void:
	_info_tower = null
	if info_panel != null:
		info_panel.visible = false


func _build_wave_buttons() -> void:
	for pi in battle.paths.size():
		var pl := battle.paths[pi]
		var pos := pl.pts[0]
		for q in pl.pts:
			if q.x >= 46.0:
				pos = q
				break
		var dup := false
		for b in _wave_btns:
			if b.position.distance_to(pos - Vector2(36, 50)) < 40:
				dup = true
		if dup:
			continue
		var b := MedalButton.new().setup("ic_horn", 72.0, "BAŞLAT")
		b.position = pos - Vector2(36, 50)
		b.tapped.connect(func(_x): _call_wave())
		world_ui.add_child(b)
		_wave_btns.append(b)


func _call_wave() -> void:
	if is_coop() and coop_cleared:
		_coop_quit()
		return
	if is_coop():
		# the room starts it on every map; whoever calls it early gets the bonus
		if spectating or _wave_pending or not battle.call_wave():
			return
		_wave_pending = true
		_handle_events()
		_close_menus()
		return
	if battle.call_wave():
		_close_menus()
		if battle.wave == 1:
			_hide_info()


func _ability(id: String) -> void:
	_close_menus()
	_select_hero(false)
	var ok := battle.can_rain() if id == "rain" else battle.can_reinforce()
	if not battle.spell_allowed(id):
		Sfx.play("deny")
		_show_info(String(battle.defs["abilities"][id]["name"]) + "  ·  kilitli", "%d. bölümde açılır." % Battle.unlock_level(battle.defs, "spell:" + id))
		return
	if not ok:
		Sfx.play("deny")
		if battle.state == Battle.State.PREP:
			_show_info("Henüz değil", "Yetenekler savaş başlayınca kullanılabilir.")
		return
	if _aim == id:
		_set_aim("")
		return
	_set_aim(id)
	Sfx.play("click")
	var ab: Dictionary = battle.defs["abilities"][id]
	_show_info(ab["name"], "Hedef bölgeye dokun." if id == "rain" else "Askerlerin ineceği yere dokun.")


## Rewarded ad: the next Arrow Rain falls burning, or the next Reinforcements
## bring four men instead of two. The player picks by using one of them; the
## other needs another ad.
func _on_boost() -> void:
	_close_menus()
	_select_hero(false)
	if battle.boosts > 0:
		_show_info("Güçlendirme hazır", "Sıradaki Ok Yağmuru alevli yağar YA DA sıradaki Destek 4 asker getirir. Hangisini önce kullanırsan.")
		return
	if not battle.can_add_boost():
		Sfx.play("deny")
		_show_info("Güçlendir", "Savaş başlayınca kullanılabilir." if battle.state == Battle.State.PREP else "Bu savaştaki güçlendirmeler bitti.")
		return
	if Profile.free_boost():   # Sınır Beyi subscribers: no ad
		if battle.add_boost():
			Sfx.play("upgrade")
			_handle_events()
			_show_info("Güçlendirme hazır (abonelik)", "Sıradaki Ok Yağmuru alevli yağar YA DA sıradaki Destek 4 asker getirir. Hangisini önce kullanırsan.")
		return
	if not AdService.can_show("boost"):
		Sfx.play("deny")
		_show_info("Güçlendir", "Şu an reklam yok, biraz sonra tekrar dene.")
		return
	AdService.show_rewarded("boost", func():
		if battle.add_boost():
			_handle_events()
			_show_info("Güçlendirme hazır", "Sıradaki Ok Yağmuru alevli yağar YA DA sıradaki Destek 4 asker getirir. Hangisini önce kullanırsan."))


## Rewarded ad: every enemy on the field freezes for a few seconds while the
## towers keep shooting.
func _on_freeze() -> void:
	_close_menus()
	_select_hero(false)
	if not battle.can_freeze():
		Sfx.play("deny")
		_show_info("Buz Nefesi", "Savaş başlayınca kullanılabilir." if battle.state == Battle.State.PREP else "Bu savaşta kullanıldı.")
		return
	if not AdService.can_show("freeze"):
		Sfx.play("deny")
		_show_info("Buz Nefesi", "Şu an reklam yok, biraz sonra tekrar dene.")
		return
	AdService.show_rewarded("freeze", func():
		if battle.cast_freeze():
			Analytics.log_event("ability", {"id": "freeze"})
			_handle_events())


## 2x speed: subscribers always; everyone else after one short ad per battle
## (if no ad can be shown, it is simply given).
func _toggle_speed() -> void:
	if speed == 1 and not speed_unlocked and not Profile.free_speed() and AdService.can_show("speed"):
		AdService.show_rewarded("speed", func():
			speed_unlocked = true
			_toggle_speed()
			_show_info("2× hız açık", "Bu savaş boyunca istediğin gibi aç kapa. Abonelikte 2× hız her zaman reklamsız."))
		return
	speed_unlocked = true
	speed = 2 if speed == 1 else 1
	btn_speed.icon_rect.texture = Atlas.ui("ic_speed2" if speed == 2 else "ic_speed1")
	Sfx.play("click")
	if is_coop() and not spectating:
		Online.send({"t": "speed", "x": speed})   # the whole room runs at one speed


func _on_wave(n: int, boss: bool) -> void:
	var txt := "DALGA %d / %d" % [n, battle.total_waves()]
	if boss:
		for g in battle.level["waves"][n - 1]["groups"]:
			if battle.defs["enemies"][g["e"]].get("boss", false):
				txt = UiTheme.upper(String(battle.defs["enemies"][g["e"]]["name"])) + " GELİYOR!"
	_flash_announce(txt, Color("#ff5a45") if boss else UiTheme.GOLD, 2.4 if boss else 1.4)
	if n == 1 and level_n == 1 and Profile.battles == 0:
		_show_info("Savaş başladı", "Komutanı seçip yola gönderebilir, yetenekleri sol alttan kullanabilirsin.")
		get_tree().create_timer(6.0).timeout.connect(func(): if _sel_spot < 0 and _aim == "" and not _hero_sel: _hide_info())


func _flash_announce(txt: String, col: Color, hold := 1.6) -> void:
	announce.text = txt
	announce.add_theme_color_override("font_color", col)
	var tw := create_tween()
	announce.modulate.a = 0.0
	tw.tween_property(announce, "modulate:a", 1.0, 0.25)
	tw.tween_interval(hold)
	tw.tween_property(announce, "modulate:a", 0.0, 0.5)


func _on_funds() -> void:
	if battle.state != Battle.State.PREP:
		return
	AdService.show_rewarded("war_funds", func():
		battle.gold += FUNDS
		battle.events.append({"t": "gold", "a": FUNDS, "p": Vector2(640, 360)})
		_handle_events())
	funds_btn.visible = false


# ---------------------------------------------------------------- overlays

func _dim() -> ColorRect:
	for c in overlay.get_children():
		c.queue_free()
	var d := ColorRect.new()
	d.color = Color(0, 0, 0, 0.55)
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(d)
	return d


func _panel(title_text: String, color := UiTheme.GOLD) -> VBoxContainer:
	var d := _dim()
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.custom_minimum_size = Vector2(520, 0)
	d.add_child(p)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 14)
	p.add_child(v)
	var t := UiTheme.title(title_text, 54, color)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	p.resized.connect(func(): p.position = (get_viewport_rect().size - p.size) / 2)
	return v


func _btn(v: Container, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(360, 64)
	b.pressed.connect(func():
		Sfx.play("click")
		cb.call())
	v.add_child(b)
	return b


func _open_pause() -> void:
	if finished or card_open:
		return
	Sfx.play("click")
	if is_coop():
		_open_coop_menu()
		return
	get_tree().paused = true
	var v := _panel("DURAKLATILDI")
	_btn(v, "Devam Et", _close_pause)
	_btn(v, "Savaş Raporu", _open_report).name = "ReportBtn"
	var mus := _btn(v, "", func(): pass)
	var snd := _btn(v, "", func(): pass)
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
	_btn(v, "Yeniden Başlat", func():
		get_tree().paused = false
		exit_requested.emit("retry"))
	_btn(v, "Haritaya Dön", func():
		get_tree().paused = false
		exit_requested.emit("map"))


## Battle report: every tower's (and the commander's) record in one table,
## laid over whatever panel is open; closing it returns there.
func _open_report() -> void:
	var d := ColorRect.new()
	d.name = "Report"
	d.color = Color(0, 0, 0, 0.6)
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.add_child(d)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(1060, 0)
	d.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	var t := UiTheme.title("SAVAŞ RAPORU", 40)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var g := GridContainer.new()
	g.name = "ReportGrid"
	g.columns = 5
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 2)
	v.add_child(g)
	for h in ["Birim", "Hasar", "Öldürme", "Kritik", "Etkiler"]:
		g.add_child(UiTheme.label(h, 19, UiTheme.GOLD, UiTheme.bold_font()))
	var rows := []
	for tw in battle.towers:
		rows.append([_tower_title(tw), battle.stats_of(tw)])
	if battle.hero != null:
		rows.append([String(battle.hd["name"]), battle.stats_of(null)])
	for id in battle.spell_stats:
		rows.append([String(battle.gs_def(id)["name"]) + " (büyü)", battle.spell_stats_of(id)])
	rows.sort_custom(func(x, y): return int(x[1].get("dmg", 0)) > int(y[1].get("dmg", 0)))
	var total := 0
	for r in rows:
		total += int(r[1].get("dmg", 0))
	for r in rows.slice(0, 14):
		var st: Dictionary = r[1]
		g.add_child(UiTheme.label(r[0], 18))
		g.add_child(UiTheme.label(num(int(st.get("dmg", 0))), 18, UiTheme.TEXT))
		g.add_child(UiTheme.label(str(int(st.get("kills", 0))), 18, UiTheme.TEXT))
		g.add_child(UiTheme.label(str(int(st.get("crit", 0))), 18, Color(1.0, 0.45, 0.38)))
		var c := []
		for k in RECORD_KEYS:
			if int(st.get(k, 0)) > 0:
				c.append(String(RECORD_KEYS[k]) % (num(int(st[k])) if not (k == "slowed" or k == "stunned") else str(int(st[k]))))
		var fx := UiTheme.label(", ".join(c) if not c.is_empty() else "-", 16, UiTheme.MUTED)
		fx.custom_minimum_size.x = 520
		fx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		g.add_child(fx)
	if rows.is_empty():
		v.add_child(UiTheme.label("Henüz kule kurulmadı.", 20, UiTheme.MUTED))
	var sum := UiTheme.label("Toplam hasar %s  ·  %d düşman yenildi" % [num(total), battle.kills], 20, UiTheme.TEXT)
	sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sum)
	var close := Button.new()
	close.name = "ReportClose"
	close.text = "Kapat"
	close.custom_minimum_size = Vector2(260, 58)
	close.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	close.pressed.connect(func():
		Sfx.play("click")
		d.queue_free())
	v.add_child(close)
	p.resized.connect(func(): p.position = (get_viewport_rect().size - p.size) / 2)


func _tower_title(tw: Battle.Tower) -> String:
	if tw.level >= 3:
		return String(battle.branch_def(tw)["name"])
	return "%s %s" % [battle.defs["towers"][tw.kind]["name"], ROMAN[tw.level]]


func _close_pause() -> void:
	get_tree().paused = false
	for c in overlay.get_children():
		c.queue_free()


const RANK_TITLES := {"stars": "YILDIZ", "level": "BÖLÜM", "hero": "KOMUTAN PUANI"}
const FUNDS_X := 352.0   # the war-chest button, right of the resource bar; the rank badge sits right of it

## Until the first wave: "GLOBAL KOMUTAN PUANI BİRİNCİSİ" (or a top-5 place)
## under the top bar, in gold. It fades out when the battle begins.
func _build_rank_banner(root: Control) -> void:
	var firsts: Array[String] = []
	var best: Array = Net.best_rank()
	for k in Net.BOARDS:
		if int(Net.ranks.get(k, 0)) == 1:
			firsts.append(String(RANK_TITLES[k]))
	var text := ""
	if not firsts.is_empty():
		text = "GLOBAL %s BİRİNCİSİ" % " · ".join(firsts)
	elif int(best[1]) > 0 and int(best[1]) <= 5:
		text = "GLOBAL %s SIRALAMASI: %d." % [RANK_TITLES[best[0]], int(best[1])]
	if text == "" or spectating:
		return
	var first := not firsts.is_empty()
	var col := UiTheme.GOLD if first else Color("#d8dde3")
	var line1 := "GLOBAL 1." if first else "GLOBAL %d." % int(best[1])
	var line2 := (" · ".join(firsts) if first else String(RANK_TITLES[best[0]])) + " SIRALAMASI"
	rank_banner = PanelContainer.new()
	rank_banner.name = "RankBanner"
	rank_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_banner.add_theme_stylebox_override("panel", UiTheme.box(Color(0.09, 0.06, 0.03, 0.94), col, 2, 8, 6))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rank_banner.add_child(h)
	var ic := TextureRect.new()
	ic.texture = Atlas.ui("ic_star")
	ic.custom_minimum_size = Vector2(36, 36)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(ic)
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -6)
	tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(tv)
	var l := UiTheme.label(line1, 22, col, UiTheme.title_font() if first else UiTheme.bold_font())
	l.name = "RankText"
	tv.add_child(l)
	tv.add_child(UiTheme.label(line2, 15, UiTheme.TEXT, UiTheme.bold_font()))
	root.add_child(rank_banner)
	# right of the war-chest button (or in its place once it is gone)
	rank_banner.position = Vector2(FUNDS_X + (372.0 if AdService.can_show("war_funds") and not spectating else 0.0), 10)
	rank_banner.pivot_offset = rank_banner.size / 2.0
	rank_banner.modulate.a = 0.0
	var tw := rank_banner.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(rank_banner, "modulate:a", 1.0, 0.4)
	if first:
		tw.tween_callback(func(): Sfx.play("star"))
		# a slow golden shimmer while it waits for the first wave
		var glow := rank_banner.create_tween().set_loops()
		glow.tween_property(rank_banner, "self_modulate", Color(1.25, 1.15, 0.85), 0.9).set_trans(Tween.TRANS_SINE)
		glow.tween_property(rank_banner, "self_modulate", Color.WHITE, 0.9).set_trans(Tween.TRANS_SINE)


func _on_won() -> void:
	finished = true
	_close_menus()
	var s := battle.stars()
	Profile.record_result(level_n, s, heroic)
	Profile.add_hero_xp(battle.xp_gained)
	Net.submit()   # the leaderboard follows every win
	Analytics.log_event("battle_won", {"level": level_n, "stars": s, "lives": battle.lives, "heroic": heroic,
			"difficulty": battle.difficulty})
	Sfx.music("")
	Sfx.play("victory")
	await get_tree().create_timer(1.2).timeout
	_speak("win")
	var v := _panel("KAHRAMANLIK ZAFERİ" if heroic else ("SEFER TAMAM" if level_n == GameData.LEVEL_COUNT else "ZAFER"))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(row)
	var stars_ui: Array[TextureRect] = []
	for i in (1 if heroic else 3):
		var st := TextureRect.new()
		st.texture = Atlas.ui("ic_star_empty")
		st.custom_minimum_size = Vector2(86, 86)
		st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		st.pivot_offset = Vector2(43, 43)
		row.add_child(st)
		stars_ui.append(st)
	var info := UiTheme.label("Kale ayakta: %d can  ·  %d düşman yenildi" % [battle.lives, battle.kills], 24)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	v.add_child(_xp_line())
	_adfree_note(v)
	_btn(v, "Savaş Raporu", _open_report).name = "ReportBtn"
	var home := _btn(v, "Ana Sayfa", func(): _leave("home"))
	home.name = "HomeBtn"
	home.add_theme_color_override("font_color", UiTheme.GOLD)
	for i in s:
		await get_tree().create_timer(0.35).timeout
		if not is_instance_valid(stars_ui[i]):
			return
		stars_ui[i].texture = Atlas.ui("ic_star")
		stars_ui[i].scale = Vector2.ONE * 1.6
		create_tween().tween_property(stars_ui[i], "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK)
		Sfx.play("star")


func _on_lost() -> void:
	finished = true
	_close_menus()
	Analytics.log_event("battle_lost", {"level": level_n, "wave": battle.wave, "heroic": heroic})
	if not battle.second_chance_used:
		Profile.add_hero_xp(battle.xp_gained)
		battle.xp_gained = 0
	Sfx.music("")
	Sfx.play("defeat")
	await get_tree().create_timer(1.0).timeout
	var v := _panel("KALE DÜŞTÜ", Color("#e0554a"))
	var info := UiTheme.label("Dalga %d / %d" % [battle.wave, battle.total_waves()], 24)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	v.add_child(_xp_line())
	if not battle.second_chance_used and AdService.can_show("second_chance"):
		var b := _btn(v, "İkinci Şans: +%d can  (reklam)" % int(battle.defs["rules"]["second_chance_lives"]),
				_second_chance)
		b.add_theme_color_override("font_color", UiTheme.GOLD)
	_adfree_note(v)
	_btn(v, "Savaş Raporu", _open_report).name = "ReportBtn"
	var home := _btn(v, "Ana Sayfa", func(): _leave("home"))
	home.name = "HomeBtn"
	_btn(v, "Tekrar Dene", func(): _leave("retry"))


## Leaving a finished battle: the level-end ad first (skipped in an ad-free hour).
func _leave(to: String) -> void:
	if _leaving:
		return
	_leaving = true
	AdService.show_interstitial(func(): exit_requested.emit(to))


var _leaving := false


func _adfree_note(v: Container) -> void:
	if Profile.sub() > 0:
		var ls := UiTheme.label("★ Abonelik: reklamsız", 18, UiTheme.GREEN)
		ls.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ls)
	elif Profile.is_adfree():
		var l := UiTheme.label("Reklamsız oyun: %d dk kaldı" % ceili(Profile.adfree_left() / 60.0), 18, UiTheme.GREEN)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)


func _xp_line() -> Label:
	var l := UiTheme.label(String(battle.hd["name"]) + ": %d. seviye  ·  +%d deneyim" % [battle.hero_level, Profile.hero_xp - int(battle.opts.get("hero_xp", 0))],
			22, Color("#c9a0ff"))
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l


func _second_chance() -> void:
	AdService.show_rewarded("second_chance", func():
		if battle.use_second_chance():
			finished = false
			for c in overlay.get_children():
				c.queue_free()
			Sfx.music("music_battle")
			_handle_events())


func _exit_tree() -> void:
	for sig in [Online.message, Online.closed, Online.link_changed, Online.kicked]:
		for cb in [_on_coop_msg, _on_coop_closed, _on_link_changed, _on_kicked]:
			if (sig as Signal).is_connected(cb):
				(sig as Signal).disconnect(cb)
	Sfx.world_muted = false
	Sfx.ambience("")
	get_tree().paused = false


# ---------------------------------------------------------------- co-op

func _coop_player(slot: int) -> Dictionary:
	for p in coop.get("players", []):
		if int(p["s"]) == slot:
			return p
	return {}


func _coop_name(slot: int) -> String:
	return String(_coop_player(slot).get("name", "%d. Oyuncu" % slot))


func _init_gates() -> void:
	coop_gates.resize(n_players)
	coop_gates.fill(0)
	coop_down.resize(n_players)
	coop_down.fill(false)
	var gs: Array = coop.get("gates", [])
	var ds: Array = coop.get("down", [])
	for i in mini(gs.size(), n_players):
		coop_gates[i] = int(gs[i])
	for i in mini(ds.size(), n_players):
		coop_down[i] = bool(ds[i])


## Watching: no map of my own, every map is a mirror; the camera follows the
## friend I came to watch.
func _setup_watch(n: int) -> void:
	heroic = false
	n_players = clampi((coop.get("players", []) as Array).size(), 1, Online.MAX_PLAYERS)
	me = clampi(int(coop.get("follow", 1)), 1, n_players)
	_init_gates()
	Atlas.ensure()
	world = Node2D.new()
	add_child(world)
	_build_mirrors(n, int(coop.get("max", 20)), int(coop.get("lives", 20)))
	battle = mirrors[me].b
	view = mirror_views[me]
	view.quality = 1.0
	own_root = mirror_roots[me]
	world_ui = Control.new()
	world_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	world_ui.size = WORLD
	own_root.add_child(world_ui)
	_build_wave_buttons()
	_build_hud()
	_build_coop_hud()
	Online.message.connect(_on_coop_msg)
	Online.link_changed.connect(_on_link_changed)
	get_viewport().size_changed.connect(_layout)
	_layout()
	Sfx.music("music_battle")
	Sfx.ambience(String(battle.level.get("theme", "")))
	_refresh_hud()
	_flash_announce.call_deferred("İZLEME — " + UiTheme.upper(NameRules.genitive(_coop_name(me))) + " HARİTASI", Color("#9fe6ff"), 2.4)


## The other players' maps (every map when watching): a background, a renderer
## fed by their snapshots, a glowing frame and a name plate over each.
func _build_mirrors(n: int, max_l := -1, lives_l := -1) -> void:
	if max_l < 0:
		max_l = battle.max_lives
		lives_l = battle.lives
	for slot in range(1, n_players + 1):
		if slot != me or spectating:
			var root := Node2D.new()
			root.position = Vector2(0, (slot - 1) * STRIDE)
			world.add_child(root)
			root.add_child(_map_bg(n))
			var p := _coop_player(slot)
			var m := CoopSync.Mirror.new(GameData.defs(), GameData.level(n), slot, String(p.get("hero", "alp")))
			m.b.max_lives = max_l
			m.b.lives = lives_l
			var v := BattleView.new()
			v.battle = m.b
			v.quality = 0.6 if slot != me else 1.0   # other maps: lighter effects
			root.add_child(v)
			mirrors[slot] = m
			mirror_views[slot] = v
			mirror_roots[slot] = root
	_frames = MapFrames.new()
	_frames.screen = self
	_frames.z_index = 40
	world.add_child(_frames)
	for slot in range(1, n_players + 1):
		var l := UiTheme.label("", 26, UiTheme.GOLD if slot == me else Color("#cfe6ff"), UiTheme.bold_font())
		l.add_theme_stylebox_override("normal", UiTheme.box(Color(0.06, 0.05, 0.04, 0.88),
				UiTheme.GOLD if slot == me else Color("#6f9fd0"), 2, 6, 4))
		l.position = Vector2(-140, (slot - 1) * STRIDE - 56.0 if slot > 1 else 6.0)
		l.size = Vector2(1560, 34)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.z_index = 50
		world.add_child(l)
		strip_lbls[slot] = l


## Thin glowing frames that keep the stacked maps apart.
class MapFrames extends Node2D:
	var screen: BattleScreen
	var t := 0.0

	func _process(delta: float) -> void:
		t += delta
		queue_redraw()

	func _draw() -> void:
		if screen == null:
			return
		var pulse := 0.75 + 0.25 * sin(t * 2.4)
		for slot in range(1, screen.n_players + 1):
			var r := Rect2(-160, (slot - 1) * BattleScreen.STRIDE, 1600, 720)
			var c := Color("#e8c66a") if slot == screen.me else Color("#7fb4ff")
			if screen.coop_down[slot - 1]:
				c = Color("#ff5a4a")
			for k in 3:
				var g := c
				g.a = [0.10, 0.22, 0.9][k] * pulse
				draw_rect(r.grow([9.0, 5.0, 1.5][k]), g, false, [10.0, 6.0, 2.0][k])


func _build_coop_hud() -> void:
	var root: Control = hud.get_child(0)
	btn_speed.visible = not spectating   # a 2x reaches the whole room
	btn_home = MedalButton.new().setup("ic_star", 64.0, "BEN" if not spectating else "İZLE")
	btn_home.name = "CoopHome"
	btn_home.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn_home.position = Vector2(-148, 8)
	btn_home.tapped.connect(func(_b): _go_home(true))
	root.add_child(btn_home)
	# one map at a time: arrows to the map above and below, named
	for up in [true, false]:
		var b := Button.new()
		b.name = "CoopUp" if up else "CoopDown"
		b.custom_minimum_size = Vector2(190, 58)
		b.add_theme_font_size_override("font_size", 24)
		b.clip_text = true
		b.set_anchors_preset(Control.PRESET_CENTER_LEFT)
		b.position = Vector2(10, -132 if up else 74)
		b.pressed.connect(func():
			Sfx.play("click")
			_idle_t = 0.0
			_view(view_slot + (-1 if up else 1)))
		root.add_child(b)
		if up:
			btn_up = b
		else:
			btn_down = b
	view_lbl = UiTheme.outlined(UiTheme.label("", 24, UiTheme.GOLD, UiTheme.bold_font()), 6)
	view_lbl.name = "CoopViewName"
	view_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	view_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
	view_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view_lbl.position.y = 10
	view_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	view_lbl.visible = false   # the map's own name plate already shows at the top
	root.add_child(view_lbl)
	view_slot = me
	_refresh_view_ui()
	if not spectating:
		btn_trade = MedalButton.new().setup("ic_gold", 64.0, "TİCARET")
		btn_trade.name = "CoopTrade"
		btn_trade.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		btn_trade.position = Vector2(-220, 8)
		btn_trade.tapped.connect(func(_b): _open_trade())
		root.add_child(btn_trade)
	else:
		# watching: none of the commands, only the camera
		btn_hero.get_parent().visible = false
		gs_tray.visible = false
		funds_btn.visible = false
		var w := UiTheme.label("İZLEME MODU", 22, Color("#9fe6ff"), UiTheme.bold_font())
		w.add_theme_stylebox_override("normal", UiTheme.box(Color(0.06, 0.05, 0.04, 0.85), Color("#6f9fd0"), 2, 6, 6))
		w.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		w.position = Vector2(14, -60)
		root.add_child(w)
		var back_b := Button.new()
		back_b.name = "WatchBack"
		back_b.text = "Lobiye Dön"
		back_b.custom_minimum_size = Vector2(200, 52)
		back_b.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
		back_b.position = Vector2(200, -66)
		back_b.pressed.connect(func():
			Sfx.play("click")
			finished = true
			Online.watch(false)
			exit_requested.emit("lobby"))
		root.add_child(back_b)
	lbl_gates = UiTheme.label("", 20, UiTheme.TEXT, UiTheme.bold_font())
	lbl_gates.name = "CoopGates"
	lbl_gates.position = Vector2(14, 64)
	lbl_gates.add_theme_stylebox_override("normal", UiTheme.box(Color(0.1, 0.08, 0.06, 0.8), UiTheme.BRONZE, 1, 6, 4))
	lbl_gates.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(lbl_gates)
	chat = ChatBox.new().setup(true, 370, 112)
	chat.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	chat.position = Vector2(-382, 82)
	root.add_child(chat)
	_refresh_gates()


func _refresh_gates() -> void:
	if lbl_gates == null:
		return
	var base := maxi(1, int(coop.get("base", 20)))
	var parts: Array[String] = []
	for i in n_players:
		var left := maxi(0, base - int(coop_gates[i]))
		parts.append(("%d.Kapı YIKIK" % (i + 1)) if coop_down[i] else ("%d.Kapı %d" % [i + 1, left]))
	lbl_gates.text = "  ".join(parts)
	lbl_gates.add_theme_color_override("font_color", Color("#e0554a") if coop_down.has(true) else UiTheme.TEXT)


func _coop_process(delta: float) -> void:
	if not spectating and not finished and not _holding():
		_snap_t += delta
		if _snap_t >= CoopSync.RATE:
			_snap_t = 0.0
			Online.send({"t": "snap", "d": CoopSync.snapshot(battle)})
	var vs := get_viewport_rect().size
	var top := _stack_pos(Vector2.ZERO).y
	var bottom := _stack_pos(vs).y
	for slot in mirrors:
		var m: CoopSync.Mirror = mirrors[slot]
		m.step(delta)
		m.b.time += delta
		if not spectating:
			m.b.lives = battle.lives
		if slot == me:
			continue   # the screen's own view is stepped by _process
		var y0 := (int(slot) - 1) * STRIDE
		var on := y0 + 720.0 > top and y0 < bottom
		mirror_roots[slot].visible = on
		if on:
			mirror_views[slot].step_visuals(delta)
	for slot in strip_lbls:
		var title := ""
		if slot == me and not spectating:
			title = "SENİN HARİTAN — " + Profile.player_name
		else:
			title = UiTheme.upper(NameRules.genitive(_coop_name(slot))) + " HARİTASI"
		var extra := ""
		if mirrors.has(slot) and (slot != me or spectating):
			var m2: CoopSync.Mirror = mirrors[slot]
			extra = "   ·   %d altın   ·   dalga %d/%d" % [m2.gold, m2.wave, maxi(m2.waves, 1)]
			if _coop_gone.has(slot):
				extra = "   ·   ODADAN AYRILDI"
			elif _lost_name(slot) != "":
				extra += "   ·   BAĞLANTI KOPTU"
			elif m2.age > 6.0:
				extra += "   ·   bağlantı bekleniyor…"
		if coop_down[slot - 1]:
			extra += "   ·   SUR YIKILDI"
		strip_lbls[slot].text = "%d.  %s%s" % [slot, title, extra]
	# idle: the camera drifts back to my own map
	_idle_t += delta
	if _idle_t > IDLE_HOME and not _pressing and _touches.is_empty():
		_idle_t = 0.0
		_go_home(false)
	btn_home.visible = view_slot != me or _offset.distance_to(_home_offset()) > 40.0 or not is_equal_approx(_zoom, 1.0)


## Glides the camera back to my own map.
func _go_home(tapped: bool) -> void:
	if tapped:
		Sfx.play("click")
	_view(me, 1.0 if tapped else _zoom)


## Online: shows one player's map (1 = top of the stack), gliding to it.
func _view(slot: int, target_zoom := -1.0) -> void:
	slot = clampi(slot, 1, maxi(n_players, 1))
	if target_zoom < 0.0:
		target_zoom = _zoom
	var z0 := _zoom
	var o0 := _offset
	var vs := get_viewport_rect().size
	var goal := ((vs - WORLD * target_zoom) / 2.0).floor() - Vector2(0, (slot - 1) * STRIDE) * target_zoom
	var same := slot == view_slot
	view_slot = slot
	Sfx.world_muted = is_coop() and not spectating and view_slot != me
	_refresh_view_ui()
	if same and o0.distance_to(goal) < 2.0 and is_equal_approx(z0, target_zoom):
		return
	if _cam_tw != null and _cam_tw.is_valid():
		_cam_tw.kill()
	_gliding = true
	_cam_tw = create_tween()
	_cam_tw.tween_method(func(k: float):
		_zoom = lerpf(z0, target_zoom, k)
		_offset = o0.lerp(goal, k)
		_clamp_camera(), 0.0, 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tw.tween_callback(func():
		_gliding = false
		_clamp_camera())


## The arrows name the map above and below; the top line names this one.
func _refresh_view_ui() -> void:
	if btn_up == null:
		return
	btn_up.visible = view_slot > 1
	btn_down.visible = view_slot < n_players
	if btn_up.visible:
		btn_up.text = "▲  " + _coop_name(view_slot - 1)
	if btn_down.visible:
		btn_down.text = "▼  " + _coop_name(view_slot + 1)
	if view_lbl != null:
		view_lbl.text = ("SENİN HARİTAN" if view_slot == me and not spectating else
				UiTheme.upper(NameRules.genitive(_coop_name(view_slot))) + " HARİTASI")
		view_lbl.add_theme_color_override("font_color", UiTheme.GOLD if view_slot == me and not spectating else Color("#9fe6ff"))


## A tap on another player's map: gold spells may be cast there, as a gift.
func _tap_other(slot: int, p: Vector2) -> void:
	if not _aim.begins_with("gs:"):
		_show_info(NameRules.genitive(_coop_name(slot)) + " haritası", "Başka haritaya kule kuramazsın ama altın büyüsü hediye edebilirsin. Kendi haritana dönmek için ★.")
		return
	var gid := _aim.substr(3)
	var price := battle.gold_spell_price()
	_set_aim("")
	if not Online.connected:
		Sfx.play("deny")
		_coop_toast("Bağlantı yok: büyü gönderilemedi, altının duruyor.", Color("#ff8a6a"))
		return
	if not battle.pay_gold_spell(gid):
		Sfx.play("deny")
		return
	battle.events.clear()   # the cast event belongs to the other map
	Online.send({"t": "spell", "to": slot, "id": gid, "p": [p.x, p.y]})
	_mirror_spell_fx(slot, gid, p)
	Sfx.play(String(GS_SFX.get(gid, "click")))
	Analytics.log_event("gold_spell", {"id": gid, "price": price, "coop_to": slot})
	_show_info(String(battle.gs_def(gid)["name"]) + " → " + _coop_name(slot),
			"-%d altın. Sıradaki fiyat: %d altın." % [price, battle.gold_spell_price()])


const GS_SFX := {"bolt": "thunder", "meteor": "launch", "frost": "freeze", "merc": "reinforce", "horn": "horn"}


## The look of a gold spell on someone else's map (the damage happens there).
func _mirror_spell_fx(slot: int, gid: String, p: Vector2) -> void:
	var v: BattleView = mirror_views.get(slot)
	if v == null:
		return
	var gd := battle.gs_def(gid)
	match gid:
		"meteor":
			var d := float(gd.get("delay", 1.0))
			v.on_event({"t": "gs", "n": "meteor_fall", "p": p, "d": d})
			get_tree().create_timer(d).timeout.connect(func():
				if is_instance_valid(v):
					v.on_event({"t": "gs", "n": "meteor", "p": p}))
		"frost":
			v.on_event({"t": "gs", "n": "frost", "p": p, "r": float(gd.get("r", 120.0)), "t2": float(gd.get("freeze", 3.0))})
		_:
			v.on_event({"t": "gs", "n": gid, "p": p})


func _spell_name(gid: String) -> String:
	if not (battle.defs["gold_spells"]["list"] as Dictionary).has(gid):
		return gid
	return String(battle.gs_def(gid)["name"])


func _on_coop_msg(m: Dictionary) -> void:
	if battle == null or finished:
		return
	var t := String(m.get("t", ""))
	var from := int(m.get("from", m.get("s", 0)))
	var to := int(m.get("to", 0))
	match t:
		"speed":
			speed = 2 if int(m.get("x", 1)) == 2 else 1
			speed_unlocked = true
			btn_speed.icon_rect.texture = Atlas.ui("ic_speed2" if speed == 2 else "ic_speed1")
			_coop_toast("%s hızı %d× yaptı (herkes için)." % [String(m.get("name", "")), speed], UiTheme.GOLD)
		"snap":
			var mm: CoopSync.Mirror = mirrors.get(int(m.get("s", 0)))
			if mm != null and m.get("d") is Dictionary:
				var k0 := mm.kills
				var w0 := mm.wave
				mm.apply(m["d"])
				if int(m.get("s", 0)) == view_slot and (spectating or view_slot != me) and not finished:
					_mirror_sounds(mm, k0, w0)
		"wave":
			var n := int(m.get("n", 0))
			var by := int(m.get("by", 0))
			var early := bool(m.get("early", false))
			_wave_pending = false
			if not spectating:
				battle.room_wave(n, early and by == me)
				_handle_events()
			if n == 1:
				Online.note("%s savaşı başlattı." % _coop_name(by))
			elif early:
				var who := "Sen" if by == me and not spectating else _coop_name(by)
				_flash_announce("%s %d. DALGAYI ERKEN BAŞLATTI" % [UiTheme.upper(who), n], Color("#ffcf6a"), 2.0)
				Online.note("%s %d. dalgayı erken başlattı." % [who, n], Color("#ffcf6a"))
			if spectating:
				Sfx.play("horn")
				if not early:
					_flash_announce("%d. DALGA" % n, UiTheme.GOLD, 1.4)
		"gold":
			var a := int(m.get("a", 0))
			Online.note("%s, %s %d altın gönderdi." % [_coop_name(from), NameRules.dative(_coop_name(to)), a], UiTheme.GOLD)
			if to == me and not spectating:
				battle.gold += a
				Sfx.play("coin")
				_coop_toast("%s sana %d altın gönderdi!" % [_coop_name(from), a], UiTheme.GOLD)
		"ask":
			if to == me and not spectating:
				_ask_popup(from, int(m.get("a", 100)))
			Online.note("%s, %s %d altın istedi." % [_coop_name(from), NameRules.dative(_coop_name(to)), int(m.get("a", 100))], Color("#8fd0ff"))
		"nope":
			if to == me and not spectating:
				_coop_toast("%s şu an altın gönderemiyor." % _coop_name(from), UiTheme.MUTED)
		"spell":
			var gid := String(m.get("id", ""))
			var pa: Array = m.get("p", [0, 0])
			var pos := Vector2(float(pa[0]), float(pa[1]))
			if not (battle.defs["gold_spells"]["list"] as Dictionary).has(gid):
				return
			Online.note("%s, %s %s hediye etti." % [_coop_name(from), NameRules.dative(_coop_name(to)), _spell_name(gid)], Color("#8fd0ff"))
			if to == me and not spectating:
				battle.apply_gold_spell(gid, pos)
				_handle_events()
				_coop_toast("%s size %s hediye etti!" % [_coop_name(from), _spell_name(gid)], Color("#8fd0ff"))
			elif from != me or spectating:
				_mirror_spell_fx(to, gid, pos)
		"lives":
			battle.lives = int(m.get("lives", battle.lives))
			for mm2 in mirrors.values():
				(mm2 as CoopSync.Mirror).b.lives = battle.lives
			var gs: Array = m.get("gates", [])
			for i in mini(gs.size(), n_players):
				coop_gates[i] = int(gs[i])
			_refresh_gates()
			var by2 := int(m.get("by", 0))
			if (by2 != me or spectating) and by2 > 0:
				_coop_toast("%d. kapıdan düşman girdi! (-%d can)" % [by2, int(m.get("a", 1))], Color("#e0554a"))
				_shake = maxf(_shake, 3.0)
				var mv: BattleView = mirror_views.get(by2)
				if mv != null:
					mv.on_event({"t": "leak", "a": int(m.get("a", 1)), "p": mv.battle.entry_pos(0)})
		"wall":
			var s := int(m.get("s", 0))
			if s >= 1 and s <= n_players:
				coop_down[s - 1] = true
			_refresh_gates()
			Sfx.play("leak")
			_flash_announce("%d. SUR YIKILDI!" % s, Color("#e0554a"), 2.4)
			Online.note("%d. sur yıkıldı (%s). Diğerleri yardım etmeli!" % [s, NameRules.genitive(_coop_name(s)) + " kapısı"], Color("#ff6a5a"))
		"done":
			var s2 := int(m.get("s", 0))
			Online.note("%s haritasını temizledi." % _coop_name(s2), UiTheme.GREEN)
		"left":
			Online.note("%s oyundan ayrıldı." % String(m.get("name", "Bir oyuncu")), UiTheme.MUTED)
		"pause":
			var fresh: Array[String] = []
			for x in m.get("lost", []):
				if _lost_name(int(x.get("s", 0))) == "":
					fresh.append(String(x.get("name", "")))
			_hold_info = m.get("lost", [])
			_hold_at = Time.get_ticks_msec()
			if not coop_hold:
				Sfx.play("deny")
			coop_hold = true
			for nm in fresh:
				Online.note("%s: bağlantı koptu. Oyun herkes için duraklatıldı." % nm, Color("#ffb44a"))
			_refresh_hold()
		"resume":
			coop_hold = false
			_hold_info = []
			_refresh_hold()
			Sfx.play("horn")
			_flash_announce("SAVAŞ DEVAM EDİYOR", UiTheme.GOLD, 1.6)
		"back_in":
			Online.note("%s geri bağlandı." % String(m.get("name", "")), UiTheme.GREEN)
		"dropped":
			_coop_gone[int(m.get("s", 0))] = true
			Online.note("%s odadan ayrıldı: oyuna onsuz devam ediliyor." % String(m.get("name", "")), Color("#ff8a6a"))
			_coop_toast("%s odadan ayrıldı." % String(m.get("name", "")), Color("#ff8a6a"))
		"quit":
			Online.note("%s yıldızlarını alıp savaştan çıktı." % String(m.get("name", "")), UiTheme.GREEN)
		"rejoin":
			# back in after a drop: catch up with what the room did meanwhile
			coop_hold = false
			_hold_info = []
			_wave_pending = false
			if not spectating:
				var n := int(m.get("wave", 0))
				if n > battle.wave:
					battle.room_wave(n, false)
					_handle_events()
				battle.lives = int(m.get("lives", battle.lives))
			var gs2: Array = m.get("gates", [])
			for i in mini(gs2.size(), n_players):
				coop_gates[i] = int(gs2[i])
			var dn: Array = m.get("down", [])
			for i in mini(dn.size(), n_players):
				coop_down[i] = bool(dn[i])
			_refresh_gates()
			_refresh_hold()
		"end":
			_coop_end(bool(m.get("won", false)), int(m.get("lives", battle.lives)), int(m.get("max", battle.max_lives)))


func _on_coop_cleared() -> void:
	if coop_cleared:
		return
	coop_cleared = true
	Online.send({"t": "done"})
	if not Online.in_room():
		_coop_end_offline()
		return
	Sfx.play("star")
	_flash_announce("HARİTAN TEMİZ!", UiTheme.GREEN, 2.0)
	_coop_toast("Soldaki ÇIK kapısıyla yıldızlarını alıp çıkabilir ya da arkadaşlarına yardım edebilirsin.", UiTheme.GREEN)


## The map on screen is another player's: its battle is heard, built from
## its snapshots (5 a second): deaths, a new wave, and the clash of a fight.
func _mirror_sounds(mm: CoopSync.Mirror, k0: int, w0: int) -> void:
	var mu := Sfx.world_muted
	Sfx.world_muted = false
	if mm.wave > w0:
		Sfx.play("horn")
	if mm.kills > k0:
		Sfx.play("die")
	if mm.enemy_count() > 0:
		var r := randf()
		if r < 0.45:
			Sfx.play("bow", 0.08, -4.0)
		elif r < 0.7:
			Sfx.play("clash", 0.08, -5.0)
		elif r < 0.85:
			Sfx.play("arrow_hit", 0.08, -6.0)
	Sfx.world_muted = mu


## The connection is gone: a cleared map still ends the battle on this
## device, with its stars, so nobody is stuck on a frozen screen.
func _coop_end_offline() -> void:
	if finished or not is_coop() or spectating:
		return
	_coop_toast("Bağlantı yok: savaş bu cihazda bitirildi.", UiTheme.GOLD)
	_coop_end(battle.lives > 0, battle.lives, maxi(battle.lives, int(coop.get("max", battle.lives))))


## Reconnecting failed for minutes (or the room is gone): the battle ends here.
func _on_coop_closed() -> void:
	if finished:
		return
	if coop_cleared:
		_coop_end_offline()
		return
	_end_card("BAĞLANTI KURULAMADI", "Odaya uzun süre yeniden bağlanılamadı. Savaş bu cihazda sona erdi.")


func _on_kicked() -> void:
	if finished:
		return
	_end_card("ODADAN AYRILDIN", "Bağlantın uzun süre gelmediği için takım arkadaşların oylamayla oyuna sensiz devam etti.")


func _end_card(title: String, text: String) -> void:
	finished = true
	coop_hold = false
	_refresh_hold()
	Sfx.music("")
	Sfx.play("defeat")
	var v := _panel(title, Color("#e0554a"))
	var l := UiTheme.label(text, 24)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(520, 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	_btn(v, "Ana Menü", func():
		Online.leave()
		exit_requested.emit("home")).name = "HomeBtn"


func _on_link_changed(up: bool) -> void:
	if finished:
		return
	if up:
		Online.note("Odaya yeniden bağlandın.", UiTheme.GREEN)
		if spectating:
			Online.watch(true)
	_refresh_hold()


func _holding() -> bool:
	return is_coop() and not finished and (coop_hold or Online.lost)


func _lost_name(slot: int) -> String:
	for x in _hold_info:
		if int(x.get("s", 0)) == slot:
			return String(x.get("name", ""))
	return ""


## The pause card: "connection lost, reconnecting" on my side; "X's
## connection is gone" for the others, with a vote after 10 seconds.
func _refresh_hold() -> void:
	if not _holding():
		if _hold_box != null:
			_hold_box.queue_free()
			_hold_box = null
			_hold_time = null
			_hold_key = ""
		return
	var since := float(Time.get_ticks_msec() - _hold_at) / 1000.0
	var key := "lost" if Online.lost else JSON.stringify(_hold_info)
	if key != _hold_key or _hold_box == null:
		_build_hold(key)
	if _hold_time == null:
		return
	if Online.lost:
		_hold_time.text = "Yeniden bağlanılıyor…  %d. deneme  ·  %d sn" % [maxi(1, Online.tries), int(Online.lost_secs)]
		return
	var parts: Array[String] = []
	for x in _hold_info:
		var secs := int(float(x.get("ms", 0)) / 1000.0 + since)
		var nm := String(x.get("name", ""))
		if bool(x.get("vote", false)):
			parts.append("%s  ·  %d sn  ·  ayırma oyu: %d / %d" % [nm, secs, int(x.get("yes", 0)), int(x.get("need", 1))])
		else:
			parts.append("%s  ·  %d sn  (oylama %d sn sonra)" % [nm, secs, maxi(0, 10 - secs)])
	_hold_time.text = "\n".join(parts)


func _build_hold(key: String) -> void:
	_hold_key = key
	if _hold_box != null:
		_hold_box.queue_free()
	var root: Control = hud.get_child(0)
	var d := ColorRect.new()
	d.name = "HoldCard"
	d.color = Color(0, 0, 0, 0.6)
	d.set_anchors_preset(Control.PRESET_FULL_RECT)
	d.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(d)
	_hold_box = d
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.09, 0.07, 0.05, 0.97),
			Color("#e0554a") if Online.lost else UiTheme.GOLD, 3, 12, 22))
	d.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var title := UiTheme.title("BAĞLANTI KOPTU" if Online.lost else "OYUN DURAKLATILDI", 44,
			Color("#ff7a6a") if Online.lost else UiTheme.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var body := UiTheme.label("", 22)
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.custom_minimum_size = Vector2(600, 0)
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(body)
	_hold_time = UiTheme.label("", 22, Color("#ffcf6a"), UiTheme.bold_font())
	_hold_time.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hold_time.name = "HoldTime"
	v.add_child(_hold_time)
	if Online.lost:
		body.text = "Oyun herkes için duraklatıldı; takım arkadaşların seni bekliyor. Bağlantın gelince kaldığın yerden devam edersin."
		_btn(v, "Savaştan Çık", func():
			Online.leave()
			exit_requested.emit("home")).name = "HoldLeave"
	else:
		var names: Array[String] = []
		for x in _hold_info:
			names.append(String(x.get("name", "")))
		body.text = "%s: bağlantı koptu. Yeniden bağlanması bekleniyor; savaş herkes için durdu." % ", ".join(names)
		if not spectating:
			_vote_rows(v)
	_center_hold.call_deferred(p)


func _center_hold(p: Control) -> void:
	if is_instance_valid(p):
		p.position = ((get_viewport_rect().size - p.size) / 2.0).floor()


func _vote_rows(v: VBoxContainer) -> void:
	for x in _hold_info:
		if not bool(x.get("vote", false)):
			continue
		var slot := int(x.get("s", 0))
		var by: Array = x.get("by", [])
		var mine := by.has(Online.me) or by.has(float(Online.me))
		var q := UiTheme.label("%s olmadan devam edilsin mi?" % String(x.get("name", "")), 22, UiTheme.TEXT, UiTheme.bold_font())
		q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(q)
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 14)
		v.add_child(row)
		for yes in [true, false]:
			var b := Button.new()
			b.name = ("VoteKick%d" if yes else "VoteWait%d") % slot
			b.text = ("✓ " if mine == yes else "") + ("Odadan ayır, devam et" if yes else "Bekle")
			b.custom_minimum_size = Vector2(300 if yes else 200, 60)
			if yes:
				b.add_theme_color_override("font_color", Color("#ff9a7a"))
			b.pressed.connect(func():
				Sfx.play("click")
				Online.send({"t": "kick", "to": slot, "yes": yes}))
			row.add_child(b)


## My map is clear: take my stars and leave; the others play on.
func _coop_quit() -> void:
	if finished or not coop_cleared:
		return
	Sfx.play("click")
	Online.send({"t": "quit"})
	_coop_end(true, battle.lives, maxi(battle.lives, battle.max_lives), true)


func _coop_end(won: bool, lives: int, max_lives: int, quit := false) -> void:
	if finished:
		return
	finished = true
	coop_hold = false
	_refresh_hold()
	_close_menus()
	for c in overlay.get_children():
		c.queue_free()
	Online.message.disconnect(_on_coop_msg)
	if Online.closed.is_connected(_on_coop_closed):
		Online.closed.disconnect(_on_coop_closed)
	var s := 0
	if not spectating:
		# stars from the share of the castle that still stands, on the solo scale
		var base := int(battle.level.get("lives", 20))
		battle.lives = int(round(float(lives) * base / maxf(1.0, max_lives)))
		if won:
			battle.state = Battle.State.WON
			s = battle.stars()
			Profile.record_result(level_n, s, false)
		Profile.add_hero_xp(battle.xp_gained)
		battle.xp_gained = 0
		Analytics.log_event("coop_end", {"level": level_n, "won": won, "players": n_players, "stars": s})
		Net.submit()
	Online.note("Savaş bitti: " + ("ZAFER!" if won else "kale düştü."), UiTheme.GREEN if won else Color("#ff6a5a"))
	Sfx.music("")
	Sfx.play("victory" if won else "defeat")
	await get_tree().create_timer(1.0).timeout
	if won:
		_speak("win")
	var v := _panel(("HARİTAN TEMİZ" if quit else "ORTAK ZAFER") if won else "KALE DÜŞTÜ", UiTheme.GOLD if won else Color("#e0554a"))
	if won and not spectating:
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		for i in 3:
			var st := TextureRect.new()
			st.texture = Atlas.ui("ic_star" if i < s else "ic_star_empty")
			st.custom_minimum_size = Vector2(72, 72)
			st.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			row.add_child(st)
	var info := UiTheme.label("Ortak kale: %d / %d can  ·  %d oyuncu%s" % [maxi(0, lives), max_lives, n_players,
			"\nYıldızların kaydedildi; savaş arkadaşların için sürüyor." if quit else ""], 24)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(info)
	var g := UiTheme.label("", 20, UiTheme.MUTED)
	var parts: Array[String] = []
	for i in n_players:
		parts.append("%s: %s" % [_coop_name(i + 1), "sur yıkıldı" if coop_down[i] else "%d sızma" % int(coop_gates[i])])
	g.text = "  ·  ".join(parts)
	g.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	g.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	g.custom_minimum_size = Vector2(480, 0)
	v.add_child(g)
	if not spectating:
		v.add_child(_xp_line())
		_btn(v, "Savaş Raporu", _open_report).name = "ReportBtn"
	_back_lbl = UiTheme.label("", 20, UiTheme.GREEN, UiTheme.bold_font())
	_back_lbl.name = "BackCount"
	_back_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_back_lbl)
	var lobby := _btn(v, "Lobiye Dön", func():
		Online.go_back()
		exit_requested.emit("lobby"))
	lobby.name = "LobbyBtn"
	lobby.add_theme_color_override("font_color", UiTheme.GOLD)
	_btn(v, "Ana Menü", func(): exit_requested.emit("home")).name = "HomeBtn"
	var upd := func():
		if is_instance_valid(_back_lbl):
			_back_lbl.text = "Lobiye dönen: %d / %d" % [Online.back, maxi(Online.of, n_players)]
			lobby.text = "Lobiye Dön  (%d/%d lobide)" % [Online.back, maxi(Online.of, n_players)]
	upd.call()
	Online.room_changed.connect(upd)
	tree_exiting.connect(func():
		if Online.room_changed.is_connected(upd):
			Online.room_changed.disconnect(upd))


## The menu in co-op: the room keeps fighting, so nothing pauses.
func _open_coop_menu() -> void:
	var v := _panel("ORTAK SAVUNMA" if not spectating else "İZLEME")
	v.get_parent().get_parent().name = "CoopMenu"
	var l := UiTheme.label("Oda %s · Savaş sürüyor, oyun durmaz." % Online.code, 20, UiTheme.MUTED)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	_btn(v, "Devam Et", _close_pause)
	if not spectating:
		_btn(v, "Savaş Raporu", _open_report).name = "ReportBtn"
	var mus := _btn(v, "", func(): pass)
	var upd := func():
		mus.text = "Müzik: " + ("Açık" if Profile.music_on else "Kapalı")
	upd.call()
	mus.pressed.connect(func():
		Profile.music_on = not Profile.music_on
		Profile.save()
		Sfx.refresh_music()
		upd.call())
	if spectating:
		_btn(v, "Lobiye Dön", func():
			finished = true
			Online.watch(false)
			exit_requested.emit("lobby")).name = "WatchBackMenu"
	var out := _btn(v, "Odadan Ayrıl", func():
		finished = true
		exit_requested.emit("home"))
	out.name = "LeaveRoom"
	out.add_theme_color_override("font_color", Color("#e0554a"))


## Gold between allies: send some of mine, or ask for some.
func _open_trade() -> void:
	if finished:
		return
	Sfx.play("click")
	for c in overlay.get_children():
		if c.name == "Trade":
			c.queue_free()
			return
	var v := _panel("ALTIN TİCARETİ")
	var dim: Control = v.get_parent().get_parent()
	dim.name = "Trade"
	var mine := UiTheme.label("", 22, UiTheme.GOLD)
	mine.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(mine)
	var upd := func(): mine.text = "Senin altının: %d" % battle.gold
	upd.call()
	for slot in range(1, n_players + 1):
		if slot == me:
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		var m: CoopSync.Mirror = mirrors.get(slot)
		var nm := UiTheme.label("%d. %s (%d)" % [slot, _coop_name(slot), m.gold if m != null else 0], 20)
		nm.custom_minimum_size = Vector2(230, 0)
		row.add_child(nm)
		for a in [50, 100, 250]:
			var b := Button.new()
			b.text = "+%d" % a
			b.name = "Send%d_%d" % [slot, a]
			b.custom_minimum_size = Vector2(86, 54)
			b.disabled = battle.gold < a
			b.pressed.connect(func(): _send_gold(slot, a, upd))
			row.add_child(b)
		var ask := Button.new()
		ask.text = "İste"
		ask.name = "Ask%d" % slot
		ask.custom_minimum_size = Vector2(86, 54)
		ask.add_theme_color_override("font_color", Color("#8fd0ff"))
		ask.pressed.connect(func():
			Sfx.play("click")
			Online.send({"t": "ask", "to": slot, "a": 100})
			_coop_toast("%s oyuncusundan 100 altın istendi." % _coop_name(slot), Color("#8fd0ff"))
			dim.queue_free())
		row.add_child(ask)
	var hint := UiTheme.label("Gönderilen altın senden düşer, onun hazinesine eklenir.", 18, UiTheme.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	_btn(v, "Kapat", func(): dim.queue_free())


func _send_gold(slot: int, a: int, upd: Callable) -> void:
	if battle.gold < a or finished or not Online.connected:
		Sfx.play("deny")
		return
	battle.gold -= a
	Online.send({"t": "gold", "to": slot, "a": a})
	Sfx.play("coin")
	_coop_toast("%s oyuncusuna %d altın gönderildi." % [_coop_name(slot), a], UiTheme.GOLD)
	upd.call()
	for c in overlay.get_children():
		if c.name == "Trade":
			c.queue_free()


## Someone asks me for gold: a small card, never pausing the battle.
func _ask_popup(from: int, a: int) -> void:
	Sfx.play("click")
	var root: Control = hud.get_child(0)
	var p := PanelContainer.new()
	p.name = "AskCard"
	p.set_anchors_preset(Control.PRESET_CENTER_TOP)
	p.position = Vector2(-330, 250)
	p.custom_minimum_size = Vector2(460, 0)
	root.add_child(p)
	var v := VBoxContainer.new()
	p.add_child(v)
	var l := UiTheme.label("%s senden %d altın istiyor." % [_coop_name(from), a], 22, UiTheme.GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var yes := Button.new()
	yes.name = "AskYes"
	yes.text = "Gönder %d" % a
	yes.custom_minimum_size = Vector2(180, 54)
	yes.disabled = battle.gold < a
	yes.pressed.connect(func():
		_send_gold(from, a, func(): pass)
		p.queue_free())
	row.add_child(yes)
	var no := Button.new()
	no.name = "AskNo"
	no.text = "Şimdi olmaz"
	no.custom_minimum_size = Vector2(180, 54)
	no.pressed.connect(func():
		Online.send({"t": "nope", "to": from})
		p.queue_free())
	row.add_child(no)
	get_tree().create_timer(12.0).timeout.connect(func():
		if is_instance_valid(p):
			p.queue_free())


var _toasts: VBoxContainer


## Short notes from the room, stacked under the wave banner (left of the chat).
func _coop_toast(text: String, col: Color) -> void:
	if _toasts == null:
		_toasts = VBoxContainer.new()
		_toasts.set_anchors_preset(Control.PRESET_CENTER_TOP)
		_toasts.position = Vector2(-430, 160)
		_toasts.size = Vector2(620, 0)
		_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hud.get_child(0).add_child(_toasts)
	var l := UiTheme.label(text, 22, col, UiTheme.bold_font())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(620, 0)
	l.add_theme_stylebox_override("normal", UiTheme.box(Color(0.08, 0.06, 0.05, 0.85), UiTheme.BRONZE, 1, 8, 4))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toasts.add_child(l)
	while _toasts.get_child_count() > 3:
		_toasts.get_child(0).free()
	var tw := l.create_tween()
	tw.tween_interval(3.6)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)
