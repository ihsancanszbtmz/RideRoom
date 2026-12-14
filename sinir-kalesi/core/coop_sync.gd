class_name CoopSync
extends RefCounted
## Co-op: a compact picture of one player's battle, sent a few times a second,
## and a "mirror" Battle that shows another player's map from those pictures.
##
## The mirror is never stepped: towers, monsters and men are placed from the
## snapshots and glide smoothly between them, so the other maps look alive
## without simulating them twice.

const RATE := 0.2       # seconds between snapshots

# enemy flags
const F_BURN := 1
const F_SLOW := 2
const F_POISON := 4
const F_STUN := 8
const F_UNDER := 16
const F_ATTACK := 32
const F_FROZEN := 64
const F_LEFT := 128


static func snapshot(b: Battle) -> Dictionary:
	var ts: Array = []
	for t in b.towers:
		ts.append([t.spot, t.kind, t.level, t.branch, t.rally.x, t.rally.y])
	var es: Array = []
	for e in b.enemies:
		if not e.alive:
			continue
		var f := 0
		if e.burn_t > 0.0: f |= F_BURN
		if e.slow_t > 0.0: f |= F_SLOW
		if e.poison_t > 0.0: f |= F_POISON
		if e.stun_t > 0.0: f |= F_STUN
		if e.under: f |= F_UNDER
		if e.attacking > 0.0: f |= F_ATTACK
		if e.frozen_t > 0.0: f |= F_FROZEN
		if e.facing < 0: f |= F_LEFT
		es.append([e.id, e.kind, int(e.pos.x), int(e.pos.y), int(round(100.0 * e.hp / maxf(1.0, e.max_hp))), f])
	var us: Array = []
	for u in b.units:
		if not u.alive:
			continue
		var kind := u.kind
		if u == b.hero:
			kind = "@" + (u.skin if u.skin != "" else "hero")
		us.append([u.id, kind, int(u.pos.x), int(u.pos.y), int(round(100.0 * u.hp / maxf(1.0, u.max_hp))),
				u.facing, 1 if u.attacking > 0.0 else 0, u.tower.spot if u.tower != null else -1])
	return {"g": b.gold, "w": b.wave, "n": b.total_waves(), "st": int(b.state), "t": ts, "e": es, "u": us,
			"k": b.kills, "h": 1 if b.horn_t > 0.0 else 0}


## Another player's map, drawn from their snapshots.
class Mirror:
	var b: Battle
	var slot := 0
	var gold := 0
	var wave := 0
	var waves := 0
	var state := 0
	var kills := 0
	var age := 99.0              # seconds since the last snapshot
	var _goal := {}              # object id -> position it is gliding to
	var _enemy := {}             # id -> Enemy
	var _unit := {}              # id -> Unit

	func _init(defs: Dictionary, level: Dictionary, p_slot: int, hero_id: String) -> void:
		slot = p_slot
		b = Battle.new(defs, level, {}, 1, {"hero": hero_id})
		b.hero.alive = false
		b.units.clear()

	func enemy_count() -> int:
		return _enemy.size()

	func apply(d: Dictionary) -> void:
		age = 0.0
		gold = int(d.get("g", 0))
		wave = int(d.get("w", 0))
		waves = int(d.get("n", 0))
		state = int(d.get("st", 0))
		kills = int(d.get("k", 0))
		b.gold = gold
		b.wave = mini(wave, b.total_waves())
		b.kills = kills
		b.horn_t = 1.0 if int(d.get("h", 0)) == 1 else 0.0
		_apply_towers(d.get("t", []))
		_apply_enemies(d.get("e", []))
		_apply_units(d.get("u", []))

	func _apply_towers(ts: Array) -> void:
		var want := {}
		for row in ts:
			want[int(row[0])] = row
		for t in b.towers.duplicate():
			var row: Variant = want.get(t.spot)
			if row == null or String(row[1]) != t.kind:
				b.towers.erase(t)
				b.spot_tower[t.spot] = null
		for spot in want:
			var row: Array = want[spot]
			if spot < 0 or spot >= b.spots.size():
				continue
			var t: Battle.Tower = b.spot_tower[spot]
			if t == null:
				t = Battle.Tower.new()
				t.id = 100000 + spot
				t.spot = spot
				t.kind = String(row[1])
				t.pos = b.spots[spot]
				b.towers.append(t)
				b.spot_tower[spot] = t
			t.level = int(row[2])
			t.branch = String(row[3])
			t.rally = Vector2(float(row[4]), float(row[5]))
			var n := b.tower_count(t) if t.kind == "archer" or t.kind == "wall" else 0
			while t.sub_cd.size() < n:
				t.sub_cd.append(0.0)
				t.sub_shot.append(0.0)
				t.sub_aim.append(Vector2.RIGHT)

	func _apply_enemies(es: Array) -> void:
		var seen := {}
		for row in es:
			var id := int(row[0])
			seen[id] = true
			var e: Battle.Enemy = _enemy.get(id)
			var p := Vector2(float(row[2]), float(row[3]))
			if e == null:
				var kind := String(row[1])
				if not b.defs["enemies"].has(kind):
					continue
				e = Battle.Enemy.new()
				e.id = id
				e.kind = kind
				e.def = b.defs["enemies"][kind]
				e.flying = bool(e.def.get("flying", false))
				e.boss = bool(e.def.get("boss", false))
				e.max_hp = 100.0
				e.pos = p
				e.anim = randf() * 10.0
				_enemy[id] = e
				b.enemies.append(e)
			_goal[id] = p
			e.hp = maxf(1.0, float(row[4]))
			var f := int(row[5])
			e.burn_t = 1.0 if f & F_BURN else 0.0
			e.slow_t = 1.0 if f & F_SLOW else 0.0
			e.slow_k = 0.5
			e.poison_t = 1.0 if f & F_POISON else 0.0
			e.stun_t = 1.0 if f & F_STUN else 0.0
			e.under = bool(f & F_UNDER)
			e.attacking = 0.3 if f & F_ATTACK else 0.0
			e.frozen_t = 1.0 if f & F_FROZEN else 0.0
			e.facing = -1 if f & F_LEFT else 1
		for id in _enemy.keys():
			if not seen.has(id):
				var e: Battle.Enemy = _enemy[id]
				b.enemies.erase(e)
				_enemy.erase(id)
				_goal.erase(id)

	func _apply_units(us: Array) -> void:
		var seen := {}
		for row in us:
			var id := int(row[0])
			seen[id] = true
			var u: Battle.Unit = _unit.get(id)
			var p := Vector2(float(row[2]), float(row[3]))
			var kind := String(row[1])
			if u == null:
				if kind.begins_with("@"):
					u = b.hero
					u.skin = kind.substr(1) if kind != "@hero" else ""
				else:
					u = Battle.Unit.new()
					u.kind = kind
				u.id = id
				u.pos = p
				u.alive = true
				_unit[id] = u
				b.units.append(u)
			u.alive = true
			u.max_hp = 100.0
			u.hp = maxf(1.0, float(row[4]))
			u.facing = int(row[5])
			u.attacking = 0.3 if int(row[6]) == 1 else 0.0
			var spot := int(row[7])
			if spot >= 0 and spot < b.spot_tower.size():
				u.tower = b.spot_tower[spot]
			if u.kind == "soldier" and u.tower == null:
				u.kind = "militia"   # its barracks has not arrived yet: draw a plain fighter
			_goal[-(id + 1)] = p
			u.home = p
		for id in _unit.keys():
			if not seen.has(id):
				var u: Battle.Unit = _unit[id]
				b.units.erase(u)
				if u == b.hero:
					u.alive = false
				_unit.erase(id)
				_goal.erase(-(id + 1))

	## Glides everything towards its last reported place.
	func step(dt: float) -> void:
		age += dt
		var k := clampf(dt * 9.0, 0.0, 1.0)
		for id in _enemy:
			var e: Battle.Enemy = _enemy[id]
			var g: Vector2 = _goal.get(id, e.pos)
			var mv := e.pos.distance_to(g)
			if mv > 160.0:
				e.pos = g
			else:
				e.pos = e.pos.lerp(g, k)
			if mv > 0.5:
				e.anim += dt * float(e.def.get("speed", 40.0)) / 22.0
		for id in _unit:
			var u: Battle.Unit = _unit[id]
			var g2: Vector2 = _goal.get(-(id + 1), u.pos)
			var mv2 := u.pos.distance_to(g2)
			if mv2 > 200.0:
				u.pos = g2
			else:
				u.pos = u.pos.lerp(g2, k)
			if mv2 > 0.5:
				u.anim += dt * 4.0
		for t in b.towers:
			t.shot_t = maxf(0.0, t.shot_t - dt)
