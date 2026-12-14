extends RefCounted
## The hermit healer: steps out of a roadside farmhouse, mends a wounded ally a
## little, and otherwise throws himself in front of a monster (no damage dealt).

var t


func _b() -> Battle:
	var b := Battle.new(GameData.defs(), GameData.level(1), {}, 5, {})
	b.gold = 99999
	b.call_wave()
	b.spawners.clear()
	for e in b.enemies:
		e.alive = false
	b._cleanup()
	b.hero.alive = false
	b.hero.respawn_t = 999.0
	b.hermit_t = 9999.0   # no random hermits: the tests place their own
	b.wave_timer = 9999.0   # and no next wave walking in
	return b


func _run(b: Battle, secs: float) -> void:
	for i in int(secs * 60.0):
		b.step(Battle.DT)


func _hermit(b: Battle) -> Battle.Unit:
	for u in b.units:
		if u.kind == "hermit" and u.alive:
			return u
	return null


func test_every_map_has_a_farmhouse() -> void:
	for n in range(1, GameData.LEVEL_COUNT + 1):
		var hs: Array = GameData.level(n).get("houses", [])
		t.check(hs.size() >= 1, "level %d has a roadside farmhouse" % n)


func test_heals_a_wounded_ally_a_little() -> void:
	var b := _b()
	var h := b.spawn_hermit(Vector2(400, 400))
	b.hero.alive = true
	b.hero.respawn_t = 0.0
	b.hero.pos = Vector2(470, 400)
	b.hero.home = b.hero.pos
	b.hero.hp = b.hero.max_hp * 0.2
	_run(b, 6.0)
	var k := b.hero.hp / b.hero.max_hp
	var per := float(GameData.defs()["rules"]["hermit"]["heal"])
	var n := int(GameData.defs()["rules"]["hermit"]["pulses"])
	t.check(k > 0.2 + per * 0.9, "the commander was mended (%.2f)" % k)
	t.check(k <= 0.2 + per * n + 0.06, "only a little (%.2f)" % k)
	t.check(h.pulses < n, "he spent his strength on it")
	t.check(float(b.hermit_stats["healed"]) > 0.0, "healing is recorded")


func test_ignores_the_healthy() -> void:
	var b := _b()
	var h := b.spawn_hermit(Vector2(400, 400))
	b.hero.alive = true
	b.hero.respawn_t = 0.0
	b.hero.pos = Vector2(470, 400)
	b.hero.home = b.hero.pos
	b.hero.hp = b.hero.max_hp * 0.9
	_run(b, 3.0)
	t.check(h.pulses == int(GameData.defs()["rules"]["hermit"]["pulses"]), "no heal on a healthy commander")


func test_sacrifice_holds_a_monster_and_dies() -> void:
	var b := _b()
	var e := b._spawn("brigand", 0)
	e.dist = 250.0
	b._place_enemy(e)
	var h := b.spawn_hermit(e.pos + Vector2(60, 40))
	h.pulses = 0
	var hp0 := e.hp
	var held := false
	for i in 60 * 30:
		b.step(Battle.DT)
		if e.blocker == h:
			held = true
		if not h.alive:
			break
	t.check(held, "the hermit stepped in front of the monster")
	t.check(not h.alive, "and was cut down")
	t.near(e.hp, hp0, 0.001, "he dealt no damage")
	t.check(float(b.hermit_stats["saved"]) >= 1.0, "the sacrifice is recorded")
	_run(b, 0.2)
	t.check(_hermit(b) == null, "the fallen hermit is removed")


func test_goes_home_when_idle() -> void:
	var b := _b()
	var h := b.spawn_hermit(Vector2(400, 400))
	_run(b, float(GameData.defs()["rules"]["hermit"]["wander"]) + 3.0)
	t.check(not h.alive and _hermit(b) == null, "nothing to do: back inside")


func test_rare_and_capped() -> void:
	var defs: Dictionary = GameData.defs()
	var hr: Dictionary = defs["rules"]["hermit"]
	t.check(float(hr["chance"]) <= 0.5 and float(hr["every"]) >= 30.0, "a rare sight")
	# whole levels played by the bot never show more than the cap
	var seen := 0
	for sd in [11, 12, 13]:
		var b := BattleBot.play(2, true, {}, sd, 1800.0, {"gated": true})
		t.check(b.hermits_out <= int(hr["max"]), "at most %d hermits a battle (%d)" % [int(hr["max"]), b.hermits_out])
		seen += b.hermits_out
	t.check(seen >= 1, "but they do appear (%d in 3 battles)" % seen)
