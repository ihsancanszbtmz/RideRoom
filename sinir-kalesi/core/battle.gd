class_name Battle
extends RefCounted
## Pure tower-defense simulation. No nodes, no rendering: the view reads the
## entity lists and the `events` queue. Advance it with step() at a fixed DT.

const DT := 1.0 / 60.0

enum State { PREP, RUNNING, WON, LOST }


class Enemy:
	var id := 0
	var kind := ""
	var def: Dictionary
	var path := 0
	var dist := 0.0
	var lane := 0.0
	var pos := Vector2.ZERO
	var hp := 1.0
	var max_hp := 1.0
	var flying := false
	var boss := false
	var blocker: Unit = null
	var atk_cd := 0.0
	var heal_cd := 0.0
	var alive := true
	var facing := 1
	var anim := 0.0
	var attacking := 0.0
	var hit_flash := 0.0
	var hit_dir := Vector2.ZERO
	# status effects
	var burn_t := 0.0
	var burn_dps := 0.0
	var slow_t := 0.0
	var slow_k := 0.0
	var poison_t := 0.0
	var poison_dps := 0.0
	var shred := 0.0
	var stun_t := 0.0
	var bleed_t := 0.0
	var bleed_dps := 0.0
	var dot_acc := 0.0      # damage-over-time not yet shown as a number
	var dot_tick := 0.0
	var dot_kind := ""
	var frozen_t := 0.0     # Buz Nefesi: frozen solid, towers keep shooting

	func speed_mul() -> float:
		if stun_t > 0.0:
			return 0.0
		return 1.0 - slow_k if slow_t > 0.0 else 1.0


class Unit:
	var id := 0
	var kind := ""        # soldier | militia | hero
	var tower: Tower = null
	var slot := 0
	var pos := Vector2.ZERO
	var home := Vector2.ZERO
	var hp := 1.0
	var max_hp := 1.0
	var dmg := Vector2i(1, 2)
	var rate := 1.0
	var armor := 0.0
	var speed := 70.0
	var engage := 55.0
	var regen := 0.0
	var atk_cd := 0.0
	var target: Enemy = null
	var alive := true
	var respawn_t := 0.0
	var life_t := -1.0
	var facing := 1
	var anim := 0.0
	var attacking := 0.0
	var moving_order := false
	var idle_t := 0.0


class Tower:
	var id := 0
	var spot := 0
	var kind := ""
	var level := 0          # 0..2, 3 = evolved (see branch)
	var branch := ""
	var has_target := false
	var pos := Vector2.ZERO
	var cd := 0.0
	var rally := Vector2.ZERO
	var units: Array[Unit] = []
	var spent := 0
	var shot_t := 0.0        # >0 right after firing (animation)
	var aim := Vector2.RIGHT
	# archer towers: one entry per archer on the roof (1, 2 or 3)
	var sub_cd: Array[float] = []
	var sub_shot: Array[float] = []
	var sub_aim: Array[Vector2] = []


class Shot:
	var kind := ""          # arrow | bolt | stone | rain
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	var pos := Vector2.ZERO
	var target: Enemy = null
	var t := 0.0
	var dur := 1.0
	var delay := 0.0
	var dmg := 0.0
	var dtype := "phys"
	var splash := 0.0
	var arc := 0.0
	var angle := 0.0
	var fx: Dictionary = {}     # branch effects carried to the impact


class Zone:
	var pos := Vector2.ZERO
	var r := 40.0
	var dps := 10.0
	var t := 3.0
	var max_t := 3.0
	var kind := "fire"


var defs: Dictionary
var level: Dictionary
var paths: Array[PathLine] = []
var exit_dist: Array[float] = []
var spots: Array[Vector2] = []
var spot_tower: Array = []      # Tower or null per spot

var enemies: Array[Enemy] = []
var units: Array[Unit] = []
var towers: Array[Tower] = []
var shots: Array[Shot] = []
var zones: Array[Zone] = []
var events: Array[Dictionary] = []

var hero: Unit
var hero_start := Vector2.ZERO
var gold := 0
var lives := 20
var max_lives := 20
var state := State.PREP
var time := 0.0
var wave := 0                    # waves started so far
var wave_timer := 0.0            # countdown to next wave (when idle)
var spawners: Array[Dictionary] = []
var rain_cd := 0.0
var reinforce_cd := 0.0
var boosts := 0                  # rewarded-ad boosts waiting: the next ability cast is empowered
var boosts_earned := 0
var freezes_used := 0
var second_chance_used := false
var kills := 0
var mods := {}                   # permanent upgrades owned

var rng := RandomNumberGenerator.new()
var _next_id := 1


func _init(p_defs: Dictionary, p_level: Dictionary, p_mods := {}, seed_value := 1) -> void:
	defs = p_defs
	level = p_level
	mods = p_mods
	rng.seed = seed_value
	for ctrl in level["paths"]:
		var pl := PathLine.from_control(ctrl)
		paths.append(pl)
		var gp: Array = level.get("gate", [])
		exit_dist.append(pl.nearest(Vector2(gp[0], gp[1])).x if gp.size() == 2 else pl.length - 170.0)
	for s in level["spots"]:
		spots.append(Vector2(s[0], s[1]))
		spot_tower.append(null)
	gold = int(level["start_gold"]) + (50 if has_mod("fort_gold") else 0)
	lives = int(level.get("lives", 20))
	max_lives = lives
	var hs: Array = level["hero_start"]
	hero_start = Vector2(hs[0], hs[1])
	_make_hero()
	var ab: Dictionary = defs["abilities"]
	rain_cd = float(ab["rain"]["start_cd"])
	reinforce_cd = float(ab["reinforce"]["start_cd"])


func total_waves() -> int:
	return (level["waves"] as Array).size()


func gate_pos(path_i := 0) -> Vector2:
	return paths[path_i].point_at(exit_dist[path_i])


func entry_pos(path_i := 0) -> Vector2:
	return paths[path_i].point_at(160.0)


# ---------------------------------------------------------------- commands

func tower_cost(kind: String, lvl: int) -> int:
	return int(defs["towers"][kind]["cost"][lvl])


func can_build(spot_i: int, kind: String) -> bool:
	return state <= State.RUNNING and spot_tower[spot_i] == null and gold >= tower_cost(kind, 0)


func build(spot_i: int, kind: String) -> Tower:
	if not can_build(spot_i, kind):
		return null
	var t := Tower.new()
	t.id = _nid()
	t.spot = spot_i
	t.kind = kind
	t.pos = spots[spot_i]
	t.spent = tower_cost(kind, 0)
	gold -= t.spent
	towers.append(t)
	spot_tower[spot_i] = t
	if kind == "barracks":
		t.rally = default_rally(t.pos)
		_sync_soldiers(t)
	_ev({"t": "sfx", "n": "build", "p": t.pos})
	_ev({"t": "built", "id": t.id, "p": t.pos, "evolve": ""})
	return t


func upgrade_cost(t: Tower) -> int:
	return -1 if t.level >= 2 else tower_cost(t.kind, t.level + 1)


func can_upgrade(t: Tower) -> bool:
	return t.level < 2 and gold >= upgrade_cost(t) and state <= State.RUNNING


func upgrade(t: Tower) -> bool:
	if not can_upgrade(t):
		return false
	var c := upgrade_cost(t)
	gold -= c
	t.spent += c
	t.level += 1
	if t.kind == "barracks":
		_sync_soldiers(t, true)
	_ev({"t": "sfx", "n": "upgrade", "p": t.pos})
	_ev({"t": "built", "id": t.id, "p": t.pos, "evolve": ""})
	return true


func sell_value(t: Tower) -> int:
	return int(floor(t.spent * float(defs["rules"]["sell_refund"])))


func sell(t: Tower) -> void:
	if not towers.has(t):
		return
	gold += sell_value(t)
	for u in t.units:
		_release_target(u)
		units.erase(u)
	towers.erase(t)
	spot_tower[t.spot] = null
	_ev({"t": "sfx", "n": "sell", "p": t.pos})
	_ev({"t": "fx", "n": "dust", "p": t.pos})


func tower_range(t: Tower) -> float:
	var r := float(tval(t, "range"))
	var up: String = {"archer": "archer_range", "mage": "mage_range", "catapult": "catapult_range"}.get(t.kind, "")
	if up != "" and has_mod(up):
		r *= 1.1 if t.kind == "catapult" else 1.12
	return r


## A tower stat: the branch value once evolved, else the per-level array entry.
func tval(t: Tower, key: String) -> Variant:
	var td: Dictionary = defs["towers"][t.kind]
	if t.level >= 3 and td["branches"][t.branch].has(key):
		return td["branches"][t.branch][key]
	var v: Variant = td[key]
	if v is Array and (key != "dmg" or v[0] is Array):
		return v[mini(t.level, 2)]
	return v


## Permanent star upgrades bought in the castle screen.
func has_mod(id: String) -> bool:
	return bool(mods.get(id, false))


func tower_rate(t: Tower) -> float:
	var r := float(tval(t, "rate"))
	if t.kind == "archer" and has_mod("archer_rate"):
		r /= 1.15
	elif t.kind == "mage" and has_mod("mage_rate"):
		r /= 1.12
	return r


func tower_dmg_mul(t: Tower) -> float:
	match t.kind:
		"archer": return 1.15 if has_mod("archer_dmg") else 1.0
		"mage": return 1.15 if has_mod("mage_dmg") else 1.0
		"catapult": return 1.15 if has_mod("catapult_dmg") else 1.0
	return 1.0


## Archers on the roof / soldiers / stones per volley for this tower level.
func tower_count(t: Tower) -> int:
	match t.kind:
		"archer": return int(tval(t, "archers"))
		"barracks": return int(tval(t, "soldiers"))
		"catapult": return int(tval(t, "shots"))
	return 1


func ability_cd(id: String) -> float:
	return float(defs["abilities"][id]["cooldown"]) * (0.8 if has_mod("fort_cd") else 1.0)


func branch_def(t: Tower) -> Dictionary:
	return defs["towers"][t.kind]["branches"].get(t.branch, {}) if t.level >= 3 else {}


func evolve_cost(kind: String, branch: String) -> int:
	return int(defs["towers"][kind]["branches"][branch]["cost"])


func can_evolve(t: Tower, branch: String) -> bool:
	return t.level == 2 and gold >= evolve_cost(t.kind, branch) and state <= State.RUNNING


func evolve(t: Tower, branch: String) -> bool:
	if not can_evolve(t, branch):
		return false
	var c := evolve_cost(t.kind, branch)
	gold -= c
	t.spent += c
	t.level = 3
	t.branch = branch
	if t.kind == "barracks":
		_sync_soldiers(t, true)
	_ev({"t": "built", "id": t.id, "p": t.pos, "evolve": branch})
	_ev({"t": "sfx", "n": "evolve", "p": t.pos})
	return true


func default_rally(p: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var bd := INF
	for pl in paths:
		var n := pl.nearest(p)
		if n.y < bd:
			bd = n.y
			best = pl.point_at(n.x)
	return best


## Distance from p to the nearest road centre line.
func road_distance(p: Vector2) -> float:
	var bd := INF
	for pl in paths:
		bd = minf(bd, pl.nearest(p).y)
	return bd


## The rally point actually used for a tap at p: p itself when it is on the
## road inside the barracks range, otherwise the nearest road point in range.
func clamp_rally(t: Tower, p: Vector2) -> Vector2:
	var r := tower_range(t)
	if t.pos.distance_to(p) <= r and road_distance(p) <= 40.0:
		return p
	var best := Vector2.INF
	var bd := INF
	for pl in paths:
		var d := 0.0
		while d <= pl.length:
			var q := pl.point_at(d)
			if t.pos.distance_to(q) <= r - 4.0:
				var dd := q.distance_squared_to(p)
				if dd < bd:
					bd = dd
					best = q
			d += 6.0
	return best


func set_rally(t: Tower, p: Vector2) -> bool:
	if t.kind != "barracks":
		return false
	p = clamp_rally(t, p)
	if p == Vector2.INF:
		return false
	t.rally = p
	for u in t.units:
		u.home = _slot_pos(p, u.slot)
		_release_target(u)
		u.moving_order = true
	_ev({"t": "sfx", "n": "rally", "p": p})
	return true


func move_hero(p: Vector2) -> void:
	if not hero.alive:
		return
	hero.home = p
	hero.moving_order = true
	_release_target(hero)
	_ev({"t": "sfx", "n": "hero_move", "p": p})


func can_rain() -> bool:
	return rain_cd <= 0.0 and state == State.RUNNING


## Arrow rain: every arrow picks a living enemy in the circle (spread over the
## crowd, birds included) and lands where that enemy will be; spare arrows
## fall around the centre. Boosted (rewarded ad): flaming arrows that burn.
func cast_rain(p: Vector2) -> bool:
	if not can_rain():
		return false
	var ab: Dictionary = defs["abilities"]["rain"]
	rain_cd = ability_cd("rain")
	var fire := _use_boost()
	var n := int(ab["arrows"])
	var rad := float(ab["radius"])
	var inside: Array[Enemy] = []
	for e in enemies:
		if e.alive and _aim_pos(e).distance_to(p) <= rad + 12.0:
			inside.append(e)
	# seeded shuffle (Array.shuffle() would use the global RNG and break replays)
	for i in range(inside.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = inside[i]
		inside[i] = inside[j]
		inside[j] = tmp
	var fx := {"burn": ab["boost_burn"]} if fire else {}
	for i in n:
		var s := Shot.new()
		s.kind = "rain"
		s.delay = float(i) / n * 1.0
		s.dur = 0.45
		if not inside.is_empty() and i < n * 0.85:
			var e: Enemy = inside[i % inside.size()]
			s.target = e
			s.to = _predict(e, s.delay + s.dur) + Vector2(rng.randf_range(-4, 4), rng.randf_range(-3, 3))
		else:
			var ang := rng.randf() * TAU
			s.to = p + Vector2(cos(ang), sin(ang)) * sqrt(rng.randf()) * rad
		s.from = s.to + Vector2(-60, -420)
		s.pos = s.from
		s.dmg = rng.randf_range(ab["dmg"][0], ab["dmg"][1])
		s.splash = float(ab["hit_radius"])
		s.angle = (s.to - s.from).angle()
		s.fx = fx
		if fire:
			s.dtype = "phys"
			s.kind = "fire_rain"
		shots.append(s)
	_ev({"t": "sfx", "n": "rain", "p": p})
	if fire:
		_ev({"t": "sfx", "n": "fire_shot", "p": p})
	return true


## Where an enemy is seen (flyers hover above their ground point).
func _aim_pos(e: Enemy) -> Vector2:
	return e.pos + (Vector2(0, -26) if e.flying else Vector2.ZERO)


func can_reinforce() -> bool:
	return reinforce_cd <= 0.0 and state == State.RUNNING


func cast_reinforce(p: Vector2) -> bool:
	if not can_reinforce():
		return false
	var ab: Dictionary = defs["abilities"]["reinforce"]
	reinforce_cd = ability_cd("reinforce")
	var count := int(ab["boost_count"]) if _use_boost() else int(ab["count"])
	var offs := [Vector2(-14, 0), Vector2(14, 0), Vector2(-28, 12), Vector2(28, 12), Vector2(0, -12)]
	for i in count:
		var u := Unit.new()
		u.id = _nid()
		u.kind = "militia"
		u.slot = i
		u.home = p + offs[i % offs.size()]
		u.pos = u.home + Vector2(0, 30)
		u.max_hp = float(ab["hp"])
		u.hp = u.max_hp
		u.dmg = Vector2i(ab["dmg"][0], ab["dmg"][1])
		u.armor = float(ab["armor"])
		u.life_t = float(ab["life"])
		u.speed = 80.0
		u.engage = 60.0
		units.append(u)
	_ev({"t": "sfx", "n": "reinforce", "p": p})
	_ev({"t": "fx", "n": "dust", "p": p})
	return true


## Rewarded-ad boost: the next ability cast (rain or reinforcement, the player
## chooses by using it) is empowered. Limited per battle.
func can_add_boost() -> bool:
	return state == State.RUNNING and boosts == 0 and boosts_earned < int(defs["rules"]["boosts_per_battle"])


func add_boost() -> bool:
	if not can_add_boost():
		return false
	boosts += 1
	boosts_earned += 1
	_ev({"t": "sfx", "n": "evolve", "p": hero.pos})
	return true


func _use_boost() -> bool:
	if boosts <= 0:
		return false
	boosts -= 1
	return true


## Rewarded-ad freeze: every enemy on the field is frozen solid for a few
## seconds (the boss for less) while towers and soldiers keep fighting.
func can_freeze() -> bool:
	return state == State.RUNNING and freezes_used < int(defs["rules"]["freezes_per_battle"])


func cast_freeze() -> bool:
	if not can_freeze():
		return false
	freezes_used += 1
	var fd: Dictionary = defs["abilities"]["freeze"]
	for e in enemies:
		if e.alive:
			var dur := float(fd["boss_time"]) if e.boss else float(fd["time"])
			e.frozen_t = maxf(e.frozen_t, dur)
			e.stun_t = maxf(e.stun_t, dur)
			e.attacking = 0.0
	_ev({"t": "freeze"})
	_ev({"t": "sfx", "n": "freeze", "p": Vector2(640, 360)})
	return true


## Bonus gold for calling the next wave before its timer runs out.
func early_bonus() -> int:
	if state == State.PREP:
		return 0
	return int(ceil(wave_timer * float(defs["rules"]["early_bonus_per_sec"])))


func can_call_wave() -> bool:
	if state == State.PREP:
		return true
	return state == State.RUNNING and wave < total_waves() and spawners.is_empty()


func call_wave() -> bool:
	if not can_call_wave():
		return false
	var bonus := early_bonus()
	if bonus > 0:
		gold += bonus
		_ev({"t": "gold", "a": bonus, "p": entry_pos(0)})
	_start_wave()
	return true


func use_second_chance() -> bool:
	if state != State.LOST or second_chance_used:
		return false
	second_chance_used = true
	lives = int(defs["rules"]["second_chance_lives"])
	state = State.RUNNING
	# The fortress guns clear everything near the gate.
	for e in enemies:
		if e.alive and e.dist > exit_dist[e.path] - 260.0:
			_kill(e, false)
	_ev({"t": "sfx", "n": "explosion", "p": gate_pos(0)})
	_ev({"t": "hit", "n": "stone", "p": gate_pos(0) + Vector2(-60, 0), "m": "ground"})
	return true


func stars() -> int:
	if state != State.WON:
		return 0
	var sl: Array = defs["rules"]["stars_lives"]
	if second_chance_used:
		return 1
	if lives >= int(sl[0]):
		return 3
	if lives >= int(sl[1]):
		return 2
	return 1


# ---------------------------------------------------------------- simulation

func step(dt := DT) -> void:
	if state == State.WON or state == State.LOST:
		return
	time += dt
	rain_cd = maxf(0.0, rain_cd - dt) if state == State.RUNNING else rain_cd
	reinforce_cd = maxf(0.0, reinforce_cd - dt) if state == State.RUNNING else reinforce_cd
	if state == State.RUNNING:
		_step_waves(dt)
	_step_enemies(dt)
	_step_units(dt)
	_step_towers(dt)
	_step_shots(dt)
	_cleanup()
	if state == State.RUNNING:
		if lives <= 0:
			lives = 0
			state = State.LOST
			_ev({"t": "lost"})
		elif wave >= total_waves() and spawners.is_empty() and enemies.is_empty():
			state = State.WON
			_ev({"t": "won"})


func _start_wave() -> void:
	if state == State.PREP:
		state = State.RUNNING
	var w: Dictionary = level["waves"][wave]
	wave += 1
	for g in w["groups"]:
		spawners.append({
			"e": g["e"], "left": int(g["n"]), "gap": float(g.get("gap", 1.0)),
			"t": float(g.get("delay", 0.0)), "path": int(g.get("path", 0)),
		})
	wave_timer = 0.0
	_ev({"t": "wave", "n": wave, "boss": _wave_has_boss(w)})
	_ev({"t": "sfx", "n": "horn", "p": entry_pos(0)})


func _wave_has_boss(w: Dictionary) -> bool:
	for g in w["groups"]:
		if defs["enemies"][g["e"]].get("boss", false):
			return true
	return false


func _step_waves(dt: float) -> void:
	for i in range(spawners.size() - 1, -1, -1):
		var s: Dictionary = spawners[i]
		s["t"] -= dt
		while s["t"] <= 0.0 and s["left"] > 0:
			_spawn(s["e"], s["path"])
			s["left"] -= 1
			s["t"] += s["gap"]
		if s["left"] <= 0:
			spawners.remove_at(i)
			if spawners.is_empty() and wave < total_waves():
				wave_timer = float(level.get("wave_gap", 20))
	if spawners.is_empty() and wave < total_waves() and wave > 0:
		wave_timer -= dt
		if wave_timer <= 0.0:
			_start_wave()


func _spawn(kind: String, path_i: int) -> Enemy:
	var d: Dictionary = defs["enemies"][kind]
	var e := Enemy.new()
	e.id = _nid()
	e.kind = kind
	e.def = d
	e.path = clampi(path_i, 0, paths.size() - 1)
	e.dist = 0.0
	e.flying = d.get("flying", false)
	e.boss = d.get("boss", false)
	e.lane = rng.randf_range(-11.0, 11.0) * (1.8 if e.flying else 1.0)
	if e.boss:
		e.lane = 0.0
	e.max_hp = float(d["hp"])
	e.hp = e.max_hp
	e.heal_cd = float(d.get("heal_every", 0.0))
	e.anim = rng.randf() * 10.0
	_place_enemy(e)
	enemies.append(e)
	if e.boss:
		_ev({"t": "sfx", "n": "boss", "p": e.pos})
	return e


func _place_enemy(e: Enemy) -> void:
	var pl := paths[e.path]
	var dir := pl.dir_at(e.dist)
	var nrm := Vector2(-dir.y, dir.x)
	var np := pl.point_at(e.dist) + nrm * e.lane
	if absf(np.x - e.pos.x) > 0.05:
		e.facing = 1 if np.x > e.pos.x else -1
	e.pos = np


func _step_enemies(dt: float) -> void:
	for e in enemies:
		if not e.alive:
			continue
		e.hit_flash = maxf(0.0, e.hit_flash - dt)
		e.attacking = maxf(0.0, e.attacking - dt)
		e.frozen_t = maxf(0.0, e.frozen_t - dt)
		_step_status(e, dt)
		if not e.alive:
			continue
		var d := e.def
		if e.heal_cd > 0.0 and e.frozen_t <= 0.0:
			e.heal_cd -= dt
			if e.heal_cd <= 0.0:
				e.heal_cd = float(d["heal_every"])
				var healed := false
				for o in enemies:
					if o.alive and o != e and o.hp < o.max_hp and o.pos.distance_to(e.pos) <= float(d["heal_radius"]):
						o.hp = minf(o.max_hp, o.hp + float(d["heal"]))
						healed = true
				if healed:
					e.attacking = 0.6
					_ev({"t": "fx", "n": "heal", "p": e.pos})
					_ev({"t": "sfx", "n": "heal", "p": e.pos})
		var b := e.blocker
		if b != null and (not b.alive or b.target != e):
			e.blocker = null
			b = null
		if e.stun_t > 0.0:
			continue
		if b != null and b.pos.distance_to(e.pos) < 34.0 * float(d["size"]):
			# Melee with the blocker.
			e.facing = 1 if b.pos.x >= e.pos.x else -1
			e.atk_cd -= dt * e.speed_mul()
			if e.atk_cd <= 0.0:
				e.atk_cd = float(d["rate"])
				e.attacking = 0.3
				_hit_unit(b, rng.randf_range(d["dmg"][0], d["dmg"][1]))
			continue
		if b != null:
			continue   # wait for the blocker to arrive
		var sp := float(d["speed"]) * e.speed_mul()
		e.anim += dt * sp / 22.0
		e.dist += sp * dt
		_place_enemy(e)
		if e.dist >= exit_dist[e.path]:
			lives -= int(d["lives"])
			e.alive = false
			_ev({"t": "leak", "a": int(d["lives"]), "p": e.pos})
			_ev({"t": "sfx", "n": "leak", "p": e.pos})


func _step_status(e: Enemy, dt: float) -> void:
	e.stun_t = maxf(0.0, e.stun_t - dt)
	e.slow_t = maxf(0.0, e.slow_t - dt)
	var dot := 0.0
	if e.burn_t > 0.0:
		e.burn_t -= dt
		dot += e.burn_dps
	if e.poison_t > 0.0:
		e.poison_t -= dt
		dot += e.poison_dps
		if e.poison_t <= 0.0:
			e.shred = 0.0
	if e.bleed_t > 0.0:
		e.bleed_t -= dt
		dot += e.bleed_dps
	if dot > 0.0:
		e.hp -= dot * dt
		_dot_number(e, dot * dt, "burn" if e.burn_t > 0.0 else ("poison" if e.poison_t > 0.0 else "bleed"))
		if e.hp <= 0.0:
			_kill(e, true)
	elif e.dot_acc > 0.0:
		e.dot_tick += dt
		if e.dot_tick >= DOT_SHOW:
			_flush_dot(e)


const DOT_SHOW := 0.5   # damage-over-time is summed and shown twice a second


func _dot_number(e: Enemy, amount: float, kind: String) -> void:
	e.dot_acc += amount
	e.dot_kind = kind
	e.dot_tick += DT
	if e.dot_tick >= DOT_SHOW or e.hp <= 0.0:
		_flush_dot(e)


func _flush_dot(e: Enemy) -> void:
	var n := int(round(e.dot_acc))
	if n > 0:
		_ev({"t": "dmg", "p": e.pos, "a": n, "c": e.dot_kind, "id": e.id, "fly": e.flying, "dot": true})
		e.dot_acc -= n
	e.dot_tick = 0.0


## Applies a branch's on-hit status effects (burn, slow, poison, stun, bleed).
func _apply_status(e: Enemy, fx: Dictionary) -> void:
	if not e.alive or fx.is_empty():
		return
	if fx.has("burn"):
		e.burn_dps = maxf(e.burn_dps if e.burn_t > 0.0 else 0.0, float(fx["burn"][0]))
		e.burn_t = float(fx["burn"][1])
	if fx.has("slow"):
		e.slow_k = float(fx["slow"][0]) * (0.6 if e.boss else 1.0)
		e.slow_t = float(fx["slow"][1])
	if fx.has("poison"):
		e.poison_dps = float(fx["poison"][0])
		e.poison_t = float(fx["poison"][1])
		e.shred = float(fx["poison"][2])
	if fx.has("stun") and not e.flying:
		e.stun_t = maxf(e.stun_t, float(fx["stun"]) * (0.35 if e.boss else 1.0))
	if fx.has("bleed") and e.def.get("mat", "flesh") != "armor":
		e.bleed_dps = float(fx["bleed"][0])
		e.bleed_t = float(fx["bleed"][1])


func _hit_unit(u: Unit, dmg: float) -> void:
	u.hp -= dmg * (1.0 - u.armor)
	if u.hp <= 0.0:
		u.alive = false
		_release_target(u)
		if u.kind == "soldier":
			u.respawn_t = float(defs["towers"]["barracks"]["respawn"]) * (0.65 if has_mod("barracks_respawn") else 1.0)
		elif u.kind == "hero":
			u.respawn_t = float(defs["hero"]["respawn"])
		_ev({"t": "fx", "n": "fall", "p": u.pos})
		_ev({"t": "sfx", "n": "unit_die", "p": u.pos})
	else:
		if rng.randf() < 0.5:
			_ev({"t": "sfx", "n": "clash", "p": u.pos})


func _release_target(u: Unit) -> void:
	if u.target != null and u.target.blocker == u:
		u.target.blocker = null
	u.target = null


func _step_units(dt: float) -> void:
	for u in units:
		u.attacking = maxf(0.0, u.attacking - dt)
		if not u.alive:
			if u.kind == "militia":
				continue
			u.respawn_t -= dt
			if u.respawn_t <= 0.0:
				u.alive = true
				u.hp = u.max_hp
				if u.kind == "hero":
					u.home = hero_start
					u.pos = hero_start
				else:
					u.pos = u.tower.pos + Vector2(0, 18)
					u.moving_order = true
				_ev({"t": "fx", "n": "dust", "p": u.pos})
			continue
		if u.life_t > 0.0:
			u.life_t -= dt
			if u.life_t <= 0.0:
				u.alive = false
				_release_target(u)
				_ev({"t": "fx", "n": "dust", "p": u.pos})
				continue
		# Target selection.
		if u.target != null and (not u.target.alive or u.target.pos.distance_to(u.home) > u.engage + 40.0):
			_release_target(u)
		if u.target == null and not u.moving_order:
			u.target = _find_melee_target(u)
			if u.target != null and u.target.blocker == null:
				u.target.blocker = u
		if u.target != null:
			var e := u.target
			var side := -1.0 if u.pos.x < e.pos.x else 1.0
			var spot := e.pos + Vector2(side * 20.0 * float(e.def["size"]), float(u.slot % 2) * 4.0)
			if u.pos.distance_to(spot) > 6.0:
				_move_unit(u, spot, dt)
			else:
				u.facing = 1 if e.pos.x >= u.pos.x else -1
				u.atk_cd -= dt
				if u.atk_cd <= 0.0:
					u.atk_cd = u.rate
					u.attacking = 0.3
					_damage(e, rng.randf_range(u.dmg.x, u.dmg.y), "phys", Vector2(-side, 0), "melee")
					if u.tower != null and u.tower.level >= 3:
						_apply_status(e, branch_def(u.tower))
			u.idle_t = 0.0
		else:
			if u.pos.distance_to(u.home) > 3.0:
				_move_unit(u, u.home, dt)
			else:
				u.moving_order = false
				u.idle_t += dt
				if u.regen > 0.0 and u.idle_t > 1.0:
					u.hp = minf(u.max_hp, u.hp + u.regen * dt)


func _move_unit(u: Unit, to: Vector2, dt: float) -> void:
	var v := to - u.pos
	var stepl := u.speed * dt
	if v.length() <= stepl:
		u.pos = to
	else:
		u.pos += v.normalized() * stepl
	if absf(v.x) > 0.5:
		u.facing = 1 if v.x > 0.0 else -1
	u.anim += dt * u.speed / 20.0


func _find_melee_target(u: Unit) -> Enemy:
	var best: Enemy = null
	var best_score := INF
	for e in enemies:
		if not e.alive or e.flying:
			continue
		var d := e.pos.distance_to(u.home)
		if d > u.engage:
			continue
		# Prefer unblocked enemies, then the one furthest along the road.
		var score := (0.0 if e.blocker == null else 10000.0) - e.dist
		if score < best_score:
			best_score = score
			best = e
	return best


func _step_towers(dt: float) -> void:
	for t in towers:
		t.shot_t = maxf(0.0, t.shot_t - dt)
		if t.kind == "barracks":
			continue
		var td: Dictionary = defs["towers"][t.kind]
		if t.kind == "archer":
			_step_archers(t, td, dt)
			continue
		t.cd -= dt
		if t.cd > 0.35:
			continue
		var e := _find_tower_target(t, tower_range(t), td["air"])
		t.has_target = e != null
		if e == null:
			continue
		t.aim = (e.pos - t.pos).normalized()
		if t.cd > 0.0:
			continue
		_fire(t, e, td)


## Each archer on the roof keeps its own rhythm (staggered) and, when several
## enemies are in range, archers spread their arrows over the leading ones.
func _step_archers(t: Tower, td: Dictionary, dt: float) -> void:
	var n := tower_count(t)
	var rate := tower_rate(t)
	while t.sub_cd.size() < n:
		t.sub_cd.append(rate * (0.35 + 0.5 * t.sub_cd.size() / float(n)))
		t.sub_shot.append(0.0)
		t.sub_aim.append(t.aim)
	var ready := false
	for i in n:
		t.sub_shot[i] = maxf(0.0, t.sub_shot[i] - dt)
		t.sub_cd[i] -= dt
		ready = ready or t.sub_cd[i] <= 0.35
	if not ready:
		return
	var targets := _tower_targets(t, tower_range(t), true, n)
	t.has_target = not targets.is_empty()
	if targets.is_empty():
		for i in n:
			t.sub_cd[i] = maxf(t.sub_cd[i], 0.0)
		return
	for i in n:
		var e: Enemy = targets[i % targets.size()]
		t.sub_aim[i] = (e.pos - t.pos).normalized()
		if t.sub_cd[i] > 0.0:
			continue
		t.sub_cd[i] = rate * rng.randf_range(0.92, 1.08)
		t.sub_shot[i] = 0.35
		t.aim = t.sub_aim[i]
		t.shot_t = 0.35
		_fire_arrow(t, e, td, i, n)


func _fire_arrow(t: Tower, e: Enemy, td: Dictionary, i: int, n: int) -> void:
	var bd := branch_def(t)
	var dr: Array = tval(t, "dmg")
	var s := Shot.new()
	s.kind = bd.get("proj", "arrow")
	s.dtype = td["dtype"]
	s.fx = bd
	s.from = t.pos + Vector2((i - (n - 1) / 2.0) * 13.0, float(tval(t, "muzzle")))
	s.pos = s.from
	s.target = e
	s.dmg = rng.randf_range(dr[0], dr[1]) * tower_dmg_mul(t)
	s.dur = s.from.distance_to(_aim_pos(e)) / float(td["proj_speed"])
	s.arc = 18.0
	shots.append(s)
	_ev({"t": "sfx", "n": {"arrow": "bow", "fire_arrow": "fire_shot", "ice_arrow": "ice_shot"}[s.kind], "p": t.pos})


func _fire(t: Tower, e: Enemy, td: Dictionary) -> void:
	var bd := branch_def(t)
	t.cd = tower_rate(t)
	t.shot_t = 0.35
	var dr: Array = tval(t, "dmg")
	var dmg := rng.randf_range(dr[0], dr[1]) * tower_dmg_mul(t)
	var muzzle := t.pos + Vector2(0, float(tval(t, "muzzle")))
	match t.kind:
		"mage":
			var s := Shot.new()
			s.kind = bd.get("proj", "bolt")
			s.dtype = td["dtype"]
			s.fx = bd
			s.from = muzzle
			s.pos = s.from
			s.target = e
			s.dmg = dmg
			if s.kind == "storm":
				_chain_lightning(t, e, s.dmg, bd)
				return
			s.dur = s.from.distance_to(_aim_pos(e)) / float(td["proj_speed"])
			if s.kind == "flask":
				s.dur = 0.7
				s.arc = 70.0
				s.to = _predict(e, s.dur)
				s.target = null
				s.splash = float(bd["splash"])
				_ev({"t": "sfx", "n": "flask_throw", "p": t.pos})
			else:
				_ev({"t": "sfx", "n": "zap", "p": t.pos})
			shots.append(s)
		"catapult":
			# one stone per loaded bucket, scattered a little around the predicted point
			var n := tower_count(t)
			var flight := float(td["flight"])
			var aimp := _predict(e, flight)
			var dir := paths[e.path].dir_at(e.dist)
			for i in n:
				var s := Shot.new()
				s.kind = bd.get("proj", "stone")
				s.dtype = td["dtype"]
				s.fx = bd
				s.target = null
				s.delay = 0.0   # the whole load leaves the sling together, then spreads
				s.dur = flight + 0.05 * i
				var along: float = [0.0, 22.0, -20.0][i % 3]
				var side: float = [0.0, 9.0, -9.0][i % 3]
				s.to = _predict(e, s.dur + s.delay) + dir * along + Vector2(-dir.y, dir.x) * side if i > 0 else aimp
				s.arc = 110.0 + 12.0 * i
				s.splash = float(tval(t, "splash")) * (1.2 if has_mod("catapult_splash") else 1.0)
				s.dmg = rng.randf_range(dr[0], dr[1]) * tower_dmg_mul(t) if i > 0 else dmg
				s.from = muzzle + Vector2(t.aim.x * 6.0, 0) + [Vector2.ZERO, Vector2(-4, 1), Vector2(4, 1)][i % 3]
				s.pos = s.from
				shots.append(s)
			_ev({"t": "sfx", "n": "launch", "p": t.pos})


## Instant lightning: first target, then jumps to the nearest unhit enemies.
func _chain_lightning(t: Tower, first: Enemy, dmg: float, bd: Dictionary) -> void:
	var ch: Array = bd["chain"]
	var pts: Array = [t.pos + Vector2(0, float(tval(t, "muzzle")))]
	var hit: Array[Enemy] = []
	var cur := first
	var amount := dmg
	for i in int(ch[0]) + 1:
		if cur == null:
			break
		hit.append(cur)
		pts.append(_aim_pos(cur) + Vector2(0, -14))
		_damage(cur, amount, "magic", (cur.pos - pts[pts.size() - 2]).normalized(), "storm")
		_ev({"t": "hit", "n": "storm", "p": pts[pts.size() - 1], "m": cur.def.get("mat", "flesh")})
		amount *= float(ch[1])
		var nxt: Enemy = null
		var bdist := float(ch[2])
		for o in enemies:
			if o.alive and not hit.has(o) and o.pos.distance_to(cur.pos) < bdist:
				bdist = o.pos.distance_to(cur.pos)
				nxt = o
		cur = nxt
	_ev({"t": "chain", "pts": pts})
	_ev({"t": "sfx", "n": "thunder", "p": t.pos})


func _predict(e: Enemy, secs: float) -> Vector2:
	if e.blocker != null or e.stun_t > secs:
		return e.pos
	var d := minf(e.dist + float(e.def["speed"]) * e.speed_mul() * secs, exit_dist[e.path])
	var pl := paths[e.path]
	var dir := pl.dir_at(d)
	return pl.point_at(d) + Vector2(-dir.y, dir.x) * e.lane


func _find_tower_target(t: Tower, rng_r: float, air: bool) -> Enemy:
	var best: Enemy = null
	var best_left := INF
	var r2 := rng_r * rng_r
	for e in enemies:
		if not e.alive or (e.flying and not air):
			continue
		if e.dist < 20.0:
			continue
		if e.pos.distance_squared_to(t.pos) > r2:
			continue
		var left := exit_dist[e.path] - e.dist
		if left < best_left:
			best_left = left
			best = e
	return best


## Up to n targets in range, the ones closest to the gate first.
func _tower_targets(t: Tower, rng_r: float, air: bool, n: int) -> Array[Enemy]:
	var out: Array[Enemy] = []
	var left: Array[float] = []
	var r2 := rng_r * rng_r
	for e in enemies:
		if not e.alive or (e.flying and not air) or e.dist < 20.0:
			continue
		if e.pos.distance_squared_to(t.pos) > r2:
			continue
		var l := exit_dist[e.path] - e.dist
		var at := out.size()
		for k in out.size():
			if l < left[k]:
				at = k
				break
		if at < n:
			out.insert(at, e)
			left.insert(at, l)
			if out.size() > n:
				out.resize(n)
				left.resize(n)
	return out


func _step_shots(dt: float) -> void:
	for s in shots:
		if s.delay > 0.0:
			s.delay -= dt
			continue
		s.t += dt
		var k := clampf(s.t / maxf(s.dur, 0.01), 0.0, 1.0)
		if s.target != null and s.target.alive:
			s.to = _aim_pos(s.target) + Vector2(0, -12)
		var prev := s.pos
		s.pos = s.from.lerp(s.to, k) + Vector2(0, -s.arc * 4.0 * k * (1.0 - k))
		if s.pos.distance_squared_to(prev) > 0.01:
			s.angle = (s.pos - prev).angle()
		if k >= 1.0:
			_impact(s)
			s.dur = -1.0   # mark done
	for z in zones:
		z.t -= dt
		for e in enemies:
			if e.alive and not e.flying and e.pos.distance_to(z.pos) <= z.r:
				e.hp -= z.dps * dt
				_dot_number(e, z.dps * dt, "burn")
				if z.kind == "fire":
					e.burn_t = maxf(e.burn_t, 0.4)
					e.burn_dps = maxf(e.burn_dps, 0.0)
				if e.hp <= 0.0:
					_kill(e, true)


func _impact(s: Shot) -> void:
	var dir := Vector2.from_angle(s.angle)
	match s.kind:
		"arrow", "bolt", "fire_arrow", "ice_arrow":
			if s.target != null and s.target.alive:
				var e := s.target
				_damage(e, s.dmg, s.dtype, dir, {"fire_arrow": "fire", "ice_arrow": "frost"}.get(s.kind, ""))
				_apply_status(e, s.fx)
				_ev({"t": "hit", "n": s.kind, "p": s.pos, "m": e.def.get("mat", "flesh"), "a": s.angle})
				match s.kind:
					"bolt": _ev({"t": "sfx", "n": "zap_hit", "p": s.pos})
					"fire_arrow": _ev({"t": "sfx", "n": "fire_hit", "p": s.pos})
					"ice_arrow": _ev({"t": "sfx", "n": "ice_hit", "p": s.pos})
					_: _ev({"t": "sfx", "n": "arrow_armor" if e.def.get("mat", "") == "armor" else "arrow_hit", "p": s.pos})
			elif s.kind != "bolt":
				_ev({"t": "fx", "n": "stuck", "p": s.to, "a": s.angle})
		"stone", "firepot", "boulder", "flask":
			_ev({"t": "hit", "n": s.kind, "p": s.to, "m": "ground"})
			_ev({"t": "sfx", "n": {"stone": "explosion", "firepot": "naphtha_hit", "boulder": "crusher_hit", "flask": "poison_hit"}[s.kind], "p": s.to})
			for e in enemies:
				if e.alive and not e.flying and e.pos.distance_to(s.to) <= s.splash:
					var falloff := 1.0
					_damage(e, s.dmg * falloff, s.dtype, (e.pos - s.to).normalized(),
							{"firepot": "fire", "flask": "poison"}.get(s.kind, ""))
					_apply_status(e, s.fx)
			if s.fx.has("zone"):
				var z := Zone.new()
				z.pos = s.to
				z.dps = float(s.fx["zone"][0])
				z.t = float(s.fx["zone"][1])
				z.max_t = z.t
				z.r = float(s.fx["zone"][2])
				zones.append(z)
		"rain", "fire_rain":
			var fire := s.kind == "fire_rain"
			var tint := "fire" if fire else ""
			var hit := false
			if s.target != null and s.target.alive:
				var e := s.target
				_damage(e, s.dmg, "phys", dir, tint)
				_apply_status(e, s.fx)
				_ev({"t": "hit", "n": "fire_arrow" if fire else "arrow", "p": s.pos, "m": e.def.get("mat", "flesh"), "a": s.angle})
				hit = true
			# a little collateral for anything standing right where it lands
			for e in enemies:
				if e.alive and e != s.target and _aim_pos(e).distance_to(s.to) <= s.splash * 0.6:
					_damage(e, s.dmg * 0.5, "phys", dir, tint)
					_apply_status(e, s.fx)
					hit = true
			if not hit:
				_ev({"t": "fx", "n": "stuck", "p": s.to, "a": s.angle})
			if fire:
				_ev({"t": "sfx", "n": "fire_hit", "p": s.to})


func _damage(e: Enemy, amount: float, dtype: String, dir := Vector2.ZERO, tint := "") -> void:
	if not e.alive:
		return
	var red: float = e.def["armor"] if dtype == "phys" else e.def["mres"]
	red = maxf(0.0, red - e.shred)
	var dealt := amount * (1.0 - red)
	e.hp -= dealt
	# floating number: the damage that actually landed, coloured by its source
	_ev({"t": "dmg", "p": e.pos, "a": maxi(1, int(round(dealt))), "c": tint if tint != "" else dtype,
			"id": e.id, "fly": e.flying, "big": dealt >= 40.0 or dealt >= e.max_hp * 0.25})
	e.hit_flash = 0.12
	e.hit_dir = dir
	if e.hp <= 0.0:
		_kill(e, true)


func _kill(e: Enemy, reward: bool) -> void:
	if not e.alive:
		return
	e.alive = false
	if e.blocker != null:
		e.blocker.target = null
		e.blocker = null
	if reward:
		var g := int(e.def["gold"])
		gold += g
		kills += 1
		_ev({"t": "gold", "a": g, "p": e.pos})
	var cause := "burn" if e.burn_t > 0.0 else ("frost" if e.slow_t > 0.0 else ("poison" if e.poison_t > 0.0 else ""))
	_ev({"t": "die", "k": e.kind, "p": e.pos, "f": e.facing, "d": e.hit_dir, "c": cause, "m": e.def.get("mat", "flesh"), "fly": e.flying})
	var snd := "die"
	if e.boss:
		snd = "boss_die"
	elif e.kind == "wolf":
		snd = "wolf_die"
	elif e.flying:
		snd = "crow_die"
	elif e.kind == "ogre":
		snd = "ogre_die"
	_ev({"t": "sfx", "n": snd, "p": e.pos})


func _cleanup() -> void:
	for i in range(enemies.size() - 1, -1, -1):
		if not enemies[i].alive:
			enemies.remove_at(i)
	for i in range(shots.size() - 1, -1, -1):
		if shots[i].dur < 0.0:
			shots.remove_at(i)
	for i in range(zones.size() - 1, -1, -1):
		if zones[i].t <= 0.0:
			zones.remove_at(i)
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if u.kind == "militia" and not u.alive:
			units.remove_at(i)
	for u in units:
		if u.target != null and not u.target.alive:
			u.target = null


# ---------------------------------------------------------------- helpers

func _make_hero() -> void:
	var h: Dictionary = defs["hero"]
	hero = Unit.new()
	hero.id = _nid()
	hero.kind = "hero"
	hero.pos = hero_start
	hero.home = hero_start
	var k := 1.2 if has_mod("fort_hero") else 1.0
	hero.max_hp = float(h["hp"]) * k
	hero.hp = hero.max_hp
	hero.dmg = Vector2i(roundi(h["dmg"][0] * k), roundi(h["dmg"][1] * k))
	hero.rate = float(h["rate"])
	hero.armor = float(h["armor"])
	hero.speed = float(h["speed"])
	hero.regen = float(h["regen"])
	hero.engage = float(h["engage"])
	units.append(hero)


func _sync_soldiers(t: Tower, keep_hp_ratio := false) -> void:
	var hp_mul := 1.25 if has_mod("barracks_hp") else 1.0
	var dmg_mul := 1.2 if has_mod("barracks_dmg") else 1.0
	while t.units.size() < tower_count(t):
		var u := Unit.new()
		u.id = _nid()
		u.kind = "soldier"
		u.tower = t
		u.slot = t.units.size()
		u.pos = t.pos + Vector2(0, 18)
		u.home = _slot_pos(t.rally, u.slot)
		u.moving_order = true
		u.anim = float(u.slot)
		t.units.append(u)
		units.append(u)
	for u in t.units:
		var ratio := u.hp / u.max_hp if keep_hp_ratio and u.max_hp > 0.0 else 1.0
		u.max_hp = float(tval(t, "soldier_hp")) * hp_mul
		u.hp = u.max_hp * maxf(ratio, 0.5) if u.alive else u.max_hp
		var sd: Array = tval(t, "soldier_dmg")
		u.dmg = Vector2i(roundi(sd[0] * dmg_mul), roundi(sd[1] * dmg_mul))
		u.armor = float(tval(t, "soldier_armor"))
		u.rate = float(tval(t, "soldier_rate"))
		u.speed = 70.0
		u.engage = 58.0


func _slot_pos(c: Vector2, slot: int) -> Vector2:
	var offs := [Vector2(0, -12), Vector2(-15, 8), Vector2(15, 8), Vector2(-26, -6), Vector2(26, -6)]
	return c + offs[slot % offs.size()]


func _ev(e: Dictionary) -> void:
	events.append(e)


func _nid() -> int:
	_next_id += 1
	return _next_id
