extends RefCounted
## Critical hits and each tower's battle record (damage, kills, crits,
## burn, slowed and stunned enemies, damage its soldiers took).

var t


func _setup(mods := {}) -> Array:
	var b := Battle.new(GameData.defs(), GameData.level(1), mods, 3, {})
	b.gold = 99999
	var tw := b.build(0, "archer")
	var e := b._spawn("ogre", 0, 60.0)
	b._place_enemy(e)
	e.spawn_t = 0.0
	return [b, tw, e]


func _crits(b: Battle, e: Battle.Enemy, n: int) -> int:
	var c := 0
	for i in n:
		e.hp = e.max_hp
		b._damage(e, 1.0, "true")
		for ev in b.events:
			if ev["t"] == "dmg" and ev.get("crit", false):
				c += 1
				if c == 1:
					t.eq(int(ev["a"]), int(round(b.crit_mul() * Battle.SHOW)), "crit shows the multiplied damage")
		b.events.clear()
	return c


func test_crit_rate() -> void:
	var s := _setup()
	var b: Battle = s[0]
	b._src = s[1]
	var c := _crits(b, s[2], 3000)
	t.check(c > 210 and c < 390, "towers crit about 10%% of hits (%d / 3000)" % c)
	b._src = null
	t.eq(_crits(b, s[2], 300), 0, "spells and thorns never crit")
	var s2 := _setup({"crit_chance": true, "crit_master": true, "crit_dmg": true})
	var b2: Battle = s2[0]
	t.check(is_equal_approx(b2.crit_chance(), 0.2) and is_equal_approx(b2.crit_mul(), 2.75), "crit upgrades raise chance and damage")
	b2._src = s2[1]
	var c2 := _crits(b2, s2[2], 3000)
	t.check(c2 > 480 and c2 < 720, "upgraded crit about 20%% (%d / 3000)" % c2)


func test_tower_record() -> void:
	var s := _setup()
	var b: Battle = s[0]
	var tw: Battle.Tower = s[1]
	var e: Battle.Enemy = s[2]
	b._src = tw
	var sum := 0.0
	for i in 50:
		e.hp = e.max_hp
		sum += b._damage(e, 2.0, "true")
	t.check(absf(float(tw.stats["dmg"]) - sum) < 0.01, "tower damage is recorded")
	t.eq(int(b.stats_of(tw)["dmg"]), int(round(sum * Battle.SHOW)), "record is shown ×10")
	e.hp = 0.5
	b._damage(e, 5.0, "true")
	t.eq(int(b.stats_of(tw)["kills"]), 1, "kill credited to the tower")
	# slowed enemies count once each, however often they are hit
	var e2 := b._spawn("bandit", 0, 80.0)
	b._place_enemy(e2)
	var e3 := b._spawn("bandit", 0, 90.0)
	b._place_enemy(e3)
	for i in 5:
		b._apply_status(e2, {"slow": [0.4, 2.0]})
	b._apply_status(e3, {"slow": [0.4, 2.0], "stun": 1.0})
	t.eq(int(b.stats_of(tw)["slowed"]), 2, "two different enemies slowed")
	t.eq(int(b.stats_of(tw)["stunned"]), 1, "one enemy stunned")
	# burn keeps counting for its tower after the arrow is gone
	b._apply_status(e3, {"burn": [3.0, 2.0]})
	b._src = null
	for i in 60:
		b._step_status(e3, Battle.DT)
	t.check(absf(float(tw.stats.get("burn", 0.0)) - 3.0) < 0.2, "one second of burn is credited (%.2f)" % float(tw.stats.get("burn", 0.0)))


func test_soldiers_record_damage_taken() -> void:
	var b := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {})
	b.gold = 99999
	var k := b.build(0, "barracks")
	var u: Battle.Unit = k.units[0]
	b._hit_unit(u, 1.0)
	t.check(float(k.stats.get("taken", 0.0)) > 0.0, "damage taken by soldiers is recorded")


func test_bot_battle_records_add_up() -> void:
	var b := BattleBot.play(2, true, {}, 11, 1800.0, {})
	var total := 0
	for tw in b.towers:
		total += int(b.stats_of(tw).get("dmg", 0))
	t.check(total > 0, "towers recorded damage in a full battle (%d)" % total)
	var crits := 0
	for tw in b.towers:
		crits += int(b.stats_of(tw).get("crit", 0))
	t.check(crits > 0, "towers landed critical hits (%d)" % crits)
