extends RefCounted
## Gatehouse archers ("Sur Okçuları") and the village inside the walls.

var t


func _b(n: int, mods: Dictionary = {}, gated := true) -> Battle:
	var b := Battle.new(GameData.defs(), GameData.level(n), mods, 5, {"gated": gated})
	b.gold = 99999
	return b


func test_gate_spots_exist_on_every_map() -> void:
	for n in range(1, 13):
		var b := _b(n, {}, false)
		var g := 0
		for i in b.spots.size():
			if b.is_gate_spot(i):
				g += 1
		t.eq(g, 2, "level %d has two gatehouse towers" % n)


func test_gate_spot_only_takes_wall_archers() -> void:
	var b := _b(12, {}, false)
	var gi := b.gate_spot0
	t.check(b.can_build(gi, "wall"), "gate spot builds wall archers")
	for k in ["archer", "barracks", "catapult", "mage"]:
		t.check(not b.can_build(gi, k), "gate spot refuses " + k)
	t.check(not b.can_build(0, "wall"), "normal spot refuses wall archers")


func test_wall_cost_matches_archer() -> void:
	var d := GameData.defs()
	t.eq(d["towers"]["wall"]["cost"], d["towers"]["archer"]["cost"], "wall archers cost the same as an archer tower")


func test_wall_levels_add_archers_and_stop_at_three() -> void:
	var b := _b(12, {}, false)
	var w := b.build(b.gate_spot0, "wall")
	t.check(w != null, "built")
	t.eq(b.tower_count(w), 1, "level I: one archer")
	t.check(b.upgrade(w), "upgrade to II")
	t.eq(b.tower_count(w), 2, "level II: two archers")
	t.check(b.upgrade(w), "upgrade to III")
	t.eq(b.tower_count(w), 3, "level III: three archers")
	t.check(not b.can_upgrade(w), "no level IV")
	for br in (GameData.defs()["towers"]["archer"]["branches"] as Dictionary).keys():
		t.check(not b.can_evolve(w, br), "wall archers do not evolve")


func test_wall_power_thirds() -> void:
	t.near(_b(12, {}, false).wall_power(), 1.0 / 3.0, 0.001, "base ⅓")
	t.near(_b(12, {"wall_drill": true}, false).wall_power(), 2.0 / 3.0, 0.001, "one drill ⅔")
	t.near(_b(12, {"wall_veteran": true}, false).wall_power(), 2.0 / 3.0, 0.001, "either drill counts (any order)")
	t.near(_b(12, {"wall_drill": true, "wall_veteran": true}, false).wall_power(), 1.0, 0.001, "both: full archer strength")


func test_wall_unlocks_with_archer_caps() -> void:
	var d := GameData.defs()
	t.eq(Battle.unlock_level(d, "tower:wall"), 1, "wall archers open with the archer")
	t.eq(Battle.unlock_level(d, "cap:wall:3"), 3, "wall III at level 3")
	var b1 := _b(1)
	var w := b1.build(b1.gate_spot0, "wall")
	t.check(w != null, "level 1: wall archers")
	t.check(not b1.can_upgrade(w), "level 1: wall stays at I")


func test_wall_damage_is_a_third() -> void:
	# same seed, an archer on a normal spot vs wall archers on the gate: count damage
	var full := _dmg_of("wall", {"wall_drill": true, "wall_veteran": true})
	var third := _dmg_of("wall", {})
	t.check(full > 0.0 and third > 0.0, "both shoot")
	t.near(third / full, 1.0 / 3.0, 0.08, "⅓ strength hits about a third as hard")


func _dmg_of(kind: String, mods: Dictionary) -> float:
	var b := _b(1, mods, false)
	b.lives = 999
	b.hero.alive = false
	b.hero.respawn_t = 9999.0
	var w := b.build(b.gate_spot0, kind)
	b.upgrade(w)
	b.upgrade(w)
	for k in 10:
		b.call_wave()
	# average per hit: total damage is capped by how much health comes down the road
	var total := 0.0
	var hits := 0
	for i in 60 * 120:
		b.step(Battle.DT)
		for e in b.events:
			if e["t"] == "dmg" and not e.get("hero", false) and not e.get("crit", false) and e.get("c", "") == "phys":
				total += float(e["a"])
				hits += 1
		b.events.clear()
	return total / maxf(1.0, hits)


func test_village_burns_with_lives() -> void:
	var b := _b(1, {}, false)
	var v := Village.new(b)
	t.check(v.houses.size() >= 6, "village has houses (%d)" % v.houses.size())
	t.check(v.folk.size() >= 8, "village has villagers (%d)" % v.folk.size())
	b.lives = b.max_lives - int(round(b.max_lives * 0.3))
	v.on_leak()
	t.near(float(v.houses_burnt()) / v.houses.size(), 0.3, 0.1, "30% lives lost → about 30% houses burn")
	t.near(float(v.folk_dead()) / v.folk.size(), 0.3, 0.1, "and about 30% of villagers die")
	b.lives = b.max_lives / 2
	v.on_leak()
	t.near(float(v.houses_burnt()) / v.houses.size(), 0.5, 0.1, "half the lives → half the village")
	var hb := v.houses_burnt()
	b.lives = b.max_lives   # healing never rebuilds
	v.on_leak()
	t.eq(v.houses_burnt(), hb, "ruins stay ruined")
	# nearest the gate burns first
	var far_burnt := false
	for h in v.houses:
		if h.burn_t < 0.0:
			far_burnt = true
		elif far_burnt:
			t.check(false, "a house burnt while a nearer one stood")


func test_villages_differ_per_map() -> void:
	var a := Village.new(_b(1, {}, false))
	var c := Village.new(_b(2, {}, false))
	var same := a.houses.size() == c.houses.size()
	if same:
		for i in a.houses.size():
			if a.houses[i].pos.distance_to(c.houses[i].pos) > 1.0:
				same = false
				break
	t.check(not same, "two maps lay out different villages")


func test_villagers_walk() -> void:
	var b := _b(3, {}, false)
	var v := Village.new(b)
	var start: Array = v.folk.map(func(f): return f.pos)
	var dummy := Node2D.new()
	for i in 60 * 10:
		v.step(1.0 / 60.0, dummy)
	var moved := 0
	for i in v.folk.size():
		if v.folk[i].pos.distance_to(start[i]) > 4.0:
			moved += 1
		t.check(v.folk[i].pos.x >= Village.X0 - 12 and v.folk[i].pos.x <= Village.X1 + 12, "villager stays inside the walls")
	dummy.free()
	t.check(moved >= v.folk.size() / 2, "most villagers moved (%d/%d)" % [moved, v.folk.size()])
