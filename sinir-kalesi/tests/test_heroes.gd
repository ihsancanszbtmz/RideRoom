extends RefCounted
## The four commanders: each fights its own way.

var t


func _hb(id: String, xp := 0) -> Battle:
	return Battle.new(GameData.defs(), GameData.level(1), {}, 5, {"hero": id, "hero_xp": xp})


func _lone(b: Battle, kind: String, dist: float) -> Battle.Enemy:
	var e := b._spawn(kind, 0, dist)
	b._place_enemy(e)
	e.spawn_t = 0.0
	return e


## Puts an enemy right next to the hero on the road.
func _near_hero(b: Battle, kind: String) -> Battle.Enemy:
	var best := 0.0
	var bd := 1e9
	var d := 0.0
	while d < b.paths[0].length:
		var p := b.paths[0].point_at(d)
		if p.distance_to(b.hero.pos) < bd:
			bd = p.distance_to(b.hero.pos)
			best = d
		d += 5.0
	return _lone(b, kind, best)


func test_every_hero_builds() -> void:
	for id in GameData.defs()["heroes"]:
		var b := _hb(id)
		t.eq(b.hero_id, id, "hero chosen: " + id)
		t.check(b.hero.max_hp > 0.0, "hero has health: " + id)
		t.check(b.hero.skin != "", "hero has a sprite: " + id)
	var bad := _hb("nobody")
	t.eq(bad.hero_id, "alp", "unknown hero falls back to Alp")


func test_archer_shoots_flyers() -> void:
	var b := _hb("sena")
	b.call_wave()
	b.enemies.clear()
	var crow := _near_hero(b, "crow")
	var hp0 := crow.hp
	for i in 60 * 3:
		b.step()
		if not crow.alive:
			break
	t.check(not crow.alive or crow.hp < hp0, "the archer hits a flyer")
	t.check(b.xp_gained > 0, "shooting gives experience")
	t.eq(b.hero.target, null, "a ranged hero does not block")


func test_mage_chain_skill() -> void:
	var b := _hb("kerem", 2000)
	t.check(b.hero_skill_rank("chain") >= 1, "chain lightning learned")
	b.call_wave()
	b.enemies.clear()
	for i in 4:
		_near_hero(b, "bandit")
	var chained := false
	for i in 60 * 8:
		b.step()
		for ev in b.events:
			if ev["t"] == "hero_skill" and ev["id"] == "chain":
				chained = true
		b.events.clear()
	t.check(chained, "the mage casts chain lightning on its own")


func test_healer_heals_then_fights() -> void:
	var b := _hb("ayla")
	var tw := b.build(0, "barracks")
	t.check(tw != null, "barracks built")
	b.call_wave()
	b.enemies.clear()
	var s: Battle.Unit = null
	for u in b.units:
		if u.tower == tw:
			s = u
	s.hp = s.max_hp * 0.3
	b.move_hero(s.pos + Vector2(40, 0))
	var healed := false
	for i in 60 * 6:
		b.step()
		for ev in b.events:
			if ev["t"] == "heal_beam":
				healed = true
		b.events.clear()
	t.check(healed, "healer heals a hurt soldier nearby")
	t.check(s.hp > s.max_hp * 0.5, "the soldier got its health back")
	# nobody hurt: she attacks
	for u in b.units:
		u.hp = u.max_hp
	var e := _near_hero(b, "bandit")
	var hp0 := e.hp
	for i in 60 * 4:
		b.step()
	t.check(not e.alive or e.hp < hp0, "with no one to heal the healer attacks")


func test_healer_revives_soldiers() -> void:
	var b := _hb("ayla", 3500)
	t.check(b.hero_skill_rank("revive") >= 1, "revive learned")
	var tw := b.build(0, "barracks")
	b.call_wave()
	b.enemies.clear()
	b.move_hero(tw.rally)
	for i in 60 * 7:
		b.step()
	for u in b.units:
		if u.tower == tw:
			u.alive = false
			u.respawn_t = 60.0
	b.skill_cd["revive"] = 0.0
	b.step()
	var up := 0
	for u in b.units:
		if u.tower == tw and u.alive:
			up += 1
	t.check(up > 0, "fallen soldiers stand up again")


func test_hero_xp_is_per_hero() -> void:
	var p: Node = load("res://autoload/profile.gd").new()
	p.from_dict({"v": 2, "hero_xp": 1500, "stars": {"1": 3}})
	t.eq(p.xp_of("alp"), 1500, "old saves: experience goes to Alp")
	t.eq(p.tutorial_done, true, "old saves skip the tutorial")
	p.hero = "sena"
	p.hero_xp = 70
	t.eq(p.xp_of("sena"), 70, "sena keeps her own experience")
	t.eq(p.xp_of("alp"), 1500, "alp untouched")
	p.free()
