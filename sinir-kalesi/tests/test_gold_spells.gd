extends RefCounted
## Gold spells: one shared price that rises 10% per cast, reset every battle.

var t


func _b(n := 12, gated := false) -> Battle:
	var b := Battle.new(GameData.defs(), GameData.level(n), {}, 3, {"gated": gated})
	b.gold = 99999
	b.call_wave()
	return b


func _enemy(b: Battle, kind: String, dist: float) -> Battle.Enemy:
	var e := b._spawn(kind, 0)
	e.dist = dist
	b._place_enemy(e)
	return e


func test_price_shared_and_rising() -> void:
	var b := _b()
	t.eq(b.gold_spell_price(), 200, "first price 200")
	var e := _enemy(b, "troll", 300.0)
	var g0 := b.gold
	t.check(b.cast_gold_spell("bolt", e.pos), "bolt cast")
	t.eq(g0 - b.gold, 200, "paid 200")
	t.eq(b.gold_spell_price(), 240, "every spell now costs 240 (+20%)")
	for i in 60 * 11:
		b.step(Battle.DT)
	t.check(b.cast_gold_spell("merc", e.pos), "another spell at the new shared price")
	t.eq(b.gold_spell_price(), 290, "third price 290 (+20% again, rounded to 5)")
	t.eq(b.gold_spent, 440, "gold spent recorded")
	var b2 := _b()
	t.eq(b2.gold_spell_price(), 200, "a new battle starts at the base price")


func test_cooldown_lock_and_ad() -> void:
	var b := _b()
	b.gold = 100
	t.check(not b.can_gold_spell("bolt"), "not enough gold")
	b.gold = 99999
	t.check(b.cast_gold_spell("bolt", Vector2(400, 300)), "cast")
	t.near(float(b.gs_cd["bolt"]), 60.0, 0.01, "the spell used waits 60 s")
	t.near(float(b.gs_cd["meteor"]), 10.0, 0.01, "the others wait 10 s")
	t.check(not b.can_gold_spell("meteor"), "no back-to-back casting")
	for i in 60 * 10 + 2:
		b.step(Battle.DT)
	t.check(b.can_gold_spell("meteor") and not b.can_gold_spell("bolt"), "after 10 s the others are ready, the used one still waits")
	t.check(b.speed_gold_spells(), "rewarded ad: faster spells")
	t.check(float(b.gs_cd["bolt"]) < 50.0 * 0.2 + 0.1, "the running wait shrank by 80%")
	t.check(not b.speed_gold_spells(), "only once per battle")
	b.cast_gold_spell("meteor", Vector2(400, 300))
	t.near(float(b.gs_cd["meteor"]), 12.0, 0.01, "60 s -> 12 s")
	t.near(float(b.gs_cd["frost"]), 2.0, 0.01, "10 s -> 2 s")
	var p := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {})
	p.gold = 9999
	t.check(not p.can_gold_spell("bolt"), "not before the battle starts")


func test_unlocks() -> void:
	var d := GameData.defs()
	t.eq(Battle.unlock_level(d, "gold:bolt"), 1, "lightning from level 1")
	t.eq(Battle.unlock_level(d, "gold:merc"), 1, "mercenaries from level 1")
	t.eq(Battle.unlock_level(d, "gold:meteor"), 2, "fireball from level 2")
	t.eq(Battle.unlock_level(d, "gold:frost"), 3, "blizzard from level 3")
	t.eq(Battle.unlock_level(d, "gold:horn"), 4, "war horn from level 4")
	var b := _b(1, true)
	t.check(b.can_gold_spell("bolt") and not b.can_gold_spell("meteor"), "level 1: fireball locked")


func _ready_all(b: Battle) -> void:
	for k in b.gs_cd:
		b.gs_cd[k] = 0.0


func test_effects() -> void:
	var b := _b()
	var e := _enemy(b, "troll", 300.0)
	var hp := e.hp
	b.cast_gold_spell("bolt", e.pos)
	t.check(e.hp < hp and e.stun_t > 0.0, "lightning hurts and stuns")
	var f := _enemy(b, "ogre", 500.0)
	hp = f.hp
	_ready_all(b)
	b.cast_gold_spell("meteor", f.pos)
	t.eq(f.hp, hp, "fireball still falling")
	for i in 60:
		b.step(Battle.DT)
	t.check(f.hp < hp and (f.burn_t > 0.0 or not f.alive), "fireball landed, burns")
	t.check(b.zones.any(func(z): return z.spell == "meteor"), "burning ground left behind")
	var g := _enemy(b, "pikeman", 650.0)
	_ready_all(b)
	b.cast_gold_spell("frost", g.pos)
	t.check(g.frozen_t > 2.0 and g.slow_t > 4.0, "blizzard freezes, then slows")
	var n0 := b.units.size()
	_ready_all(b)
	b.cast_gold_spell("merc", Vector2(500, 400))
	t.eq(b.units.size() - n0, 3, "three mercenaries")
	var tw := b.build(0, "archer")
	var r0 := b.tower_rate(tw)
	_ready_all(b)
	b.cast_gold_spell("horn", Vector2.ZERO)
	t.near(b.tower_rate(tw), r0 / 1.5, 0.001, "war horn: towers shoot 50% faster")
	t.near(b.tower_dmg_mul(tw), 1.25, 0.001, "and hit 25% harder")
	for i in 60 * 30:
		b.step(Battle.DT)
	t.check(b.horn_t <= 0.0 and b.tower_dmg_mul(tw) == 1.0, "the horn fades")
	t.check(not b.units.any(func(u): return u.kind == "merc"), "mercenaries leave after their time")


func test_record() -> void:
	var b := _b()
	var e := _enemy(b, "troll", 300.0)
	b.cast_gold_spell("bolt", e.pos)
	var st := b.spell_stats_of("bolt")
	t.eq(int(st.get("casts", 0)), 1, "casts recorded")
	t.eq(int(st.get("spent", 0)), 200, "gold recorded")
	t.check(int(st.get("dmg", 0)) > 0, "damage recorded (shown units)")
