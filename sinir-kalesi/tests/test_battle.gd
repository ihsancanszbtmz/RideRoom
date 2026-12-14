extends RefCounted

var t


func _b(n := 1) -> Battle:
	return Battle.new(GameData.defs(), GameData.level(n), {}, 3)


func test_path_geometry() -> void:
	var p := PathLine.from_control([[0, 0], [100, 0], [200, 0]])
	t.near(p.length, 200.0, 0.5, "straight path length")
	t.check(p.point_at(50).distance_to(Vector2(50, 0)) < 0.5, "point_at")
	var n := p.nearest(Vector2(120, 30))
	t.near(n.x, 120.0, 0.5, "nearest along")
	t.near(n.y, 30.0, 0.5, "nearest offset")


func test_build_upgrade_sell() -> void:
	var b := _b()
	var g0 := b.gold
	var tw := b.build(0, "archer")
	t.check(tw != null, "build")
	t.eq(b.gold, g0 - 70, "build cost")
	t.check(b.build(0, "mage") == null, "spot taken")
	t.check(b.upgrade(tw), "upgrade")
	t.eq(tw.level, 1, "level")
	var before := b.gold
	b.sell(tw)
	t.eq(b.gold, before + int(floor(180 * 0.6)), "sell refund")
	t.check(b.spot_tower[0] == null, "spot freed")


func test_barracks_soldiers_and_rally() -> void:
	var b := _b()
	var tw := b.build(2, "barracks")
	t.eq(tw.units.size(), 3, "three soldiers")
	t.check(b.road_distance(tw.rally) < 1.0, "default rally on road")
	t.check(b.set_rally(tw, tw.pos + Vector2(500, 0)), "far tap still moves the rally point")
	t.check(tw.pos.distance_to(tw.rally) <= b.tower_range(tw), "far tap clamped into range")
	t.check(b.road_distance(tw.rally) < 1.0, "far tap clamped onto the road")
	var r := b.default_rally(tw.pos)
	t.check(b.set_rally(tw, r + Vector2(5, 0)), "rally near road")


func test_wave_flow_and_gold() -> void:
	var b := _b()
	t.eq(b.state, Battle.State.PREP, "prep")
	t.check(b.call_wave(), "start")
	t.eq(b.state, Battle.State.RUNNING, "running")
	b.hero.alive = false
	b.hero.respawn_t = 9999.0
	for i in 60 * 120:
		b.step()
	t.check(b.lives < 20, "undefended enemies leak")
	t.check(b.wave >= 2, "next wave comes automatically")


func test_tower_kills_enemies() -> void:
	var b := _b()
	for i in b.spots.size():
		b.gold = 9999
		b.build(i, "archer")
	b.call_wave()
	for i in 60 * 40:
		b.step()
	t.check(b.kills >= 6, "archers kill the first wave (kills=%d)" % b.kills)
	t.eq(b.lives, 20, "no leaks with full defence")


func test_armor_and_magic() -> void:
	var b := _b()
	b.call_wave()
	var e := b._spawn("shield", 0)
	var hp := e.hp
	b._damage(e, 10.0, "phys")
	t.near(hp - e.hp, 4.5, 0.01, "armor reduces physical")
	b._damage(e, 10.0, "magic")
	t.near(hp - e.hp, 14.5, 0.01, "magic ignores armor")


func test_second_chance() -> void:
	var b := _b()
	b.call_wave()
	b.lives = 0
	b.step()
	t.eq(b.state, Battle.State.LOST, "lost")
	t.check(b.use_second_chance(), "second chance")
	t.eq(b.lives, 10, "lives restored")
	t.check(not b.use_second_chance(), "only once")
	t.eq(b.state, Battle.State.RUNNING, "running again")


func test_balance_bot_wins_every_level() -> void:
	# The bot plays the campaign in order: stars buy upgrades, hero XP carries over.
	for r in BattleBot.campaign(GameData.LEVEL_COUNT, 11):
		print("    level %d: won=%s lives=%d wave=%d/%d hero=%d stars_in=%d" % [r["level"], r["won"], r["lives"],
				r["wave"], r["waves"], r["hero_level"], r["stars_in"]])
		t.check(r["won"], "bot wins level %d" % r["level"])


func test_balance_not_trivial() -> void:
	# Without abilities, the hero or upgrades a weak defence must lose lives.
	var b := Battle.new(GameData.defs(), GameData.level(1), {}, 5)
	b.build(0, "archer")
	b.call_wave()
	var guard := 0
	while b.state == Battle.State.RUNNING and guard < 60 * 900:
		b.step()
		b.events.clear()
		guard += 1
	t.eq(b.state, Battle.State.LOST, "a single tower loses level 1")


func _evolved(b: Battle, kind: String, branch: String, spot := 0) -> Battle.Tower:
	b.gold = 5000
	var tw := b.build(spot, kind)
	b.upgrade(tw)
	b.upgrade(tw)
	t.check(not b.upgrade(tw), "%s: no plain level 4" % kind)
	t.check(b.evolve(tw, branch), "%s -> %s" % [kind, branch])
	t.eq(tw.level, 3, "evolved level")
	return tw


func _enemy_near(b: Battle, tw: Battle.Tower, kind := "bandit") -> Battle.Enemy:
	b.state = Battle.State.RUNNING
	var e := b._spawn(kind, 0)
	var pl := b.paths[0]
	e.dist = pl.nearest(tw.pos).x
	b._place_enemy(e)
	return e


func test_evolutions_apply_status() -> void:
	var b := _b()
	var fire := _evolved(b, "archer", "fire")
	var e := _enemy_near(b, fire, "ogre")
	for i in 120:
		b.step()
	t.check(e.burn_t > 0.0 or not e.alive, "fire arrows burn")
	var b2 := _b()
	var ice := _evolved(b2, "archer", "frost")
	var e2 := _enemy_near(b2, ice, "ogre")
	for i in 120:
		b2.step()
	t.check(e2.slow_t > 0.0, "frost arrows slow")
	t.near(e2.speed_mul(), 0.55, 0.01, "slow factor")
	var b3 := _b()
	var cr := _evolved(b3, "catapult", "crusher")
	var e3 := _enemy_near(b3, cr, "ogre")
	var stunned := false
	for i in 300:
		b3.step()
		stunned = stunned or e3.stun_t > 0.0
	t.check(stunned, "crusher stuns")


func test_storm_chains_and_poison_shreds() -> void:
	var b := _b()
	var st := _evolved(b, "mage", "storm")
	var es: Array = []
	for k in 4:
		var e := _enemy_near(b, st, "ogre")
		e.dist += k * 18.0
		b._place_enemy(e)
		es.append(e)
	for i in 30:
		b.step()
	var hurt := 0
	for e in es:
		if e.hp < e.max_hp:
			hurt += 1
	t.check(hurt >= 3, "lightning hits several enemies (%d)" % hurt)
	var b2 := _b()
	var v := _evolved(b2, "mage", "venom")
	var e2 := _enemy_near(b2, v, "shield")
	var hit := false
	for i in 120:
		b2.step()
		hit = hit or e2.shred > 0.0
	t.check(hit, "poison shreds armor")


func test_naphtha_zone_and_blade_bleed() -> void:
	var b := _b()
	var n := _evolved(b, "catapult", "naphtha")
	var e := _enemy_near(b, n, "ogre")
	var zoned := false
	for i in 240:
		b.step()
		zoned = zoned or not b.zones.is_empty()
	t.check(zoned, "fire zone created")
	var b2 := _b()
	var bl := _evolved(b2, "barracks", "blade", 2)
	t.eq(int(bl.units[0].max_hp), 125, "blade soldier hp")
	var g := _evolved(_b(), "barracks", "guard", 2)
	t.near(g.units[0].armor, 0.5, 0.001, "guard armor")


func test_damage_numbers_match_hp_loss() -> void:
	var b := _b()
	var e := b._spawn("bandit", 0)
	b._place_enemy(e)
	b.events.clear()
	var before := e.hp
	b._damage(e, 9.0, "magic", Vector2.RIGHT, "storm")
	var ev: Dictionary = {}
	for x in b.events:
		if x["t"] == "dmg":
			ev = x
	t.check(not ev.is_empty(), "damage number event emitted")
	t.eq(int(ev.get("a", -1)), int(round((before - e.hp) * Battle.SHOW)), "number shows the damage that landed (×10)")
	t.eq(ev.get("c", ""), "storm", "number carries its source colour")
	# damage over time is summed, not shown every frame
	b.events.clear()
	e.burn_dps = 10.0
	e.burn_t = 2.0
	for i in 60:
		b._step_status(e, Battle.DT)
	var dots := b.events.filter(func(x): return x["t"] == "dmg")
	t.check(dots.size() >= 1 and dots.size() <= 3, "burn shown about twice a second (%d)" % dots.size())
	var total := 0
	for x in dots:
		total += int(x["a"])
	t.near(total / Battle.SHOW + e.dot_acc, 10.0, 0.6, "shown + pending burn equals the burn damage")


func test_level_adds_archers_soldiers_and_stones() -> void:
	var b := _b()
	b.gold = 5000
	var a := b.build(0, "archer")
	t.eq(b.tower_count(a), 1, "one archer at level I")
	b.upgrade(a)
	t.eq(b.tower_count(a), 2, "two archers at level II")
	b.upgrade(a)
	t.eq(b.tower_count(a), 3, "three archers at level III")
	var dr: Array = b.tval(a, "dmg")
	t.check(int(dr[1]) <= 8, "per-arrow damage grows only a little")
	var k := b.build(2, "barracks")
	t.eq(k.units.size(), 3, "three soldiers")
	b.upgrade(k)
	t.eq(k.units.size(), 4, "four soldiers")
	b.upgrade(k)
	t.eq(k.units.size(), 5, "five soldiers")
	var c := b.build(4, "catapult")
	b.upgrade(c)
	b.upgrade(c)
	t.eq(b.tower_count(c), 3, "three stones per volley")
	# three archers really shoot three arrows
	var e := _enemy_near(b, a, "ogre")
	b.shots.clear()
	var seen := {}
	for i in 120:
		b.step()
		for s in b.shots:
			if s.kind == "arrow":
				seen[s] = true
	var origins := {}
	for s in seen:
		origins[int(s.from.x)] = true
	t.check(seen.size() >= 3, "all archers fire (%d arrows)" % seen.size())
	t.eq(origins.size(), 3, "arrows leave from three archers")
	t.check(e.hp < e.max_hp, "arrows land")


func test_arrow_rain_hits_crowd_and_birds() -> void:
	var b := _b()
	b.state = Battle.State.RUNNING
	b.rain_cd = 0.0
	var p := b.paths[0].point_at(400.0)
	var hit := []
	for i in 8:
		var e := b._spawn("crow" if i % 2 else "bandit", 0)
		e.dist = 390.0 + i * 3.0
		b._place_enemy(e)
		e.def = e.def.duplicate()
		e.def["speed"] = 0.0
		hit.append(e)
	t.check(b.cast_rain(p), "rain cast")
	for i in 120:
		b.step()
	var damaged := 0
	for e in hit:
		if not e.alive or e.hp < e.max_hp:
			damaged += 1
	t.check(damaged >= 7, "rain hits nearly everything in the circle (%d/8)" % damaged)


func test_ad_boosts_and_freeze() -> void:
	var b := _b()
	b.state = Battle.State.RUNNING
	b.reinforce_cd = 0.0
	t.check(b.add_boost(), "ad grants a boost")
	t.check(not b.add_boost(), "one boost waits at a time")
	var before := b.units.size()
	b.cast_reinforce(b.paths[0].point_at(300.0))
	t.eq(b.units.size() - before, 4, "boosted reinforcement brings four")
	t.eq(b.boosts, 0, "boost consumed by the ability the player chose")
	b.reinforce_cd = 0.0
	before = b.units.size()
	b.cast_reinforce(b.paths[0].point_at(300.0))
	t.eq(b.units.size() - before, 2, "unboosted brings two")
	var e := b._spawn("bandit", 0)
	e.dist = 200.0
	b._place_enemy(e)
	var d0 := e.dist
	t.check(b.cast_freeze(), "freeze cast")
	t.check(not b.cast_freeze(), "freeze once per battle")
	for i in 120:
		b.step()
	t.near(e.dist, d0, 0.01, "frozen enemy does not move")
	t.check(e.frozen_t > 0.0, "still frozen after 2 s")


func test_star_upgrades_apply() -> void:
	var plain := _b()
	var up := Battle.new(GameData.defs(), GameData.level(1), {"archer_dmg": true, "archer_rate": true,
			"archer_range": true, "fort_gold": true, "fort_hero": true}, 1)
	plain.gold = 999
	up.gold = 999
	var a := plain.build(0, "archer")
	var b2 := up.build(0, "archer")
	t.check(up.tower_range(b2) > plain.tower_range(a), "range upgrade")
	t.check(up.tower_rate(b2) < plain.tower_rate(a), "attack speed upgrade")
	t.check(up.tower_dmg_mul(b2) > 1.0, "damage upgrade")
	t.check(up.hero.max_hp > plain.hero.max_hp, "hero upgrade")
	var u2 := Battle.new(GameData.defs(), GameData.level(1), {"fort_gold": true}, 1)
	t.eq(u2.gold, int(GameData.level(1)["start_gold"]) + 50, "war chest gold")


func _lone(b: Battle, kind: String, dist := 300.0) -> Battle.Enemy:
	var e := b._spawn(kind, 0, dist)
	b._place_enemy(e)
	e.spawn_t = 0.0
	return e


func test_damage_types() -> void:
	var b := _b()
	b.call_wave()
	var e := _lone(b, "pikeman")   # armour 0.75
	var a := float(e.def["armor"])
	var hp0 := e.hp
	t.near(b._damage(e, 100.0, "phys"), 100.0 * (1.0 - a), 0.01, "physical: armour cuts")
	t.near(b._damage(e, 100.0, "blast"), 100.0 * (1.0 - a * 0.5), 0.01, "blast: half armour")
	t.near(b._damage(e, 10.0, "true"), 10.0, 0.01, "true damage ignores armour")
	t.near(hp0 - e.hp, 100.0 * (1.0 - a) + 100.0 * (1.0 - a * 0.5) + 10.0, 0.01, "hp loss matches")
	var m := _lone(b, "talisman")
	t.near(b._damage(m, 100.0, "magic"), 100.0 * (1.0 - float(m.def["mres"])), 0.01, "magic: resistance cuts")


func test_branch_skills() -> void:
	var b := _b()
	var tw := _evolved(b, "archer", "fire")
	var sk := b.skill_defs(tw)
	t.eq(sk.size(), 2, "two skills per specialisation")
	var burn0 := float(b.branch_def(tw)["burn"][0])
	var g := b.gold
	t.check(b.buy_skill(tw, 0), "buy embers rank 1")
	t.eq(b.gold, g - int(sk[0]["cost"][0]), "skill costs gold")
	t.check(float(b.branch_def(tw)["burn"][0]) > burn0, "embers raise burn damage")
	b.buy_skill(tw, 0)
	b.buy_skill(tw, 0)
	t.check(not b.can_buy_skill(tw, 0), "skill maxes at rank 3")
	t.check(b.buy_skill(tw, 1), "volley skill")
	t.check(tw.spec_cd.has(String(sk[1]["id"])), "special skill gets a timer")
	var tw2 := _evolved(b, "barracks", "guard", 1)
	t.check(b.buy_skill(tw2, 1), "thorns")
	t.check(float(b.branch_def(tw2).get("reflect", 0.0)) > 0.0, "thorns reflect damage")


func test_hero_levels_and_skills() -> void:
	var b := _b()
	t.eq(b.hero_level, 1, "fresh hero is level 1")
	var hp1 := b.hero.max_hp
	var need: int = int(b.defs["rules"]["hero_xp"][3])
	b._give_xp(need / float(b.hd.get("xp_mul", 1.0)) + 1.0)
	t.eq(b.hero_level, 5, "xp levels the hero up")
	t.check(b.hero.max_hp > hp1, "levels add health")
	t.eq(b.hero_skill_rank("warcry"), 2, "war cry rank at level 5")
	t.eq(b.hero_skill_rank("bulwark"), 1, "bulwark rank at level 5")
	var lv := 0
	for ev in b.events:
		if ev["t"] == "level_up":
			lv += 1
	t.eq(lv, 1, "one level-up event")
	var b2 := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {"hero_xp": 999999})
	t.eq(b2.hero_level, 10, "carried xp caps at level 10")


func test_enemy_abilities() -> void:
	var b := _b()
	b.call_wave()
	# split
	var be := _lone(b, "beetle")
	var n0 := b.enemies.size()
	b._damage(be, 99999.0, "true")
	b.step()
	t.eq(b.enemies.filter(func(x): return x.alive and x.kind == "mite").size(), 3, "beetle splits into three mites")
	# regeneration after not being hit
	var tr := _lone(b, "troll", 200.0)
	tr.hp = tr.max_hp * 0.5
	tr.last_hit = b.time - 3.0
	var h0 := tr.hp
	b._step_abilities(tr, tr.def, 0.5)
	t.check(tr.hp > h0, "troll regenerates")
	# enrage below half health
	var bz := _lone(b, "berserker", 250.0)
	bz.hp = bz.max_hp * 0.4
	b._step_abilities(bz, bz.def, 0.016)
	t.check(bz.enraged and bz.speed_mul() > 1.0, "berserker enrages and speeds up")
	# burrowing digger can't be hit
	var dg := _lone(b, "digger")
	dg.dist = b.exit_dist[0] * 0.45
	b._place_enemy(dg)
	b._step_abilities(dg, dg.def, 0.016)
	t.check(dg.under, "digger burrows mid-road")
	t.near(b._damage(dg, 50.0, "true"), 0.0, 0.001, "burrowed enemy takes no damage")
	# necromancer raises skeletons
	var nc := _lone(b, "necro", 150.0)
	nc.raise_cd = 0.0
	b._step_abilities(nc, nc.def, 0.016)
	t.check(b.enemies.filter(func(x): return x.kind == "skeleton").size() >= 1 or b._born.size() >= 1,
			"necromancer raises skeletons")


func test_difficulty_and_heroic() -> void:
	var easy := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {"difficulty": "easy"})
	var hard := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {"difficulty": "hard"})
	var normal := _b()
	t.check(easy.hp_mul < normal.hp_mul and hard.hp_mul > normal.hp_mul, "difficulty scales enemy health")
	var her := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {"heroic": true})
	t.eq(her.total_waves(), 6, "heroic: six waves")
	t.eq(her.lives, 1, "heroic: one life")
	t.check(her.gold > normal.gold, "heroic: more starting gold")
	t.check(her.hp_mul > normal.hp_mul, "heroic: tougher enemies")


func test_campaign_levels_are_valid() -> void:
	for n in GameData.LEVEL_COUNT:
		var lv := GameData.level(n + 1)
		t.check(lv.has("name") and lv["waves"].size() >= 8, "level %d has waves" % (n + 1))
		var b := Battle.new(GameData.defs(), lv, {}, 1)
		for w in lv["waves"]:
			for g in w["groups"]:
				t.check(b.defs["enemies"].has(g["e"]), "level %d: known enemy %s" % [n + 1, g["e"]])
				t.check(int(g.get("path", 0)) < b.paths.size(), "level %d: path exists" % (n + 1))
