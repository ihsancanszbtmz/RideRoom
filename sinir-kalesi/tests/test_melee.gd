extends RefCounted
## One set of melee rules for every melee unit: 1.5x reach, a 2-second
## loiter zone a third wider, and catching enemies that slip past.

var t


func _b() -> Battle:
	var b := Battle.new(GameData.defs(), GameData.level(1), {}, 3, {})
	b.gold = 99999
	b.call_wave()
	b.spawners.clear()
	for e in b.enemies:
		e.alive = false
	b._cleanup()
	b.hero.alive = false
	b.hero.respawn_t = 999.0
	return b


func _unit(b: Battle, home: Vector2) -> Battle.Unit:
	var u := Battle.Unit.new()
	u.id = b._nid()
	u.kind = "militia"
	u.home = home
	u.pos = home
	u.max_hp = 9999.0
	u.hp = u.max_hp
	u.dmg = Vector2i(0, 0)
	u.engage = 60.0
	u.speed = 120.0
	b.units.append(u)
	return u


func _enemy(b: Battle, dist: float, stun := 0.0) -> Battle.Enemy:
	var e := b._spawn("ogre", 0)
	e.dist = dist
	b._place_enemy(e)
	e.stun_t = stun
	return e


func _run(b: Battle, secs: float) -> void:
	for i in int(secs * 60.0):
		b.step(Battle.DT)


func test_barracks_rally_range() -> void:
	var r: Array = GameData.defs()["towers"]["barracks"]["range"]
	t.check(int(r[0]) == 120 and int(r[1]) == 140 and int(r[2]) == 160, "rally range 120 / 140 / 160")


func test_reach_is_one_and_a_half() -> void:
	var b := _b()
	var u := _unit(b, Vector2.ZERO)
	t.near(b.melee_reach(u), 90.0, 0.01, "60 -> 90")
	t.near(b.linger_reach(u), 120.0, 0.01, "loiter zone 120")
	b.hero.alive = true
	t.near(b.melee_reach(b.hero), float(GameData.defs()["heroes"]["alp"]["engage"]) * 1.5, 0.01, "the melee commander too")


func test_reach_catches_further_enemies() -> void:
	var b := _b()
	var e := _enemy(b, 500.0, 99.0)
	var u := _unit(b, e.pos + Vector2(80, 0))   # 80: outside the old 60, inside 90
	_run(b, 0.2)
	t.check(u.target == e, "an enemy 80 away is attacked")


func test_two_second_rule() -> void:
	var b := _b()
	var e := _enemy(b, 500.0, 99.0)
	var u := _unit(b, e.pos + Vector2(105, 0))   # beyond reach 90, inside the 120 zone
	_run(b, 1.8)
	t.check(u.target == null, "not yet after 1.8 s")
	_run(b, 0.4)
	t.check(u.target == e, "after 2 s in the zone the unit goes")
	var b2 := _b()
	var f := _enemy(b2, 500.0, 99.0)
	var w := _unit(b2, f.pos + Vector2(140, 0))   # outside the zone
	_run(b2, 3.0)
	t.check(w.target == null, "beyond the zone: stays home")


func test_catch_the_one_that_slips_past() -> void:
	var b := _b()
	var a := _enemy(b, 500.0, 99.0)   # held in place
	var u := _unit(b, a.pos)
	_run(b, 0.5)
	t.check(u.target == a and a.blocker == u, "fighting the first")
	var r := _enemy(b, 470.0)           # walks up behind and past toward the castle
	var switched := false
	for i in 60 * 6:
		b.step(Battle.DT)
		if u.target == r:
			switched = true
			break
	t.check(switched, "lets go of the first and catches the runner")
	t.check(r.blocker == u, "and holds it")
