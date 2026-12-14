extends RefCounted
## Progressive unlocks: each campaign level opens towers, tower levels,
## evolutions, skills, spells and star upgrade tiers in order, and the enemies
## of a level only ask for what the player already has.

var t

const AIR_TOWERS := ["archer", "mage"]


func _gb(n: int) -> Battle:
	var b := Battle.new(GameData.defs(), GameData.level(n), {}, 5, {"gated": true})
	b.gold = 99999
	return b


func _branch(kind: String) -> String:
	return String((GameData.defs()["towers"][kind]["branches"] as Dictionary).keys()[0])


func test_unlock_schedule() -> void:
	var d := GameData.defs()
	t.eq(Battle.unlock_level(d, "tower:barracks"), 1, "barracks from level 1")
	t.eq(Battle.unlock_level(d, "tower:archer"), 2, "archer from level 2")
	t.eq(Battle.unlock_level(d, "tower:catapult"), 3, "catapult from level 3")
	t.eq(Battle.unlock_level(d, "tower:mage"), 4, "mage from level 4")
	t.eq(Battle.unlock_level(d, "spell:reinforce"), 1, "reinforcements from level 1")
	t.eq(Battle.unlock_level(d, "spell:rain"), 2, "arrow rain from level 2")
	t.eq(Battle.unlock_level(d, "cap:barracks:2"), 2, "barracks II from level 2")
	t.eq(Battle.unlock_level(d, "cap:barracks:3"), 3, "barracks III from level 3")
	t.eq(Battle.unlock_level(d, "cap:archer:2"), 3, "archer II from level 3")
	t.eq(Battle.unlock_level(d, "cap:mage:3"), 6, "mage III from level 6")
	t.eq(Battle.unlock_level(d, "evolve"), 5, "evolutions from level 5")
	t.eq(Battle.unlock_level(d, "skills"), 7, "specialist skills from level 7")
	var u1 := Battle.unlocks_for(d, 1)
	t.eq((u1["towers"] as Array).size(), 1, "level 1: one tower")
	t.eq(int(u1["caps"]["barracks"]), 1, "level 1: barracks stays at I")
	t.check(not bool(u1["evolve"]) and not bool(u1["skills"]), "level 1: no evolutions or skills")
	var u12 := Battle.unlocks_for(d, 12)
	t.eq((u12["towers"] as Array).size(), 5, "level 12: every tower (with the gatehouse archers)")
	t.check(bool(u12["evolve"]) and bool(u12["skills"]) and (u12["caps"] as Dictionary).values().all(func(c): return int(c) == 3), "level 12: everything open")


func test_upgrade_tiers_follow_campaign() -> void:
	var d := GameData.defs()
	t.eq(Battle.upgrade_need(d, "barracks", 0), 1, "barracks tier 1 at level 1")
	t.eq(Battle.upgrade_need(d, "barracks", 1), 4, "tier 2 at level 4")
	t.eq(Battle.upgrade_need(d, "barracks", 2), 7, "tier 3 at level 7")
	t.eq(Battle.upgrade_need(d, "archer", 0), 2, "archer line opens with the archer")
	t.eq(Battle.upgrade_need(d, "mage", 0), 4, "mage line opens with the mage")
	t.eq(Battle.upgrade_need(d, "rain", 0), 2, "rain line opens with the spell")
	t.eq(Battle.upgrade_need(d, "fort", 2), 7, "castle tier 3 at level 7")


func test_gated_battle_level_1() -> void:
	var b := _gb(1)
	t.check(b.can_build(0, "barracks"), "level 1 builds barracks")
	for k in ["archer", "catapult", "mage"]:
		t.check(not b.can_build(0, k), "level 1 cannot build " + k)
	t.check(not b.spell_allowed("rain") and b.spell_allowed("reinforce"), "level 1: reinforcements only")
	t.check(not b.can_rain(), "level 1: arrow rain locked")
	var tw := b.build(0, "barracks")
	t.check(not b.can_upgrade(tw), "level 1: barracks stays at I")
	var b2 := _gb(2)
	var k2 := b2.build(0, "barracks")
	var a2 := b2.build(1, "archer")
	t.check(b2.upgrade(k2) and not b2.can_upgrade(k2), "level 2: barracks up to II")
	t.check(not b2.can_upgrade(a2), "level 2: archer stays at I")
	var free := Battle.new(GameData.defs(), GameData.level(1), {}, 5, {})
	free.gold = 99999
	t.check(free.can_build(0, "mage"), "ungated battle builds anything")


func test_gated_evolve_and_skills() -> void:
	var b3 := _gb(3)
	var tw := b3.build(0, "barracks")
	t.check(tw != null and b3.upgrade(tw) and b3.upgrade(tw), "level 3: barracks reaches III")
	t.check(not b3.can_evolve(tw, _branch("barracks")), "level 3: no evolution")
	var c3 := b3.build(1, "catapult")
	t.check(not b3.can_upgrade(c3), "level 3: catapult stays at I")
	var b5 := _gb(5)
	var a := b5.build(0, "archer")
	b5.upgrade(a)
	b5.upgrade(a)
	t.check(b5.evolve(a, _branch("archer")), "level 5 evolves")
	t.check(not b5.can_buy_skill(a, 0), "level 5: specialist skills locked")
	var c5 := b5.build(1, "mage")
	t.check(b5.upgrade(c5) and not b5.can_upgrade(c5), "level 5: mage up to II")
	var b7 := _gb(7)
	var m := b7.build(0, "mage")
	b7.upgrade(m)
	b7.upgrade(m)
	b7.evolve(m, _branch("mage"))
	t.check(b7.can_buy_skill(m, 0), "level 7: specialist skills open")


func test_enemies_match_unlocked_towers() -> void:
	var d := GameData.defs()
	for n in range(1, GameData.LEVEL_COUNT + 1):
		var allowed: Array = Battle.unlocks_for(d, n)["towers"]
		var air := false
		for k in AIR_TOWERS:
			air = air or allowed.has(k)
		for w in GameData.level(n)["waves"]:
			for g in w["groups"]:
				var e: Dictionary = d["enemies"][g["e"]]
				if bool(e.get("flying", false)):
					t.check(air, "level %d: flyer %s needs an archer or mage" % [n, g["e"]])
	# heavy armour (mage targets) only once the mage tower is there
	var mage_at := Battle.unlock_level(d, "tower:mage")
	var first_heavy := 99
	for n in range(1, GameData.LEVEL_COUNT + 1):
		for w in GameData.level(n)["waves"]:
			for g in w["groups"]:
				if float(d["enemies"][g["e"]].get("armor", 0.0)) >= 0.7:
					first_heavy = mini(first_heavy, n)
	t.eq(first_heavy, mage_at, "heavily armoured enemies arrive with the mage tower")


func test_profile_star_tiers_gated() -> void:
	var P: GDScript = load("res://autoload/profile.gd")
	var p: Node = P.new()
	p.stars = {"1": 3}
	t.eq(p.reached_level(), 2, "one level won: level 2 reached")
	t.check(p.can_buy_upgrade("archer_dmg"), "archer tier 1 once level 2 is open")
	t.check(not p.can_buy_upgrade("mage_dmg"), "mage line waits for level 4")
	p.owned = {"barracks_hp": true}
	t.check(not p.can_buy_upgrade("barracks_dmg"), "tier 2 waits for level 4")
	p.stars = {"1": 3, "2": 3, "3": 3}
	t.eq(p.reached_level(), 4, "three levels won: level 4 reached")
	t.check(p.can_buy_upgrade("barracks_dmg"), "tier 2 at level 4")
	t.check(not p.can_buy_upgrade("barracks_respawn"), "tier 3 waits for level 7")
	p.free()
