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
		if a.begins_with("--capture"):
			var dir := a.get_slice("=", 1) if a.contains("=") else "user://shots"
			await _capture(dir)
		elif a.begins_with("--fxshots="):
			await _capture_fx(a.get_slice("=", 1))
		elif a == "--selftest":
			await _selftest()
		elif a == "--perf":
			await _perf()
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
	main.show_upgrades(main.show_menu)
	await _wait(0.5)
	await _shot(dir, "02f_upgrades")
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
				b.skill_cd[ids[0]] = 0.0
			if k == 5:
				if id == "ayla":
					for u in b.units:
						if u.tower == tw:
							u.alive = false
							u.respawn_t = 30.0
				b.skill_cd[ids[1]] = 0.0
				if id == "alp":
					b.hero.hp = b.hero.max_hp * 0.4
			await _wait(0.2)
			await _shot(dir, "hero_%s_%d" % [id, k])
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
	var archer_btn: MedalButton = bs._ring_btns[0]
	await _press(archer_btn)
	await _wait(0.1)
	check(b.towers.is_empty() and bs._preview == "archer", "first tap previews")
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
	# play out with bot
	var played0 := Sfx.played
	await _ff(bs, 900.0)
	check(b.state == Battle.State.WON, "bot wins level 1 in the real scene")
	check(Sfx.played > played0 + 20, "sounds played (%d)" % (Sfx.played - played0))
	await _wait(3.0)
	check(Profile.level_stars(1) > 0, "stars saved")
	check(Profile.level_unlocked(2), "level 2 unlocked")
	check(Profile.hero_xp > 0, "hero gained experience (%d xp)" % Profile.hero_xp)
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
	main.show_upgrades(main.show_menu)
	await _wait(0.3)
	check(Profile.free_stars() == Profile.total_stars(), "upgrade screen")
	var sc: ScrollContainer = main.find_child("UpgradeScroll", true, false)
	var cl: Button = main.find_child("UpgradesClose", true, false)
	check(sc != null and cl != null and cl.get_global_rect().end.y <= 720.0 and main.find_child("BackBtn", true, false) != null,
			"upgrade screen fits with back and close buttons")
	check(not Profile.can_buy_upgrade("archer_rate"), "tier 2 locked before tier 1")
	check(Profile.buy_upgrade("archer_dmg") and Profile.free_stars() == Profile.total_stars() - 1, "tier 1 costs one star")
	check(Profile.can_buy_upgrade("archer_rate") == (Profile.free_stars() >= 2), "tier 2 opens after tier 1")
	Profile.reset_upgrades()
	main.show_upgrades()
	await _wait(0.2)
	await _press(main.find_child("UpgradesClose", true, false))
	await _wait(0.2)
	check(main.find_child("PlayBtn", true, false) != null, "close returns to the menu")
	print("SELFTEST %d checks, %d failed" % [checks, fails])


func _perf() -> void:
	main.start_battle(3)
	await _wait(0.3)
	var bs: BattleScreen = main.battle()
	var b := bs.battle
	b.gold = 99999
	for i in b.spots.size():
		var t := b.build(i, ["archer", "barracks", "mage", "catapult"][i % 4])
		b.upgrade(t)
		b.upgrade(t)
		var names: Array = b.defs["towers"][t.kind]["branches"].keys()
		b.evolve(t, names[(i / 4) % 2])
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
