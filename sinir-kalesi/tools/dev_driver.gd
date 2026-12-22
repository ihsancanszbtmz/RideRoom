extends Node
## Development driver (never shipped): --selftest, --capture=DIR, --perf.

var main: Node
var fails := 0
var checks := 0


func _ready() -> void:
	main = get_parent()
	process_mode = Node.PROCESS_MODE_ALWAYS
	await get_tree().process_frame
	await get_tree().process_frame
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server=") or a.begins_with("--room-file=") or a.begins_with("--shots="):
			continue
		BattleScreen.ungated = a != "--selftest"   # captures and perf build every tower
		if a.begins_with("--capture"):
			var dir := a.get_slice("=", 1) if a.contains("=") else "user://shots"
			await _capture(dir)
		elif a.begins_with("--fxshots="):
			await _capture_fx(a.get_slice("=", 1))
		elif a == "--selftest":
			await _selftest()
		elif a.begins_with("--buttons"):
			await _button_audit(a.get_slice("=", 1))
		elif a == "--perf":
			await _perf()
		elif a.begins_with("--coop="):
			await _coop_test(a.get_slice("=", 1))
	get_tree().quit(1 if fails > 0 else 0)


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(dir: String, name: String) -> void:
	await _frames(3)
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(dir)
	img.save_png(dir.path_join(name + ".png"))
	print("shot ", name)


func check(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		print("  FAIL ", msg)
	else:
		print("  ok   ", msg)


func _click(p: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.position = p
	e.global_position = p
	e.pressed = true
	Input.parse_input_event(e)
	await _frames(1)
	var r := e.duplicate()
	r.pressed = false
	Input.parse_input_event(r)
	await _frames(2)


func _press(c: Control) -> void:
	await _click(c.get_global_rect().get_center())


## Fast-forward the running battle with the bot for `secs` simulated seconds.
func _ff(bs: BattleScreen, secs: float, with_bot := true) -> void:
	if with_bot and bs.bot == null:
		bs.bot = BattleBot.new(bs.battle)
	var t := 0.0
	while t < secs and not bs.finished:
		if bs._holding():   # co-op: someone's connection is gone, every map waits
			await _frames(1)
			continue
		for i in 60:
			if bs.bot != null:
				bs.bot.update(Battle.DT)
			bs.battle.step()
			bs._handle_events()
			t += Battle.DT
			if bs.finished:
				break
		await _frames(1)


func _capture(dir: String) -> void:
	Profile.wipe()
	Profile.stars = {"1": 3, "2": 2}
	await _wait(0.6)
	await _shot(dir, "01_menu")
	main.show_settings()
	await _wait(0.5)
	await _shot(dir, "01b_settings")
	main.show_campaign()
	await _wait(0.6)
	await _shot(dir, "02_campaign")
	Profile.stars["3"] = 3
	Profile.hero_xp = 4200
	main.show_level(3)
	await _wait(0.5)
	await _shot(dir, "02b_level")
	Profile.tutorial_done = true
	for k in GameData.defs()["enemies"]:
		Profile.seen[k] = true
	Profile.stars["4"] = 2
	Profile.stars["6"] = 1
	Profile.hero_xps = {"alp": 4200, "sena": 2600, "kerem": 900, "ayla": 2100}
	main.show_heroes("sena", main.show_menu)
	await _wait(0.6)
	await _shot(dir, "02c_heroes_sena")
	main.show_heroes("kerem")
	await _wait(0.6)
	await _shot(dir, "02d_heroes_kerem")
	main.show_heroes("ayla")
	await _wait(0.6)
	await _shot(dir, "02e_heroes_ayla")
	Profile.seen.erase("hero:sena")
	main.show_hero_unlock("sena", main.show_menu)
	await _wait(0.25)
	await _shot(dir, "02j_hero_unlock_flash")
	await _wait(1.6)
	await _shot(dir, "02k_hero_unlock")
	main.show_upgrades(main.show_menu)
	await _wait(0.5)
	await _shot(dir, "02f_upgrades")
	main.show_level(2)
	await _wait(0.4)
	await _press(main.find_child("Play2", true, false))
	await _wait(0.5)
	await _shot(dir, "02i_star_warning")
	# the first battle's tutorial and an enemy card
	Profile.tutorial_done = false
	main.start_battle(1)
	await _wait(0.6)
	await _shot(dir, "02g_tutorial")
	var tb: BattleScreen = main.battle()
	tb._cards.clear()
	tb._next_card()
	Profile.seen.erase("crow")
	tb._introduce("crow")
	await _wait(0.5)
	await _shot(dir, "02h_enemy_card")
	tb._next_card()
	Profile.tutorial_done = true
	main.start_battle(2)
	await _wait(0.4)
	var bs: BattleScreen = main.battle()
	await _shot(dir, "03_prep")
	await _ff(bs, 95.0)
	bs.bot = null
	await _wait(0.3)
	await _shot(dir, "04_battle")
	# open build menu on a free spot
	for i in bs.battle.spots.size():
		if bs.battle.spot_tower[i] == null:
			bs.tap_world(bs.battle.spots[i])
			break
	await _wait(0.4)
	await _shot(dir, "05_build_menu")
	if not bs._ring_btns.is_empty():
		await _press(bs._ring_btns[0])
		await _wait(0.3)
		await _shot(dir, "05b_confirm_undo")
		var ub: MedalButton = bs._ring.get_node_or_null("RingUndo") if bs._ring != null else null
		if ub != null:
			await _press(ub)
			await _wait(0.2)
		bs._close_menus()
	# the commander's power meter, full and throbbing
	var nsk: Array = bs.battle.next_skill()
	if String(nsk[0]) != "":
		var sp0 := bs.speed
		bs.speed = 0
		bs.battle.skill_pw[nsk[0]] = bs.battle.hero_skill_cost(nsk[0])
		bs._zoom_at(bs.battle.hero.pos * bs._zoom + bs._offset, 2.2)
		await _wait(0.12)
		await _shot(dir, "05c_power_meter")
		bs.speed = sp0
		bs._zoom_at(Vector2(640, 360), 1.0)
		await _wait(0.2)
	bs._close_menus()
	for t in bs.battle.towers:
		if t.kind == "barracks":
			bs.tap_world(t.pos)
			break
	await _wait(0.4)
	await _shot(dir, "06_tower_menu")
	bs._close_menus()
	# evolved towers in action
	main.start_battle(1)
	await _wait(0.3)
	bs = main.battle()
	var b1 := bs.battle
	b1.gold = 99999
	var kinds := ["archer", "mage", "catapult", "barracks", "archer", "mage", "catapult", "barracks"]
	var brs := ["fire", "storm", "naphtha", "guard", "frost", "venom", "crusher", "blade"]
	for i in mini(8, b1.spots.size()):
		var t := b1.build(i, kinds[i])
		b1.upgrade(t)
		b1.upgrade(t)
		b1.evolve(t, brs[i])
	await _wait(1.5)
	b1.call_wave()
	for i in 30:
		var e := b1._spawn(["raider", "pikeman", "troll", "beetle", "necro", "wyvern", "berserker", "ram", "talisman",
				"slinger", "digger", "ogre"][i % 12], i % b1.paths.size())
		e.dist = 160.0 + i * 22.0
		b1._place_enemy(e)
	await _wait(2.2)
	await _shot(dir, "06b_evolved")
	await _wait(1.3)
	await _shot(dir, "06c_evolved")
	# a tower's battle record, live in its info box, and the whole report
	bs.tap_world(b1.towers[0].pos)
	await _wait(0.6)
	await _shot(dir, "06j_tower_record")
	bs._close_menus()
	bs._open_report()
	await _wait(0.4)
	await _shot(dir, "06k_report")
	var rpt: Node = bs.find_child("Report", true, false)
	if rpt != null:
		rpt.queue_free()
	await _wait(0.2)
	# orders: purple flag where the hero goes, blue flag where the guards rally
	b1.move_hero(b1.hero.pos + Vector2(-260, 120))
	for t in b1.towers:
		if t.kind == "barracks":
			b1.set_rally(t, t.pos + Vector2(-400, 300))   # far tap: clamped onto the road in range
			break
	await _wait(0.25)
	await _shot(dir, "06e_flags")
	# zoomed in on the catapults, stones in the air
	for t in b1.towers:
		if t.kind == "catapult":
			bs._zoom_at(t.pos + bs._offset, 1.8)
			break
	for k in 4:
		await _wait(0.45)
		await _shot(dir, "06f_zoom_%d" % k)
	bs._zoom_at(Vector2(640, 360), 1.0)
	bs._layout()
	b1.cast_freeze()
	await _wait(0.3)
	await _shot(dir, "06g_freeze")
	# gold spells: the tray, then each spell on the crowd
	await _wait(6.5)
	bs._toggle_gs_tray()
	await _wait(0.3)
	await _shot(dir, "06l_gold_tray")
	var crowd := Vector2(640, 360)
	for e in b1.enemies:
		if e.alive and e.pos.x > 300 and e.pos.x < 1100:
			crowd = e.pos
			break
	b1.gs_cd.clear()
	b1.gold += 2000
	b1.cast_gold_spell("meteor", crowd)
	await _wait(0.45)
	await _shot(dir, "06m_meteor_fall")
	await _wait(0.45)
	await _shot(dir, "06n_meteor_hit")
	b1.gs_cd.clear()
	b1.gold += 2000
	b1.cast_gold_spell("bolt", crowd + Vector2(-60, 0))
	await _wait(0.08)
	await _shot(dir, "06o_bolt")
	b1.gs_cd.clear()
	b1.gold += 2000
	b1.cast_gold_spell("frost", crowd + Vector2(80, 20))
	await _wait(0.25)
	await _shot(dir, "06p_blizzard")
	b1.gs_cd.clear()
	b1.gold += 2000
	b1.cast_gold_spell("merc", crowd + Vector2(-120, 30))
	b1.gs_cd.clear()
	b1.gold += 2000
	b1.cast_gold_spell("horn", Vector2.ZERO)
	await _wait(0.8)
	await _shot(dir, "06q_merc_horn")
	# the hermit healer steps out, mends the commander, then throws himself on the road
	b1.hero.alive = true
	b1.hero.hp = b1.hero.max_hp * 0.3
	var hm: Battle.Unit = b1.spawn_hermit(b1.hero.pos + Vector2(-80, 30))
	await _wait(1.8)
	await _shot(dir, "06s_hermit_heal")
	hm.pulses = 0
	b1.hero.hp = b1.hero.max_hp
	await _wait(2.0)
	await _shot(dir, "06t_hermit_sacrifice")
	bs._open_report()
	await _wait(0.4)
	await _shot(dir, "06r_report_spells")
	var rpt2: Node = bs.find_child("Report", true, false)
	if rpt2 != null:
		rpt2.queue_free()
	bs._toggle_gs_tray()
	# level III archer tower offering its two specialisations
	for i in b1.spots.size():
		if b1.spot_tower[i] == null:
			var ta := b1.build(i, "archer")
			b1.upgrade(ta)
			b1.upgrade(ta)
			await _wait(1.4)
			bs.tap_world(ta.pos)
			await _wait(0.4)
			await _shot(dir, "06d_evolve_choice")
			bs._close_menus()
			b1.evolve(ta, "fire")
			b1.buy_skill(ta, 0)
			b1.buy_skill(ta, 1)
			await _wait(1.0)
			bs.tap_world(ta.pos)
			await _wait(0.4)
			await _shot(dir, "06i_skills")
			bs._close_menus()
			break
	# the three new bosses side by side on the last map
	main.start_battle(12)
	await _wait(0.3)
	bs = main.battle()
	bs.battle.call_wave()
	var bi := 0
	for k in ["brigand", "giant", "witch", "warlord", "skeleton", "skeleton", "mite", "mite"]:
		var eb := bs.battle._spawn(k, bi % bs.battle.paths.size())
		eb.dist = 260.0 + bi * 45.0
		bs.battle._place_enemy(eb)
		bi += 1
	await _wait(1.2)
	await _shot(dir, "06h_bosses")
	main.start_battle(3)
	await _wait(0.3)
	bs = main.battle()
	await _ff(bs, 520.0)
	bs.bot = null
	bs.view._dmgs.clear()   # fast-forward piles every hit into a few numbers; start fresh
	await _wait(0.5)
	await _shot(dir, "07_boss")
	await _ff(bs, 400.0)
	await _wait(3.0)
	await _shot(dir, "08_result")
	# level 2 as a player meets it: barracks up to II, archer I, the rest locked
	BattleScreen.ungated = false
	Profile.seen["unlock:2"] = true
	main.start_battle(2)
	await _wait(0.4)
	bs = main.battle()
	for i in bs.battle.spots.size():
		if bs.battle.spot_tower[i] == null:
			bs.tap_world(bs.battle.spots[i])
			break
	await _wait(0.4)
	await _shot(dir, "05d_locked_ring")
	bs._close_menus()
	Profile.seen.erase("unlock:3")
	main.start_battle(3)
	await _wait(1.2)
	bs = main.battle()
	await _shot(dir, "05e_unlock_card")
	for i in 3:
		if bs.card_open:
			bs._next_card()
			await _wait(0.3)
	await _shot(dir, "05f_unlock_card2")
	while bs.card_open:
		bs._next_card()
		await _wait(0.2)
	BattleScreen.ungated = true
	# subscriptions and a starred commander
	main.show_menu()
	await _wait(0.5)
	await _shot(dir, "09_menu_sub")
	main.show_subs(main.show_menu)
	await _wait(0.6)
	await _shot(dir, "09b_subs")
	Profile.set_sub(2)
	main.show_subs(main.show_menu)
	await _wait(0.6)
	await _shot(dir, "09c_subs_active")
	main.show_heroes("alp", main.show_menu)
	await _wait(0.6)
	await _shot(dir, "09d_starred_hero")
	Profile.hero_xps["alp"] = 30000
	main.start_battle(1)
	await _wait(0.3)
	var sbs: BattleScreen = main.battle()
	sbs._cards.clear()
	sbs._next_card()
	sbs.battle.gold = 99999
	var stw := sbs.battle.build(5, "barracks")
	var spost: Vector2 = stw.rally
	sbs.battle.hero.pos = spost + Vector2(-40, -50)
	sbs.battle.move_hero(spost + Vector2(-40, -50))
	sbs.battle.call_wave()
	await _ff(sbs, 12.0)
	sbs._zoom_at(sbs.battle.hero.pos * sbs._zoom + sbs._offset, 2.2)
	for k in 3:
		if k == 1:
			var ids: Array = sbs.battle.hd["skills"].keys()
			sbs.battle.skill_pw[ids[0]] = sbs.battle.hero_skill_cost(ids[0])
		await _wait(0.35)
		await _shot(dir, "09e_starred_battle_%d" % k)
	Profile.set_sub(0)
	# gatehouse archers and the village behind the walls: whole, then burning
	for lv in [3, 8]:
		main.start_battle(lv)
		await _wait(0.3)
		var vbs: BattleScreen = main.battle()
		vbs._cards.clear()
		vbs._next_card()
		var vb := vbs.battle
		vb.gold = 99999
		vb.mods["wall_drill"] = true
		for gi in [vb.gate_spot0, vb.gate_spot0 + 1]:
			var w := vb.build(gi, "wall")
			if w != null and lv == 8:
				vb.upgrade(w)
				vb.upgrade(w)
		var gpos := Vector2(vb.level["gate"][0], vb.level["gate"][1])
		vbs._zoom_at(Vector2(640, 360), 1.7)
		vbs._offset = Vector2(640, 360) - Vector2(1300, gpos.y) * vbs._zoom
		vbs._clamp_camera()
		await _wait(2.5)
		await _shot(dir, "10a_village_%d" % lv)
		vb.call_wave()
		await _ff(vbs, 8.0)
		vb.lives = vb.max_lives - int(round(vb.max_lives * (0.3 if lv == 3 else 0.55)))
		vbs.view.on_event({"t": "leak", "a": 3, "p": gpos})
		await _wait(1.6)
		await _shot(dir, "10b_village_burning_%d" % lv)
		await _wait(3.0)
		await _shot(dir, "10c_village_ruin_%d" % lv)
		vbs._zoom_at(Vector2(640, 360), 1.0)


## Close-up frames of projectiles, archers and order flags (art review).
func _capture_fx(dir: String) -> void:
	await _hero_fx(dir)
	main.start_battle(1)
	await _wait(0.3)
	var bs: BattleScreen = main.battle()
	var b := bs.battle
	b.gold = 99999
	var cat := b.build(8, "catapult")
	b.upgrade(cat)
	b.upgrade(cat)
	var arc := b.build(9, "archer")
	b.upgrade(arc)
	b.upgrade(arc)
	var mg := b.build(10, "mage")
	b.upgrade(mg)
	await _wait(1.0)
	b.call_wave()
	for i in 14:
		var e := b._spawn(["ogre", "bandit", "shield", "crow"][i % 4], 0)
		e.dist = 1500.0 + i * 26.0
		b._place_enemy(e)
	b.move_hero(Vector2(900, 330))
	bs._zoom_at(Vector2(640, 300), 1.8)
	bs._offset += Vector2(-700, 120)
	bs._clamp_camera()
	_hide_tutorial(bs)
	for k in 6:
		await _wait(0.22)
		_hide_tutorial(bs)
		await _shot(dir, "fx_%d" % k)
	# mages: poison flask and lightning leave from the tower top
	b.upgrade(mg)
	b.evolve(mg, "venom")
	var st := b.build(7, "mage")
	b.upgrade(st)
	b.upgrade(st)
	b.evolve(st, "storm")
	for i in 10:
		var e := b._spawn(["ogre", "bandit"][i % 2], 0)
		e.dist = 1350.0 + i * 30.0
		b._place_enemy(e)
	bs._zoom_at(Vector2(640, 360), 1.0)
	bs._layout()
	bs._zoom_at((mg.pos + st.pos) / 2.0 + bs._offset, 1.6)
	for k in 4:
		await _wait(0.3)
		_hide_tutorial(bs)
		await _shot(dir, "fx_mage_%d" % k)
	# boosted (flaming) arrow rain, then the freeze
	b.boosts = 1
	b.rain_cd = 0.0
	b.cast_rain(b.enemies[b.enemies.size() - 1].pos)
	await _wait(0.5)
	await _shot(dir, "fx_firerain")
	b.cast_freeze()
	await _wait(0.35)
	await _shot(dir, "fx_freeze")


## Each commander at level 10 next to a soldier post, enemies walking in:
## basic attacks, heals and both skills, caught over a few frames.
func _hero_fx(dir: String) -> void:
	Profile.tutorial_done = true
	for k in GameData.defs()["enemies"]:
		Profile.seen[k] = true
	for id in ["sena", "kerem", "ayla", "alp"]:
		Profile.hero = id
		Profile.hero_xps[id] = 30000
		main.start_battle(1)
		await _wait(0.3)
		var bs: BattleScreen = main.battle()
		var b := bs.battle
		b.gold = 99999
		var tw := b.build(5, "barracks")
		b.upgrade(tw)
		var post: Vector2 = tw.rally
		b.hero.pos = post + Vector2(-40, -50)
		b.move_hero(post + Vector2(-40, -50))
		b.call_wave()
		b.enemies.clear()
		var near := 0.0
		var bd := 1e9
		var d := 0.0
		while d < b.paths[0].length:
			if b.paths[0].point_at(d).distance_to(post) < bd:
				bd = b.paths[0].point_at(d).distance_to(post)
				near = d
			d += 5.0
		for i in 9:
			var e := b._spawn(["bandit", "shield", "crow"][i % 3], 0)
			e.dist = near - 60.0 - i * 22.0
			b._place_enemy(e)
		for u in b.units:
			if u.tower == tw:
				u.hp = u.max_hp * 0.35
		bs._zoom_at(post + bs._offset, 2.0)
		var ids: Array = b.hd["skills"].keys()
		for k in 8:
			if k == 2:
				b.skill_pw[ids[0]] = b.hero_skill_cost(ids[0])
			if k == 5:
				if id == "ayla":
					for u in b.units:
						if u.tower == tw:
							u.alive = false
							u.respawn_t = 30.0
				b.skill_pw[ids[1]] = b.hero_skill_cost(ids[1])
				if id == "alp":
					b.hero.hp = b.hero.max_hp * 0.4
			await _wait(0.2)
			await _shot(dir, "hero_%s_%d" % [id, k])
		# catch the commander's own strike in flight: the sword arc or the trailing arrow
		for j in 2:
			for f in 240:
				await get_tree().process_frame
				var hit := false
				if id == "alp":
					hit = not bs.view._slashes.is_empty() and float(bs.view._slashes[0][2]) > 0.08
				else:
					for sh in b.shots:
						if sh.hero and sh.t > 0.12:
							hit = true
				if hit:
					break
			await _shot(dir, "hero_%s_strike%d" % [id, j])
			await _wait(0.4)
	Profile.hero = "alp"


func _hide_tutorial(bs: BattleScreen) -> void:
	bs._hide_info()


func _selftest() -> void:
	print("SELFTEST")
	Profile.wipe()
	AdService.mock_seconds = 0.3
	AdService.interstitial_mock_seconds = 0.3
	await _wait(0.3)
	var play: Button = main.find_child("*", true, false) as Button
	# menu -> campaign
	main.show_campaign()
	await _wait(0.5)
	var l1: Button = main.find_child("Level1", true, false)
	var l2: Button = main.find_child("Level2", true, false)
	check(l1 != null and not l1.disabled, "campaign shows level 1")
	check(main.find_child("Level12", true, false) != null, "campaign lists 12 levels")
	check(l2 != null and l2.disabled, "level 2 locked")
	await _press(l1)
	await _wait(0.3)
	var p1: Button = main.find_child("Play1", true, false)
	var h1: Button = main.find_child("Heroic1", true, false)
	check(p1 != null, "level screen has a battle button")
	check(h1 != null and h1.disabled, "heroic locked before 3 stars")
	await _press(p1)
	await _wait(0.3)
	var bs: BattleScreen = main.battle()
	check(bs != null, "battle started")
	if ResourceLoader.exists("res://assets/audio_el/v_alp_hi.wav"):
		Sfx.spoken.clear()
		bs._select_hero(true)
		bs._select_hero(false)
		bs._select_hero(true)
		check(Sfx.spoken.size() == 1 and Sfx.spoken[0].begins_with("v_alp_sel"), "commander answers once, no chatter")
		bs._select_hero(false)
		bs._speak("win")
		check(Sfx.spoken.back() == "v_alp_win", "important lines always play")
		Profile.voice_on = false
		bs._speak("win")
		check(Sfx.spoken.size() == 2, "commander voices can be turned off")
		Profile.voice_on = true
		var all := true
		for hv in GameData.defs()["heroes"]:
			for kv in Sfx.VOICE_KEYS:
				all = all and Sfx._streams.has("v_%s_%s" % [hv, kv])
		check(all, "every commander has every line")
	await _wait(0.3)
	# first battle: the tutorial stops the game until it is read
	check(bs.card_open and get_tree().paused, "tutorial card pauses the first battle")
	var steps := 0
	while bs.card_open and steps < 10:
		var ok: Button = bs.find_child("CardOk", true, false)
		if ok == null:
			break
		await _press(ok)
		await _wait(0.15)
		steps += 1
	check(steps == bs.TUTORIAL.size() and Profile.tutorial_done and not get_tree().paused, "tutorial steps read (%d)" % steps)
	# a first-time enemy gets a card with its weakness
	Profile.seen.erase("crow")
	bs._introduce("crow")
	await _wait(0.2)
	check(bs.card_open and get_tree().paused, "new enemy card pauses")
	var okc: Button = bs.find_child("CardOk", true, false)
	await _press(okc)
	await _wait(0.15)
	check(not bs.card_open and not get_tree().paused, "enemy card closes and the battle resumes")
	for k in GameData.defs()["enemies"]:
		Profile.seen[k] = true   # the rest of the test drives the battle without cards
	var b := bs.battle
	var g0 := b.gold
	# tap spot -> ring -> tap archer twice
	var sp := b.spots[2] + bs._offset
	await _click(sp)
	await _wait(0.3)
	check(bs._ring != null and bs._ring_btns.size() == 4, "build ring opens")
	# level 1 has barracks and archers: catapult and mage are locked with their level
	var locked := bs._ring_btns.filter(func(x): return x.key.begins_with("lock:"))
	var keys: Array = bs._ring_btns.map(func(x): return x.key)
	check(locked.size() == 2 and keys.has("barracks") and keys.has("archer"), "level 1: barracks and archer open, two locked (%s)" % str(keys))
	var lock_cat: Variant = null
	for x in locked:
		if String(x.key).contains("catapult"):
			lock_cat = x
	if lock_cat != null:
		await _press(lock_cat)
		await _wait(0.1)
	check(b.towers.is_empty() and bs.info_body.text.contains("2. bölümde"), "locked catapult says it opens at level 2")
	check(not b.can_rain() and b.spell_allowed("reinforce"), "level 1: rain locked, reinforcements open")
	# the rest of the test drives every tower: lift the gates
	b.gated = false
	BattleScreen.ungated = true
	bs._close_menus()
	await _click(sp)
	await _wait(0.3)
	var archer_btn: MedalButton = bs._ring_btns[0]
	await _press(archer_btn)
	await _wait(0.2)
	check(b.towers.is_empty() and bs._preview == "archer", "first tap previews")
	var undo: MedalButton = bs._ring.get_node_or_null("RingUndo")
	check(undo != null, "armed choice shows a red X")
	if undo != null:
		await _press(undo)
		await _wait(0.2)
		check(bs._ring != null and bs._preview == "" and b.towers.is_empty(), "red X takes the choice back")
	var rc: MedalButton = bs._ring.get_node_or_null("RingClose") if bs._ring != null else null
	check(rc != null and rc.visible, "ring has a close X")
	if rc != null:
		await _press(rc)
		await _wait(0.1)
		check(bs._ring == null, "close X closes the ring")
	await _click(sp)
	await _wait(0.3)
	archer_btn = bs._ring_btns[0]
	await _press(archer_btn)
	await _wait(0.1)
	await _press(archer_btn)
	await _wait(0.1)
	check(b.towers.size() == 1 and b.gold == g0 - 70, "second tap builds archer")
	# upgrade via tower ring
	b.gold += 500
	await _click(b.spots[2] + bs._offset + Vector2(0, -30))
	await _wait(0.3)
	var up: MedalButton = null
	for x in bs._ring_btns:
		if x.key == "upgrade":
			up = x
	check(up != null, "tower ring has upgrade")
	if up != null:
		await _press(up)
		await _press(up)
		check(b.towers[0].level == 1, "upgrade works")
		b.upgrade(b.towers[0])
		bs._close_menus()
		await _click(b.spots[2] + bs._offset + Vector2(0, -30))
		await _wait(0.3)
		var evo: MedalButton = null
		for x in bs._ring_btns:
			if x.key == "evo:frost":
				evo = x
		check(evo != null, "level III tower offers evolutions")
		if evo != null:
			await _press(evo)
			await _press(evo)
			check(b.towers[0].level == 3 and b.towers[0].branch == "frost", "evolve to frost archers")
			# specialisation skills appear on the evolved tower's ring
			bs._close_menus()
			await _click(b.spots[2] + bs._offset + Vector2(0, -30))
			await _wait(0.3)
			var sk: MedalButton = null
			for x in bs._ring_btns:
				if x.key == "skill:0":
					sk = x
			check(sk != null, "evolved tower offers skills")
			if sk != null:
				var gs := b.gold
				await _press(sk)
				await _press(sk)
				check(b.skill_rank(b.towers[0], String(b.skill_defs(b.towers[0])[0]["id"])) == 1 and b.gold < gs, "skill rank 1 bought")
			bs._close_menus()
	# tapping an enemy shows its field note
	var en := b._spawn("bandit", 0, 300.0)
	for dd in range(120, 900, 20):   # a stretch of road clear of plots and the hero
		en.dist = float(dd)
		b._place_enemy(en)
		var clear := en.pos.distance_to(b.hero.pos) > 60.0
		for spt in b.spots:
			if absf(en.pos.x - spt.x) < 50.0 and en.pos.y > spt.y - 100.0 and en.pos.y < spt.y + 40.0:
				clear = false
		if clear:
			break
	await _frames(2)
	await _click(en.pos + bs._offset + Vector2(0, -18))
	check(bs.info_title.text.ends_with(String(b.defs["enemies"]["bandit"]["name"])), "enemy info on tap")
	bs._hide_info()
	en.alive = false
	b.enemies.erase(en)
	# wave call
	await _press(bs._wave_btns[0])
	check(b.state == Battle.State.RUNNING, "wave started from horn button")
	# pause
	await _press(bs.btn_pause)
	check(get_tree().paused, "pause")
	bs._close_pause()
	await _frames(2)
	check(not get_tree().paused, "resume")
	# hero move
	await _click(b.hero.pos + bs._offset + Vector2(0, -20))
	check(bs._hero_sel, "hero selected")
	var dest := Vector2(400, 300)
	await _click(dest + bs._offset)
	check(b.hero.home.distance_to(dest) < 1.0, "hero ordered to move")
	# a selected hero walks onto a tower plot instead of opening its menu
	await _click(b.hero.pos + bs._offset + Vector2(0, -20))
	var plot := b.spots[b.spots.size() - 1]
	await _click(plot + bs._offset)
	check(b.hero.home.distance_to(plot) < 1.0 and bs._sel_spot < 0, "hero walks onto a plot when ordered")
	# zoom in on a point, it stays under the cursor; zoom back out
	var focus := Vector2(640, 360)
	var before := bs.to_world(focus)
	bs._zoom_at(focus, 1.6)
	check(absf(bs._zoom - 1.6) < 0.01 and bs.to_world(focus).distance_to(before) < 1.0, "zoom keeps focus point")
	bs._offset += Vector2(5000, 5000)
	bs._clamp_camera()
	check(bs.to_world(Vector2.ZERO).x >= -160.0 - 0.5 and bs.to_world(Vector2.ZERO).y >= -0.5, "pan clamped to map")
	bs._zoom_at(focus, 1.0)
	bs._layout()
	# ability needs running battle
	await _ff(bs, 12.0, false)
	await _press(bs.btn_rain)
	check(bs._aim == "rain", "rain aiming")
	await _click(Vector2(500, 300) + bs._offset)
	check(b.rain_cd > 0.0, "rain cast")
	# rewarded-ad boost -> next reinforcements bring four men
	await _press(bs.btn_boost)
	await _wait(0.8)
	check(b.boosts == 1, "boost bought with rewarded ad")
	var units0 := b.units.size()
	b.reinforce_cd = 0.0
	b.cast_reinforce(b.paths[0].pts[3])
	check(b.units.size() - units0 == 4 and b.boosts == 0, "boosted reinforcements: 4 men")
	# rewarded-ad freeze
	await _press(bs.btn_freeze)
	await _wait(0.8)
	check(b.freezes_used == 1, "freeze via rewarded ad")
	# gold spells: tray, aim, cast, shared price goes up
	await _wait(6.5)
	b.gold = 5000
	await _press(bs.btn_gold)
	await _wait(0.1)
	check(bs.gs_tray.visible and bs.gs_btns.size() == 5, "gold spell tray opens with five spells")
	var price0 := b.gold_spell_price()
	check(bs.btn_gold.caption.text == str(price0), "gold button shows the price")
	await _press(bs.gs_btns["bolt"])
	check(bs._aim == "gs:bolt", "lightning aiming")
	var g_before := b.gold
	await _click(b.paths[0].pts[4] * bs._zoom + bs._offset)
	check(b.gold_casts == 1 and g_before - b.gold == price0, "lightning cast, price paid")
	check(b.gold_spell_price() > price0 and bs.btn_gold.caption.text == str(b.gold_spell_price()), "every gold spell got dearer")
	await _wait(0.1)
	check(absf(float(b.gs_cd.get("bolt", 0.0)) - 60.0) < 0.5 and absf(float(b.gs_cd.get("merc", 0.0)) - 10.0) < 0.5,
			"lightning waits 60 s, the others 10 s (%.1f / %.1f)" % [float(b.gs_cd.get("bolt", 0.0)), float(b.gs_cd.get("merc", 0.0))])
	check(bs.gs_btns["merc"].caption.text == "10", "locked spell shows its wait (%s)" % bs.gs_btns["merc"].caption.text)
	await _press(bs.gs_btns["horn"])
	check(b.horn_t <= 0.0, "war horn locked right after another spell")
	await _press(bs.btn_gs_ad)
	await _wait(0.8)
	check(b.gs_fast and float(b.gs_cd.get("horn", 0.0)) <= 2.0 and float(b.gs_cd.get("bolt", 0.0)) <= 12.0,
			"ad cuts the waits by 80%% (%.1f / %.1f)" % [float(b.gs_cd.get("bolt", 0.0)), float(b.gs_cd.get("horn", 0.0))])
	await _wait(2.2)
	await _press(bs.gs_btns["horn"])
	check(b.horn_t > 0.0, "war horn sounds at once (no target)")
	await _press(bs.btn_gold)
	check(not bs.gs_tray.visible, "tray closes")
	# play out with bot
	var played0 := Sfx.played
	await _ff(bs, 900.0)
	check(b.state == Battle.State.WON, "bot wins level 1 in the real scene")
	check(Sfx.played > played0 + 20, "sounds played (%d)" % (Sfx.played - played0))
	await _wait(3.0)
	check(Profile.level_stars(1) > 0, "stars saved")
	check(Profile.level_unlocked(2), "level 2 unlocked")
	check(Profile.hero_xp > 0, "hero gained experience (%d xp)" % Profile.hero_xp)
	var rep_btn: Button = bs.find_child("ReportBtn", true, false)
	check(rep_btn != null, "result screen offers the battle report")
	if rep_btn != null:
		await _press(rep_btn)
		await _wait(0.3)
		var grid: GridContainer = bs.find_child("ReportGrid", true, false)
		check(grid != null and grid.get_child_count() >= 10, "report lists the towers (%d cells)" % (grid.get_child_count() if grid != null else 0))
		var tot := 0
		for tw in b.towers:
			tot += int(b.stats_of(tw).get("dmg", 0))
		check(tot > 0, "towers recorded their damage (%d)" % tot)
		await _press(bs.find_child("ReportClose", true, false))
		await _wait(0.2)
		check(bs.find_child("ReportGrid", true, false) == null and bs.find_child("HomeBtn", true, false) != null, "report closes back to the result")
	var home: Button = bs.find_child("HomeBtn", true, false)
	check(home != null, "result screen offers Ana Sayfa")
	if home != null:
		await _press(home)
		await _wait(0.1)
		check(AdService.showing, "level-end ad shows")
		await _wait(0.8)
		check(main.find_child("PlayBtn", true, false) != null, "Ana Sayfa returns to the title menu")
	# commanders: unlock, choose, train with an ad, take into battle
	Profile.stars["2"] = 1
	await _press(main.find_child("HeroesBtn", true, false))
	await _wait(0.3)
	check(main.find_child("Hero_ayla", true, false) != null, "four commanders listed")
	await _press(main.find_child("Hero_sena", true, false))
	await _wait(0.3)
	await _press(main.find_child("ChooseHero", true, false))
	await _wait(0.3)
	check(Profile.hero == "sena", "archer commander chosen")
	var sx := Profile.xp_of("sena")
	await _press(main.find_child("TrainHero", true, false))
	await _wait(0.8)
	check(Profile.xp_of("sena") == sx + Profile.TRAIN_XP, "training ad gives experience")
	await _press(main.find_child("BackBtn", true, false))
	await _wait(0.2)
	main.start_battle(1)
	await _wait(0.2)
	bs = main.battle()
	check(bs.battle.hero_id == "sena" and bs.battle.hero.skin == "hero_sena", "chosen commander goes to battle")
	await _ff(bs, 60.0)
	check(bs.battle.xp_gained > 0, "archer commander fights (%d xp)" % bs.battle.xp_gained)
	var ns: Array = bs.battle.next_skill()
	var pw := 0.0
	for k in bs.battle.skill_pw:
		pw += float(bs.battle.skill_pw[k])
	check(String(ns[0]) != "" and pw > 0.0, "fighting charges the skill power (%s %.0f%%)" % [ns[0], float(ns[1]) * 100.0])
	Profile.hero = "alp"
	# ad-free hour: six ads play one after another by themselves
	main.show_menu()
	await _wait(0.2)
	await _press(main.find_child("AdFreeBtn", true, false))
	var tw := 0.0
	while not Profile.is_adfree() and tw < 30.0:
		await _wait(0.5)
		tw += 0.5
	check(Profile.is_adfree() and Profile.adfree_progress == 0, "six chained ads give an ad-free hour (%.0fs)" % tw)
	var st: Label = main.find_child("AdFreeStatus", true, false)
	check(st != null and st.text.begins_with("Tamamlandı"), "ad-free reward shown")
	await _press(main.find_child("AdFreeStop", true, false))
	await _wait(0.2)
	# no level-end ad while ad-free
	main.start_battle(1)
	await _wait(0.2)
	bs = main.battle()
	bs._leave("home")
	await _wait(0.1)
	check(not AdService.showing and main.find_child("PlayBtn", true, false) != null, "no level-end ad in the ad-free hour")
	Profile.adfree_until = 0.0
	# heroic mode: one life, the last six waves, more gold
	Profile.stars["1"] = 3
	check(Profile.heroic_unlocked(1), "heroic opens at 3 stars")
	main.start_battle(1, true)
	await _wait(0.2)
	bs = main.battle()
	check(bs.battle.heroic and bs.battle.lives == 1 and bs.battle.total_waves() == 6, "heroic battle rules")
	# difficulty scales enemy health
	Profile.difficulty = "hard"
	main.start_battle(1)
	await _wait(0.2)
	bs = main.battle()
	check(bs.battle.hp_mul > 1.1, "hard difficulty: tougher enemies")
	Profile.difficulty = "normal"
	# defeat + second chance
	main.start_battle(2)
	await _wait(0.2)
	bs = main.battle()
	bs.battle.call_wave()
	bs.battle.lives = 1
	await _ff(bs, 120.0, false)
	check(bs.battle.state == Battle.State.LOST, "defeat")
	await _wait(1.5)
	bs._second_chance()
	await _wait(1.0)
	check(bs.battle.state == Battle.State.RUNNING and bs.battle.lives == 10, "second chance via rewarded ad")
	# unspent stars: a warning before the battle
	main.show_level(1)
	await _wait(0.3)
	await _press(main.find_child("Play1", true, false))
	await _wait(0.3)
	check(main.find_child("StarWarning", true, false) != null, "unspent stars warning before battle")
	await _press(main.find_child("SpendStars", true, false))
	await _wait(0.3)
	check(main.find_child("UpgradeScroll", true, false) != null, "warning leads to the upgrades")
	await _press(main.find_child("UpgradesClose", true, false))
	await _wait(0.3)
	check(main.find_child("Play1", true, false) != null, "closing upgrades returns to the level")
	await _press(main.find_child("Play1", true, false))
	await _wait(0.3)
	await _press(main.find_child("StartAnyway", true, false))
	await _wait(0.3)
	check(main.battle() != null, "start anyway starts the battle")
	main.show_upgrades(main.show_menu)
	await _wait(0.3)
	check(Profile.free_stars() == Profile.total_stars(), "upgrade screen")
	var sc: ScrollContainer = main.find_child("UpgradeScroll", true, false)
	var cl: Button = main.find_child("UpgradesClose", true, false)
	check(sc != null and cl != null and cl.get_global_rect().end.y <= 720.0 and main.find_child("BackBtn", true, false) != null,
			"upgrade screen fits with back and close buttons")
	var rows := sc.get_child(0) as Control
	check(rows.size.y <= sc.size.y + 1.0, "all upgrade rows fit without scrolling (%.0f / %.0f)" % [rows.size.y, sc.size.y])
	var r4 := Profile.reached_level() >= 4
	check(Profile.can_buy_upgrade("barracks_dmg") == (r4 and Profile.free_stars() >= 2), "tier 2 needs level 4, not tier 1")
	check(Profile.buy_upgrade("barracks_hp") and Profile.free_stars() == Profile.total_stars() - 1, "tier 1 costs one star")
	Profile.reset_upgrades()
	main.show_upgrades()
	await _wait(0.2)
	await _press(main.find_child("UpgradesClose", true, false))
	await _wait(0.2)
	check(main.find_child("PlayBtn", true, false) != null, "close returns to the menu")
	await _subs_test()
	await _hero_unlock_test()
	await _online_gate_test()
	await _rank_badge_test()
	print("SELFTEST %d checks, %d failed" % [checks, fails])


## Online needs 2 stars on level 1, or 1 star and the whole tutorial.
func _online_gate_test() -> void:
	var keep_stars: Dictionary = Profile.stars.duplicate(true)
	var keep_acc := Profile.account
	Profile.account = true
	Profile.stars = {}
	Profile.tutorial_full = false
	Profile.tutorial_forced = false
	main.show_online()
	await _wait(0.2)
	check(main.find_child("OnlineGate", true, false) != null and main.find_child("CreateRoom", true, false) == null,
			"online: shut without level 1")
	Profile.stars = {"1": 1}
	main.show_online()
	await _wait(0.2)
	check(Profile.online_block() == "tutorial" and main.find_child("OnlineGate", true, false) != null,
			"online: 1 star with a skipped tutorial is not enough")
	await _press(main.find_child("GateGo", true, false))
	await _wait(0.5)
	var bs = main.battle()
	check(bs != null and Profile.tutorial_forced and bs.card_open, "online: the gate starts level 1 with the tutorial")
	var skip_btn := false
	for b in (bs.find_children("*", "Button", true, false) if bs != null else []):
		if (b as Button).text == "Eğitimi geç" and (b as Button).is_visible_in_tree():
			skip_btn = true
	check(not skip_btn, "online: this tutorial cannot be skipped")
	var steps := 0
	while bs != null and bs.card_open and steps < 10:
		await _press(bs.find_child("CardOk", true, false))
		await _wait(0.25)
		steps += 1
	check(Profile.tutorial_full and not Profile.tutorial_forced and Profile.online_block() == "", "online: tutorial read through opens online play")
	Profile.stars = {"1": 2}
	Profile.tutorial_full = false
	check(Profile.online_block() == "", "online: 2 stars open it without the tutorial")
	main.show_online()
	await _wait(0.2)
	check(main.find_child("CreateRoom", true, false) != null, "online: the room screen opens")
	Profile.stars = keep_stars
	Profile.account = keep_acc
	Profile.tutorial_full = true
	main.show_menu()
	await _wait(0.2)


## The global-rank badge sits right of the war-chest button and fits the bar.
func _rank_badge_test() -> void:
	var keep: Dictionary = Net.ranks.duplicate()
	Net.ranks = {"stars": 3, "level": 2, "hero": 1}
	main.start_battle(1)
	await _wait(1.4)
	var bs = main.battle()
	var rb: Control = bs.find_child("RankBanner", true, false) if bs != null else null
	check(rb != null and rb.visible, "rank badge shows before the first wave")
	if rb != null:
		var r := rb.get_global_rect()
		var fr: Rect2 = bs.funds_btn.get_global_rect()
		var ok: bool = r.position.x >= (fr.end.x if bs.funds_btn.visible else 300.0) - 1.0 and r.end.x < bs.btn_speed.get_global_rect().position.x
		check(ok and r.position.y < 40.0, "rank badge beside the war chest, clear of the buttons (%s / %s)" % [r, fr])
		var txt: Label = rb.find_child("RankText", true, false)
		check(txt != null and txt.text == "GLOBAL 1.", "rank badge says GLOBAL 1.")
	await _shot(OS.get_user_data_dir(), "rank_badge")
	Net.ranks = keep
	main.show_menu()
	await _wait(0.2)


## Winning the level that frees a commander shows the reveal once, after the ad.
func _hero_unlock_test() -> void:
	main.current_level = 1
	check(main.fresh_hero() == "", "no commander reveal after level 1")
	Profile.stars["2"] = maxi(1, Profile.level_stars(2))
	Profile.seen.erase("hero:sena")
	main.current_level = 2
	check(main.fresh_hero() == "sena", "level 2 win frees Avcı Hilal")
	var played0 := Sfx.played
	main._on_battle_exit("home")
	await _wait(1.8)
	check(main.find_child("HeroUnlock", true, false) != null, "commander reveal shown")
	var hn: Label = main.find_child("HeroName", true, false)
	check(hn != null and hn.text == "AVCI HİLAL", "reveal names the commander (%s)" % (hn.text if hn != null else "-"))
	check(Sfx.played > played0, "reveal fanfare plays")
	await _press(main.find_child("HeroUnlockOk", true, false))
	await _wait(0.3)
	check(main.find_child("PlayBtn", true, false) != null, "reveal continues to where the player was going")
	check(main.fresh_hero() == "", "reveal shown only once")


func _subs_test() -> void:
	Billing.mock_seconds = 0.3
	Profile.set_sub(0)
	# 2x speed without a subscription: one short ad per battle
	main.start_battle(1)
	await _wait(0.3)
	var bs: BattleScreen = main.battle()
	bs._cards.clear()
	bs._next_card()
	var ads0 := Profile.ads_left("speed")
	await _press(bs.btn_speed)
	await _wait(0.8)
	check(bs.speed == 2 and Profile.ads_left("speed") == ads0 - 1, "2x speed after a short ad")
	await _press(bs.btn_speed)
	await _press(bs.btn_speed)
	await _wait(0.2)
	check(bs.speed == 2 and Profile.ads_left("speed") == ads0 - 1, "2x stays free for the rest of the battle")
	main.show_menu()
	await _wait(0.3)
	var sb: Button = main.find_child("SubBtn", true, false)
	check(sb != null and main.find_child("AdFreeBtn", true, false) != null, "menu offers the subscriptions")
	await _press(sb)
	await _wait(0.4)
	check(main.find_child("SubCard1", true, false) != null and main.find_child("SubCard3", true, false) != null, "three subscription plans")
	var pr: Label = main.find_child("SubPrice2", true, false)
	check(pr != null and pr.text.contains("100"), "plan price shown (%s)" % (pr.text if pr else "-"))
	var cards: Control = main.find_child("SubCards", true, false)
	check(cards != null and cards.get_global_rect().end.x <= 1280.0 and cards.get_global_rect().end.y <= 720.0, "plans fit on screen")
	await _press(main.find_child("SubBuy2", true, false))
	await _wait(1.0)
	check(Profile.sub() == 2 and Profile.star_heroes() and not Profile.free_boost(), "Yıldızlı Komutan plan active")
	var b2: Button = main.find_child("SubBuy2", true, false)
	check(b2 != null and b2.disabled, "active plan marked")
	main.show_menu()
	await _wait(0.3)
	check(main.find_child("AdFreeBtn", true, false) == null, "no ad-free-hour button for subscribers")
	main.start_battle(1)
	await _wait(0.3)
	bs = main.battle()
	check(bs.battle.hero_star and bs.battle.hero_skill_cost("warcry") == 50.0, "starred commander in battle (50 power)")
	ads0 = Profile.ads_left("speed")
	await _press(bs.btn_speed)
	await _wait(0.3)
	check(bs.speed == 2 and Profile.ads_left("speed") == ads0, "subscriber: 2x without an ad")
	main.show_subs(main.show_menu)
	await _wait(0.3)
	await _press(main.find_child("SubBuy3", true, false))
	await _wait(1.0)
	check(Profile.sub() == 3 and Profile.free_boost(), "upgrade to Sınır Beyi")
	main.start_battle(1)
	await _wait(0.3)
	bs = main.battle()
	bs._cards.clear()
	bs._next_card()
	bs._call_wave()
	await _wait(0.3)
	var boost_ads := Profile.ads_left("boost")
	await _press(bs.btn_boost)
	await _wait(0.3)
	check(bs.battle.boosts > 0 and Profile.ads_left("boost") == boost_ads, "Sınır Beyi: boost without an ad")
	await _ff(bs, 20.0)
	check(bs.battle.xp_gained >= 0, "starred battle runs")
	main.show_subs(main.show_menu)
	await _wait(0.3)
	await _press(main.find_child("SubManage", true, false))
	await _wait(0.3)
	check(Profile.sub() == 0, "test cancel ends the perks")
	main.show_menu()
	await _wait(0.2)


func _perf() -> void:
	main.start_battle(3)
	await _wait(0.3)
	var bs: BattleScreen = main.battle()
	var b := bs.battle
	b.gold = 99999
	for i in b.spots.size():
		var t := b.build(i, "wall" if b.is_gate_spot(i) else ["archer", "barracks", "mage", "catapult"][i % 4])
		if t == null:
			continue
		b.upgrade(t)
		b.upgrade(t)
		if t.kind != "wall":
			var names: Array = b.defs["towers"][t.kind]["branches"].keys()
			b.evolve(t, names[(i / 4) % 2])
	b.lives = 14
	bs.view.on_event({"t": "leak", "a": 6, "p": b.gate_pos()})   # a burning village too
	b.lives = 999   # the test crowd starts deep on the road: never lose mid-measurement
	b.call_wave()
	for i in 140:
		var e := b._spawn(["bandit", "wolf", "pikeman", "necro", "crow", "troll", "raider", "wyvern", "beetle", "berserker"][i % 10], 0)
		e.dist = 100.0 + i * 12.0
		b._place_enemy(e)
	await _wait(1.0)
	bs.view.prof_draw_us = 0
	bs.view.prof_step_us = 0
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var dc := 0.0
	var prim := 0.0
	var worst := 0.0
	var last := t0
	while Time.get_ticks_usec() - t0 < 4_000_000:
		await get_tree().process_frame
		frames += 1
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		dc += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		prim += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	var secs := (Time.get_ticks_usec() - t0) / 1e6
	print("PERF view draw=%.2fms step=%.2fms particles=%d" % [bs.view.prof_draw_us / 1000.0 / frames,
			bs.view.prof_step_us / 1000.0 / frames, bs.view._parts.size()])
	var ts := Time.get_ticks_usec()
	for i in 120:
		b.step()
		b.events.clear()
	var step_ms := (Time.get_ticks_usec() - ts) / 1000.0 / 120.0
	print("PERF sim step=%.3fms (x2 speed at 60fps = %.2fms/frame)" % [step_ms, step_ms * 2])
	print("PERF enemies=%d units=%d towers=%d fps=%.1f draw_calls=%.0f primitives=%.0f worst_frame=%.1fms process=%.2fms" % [
		b.enemies.size(), b.units.size(), b.towers.size(), frames / secs, dc / frames, prim / frames, worst,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0])


# ---------------------------------------------------------------- co-op (two or three game instances)

func _arg(k: String, def := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + k + "="):
			return a.substr(k.length() + 3)
	return def


func _until(cond: Callable, secs: float) -> bool:
	var t := 0.0
	while t < secs:
		if cond.call():
			return true
		await _frames(1)
		t += get_process_delta_time()
	return cond.call()


var _hold_seen: Array = []


## Host side of the drop test: the guest's link goes, my battle pauses, then resumes.
func _watch_hold(bs: BattleScreen, shots: String) -> void:
	if not await _until(func(): return bs.coop_hold, 240.0):
		return
	_hold_seen.append("pause")
	await _wait(0.4)
	if bs.find_child("HoldCard", true, false) != null:
		_hold_seen.append("card")
	if shots != "":
		await _shot(shots, "c09_host_paused")
	# after 10 s the vote: I choose to wait for him
	if await _until(func(): return bs.find_child("VoteKick2", true, false) != null, 20.0):
		_hold_seen.append("vote")
		await _wait(0.3)
		if shots != "":
			await _shot(shots, "c10_host_vote")
		var wb: Button = bs.find_child("VoteWait2", true, false)
		if wb != null:
			wb.pressed.emit()
	if await _until(func(): return not bs.coop_hold, 40.0):
		_hold_seen.append("resume")


## Plays one co-op battle against the local server: --coop=host|guest|watch
## --server=http://127.0.0.1:8787 --room-file=PATH (--shots=DIR for pictures).
func _coop_test(role: String) -> void:
	var file := _arg("room-file", "user://room.txt")
	var shots := _arg("shots", "")
	Profile.wipe()
	Profile.player_name = {"host": "Atakan", "guest": "Melih", "watch": "Elif"}.get(role, "Kerem")
	Profile.hero = {"host": "alp", "guest": "sena", "watch": "kerem"}.get(role, "alp")
	Profile.tutorial_done = true
	main._hook_online()
	if role == "host":
		Online.create_room()
		check(await _until(func(): return Online.code != "" and Online.me > 0, 10.0), "host: room created")
		var f := FileAccess.open(file, FileAccess.WRITE)
		f.store_string(Online.code)
		f.close()
		main.show_lobby()
		check(await _until(func(): return Online.count("lobby") >= 2, 60.0), "host: the guest is in the lobby")
		Online.say("selam amk hazır mısınız")
		check(await _until(func(): return Online.chat_log.any(func(l): return String(l["text"]).contains("hazır")), 5.0),
				"host: chat comes back from the room")
		check(Online.chat_log.any(func(l): return String(l["text"]) == "selam *** hazır mısınız"), "host: chat is cleaned")
		await _wait(0.5)
		if shots != "":
			await _shot(shots, "c01_lobby_host")
		var go: Button = main.find_child("LobbyStart", true, false)
		check(go != null and not go.disabled, "host: start button ready (%s)" % ("missing" if go == null else ("disabled" if go.disabled else "ok")))
		if go != null:
			print("start button at ", go.get_global_rect())
			await _press(go)
		if not await _until(func(): return main.battle() != null, 3.0):
			print("click did not start; host=", Online.is_host(), " lobby=", Online.count("lobby"), " state=", Online.my_state())
	else:
		check(await _until(func(): return FileAccess.file_exists(file), 60.0), role + ": room code found")
		await _wait(0.4)
		var code := FileAccess.get_file_as_string(file).strip_edges()
		if role == "watch":
			check(await _until(func(): return main.battle() == null, 1.0), "watch: not in a battle")
			# the host writes <room-file>.go once its battle is running
			check(await _until(func(): return FileAccess.file_exists(file + ".go"), 120.0), "watch: the host's battle is running")
			await _wait(1.0)
			main._follow = "Melih"
			Online.join(code, true)
		else:
			Online.join(code)
			check(await _until(func(): return Online.me > 0, 10.0), role + ": joined the room")
			main.show_lobby()
	check(await _until(func(): return main.battle() != null, 60.0), role + ": the battle began")
	var bs: BattleScreen = main.battle()
	if bs == null:
		return
	if role == "host":
		var gf := FileAccess.open(file + ".go", FileAccess.WRITE)
		gf.store_string("go")
		gf.close()
	check(bs.is_coop() and bs.n_players == 2, role + ": two maps")
	if role == "watch":
		check(bs.spectating and bs.mirrors.size() == 2, "watch: every map is a mirror")
		check(bs.me == 2, "watch: following Melih's map (2)")
		check(await _until(func(): return (bs.mirrors[1] as CoopSync.Mirror).age < 1.0 and (bs.mirrors[2] as CoopSync.Mirror).age < 1.0, 10.0),
				"watch: both maps stream in")
		await _wait(3.0)
		if shots != "":
			await _shot(shots, "c05_watch")
		check(await _until(func(): return bs.finished, 400.0), "watch: sees the end")
		await _wait(1.6)
		check(main.find_child("LobbyBtn", true, false) != null, "watch: end panel with Lobiye Dön")
		return
	var me := 1 if role == "host" else 2
	check(bs.me == me and is_equal_approx(bs.own_root.position.y, (me - 1) * BattleScreen.STRIDE), role + ": my map sits in my slot")
	check(bs.battle.wave_hold and bs.battle.coop, role + ": the room runs the waves")
	check(bs.chat != null, role + ": chat box in battle")
	bs.bot = BattleBot.new(bs.battle)
	await _ff(bs, 6.0)
	if role == "host":
		_watch_hold(bs, shots)
	var other := 2 if me == 1 else 1
	var om: CoopSync.Mirror = bs.mirrors[other]
	check(await _until(func(): return om.age < 1.0 and om.b.towers.size() > 0, 15.0), role + ": the other map streams in with its towers")
	check(bs.battle.wave >= 1, role + ": wave 1 started (by the room)")
	if role == "host":
		bs.battle.gold += 3000
		bs.battle.gs_cd.clear()
		bs._set_aim("gs:bolt")
		var target := Vector2(640, 360)
		var gold0 := bs.battle.gold
		bs._tap_other(2, target)
		check(bs.battle.gold < gold0, "host: paid for the gift")
		bs._send_gold(2, 100, func(): pass)
		check(await _until(func(): return Online.chat_log.any(func(l): return String(l["text"]).contains("Melih'e Gök")), 5.0),
				"host: 'Atakan, Melih'e … hediye etti' in the chat")
		check(await _until(func(): return bs.find_child("AskCard", true, false) != null, 30.0), "host: Melih asks for gold")
		if shots != "":
			await _wait(0.3)
			await _shot(shots, "c02_host_battle")
		bs._go_home(true)
		await _wait(0.8)
		bs._offset.y -= 900.0
		bs._clamp_camera()
		await _wait(0.3)
		if shots != "":
			await _shot(shots, "c03_host_sees_melih")
		bs._idle_t = 99.0
		await _wait(1.2)
		check(bs._offset.distance_to(bs._home_offset()) < 60.0, "host: idle camera returns home")
	else:
		check(await _until(func(): return Online.chat_log.any(func(l): return String(l["text"]).contains("hediye etti")), 30.0),
				"guest: the gift note arrives")
		check(await _until(func(): return Online.chat_log.any(func(l): return String(l["text"]).contains("100 altın gönderdi")), 10.0),
				"guest: the gold note arrives")
		Online.send({"t": "ask", "to": 1, "a": 100})
		Online.say("teşekkürler!")
		var w0 := bs.battle.wave
		bs.battle.gs_cd.clear()
		check(await _until(func(): return bs.battle.can_call_wave(), 60.0), "guest: can call the next wave early")
		bs._call_wave()
		check(await _until(func(): return bs.battle.wave > w0, 10.0), "guest: the early wave starts")
		check(Online.chat_log.any(func(l): return String(l["text"]).contains("erken başlattı")), "guest: 'erken başlattı' note")
		if shots != "":
			await _shot(shots, "c04_guest_battle")
		# the connection drops mid-battle: the room waits, I come back where I was
		var wv := bs.battle.wave
		var gold_before := bs.battle.gold
		Online.test_block = true   # stay away long enough for the vote to open
		Online.ws.close()
		check(await _until(func(): return Online.lost, 6.0), "guest: knows the connection is gone")
		check(await _until(func(): return bs.find_child("HoldCard", true, false) != null, 3.0), "guest: 'BAĞLANTI KOPTU' card")
		var t_frozen := bs.battle.time
		var moved := false
		for i in 8:   # it reconnects within a second or so on a local server
			await _frames(1)
			if Online.lost and not is_equal_approx(bs.battle.time, t_frozen):
				moved = true
		check(not moved, "guest: my map holds still while the link is down")
		if shots != "":
			await _shot(shots, "c08_guest_lost")
		await _wait(14.0)
		Online.test_block = false
		check(await _until(func(): return not Online.lost and Online.connected, 25.0), "guest: reconnected by itself (%d tries)" % Online.tries)
		check(await _until(func(): return bs.find_child("HoldCard", true, false) == null, 10.0), "guest: the card goes, the battle goes on")
		check(bs.battle.wave >= wv and bs.battle.gold >= gold_before - 1, "guest: my map is where I left it")
		check(Online.chat_log.any(func(l): return String(l["text"]).contains("yeniden bağlandın")), "guest: 'yeniden bağlandın' note")
	var waves_seen := bs.battle.wave
	await _ff(bs, 900.0)
	if role == "host":
		check(_hold_seen.size() >= 4, "host: saw the room pause for Melih and go on (%s)" % str(_hold_seen))
	check(await _until(func(): return bs.finished, 120.0), role + ": the battle ended for both")
	check(bs.battle.wave >= waves_seen, role + ": waves only go forward")
	await _wait(1.6)
	var lb: Button = main.find_child("LobbyBtn", true, false)
	check(lb != null, role + ": end panel has Lobiye Dön")
	check(lb != null and lb.text.contains("/2"), role + ": it counts who is back (" + (lb.text if lb != null else "") + ")")
	if role == "host":
		if shots != "":
			await _shot(shots, "c06_end_host")
		await _press(lb)
		check(await _until(func(): return main.find_child("Lobby", true, false) != null, 5.0), "host: back in the lobby")
		check(await _until(func(): return Online.back == 2, 20.0), "host: 2/2 back")
		if shots != "":
			await _wait(0.4)
			await _shot(shots, "c07_lobby_after")
	else:
		await _wait(2.0)
		await _press(lb)
		check(await _until(func(): return main.find_child("Lobby", true, false) != null, 5.0), role + ": back in the lobby")
		await _wait(6.0)
	print("COOP %s: %d checks, %d failed" % [role, checks, fails])


# ---------------------------------------------------------------- every button

## What a finger would hit at `p`: the control on top, and the parents it
## passes the touch on to.
func _hits(p: Vector2) -> Array:
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	await _frames(2)
	var out := []
	var c: Node = get_viewport().gui_get_hovered_control()
	while c is Control:
		out.append(c)
		if (c as Control).mouse_filter == Control.MOUSE_FILTER_STOP:
			break
		c = c.get_parent()
	return out


## Every visible button and text box under `scope` must be on the screen and
## must be what a finger hits: nothing may lie over it, seen or unseen.
func _audit(where: String, scope: Node) -> void:
	await _wait(0.55)
	if scope == null:
		check(false, where + ": screen is there")
		return
	var view := Rect2(Vector2.ZERO, get_viewport().get_visible_rect().size)
	var n := 0
	var bad := []
	for found in scope.find_children("*", "Control", true, false):
		if not is_instance_valid(found):   # the list was filled anew meanwhile
			continue
		var c: Control = found
		if not (c is BaseButton or c is LineEdit or c is Slider) or not c.is_visible_in_tree() or c.mouse_filter == Control.MOUSE_FILTER_IGNORE:
			continue
		var r := c.get_global_rect()
		var clip := view
		var scrolls := false
		var a := c.get_parent()
		while a is Control:
			if a is ScrollContainer:
				clip = clip.intersection((a as Control).get_global_rect())
				scrolls = true
			a = a.get_parent()
		var label := "%s '%s'" % [c.name, String(c.get("text")) if c.get("text") != null else ""]
		if scrolls and not clip.has_point(r.get_center()):
			continue
		n += 1
		if not scrolls and not view.grow(1).encloses(r):
			bad.append(label + " off screen " + str(r))
			continue
		var hit: Array = await _hits(r.get_center())
		if not is_instance_valid(c):
			continue
		if not hit.has(c):
			bad.append(label + " covered by " + (str(hit[0].get_path()).right(60) if not hit.is_empty() else "nothing"))
	check(bad.is_empty() and n > 0, "%s: %d buttons can be pressed %s" % [where, n, "" if bad.is_empty() else str(bad)])


## Presses the back arrow and expects to land on the screen named `want`.
func _back_to(where: String, want: String) -> void:
	var b: Control = main.find_child("BackBtn", true, false)
	if b == null:
		check(false, where + ": has a back arrow")
		return
	await _press(b)
	await _wait(0.3)
	check(main.find_child(want, true, false) != null, "%s: back arrow leads to %s" % [where, want])


func _button_audit(size: String) -> void:
	Profile.wipe()
	AdService.mock_seconds = 0.2
	AdService.interstitial_mock_seconds = 0.2
	for ratio in [Vector2i(int(size.get_slice("x", 0)), int(size.get_slice("x", 1)))]:
		get_window().size = ratio
		await _wait(0.3)
		var z := "[%dx%d] " % [ratio.x, ratio.y]
		Profile.account = false
		Profile.stars = {}
		main.show_account(main.show_menu, true)
		await _audit(z + "account (new)", main.ui_root)
		main.show_account(main.show_menu, false, true)
		await _audit(z + "account (login)", main.ui_root)
		Profile.account = true
		Profile.player_name = "Atakan"
		main.show_menu()
		await _audit(z + "menu", main.ui_root)
		await _press(main.find_child("OnlineBtn", true, false))
		await _audit(z + "online gate", main.ui_root)
		await _back_to(z + "online gate", "PlayBtn")
		Profile.stars = {"1": 3, "2": 3, "3": 2, "4": 2, "5": 1}
		Profile.tutorial_done = true
		main.show_menu()
		await _wait(0.5)
		await _press(main.find_child("OnlineBtn", true, false))
		await _audit(z + "online", main.ui_root)
		await _back_to(z + "online", "PlayBtn")
		main.show_online()
		main.show_friends(main.show_online)
		await _audit(z + "friends", main.ui_root)
		await _back_to(z + "friends", "OnlineMenu")
		Online.lost = true   # looks like a room without a server
		Online.lost_secs = 0.0
		Online.test_block = true
		Online.code = "ABCD"
		Online.me = 1
		Online.host = 1
		Online.players = [{"s": 1, "name": "Atakan", "hero": "alp", "st": "lobby", "bs": 0},
				{"s": 2, "name": "Melih", "hero": "sena", "st": "lobby", "bs": 0}]
		main.show_lobby()
		await _audit(z + "lobby", main.ui_root)
		await _back_to(z + "lobby", "OnlineMenu")
		check(not Online.in_room(), z + "lobby: back arrow leaves the room")
		Online.test_block = false
		main.show_board()
		await _audit(z + "leaderboard", main.ui_root)
		await _back_to(z + "leaderboard", "PlayBtn")
		main.show_heroes("", main.show_menu)
		await _audit(z + "commanders", main.ui_root)
		await _back_to(z + "commanders", "PlayBtn")
		main.show_upgrades(main.show_menu)
		await _audit(z + "upgrades", main.ui_root)
		await _back_to(z + "upgrades", "PlayBtn")
		main.show_subs(main.show_menu)
		await _audit(z + "subscriptions", main.ui_root)
		await _back_to(z + "subscriptions", "PlayBtn")
		main.show_campaign()
		await _audit(z + "campaign", main.ui_root)
		main.show_level(2)
		await _audit(z + "level", main.ui_root)
		main.show_settings()
		await _audit(z + "settings", main.ui_root)
		main.show_credits()
		await _audit(z + "credits", main.ui_root)
		main.show_rename(main.show_menu)
		await _audit(z + "rename", main.ui_root)
		main.start_battle(5)
		await _wait(0.4)
		var bs: BattleScreen = main.battle()
		await _audit(z + "battle", bs)
		bs._open_pause()
		await _audit(z + "battle pause", bs.overlay)
	main.show_menu()
	print("BUTTONS %d checks, %d failed" % [checks, fails])
