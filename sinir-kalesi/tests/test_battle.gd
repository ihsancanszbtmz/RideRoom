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
	t.check(not b.set_rally(tw, tw.pos + Vector2(500, 0)), "rally out of range rejected")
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
	for n in GameData.LEVEL_COUNT:
		var b := BattleBot.play(n + 1)
		print("    level %d: state=%s lives=%d wave=%d/%d time=%.0fs gold=%d" % [n + 1, Battle.State.keys()[b.state], b.lives, b.wave, b.total_waves(), b.time, b.gold])
		t.eq(b.state, Battle.State.WON, "bot wins level %d" % (n + 1))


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
