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
	var burn_src: Tower = null
	var poison_src: Tower = null
	var bleed_src: Tower = null
	var dot_acc := 0.0      # damage-over-time not yet shown as a number
	var dot_tick := 0.0
	var dot_kind := ""
	var frozen_t := 0.0     # Buz Nefesi: frozen solid, towers keep shooting
	# special abilities
	var under := false      # burrowed: cannot be targeted or blocked
	var last_hit := -99.0   # battle time of the last damage taken (troll regeneration)
	var haste_t := 0.0
	var haste_k := 1.0
	var ab_cd := 0.0        # summon / throw / blink / war cry
	var raise_cd := 0.0
	var ranged_cd := 0.0
	var enraged := false
	var spawn_t := 0.0      # >0 while rising from the ground (raised skeletons)

	func speed_mul() -> float:
		if stun_t > 0.0 or spawn_t > 0.0:
			return 0.0
		var k := 1.0 - slow_k if slow_t > 0.0 else 1.0
		if haste_t > 0.0:
			k *= haste_k
		if enraged:
			k *= float(def["enrage"][1])
		if under:
			k *= 1.5
		return k


class Unit:
	var id := 0
	var kind := ""        # soldier | militia | merc | hero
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
	var engage := 55.0      # base melee reach from home; see melee_reach()
	var linger_e: Enemy = null   # enemy waiting just outside reach (2-second rule)
	var linger_t := 0.0
	var switch_cd := 0.0    # time until this unit may switch targets again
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
	var buff_t := 0.0       # war cry: damage bonus
	var buff_k := 0.0
	var shield := 0.0       # hero bulwark: damage absorbed before hp
	var shield_t := 0.0
	var skin := ""          # sprite base name (heroes)
	var mode := ""          # hermit: "" | heal | walk | sacrifice | home
	var pulses := 0         # hermit: heals left
	var aim := Vector2.RIGHT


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
	# specialisation skills (bought with gold once evolved)
	var skills := {}         # skill id -> rank 1..3
	var bd: Dictionary = {}  # effective branch stats with skill ranks applied
	var spec_cd := {}        # skill id -> seconds to the next special
	var stun_t := 0.0        # silenced by the siege giant's boulder
	var stats := {}          # battle record: see Battle.stat()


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
	var unit: Unit = null       # enemy shots at soldiers
	var tower: Tower = null     # the giant's boulder
	var hero := false           # fired by the hero: hits give experience
	var src: Tower = null       # the tower that fired it (battle record)


class Zone:
	var pos := Vector2.ZERO
	var r := 40.0
	var dps := 10.0
	var t := 3.0
	var max_t := 3.0
	var kind := "fire"
	var src: Tower = null
	var spell := ""        # a gold spell's burning ground (battle record)


var defs: Dictionary
var level: Dictionary
var paths: Array[PathLine] = []
var exit_dist: Array[float] = []
var spots: Array[Vector2] = []
var spot_tower: Array = []      # Tower or null per spot
var gate_spot0 := -1             # spots from here on are the two gatehouse towers (wall archers only)

## Gatehouse towers, painted on the map at the gate (tools/make_maps.py draw_gate).
const GATE_TOWERS := [Vector2(-7, -56), Vector2(-7, 44)]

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
## Gold spells: bought with gold during the battle. Every cast raises the price
## of all of them by 20% (compounding); a new battle starts at the base price.
## A cast puts that spell on a 60 s cooldown and the others on a 10 s lock; a
## rewarded ad cuts both by 80% for the rest of the battle.
var gold_casts := 0
var gold_spent := 0
var gs_cd := {}                  # spell id -> seconds until it can be cast again
var gs_cd_max := {}              # spell id -> the full wait it started from (for the dial)
var gs_fast := false             # rewarded ad watched: cooldowns -80% this battle
var horn_t := 0.0                # war horn: towers shoot faster and harder
var _gs_pending: Array = []      # [delay, spell id, position]  (falling fireballs)
var spell_stats := {}            # spell id -> battle record
var _spell := ""                 # the gold spell dealing damage right now
var second_chance_used := false
var coop := false                # co-op battle: lives belong to the room
var wave_hold := false           # co-op: the room starts every wave, for all maps at once
var wave_asked := 0              # the wave this map last asked the room for
var prep_auto := 0.0             # co-op: seconds before the first wave asks itself
var hermit_t := -1.0             # seconds to the next chance of a hermit stepping out
var hermits_out := 0             # hermits that came out this battle
var hermit_stats := {"healed": 0.0, "saved": 0.0, "count": 0}
var kills := 0
var mods := {}                   # permanent upgrades owned
var opts := {}                   # difficulty, heroic, hero_xp
var difficulty := "normal"
var heroic := false
var hp_mul := 1.0
var hero_level := 1
var hero_xp := 0                 # total (persistent) hero experience
var xp_gained := 0               # earned in this battle
var hero_id := "alp"
var hd: Dictionary = {}          # the chosen hero's definition
## Gated battles (the real game) follow the level's unlocks; tests may skip them.
var gated := false
var allow := {}
## Starred commander (subscription): skills need half the power, half the respawn time.
const STAR_POWER := 0.5
const STAR_RESPAWN := 0.5
var hero_star := false
var skill_pw := {}               # hero skill id -> power gathered toward its cost
var _hero_dmg := false           # damage being dealt right now comes from the hero
var _src: Tower = null           # the tower whose attack is resolving right now
var hero_stats := {}             # the commander's battle record

## Health and damage are shown ten times larger than the simulation counts
## them (an archer hits for 40-60, a bandit has 340 health): bigger, punchier
## numbers; every ratio stays the same.
const SHOW := 10.0
const CRIT_CHANCE := 0.10        # every tower, soldier and the commander
const CRIT_MUL := 2.0
var heal_cd := 0.0               # healer hero: next heal
var seen := {}                   # enemy kinds spawned in this battle

var rng := RandomNumberGenerator.new()
var _next_id := 1
var _busy := false               # iterating the entity lists: new enemies wait in _born
var _born: Array[Enemy] = []


## Progressive unlocks: what level n allows. Each tower kind has its own
## highest level ("caps": kind -> 1..3), raised level by level; plus
## evolutions, specialization skills and spells. Rules in defs.rules.unlocks.
static func unlocks_for(p_defs: Dictionary, n: int) -> Dictionary:
	var out := {"towers": [], "caps": {}, "evolve": false, "skills": false, "spells": [], "gold": [], "level": n}
	for u in p_defs["rules"].get("unlocks", []):
		if int(u["level"]) > n:
			continue
		var caps: Dictionary = u.get("caps", {})
		for k in caps:
			if not (out["towers"] as Array).has(k):
				out["towers"].append(k)
			out["caps"][k] = int(caps[k])
		for k in u.get("spells", []):
			out["spells"].append(k)
		for k in u.get("gold", []):
			out["gold"].append(k)
		for k in ["evolve", "skills"]:
			if u.has(k):
				out[k] = u[k]
	return out


## The first level that brings an unlock: "tower:mage", "cap:archer:3",
## "evolve", "skills" or "spell:rain".
static func unlock_level(p_defs: Dictionary, what: String) -> int:
	for u in p_defs["rules"].get("unlocks", []):
		var hit := false
		var caps: Dictionary = u.get("caps", {})
		if what.begins_with("tower:"):
			hit = caps.has(what.substr(6))
		elif what.begins_with("cap:"):
			var parts := what.split(":")
			hit = int(caps.get(parts[1], 0)) >= int(parts[2])
		elif what.begins_with("spell:"):
			hit = (u.get("spells", []) as Array).has(what.substr(6))
		elif what.begins_with("gold:"):
			hit = (u.get("gold", []) as Array).has(what.substr(5))
		else:
			hit = bool(u.get(what, false))
		if hit:
			return int(u["level"])
	return 1


## Star upgrade (line, tier index i): the level the campaign must reach first.
## A tower or spell line opens with that tower/spell; tiers 2 and 3 open later.
static func upgrade_need(p_defs: Dictionary, line: String, i: int) -> int:
	var need := int((p_defs["rules"].get("upgrade_tier_levels", [1, 1, 1]) as Array)[i])
	if p_defs["towers"].has(line):
		need = maxi(need, unlock_level(p_defs, "tower:" + line))
	elif p_defs["abilities"].has(line):
		need = maxi(need, unlock_level(p_defs, "spell:" + line))
	return need


func _init(p_defs: Dictionary, p_level: Dictionary, p_mods := {}, seed_value := 1, p_opts := {}) -> void:
	defs = p_defs
	mods = p_mods
	opts = p_opts
	gated = bool(opts.get("gated", false))
	allow = unlocks_for(defs, int(p_level.get("id", 1)))
	rng.seed = seed_value
	difficulty = String(opts.get("difficulty", "normal"))
	heroic = bool(opts.get("heroic", false))
	hp_mul = float(defs["rules"]["difficulty"].get(difficulty, {"hp": 1.0})["hp"])
	level = p_level
	hp_mul *= float(level.get("hp", 1.0))   # per-level tuning
	if heroic:
		# Heroic challenge: the level's hardest waves, a single life, a richer war chest.
		var hr: Dictionary = defs["rules"]["heroic"]
		level = p_level.duplicate()
		var all: Array = p_level["waves"]
		level["waves"] = all.slice(maxi(0, all.size() - int(hr["waves"])))
		level["lives"] = int(hr["lives"])
		level["start_gold"] = int(round(float(p_level["start_gold"]) * float(hr["gold_mul"]) / 10.0)) * 10
		hp_mul *= float(hr["hp"])
	hero_id = String(opts.get("hero", "alp"))
	hero_star = bool(opts.get("hero_star", false))
	if not defs["heroes"].has(hero_id):
		hero_id = "alp"
	hd = defs["heroes"][hero_id]
	hero_xp = int(opts.get("hero_xp", 0))
	hero_level = level_for_xp(hero_xp)
	for ctrl in level["paths"]:
		var pl := PathLine.from_control(ctrl)
		paths.append(pl)
		var gp: Array = level.get("gate", [])
		exit_dist.append(pl.nearest(Vector2(gp[0], gp[1])).x if gp.size() == 2 else pl.length - 170.0)
	for s in level["spots"]:
		spots.append(Vector2(s[0], s[1]))
		spot_tower.append(null)
	if level.has("gate"):
		gate_spot0 = spots.size()
		for o in GATE_TOWERS:
			spots.append(Vector2(level["gate"][0], level["gate"][1]) + o)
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
	for id in hd["skills"]:
		skill_pw[id] = 0.0


func total_waves() -> int:
	return (level["waves"] as Array).size()


func gate_pos(path_i := 0) -> Vector2:
	return paths[path_i].point_at(exit_dist[path_i])


func entry_pos(path_i := 0) -> Vector2:
	return paths[path_i].point_at(160.0)


# ---------------------------------------------------------------- commands

func tower_cost(kind: String, lvl: int) -> int:
	return int(defs["towers"][kind]["cost"][lvl])


func tower_allowed(kind: String) -> bool:
	return not gated or (allow["towers"] as Array).has(kind)


## Highest level index this battle allows for a tower kind (0 = I, 2 = III).
func level_cap(kind: String) -> int:
	return 2 if not gated else clampi(int((allow["caps"] as Dictionary).get(kind, 1)) - 1, 0, 2)


func evolve_allowed() -> bool:
	return not gated or bool(allow["evolve"])


func skills_allowed() -> bool:
	return not gated or bool(allow["skills"])


func spell_allowed(id: String) -> bool:
	return not gated or (allow["spells"] as Array).has(id)


func can_build(spot_i: int, kind: String) -> bool:
	return state <= State.RUNNING and spot_tower[spot_i] == null and gold >= tower_cost(kind, 0) and tower_allowed(kind) \
			and is_gate_spot(spot_i) == (kind == "wall")


## The two gatehouse towers take wall archers only; every other spot any tower but those.
func is_gate_spot(spot_i: int) -> bool:
	return gate_spot0 >= 0 and spot_i >= gate_spot0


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
	return t.level < level_cap(t.kind) and t.level < 2 and gold >= upgrade_cost(t) and state <= State.RUNNING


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
	var up: String = {"archer": "archer_range", "mage": "mage_range", "catapult": "catapult_range", "wall": "wall_watch"}.get(t.kind, "")
	if up != "" and has_mod(up):
		r *= {"catapult": 1.1, "wall": 1.15}.get(t.kind, 1.12)
	return r


## A tower stat: the branch value once evolved, else the per-level array entry.
func tval(t: Tower, key: String) -> Variant:
	var td: Dictionary = defs["towers"][t.kind]
	if t.level >= 3 and t.bd.has(key):
		return t.bd[key]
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
	elif t.kind == "wall" and has_mod("wall_watch"):
		r /= 1.15
	if horn_t > 0.0:
		r /= float(gs_def("horn")["rate"])
	return r


func horn_dmg() -> float:
	return float(gs_def("horn")["dmg"]) if horn_t > 0.0 else 1.0


func tower_dmg_mul(t: Tower) -> float:
	match t.kind:
		"archer": return (1.15 if has_mod("archer_dmg") else 1.0) * horn_dmg()
		"mage": return (1.15 if has_mod("mage_dmg") else 1.0) * horn_dmg()
		"catapult": return (1.15 if has_mod("catapult_dmg") else 1.0) * horn_dmg()
		"wall": return wall_power() * horn_dmg()
	return 1.0


## Wall archers start at a third of an archer tower's strength; each of the
## two drill upgrades adds another third (bought in any order).
func wall_power() -> float:
	return (1.0 + (1.0 if has_mod("wall_drill") else 0.0) + (1.0 if has_mod("wall_veteran") else 0.0)) / 3.0


## Archers on the roof / soldiers / stones per volley for this tower level.
func tower_count(t: Tower) -> int:
	match t.kind:
		"archer", "wall": return int(tval(t, "archers"))
		"barracks": return int(tval(t, "soldiers"))
		"catapult": return int(tval(t, "shots"))
	return 1


func ability_cd(id: String) -> float:
	var k := 0.8 if has_mod("fort_cd") else 1.0
	if id == "rain" and has_mod("rain_cd"):
		k *= float(defs["abilities"]["rain"]["cd_up"])
	return float(defs["abilities"][id]["cooldown"]) * k


## The evolved tower's stats with its bought skill ranks applied.
func branch_def(t: Tower) -> Dictionary:
	return t.bd if t.level >= 3 else {}


func skill_defs(t: Tower) -> Array:
	if t.level < 3:
		return []
	return defs["towers"][t.kind]["branches"][t.branch].get("skills", [])


func skill_rank(t: Tower, id: String) -> int:
	return int(t.skills.get(id, 0))


## Gold for the next rank of skill i, or -1 when maxed.
func skill_cost(t: Tower, i: int) -> int:
	var sd: Dictionary = skill_defs(t)[i]
	var r := skill_rank(t, sd["id"])
	var costs: Array = sd["cost"]
	return -1 if r >= costs.size() else int(costs[r])


func can_buy_skill(t: Tower, i: int) -> bool:
	if t.level < 3 or i >= skill_defs(t).size() or state > State.RUNNING or not skills_allowed():
		return false
	var c := skill_cost(t, i)
	return c > 0 and gold >= c


func buy_skill(t: Tower, i: int) -> bool:
	if not can_buy_skill(t, i):
		return false
	var sd: Dictionary = skill_defs(t)[i]
	var c := skill_cost(t, i)
	gold -= c
	t.spent += c
	t.skills[sd["id"]] = skill_rank(t, sd["id"]) + 1
	_rebuild_branch(t)
	if sd.has("special") and not t.spec_cd.has(sd["id"]):
		t.spec_cd[sd["id"]] = 2.0
	if t.kind == "barracks":
		_sync_soldiers(t, true)
	_ev({"t": "built", "id": t.id, "p": t.pos, "evolve": "skill"})
	_ev({"t": "sfx", "n": "upgrade", "p": t.pos})
	return true


## Deep-copies the branch definition and applies every owned skill rank's ops:
## ["mul"|"add"|"set", key, index (-1 = whole value / every element), [per rank]].
func _rebuild_branch(t: Tower) -> void:
	var base: Dictionary = defs["towers"][t.kind]["branches"][t.branch]
	var out: Dictionary = base.duplicate(true)
	out.erase("skills")
	for sd in base.get("skills", []):
		var r := skill_rank(t, sd["id"])
		if r <= 0:
			continue
		for op in sd.get("ops", []):
			var key: String = op[1]
			var idx := int(op[2])
			var val := float(op[3][r - 1])
			if op[0] == "set":
				out[key] = val
				continue
			var v: Variant = out.get(key, 0.0)
			if v is Array:
				var arr: Array = (v as Array).duplicate()
				for k in arr.size():
					if idx < 0 or idx == k:
						arr[k] = float(arr[k]) * val if op[0] == "mul" else float(arr[k]) + val
				out[key] = arr
			else:
				out[key] = float(v) * val if op[0] == "mul" else float(v) + val
	if out.has("slow"):
		out["slow"][0] = minf(float(out["slow"][0]), 0.75)
	t.bd = out


## Rank-scaled parameter of a special skill.
func _sp(sp: Dictionary, key: String, r: int) -> float:
	var v: Variant = sp[key]
	return float(v[r - 1]) if v is Array else float(v)


func evolve_cost(kind: String, branch: String) -> int:
	return int(defs["towers"][kind]["branches"][branch]["cost"])


func can_evolve(t: Tower, branch: String) -> bool:
	return t.level == 2 and defs["towers"][t.kind].has("branches") and gold >= evolve_cost(t.kind, branch) \
			and state <= State.RUNNING and evolve_allowed()


func evolve(t: Tower, branch: String) -> bool:
	if not can_evolve(t, branch):
		return false
	var c := evolve_cost(t.kind, branch)
	gold -= c
	t.spent += c
	t.level = 3
	t.branch = branch
	_rebuild_branch(t)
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
	return rain_cd <= 0.0 and state == State.RUNNING and spell_allowed("rain")


## Arrow rain: every arrow picks a living enemy in the circle (spread over the
## crowd, birds included) and lands where that enemy will be; spare arrows
## fall around the centre. Boosted (rewarded ad): flaming arrows that burn.
func cast_rain(p: Vector2) -> bool:
	if not can_rain():
		return false
	var ab: Dictionary = defs["abilities"]["rain"]
	rain_cd = ability_cd("rain")
	var fire := _use_boost()
	var n := int(ab["arrows"]) + (int(ab["arrows_up"]) if has_mod("rain_more") else 0)
	var rad := float(ab["radius"]) * (float(ab["radius_up"]) if has_mod("rain_heavy") else 1.0)
	var dmul := float(ab["dmg_up"]) if has_mod("rain_heavy") else 1.0
	var inside: Array[Enemy] = []
	for e in enemies:
		if _hittable(e) and _aim_pos(e).distance_to(p) <= rad + 12.0:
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
		s.src = _src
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
		s.dmg = rng.randf_range(ab["dmg"][0], ab["dmg"][1]) * dmul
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
	return reinforce_cd <= 0.0 and state == State.RUNNING and spell_allowed("reinforce")


func cast_reinforce(p: Vector2) -> bool:
	if not can_reinforce():
		return false
	var ab: Dictionary = defs["abilities"]["reinforce"]
	reinforce_cd = ability_cd("reinforce")
	var base_n := int(ab["count_up"]) if has_mod("reinf_three") else int(ab["count"])
	var count := maxi(int(ab["boost_count"]), base_n + 2) if _use_boost() else base_n
	var hp_k := float(ab["hp_up"]) if has_mod("reinf_mail") else 1.0
	var dmg_k := float(ab["dmg_up"]) if has_mod("reinf_spear") else 1.0
	var offs := [Vector2(-14, 0), Vector2(14, 0), Vector2(-28, 12), Vector2(28, 12), Vector2(0, -12)]
	for i in count:
		var u := Unit.new()
		u.id = _nid()
		u.kind = "militia"
		u.slot = i
		u.home = p + offs[i % offs.size()]
		u.pos = u.home + Vector2(0, 30)
		u.max_hp = float(ab["hp"]) * hp_k
		u.hp = u.max_hp
		u.dmg = Vector2i(roundi(ab["dmg"][0] * dmg_k), roundi(ab["dmg"][1] * dmg_k))
		u.armor = float(ab["armor"]) + (float(ab["armor_up"]) if has_mod("reinf_mail") else 0.0)
		u.life_t = float(ab["life"]) + (float(ab["life_up"]) if has_mod("reinf_spear") else 0.0)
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


# ---------------------------------------------------------------- gold spells

func gs_def(id: String) -> Dictionary:
	return defs["gold_spells"]["list"][id]


func gold_spell_ids() -> Array:
	return defs["gold_spells"]["order"]


func gold_spell_allowed(id: String) -> bool:
	return not gated or (allow["gold"] as Array).has(id)


func gold_spell_base() -> int:
	return int(defs["gold_spells"]["base"])


## Current price, the same for every gold spell: +20% per cast this battle.
func gold_spell_price() -> int:
	var raw := float(gold_spell_base()) * pow(1.0 + float(defs["gold_spells"]["price_up"]), gold_casts)
	return int(round(raw / 5.0)) * 5


func can_gold_spell(id: String) -> bool:
	return state == State.RUNNING and gold_spell_allowed(id) and float(gs_cd.get(id, 0.0)) <= 0.0 \
			and gold >= gold_spell_price() and not (id == "horn" and horn_t > 0.0)


func cast_gold_spell(id: String, p: Vector2) -> bool:
	if not pay_gold_spell(id):
		return false
	apply_gold_spell(id, p)
	return true


## Pays for a gold spell and starts the waits (co-op: the spell may land on
## another player's map, see apply_gold_spell there).
func pay_gold_spell(id: String) -> bool:
	if not can_gold_spell(id):
		return false
	var price := gold_spell_price()
	gold -= price
	gold_casts += 1
	gold_spent += price
	var cut := 1.0 - float(defs["gold_spells"]["ad_cut"]) if gs_fast else 1.0
	for k in gold_spell_ids():
		var w := float(defs["gold_spells"]["cooldown" if k == id else "lock"]) * cut
		if w > float(gs_cd.get(k, 0.0)):
			gs_cd[k] = w
			gs_cd_max[k] = w
	_spell = id
	_stat("casts", 1.0)
	_stat("spent", float(price))
	_spell = ""
	_ev({"t": "gs_cast", "n": id, "price": price})
	return true


## The effect of a gold spell at p (free: whoever cast it has paid).
func apply_gold_spell(id: String, p: Vector2) -> void:
	if not (defs["gold_spells"]["list"] as Dictionary).has(id):
		return
	var gd := gs_def(id)
	_spell = id
	match id:
		"bolt": _cast_bolt(p, gd)
		"meteor":
			_gs_pending.append([float(gd["delay"]), id, p])
			_ev({"t": "gs", "n": "meteor_fall", "p": p, "d": float(gd["delay"])})
			_ev({"t": "sfx", "n": "launch", "p": p})
		"frost": _cast_frost(p, gd)
		"merc": _cast_merc(p, gd)
		"horn":
			horn_t = float(gd["t"])
			_ev({"t": "gs", "n": "horn", "p": hero.pos})
			_ev({"t": "sfx", "n": "horn", "p": hero.pos})
	_spell = ""


## Rewarded ad: every gold-spell wait is 80% shorter for the rest of the battle
## (60 s -> 12 s, the 10 s lock -> 2 s); waits already running shrink too.
## Current wait for "cooldown" (the spell cast) or "lock" (the others).
func gs_wait(which: String) -> float:
	return float(defs["gold_spells"][which]) * ((1.0 - float(defs["gold_spells"]["ad_cut"])) if gs_fast else 1.0)


func can_speed_gold_spells() -> bool:
	return state == State.RUNNING and not gs_fast


func speed_gold_spells() -> bool:
	if not can_speed_gold_spells():
		return false
	gs_fast = true
	var cut := 1.0 - float(defs["gold_spells"]["ad_cut"])
	for k in gs_cd:
		gs_cd[k] = float(gs_cd[k]) * cut
		gs_cd_max[k] = float(gs_cd_max.get(k, 1.0)) * cut
	_ev({"t": "sfx", "n": "evolve", "p": hero.pos})
	return true


func _step_gold_spells(dt: float) -> void:
	for pd in _gs_pending:
		pd[0] -= dt
	for pd in _gs_pending.duplicate():
		if float(pd[0]) <= 0.0:
			_gs_pending.erase(pd)
			_spell = String(pd[1])
			_meteor_land(pd[2], gs_def(pd[1]))
			_spell = ""


## Lightning: the toughest enemy near the point, then it forks to the nearest ones.
func _cast_bolt(p: Vector2, gd: Dictionary) -> void:
	var first: Enemy = null
	for e in enemies:
		if _hittable(e) and _aim_pos(e).distance_to(p) <= float(gd["r"]):
			if first == null or e.hp > first.hp:
				first = e
	var ch: Array = gd["chain"]
	var pts: Array = [p + Vector2(-30, -520)]
	var hit: Array[Enemy] = []
	var cur := first
	var amount := rng.randf_range(gd["dmg"][0], gd["dmg"][1])
	if cur == null:
		pts.append(p)
	for i in int(ch[0]) + 1:
		if cur == null:
			break
		hit.append(cur)
		pts.append(_aim_pos(cur) + Vector2(0, -12))
		_damage(cur, amount, "magic", Vector2.DOWN, "storm")
		_apply_status(cur, {"stun": float(gd["stun"])})
		_ev({"t": "hit", "n": "storm", "p": pts[pts.size() - 1], "m": cur.def.get("mat", "flesh")})
		amount *= float(ch[1])
		var nxt: Enemy = null
		var bdist := float(ch[2])
		for o in enemies:
			if _hittable(o) and not hit.has(o) and o.pos.distance_to(cur.pos) < bdist:
				bdist = o.pos.distance_to(cur.pos)
				nxt = o
		cur = nxt
	_ev({"t": "chain", "pts": pts, "big": true})
	_ev({"t": "gs", "n": "bolt", "p": pts[1] if pts.size() > 1 else p})
	_ev({"t": "sfx", "n": "thunder", "p": p})


func _meteor_land(p: Vector2, gd: Dictionary) -> void:
	var r := float(gd["r"])
	for e in enemies:
		if _hittable(e) and _aim_pos(e).distance_to(p) <= r:
			var near := 1.0 - 0.35 * clampf(_aim_pos(e).distance_to(p) / r, 0.0, 1.0)
			_damage(e, rng.randf_range(gd["dmg"][0], gd["dmg"][1]) * near, "blast", (e.pos - p).normalized(), "fire")
			_apply_status(e, {"burn": gd["burn"]})
	var z := Zone.new()
	z.pos = p
	z.dps = float(gd["zone"][0])
	z.t = float(gd["zone"][1])
	z.max_t = z.t
	z.r = float(gd["zone"][2])
	z.spell = "meteor"
	zones.append(z)
	_ev({"t": "gs", "n": "meteor", "p": p})
	_ev({"t": "sfx", "n": "naphtha_hit", "p": p})
	_ev({"t": "sfx", "n": "explosion", "p": p})


func _cast_frost(p: Vector2, gd: Dictionary) -> void:
	for e in enemies:
		if _hittable(e) and _aim_pos(e).distance_to(p) <= float(gd["r"]):
			_damage(e, rng.randf_range(gd["dmg"][0], gd["dmg"][1]), "magic", Vector2.ZERO, "frost")
			if not e.alive:
				continue
			var dur := float(gd["freeze"]) * (0.35 if e.boss else 1.0)
			e.frozen_t = maxf(e.frozen_t, dur)
			e.stun_t = maxf(e.stun_t, dur)
			e.attacking = 0.0
			_stat_unique("stunned", e.id)
			e.slow_k = float(gd["slow"][0]) * (0.6 if e.boss else 1.0)
			e.slow_t = dur + float(gd["slow"][1])
			_stat_unique("slowed", e.id)
	_ev({"t": "gs", "n": "frost", "p": p, "r": float(gd["r"]), "t2": float(gd["freeze"])})
	_ev({"t": "sfx", "n": "freeze", "p": p})


func _cast_merc(p: Vector2, gd: Dictionary) -> void:
	var offs := [Vector2(-18, 0), Vector2(18, 0), Vector2(0, 14), Vector2(-30, 14), Vector2(30, 14)]
	for i in int(gd["count"]):
		var u := Unit.new()
		u.id = _nid()
		u.kind = "merc"
		u.slot = i
		u.home = p + offs[i % offs.size()]
		u.pos = u.home + Vector2(0, 34)
		u.max_hp = float(gd["hp"])
		u.hp = u.max_hp
		u.dmg = Vector2i(int(gd["dmg"][0]), int(gd["dmg"][1]))
		u.armor = float(gd["armor"])
		u.rate = float(gd["rate"])
		u.life_t = float(gd["life"])
		u.speed = 90.0
		u.engage = 70.0
		units.append(u)
	_ev({"t": "gs", "n": "merc", "p": p})
	_ev({"t": "sfx", "n": "reinforce", "p": p})
	_ev({"t": "fx", "n": "dust", "p": p})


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
	if wave_hold:
		# co-op: ask the room; it starts the wave on every map
		if wave_asked >= wave + 1:
			return false
		wave_asked = wave + 1
		_ev({"t": "want_wave", "n": wave + 1, "early": state != State.PREP})
		return true
	var bonus := early_bonus()
	if bonus > 0:
		gold += bonus
		_ev({"t": "gold", "a": bonus, "p": entry_pos(0)})
		# calling early also brings the spells that much closer
		rain_cd = maxf(0.0, rain_cd - wave_timer)
		reinforce_cd = maxf(0.0, reinforce_cd - wave_timer)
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
	if second_chance_used or heroic:
		return 1
	if lives >= int(sl[0]):
		return 3
	if lives >= int(sl[1]):
		return 2
	return 1


# ---------------------------------------------------------------- hero levels

func level_for_xp(xp: int) -> int:
	var th: Array = defs["rules"]["hero_xp"]
	var lv := 1
	for need in th:
		if xp >= int(need):
			lv += 1
	return lv


## Progress inside the current level, 0..1 (1 at the top level).
func hero_xp_frac() -> float:
	var th: Array = defs["rules"]["hero_xp"]
	if hero_level > th.size():
		return 1.0
	var lo := 0 if hero_level == 1 else int(th[hero_level - 2])
	var hi := int(th[hero_level - 1])
	return clampf(float(hero_xp - lo) / float(hi - lo), 0.0, 1.0)


func hero_skill_rank(id: String) -> int:
	var r := 0
	if not hd["skills"].has(id):
		return 0
	for need in hd["skills"][id]["at"]:
		if hero_level >= int(need):
			r += 1
	return r


var _xp_acc := 0.0


func _give_xp(amount: float) -> void:
	_xp_acc += amount * float(hd.get("xp_mul", 1.0))
	var a := int(_xp_acc)
	if a <= 0:
		return
	_xp_acc -= a
	hero_xp += a
	xp_gained += a
	var nl := level_for_xp(hero_xp)
	if nl > hero_level:
		hero_level = nl
		_apply_hero_stats(true)
		_ev({"t": "level_up", "n": hero_level, "p": hero.pos})
		_ev({"t": "sfx", "n": "level_up", "p": hero.pos})


# ---------------------------------------------------------------- simulation

func step(dt := DT) -> void:
	if state == State.WON or state == State.LOST:
		return
	time += dt
	if wave_hold and state == State.PREP and prep_auto > 0.0:
		prep_auto -= dt
		if prep_auto <= 0.0:
			_next_wave_due()
	rain_cd = maxf(0.0, rain_cd - dt) if state == State.RUNNING else rain_cd
	reinforce_cd = maxf(0.0, reinforce_cd - dt) if state == State.RUNNING else reinforce_cd
	if state == State.RUNNING:
		for k in gs_cd:
			gs_cd[k] = maxf(0.0, float(gs_cd[k]) - dt)
		horn_t = maxf(0.0, horn_t - dt)
		_step_gold_spells(dt)
	if state == State.RUNNING:
		_step_waves(dt)
	_busy = true
	_step_enemies(dt)
	_step_units(dt)
	_step_hermit_spawn(dt)
	_step_towers(dt)
	_step_shots(dt)
	_busy = false
	if not _born.is_empty():
		enemies.append_array(_born)
		_born.clear()
	_cleanup()
	if state == State.RUNNING:
		if lives <= 0 and not coop:   # co-op: the room decides when the shared castle falls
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
			_next_wave_due()


## The next wave is due: alone it simply starts; in co-op the room is asked and
## starts it on every map (the first map to ask wins).
func _next_wave_due() -> void:
	if not wave_hold:
		_start_wave()
		return
	if wave_asked < wave + 1:
		wave_asked = wave + 1
		_ev({"t": "want_wave", "n": wave + 1, "early": false})


## Co-op: the room started wave n. The map that called it early gets the
## early-call bonus; the others just get the wave.
func room_wave(n: int, early_mine: bool) -> bool:
	if n <= wave or state == State.WON or state == State.LOST:
		return false
	if early_mine and state == State.RUNNING and spawners.is_empty():
		var bonus := early_bonus()
		if bonus > 0:
			gold += bonus
			_ev({"t": "gold", "a": bonus, "p": entry_pos(0)})
			rain_cd = maxf(0.0, rain_cd - wave_timer)
			reinforce_cd = maxf(0.0, reinforce_cd - wave_timer)
	while wave < n and wave < total_waves():
		_start_wave()
	wave_asked = maxi(wave_asked, wave)
	return true


func _spawn(kind: String, path_i: int, at_dist := 0.0) -> Enemy:
	var d: Dictionary = defs["enemies"][kind]
	var e := Enemy.new()
	e.id = _nid()
	e.kind = kind
	e.def = d
	e.path = clampi(path_i, 0, paths.size() - 1)
	e.dist = at_dist
	e.flying = d.get("flying", false)
	e.boss = d.get("boss", false)
	e.lane = rng.randf_range(-11.0, 11.0) * (1.8 if e.flying else 1.0)
	if e.boss:
		e.lane = 0.0
	e.max_hp = float(d["hp"]) * hp_mul
	e.hp = e.max_hp
	e.heal_cd = float(d.get("heal_every", 0.0))
	e.anim = rng.randf() * 10.0
	for k in ["summon", "throw", "blink", "warcry"]:
		if d.has(k):
			e.ab_cd = float(d[k]["every"]) * 0.6
	if d.has("raise"):
		e.raise_cd = float(d["raise"]["every"]) * 0.5
	if d.has("ranged"):
		e.ranged_cd = 0.5
	_place_enemy(e)
	if _busy:
		_born.append(e)
	else:
		enemies.append(e)
	if not seen.has(kind):
		seen[kind] = true
		_ev({"t": "new_enemy", "k": kind})
	if e.boss:
		_ev({"t": "sfx", "n": "boss", "p": e.pos})
	return e


## Can towers, spells and soldiers touch it?
func _hittable(e: Enemy) -> bool:
	return e.alive and not e.under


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
		e.haste_t = maxf(0.0, e.haste_t - dt)
		e.spawn_t = maxf(0.0, e.spawn_t - dt)
		_step_status(e, dt)
		if not e.alive:
			continue
		var d := e.def
		_step_abilities(e, d, dt)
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
				var hit := rng.randf_range(d["dmg"][0], d["dmg"][1])
				if e.enraged:
					hit *= float(d["enrage"][2])
				_hit_unit(b, hit, e)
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


## Special enemy behaviour: regeneration, rage, burrowing, raising the dead,
## slings, and the bosses' summon / throw / blink / war cry.
func _step_abilities(e: Enemy, d: Dictionary, dt: float) -> void:
	if d.has("regen") and e.hp < e.max_hp and time - e.last_hit > 2.0 and e.burn_t <= 0.0 and e.poison_t <= 0.0:
		e.hp = minf(e.max_hp, e.hp + e.max_hp * float(d["regen"]) * dt)
	if d.has("enrage") and not e.enraged and e.hp < e.max_hp * float(d["enrage"][0]):
		e.enraged = true
		_ev({"t": "fx", "n": "enrage", "p": e.pos, "id": e.id})
		_ev({"t": "sfx", "n": "roar", "p": e.pos})
	if d.has("burrow"):
		var br: Array = d["burrow"]
		var f := e.dist / exit_dist[e.path]
		var go_under := f >= float(br[0]) and f < float(br[1])
		if go_under != e.under:
			e.under = go_under
			if go_under and e.blocker != null:
				e.blocker.target = null
				e.blocker = null
			_ev({"t": "fx", "n": "burrow", "p": e.pos})
			_ev({"t": "sfx", "n": "burrow", "p": e.pos})
	var busy := e.frozen_t > 0.0 or e.stun_t > 0.0 or e.under or e.spawn_t > 0.0
	if busy:
		return
	if d.has("raise"):
		e.raise_cd -= dt
		if e.raise_cd <= 0.0:
			var rd: Dictionary = d["raise"]
			e.raise_cd = float(rd["every"])
			var live := 0
			for o in enemies:
				if o.alive and o.kind == rd["kind"]:
					live += 1
			var n := mini(int(rd["n"]), int(rd["max"]) - live)
			for i in n:
				var sk := _spawn(rd["kind"], e.path, maxf(0.0, e.dist + rng.randf_range(-30.0, 26.0)))
				sk.spawn_t = 0.9
				_ev({"t": "fx", "n": "raise", "p": sk.pos})
			if n > 0:
				e.attacking = 0.8
				_ev({"t": "sfx", "n": "raise", "p": e.pos})
	if d.has("ranged") and e.blocker == null:
		var rg: Array = d["ranged"]
		e.ranged_cd -= dt
		if e.ranged_cd <= 0.0:
			var best: Unit = null
			var bdist := float(rg[0])
			for u in units:
				if u.alive and u.pos.distance_to(e.pos) < bdist:
					bdist = u.pos.distance_to(e.pos)
					best = u
			if best != null:
				e.ranged_cd = float(rg[3])
				e.attacking = 0.35
				e.facing = 1 if best.pos.x >= e.pos.x else -1
				var s := Shot.new()
				s.src = _src
				s.kind = "sling"
				s.from = e.pos + Vector2(e.facing * 8.0, -26)
				s.pos = s.from
				s.unit = best
				s.to = best.pos + Vector2(0, -14)
				s.dur = maxf(0.25, s.from.distance_to(s.to) / 360.0)
				s.arc = 16.0
				s.dmg = rng.randf_range(rg[1], rg[2])
				shots.append(s)
				_ev({"t": "sfx", "n": "sling", "p": e.pos})
			else:
				e.ranged_cd = 0.3
	if d.has("summon"):
		e.ab_cd -= dt
		if e.ab_cd <= 0.0:
			var sm: Dictionary = d["summon"]
			e.ab_cd = float(sm["every"])
			e.attacking = 0.9
			for i in int(sm["n"]):
				var m := _spawn(sm["kind"], e.path, maxf(0.0, e.dist - 40.0 - i * 18.0))
				_ev({"t": "fx", "n": "dust", "p": m.pos})
			_ev({"t": "sfx", "n": "horn", "p": e.pos})
	if d.has("throw"):
		e.ab_cd -= dt
		if e.ab_cd <= 0.0:
			var th: Dictionary = d["throw"]
			var tgt: Tower = null
			var bd2 := float(th["range"])
			for t in towers:
				if t.stun_t <= 0.0 and t.pos.distance_to(e.pos) < bd2:
					bd2 = t.pos.distance_to(e.pos)
					tgt = t
			if tgt == null:
				e.ab_cd = 1.0
			else:
				e.ab_cd = float(th["every"])
				e.attacking = 0.9
				e.facing = 1 if tgt.pos.x >= e.pos.x else -1
				var s := Shot.new()
				s.src = _src
				s.kind = "giant_rock"
				s.from = e.pos + Vector2(e.facing * 14.0, -84)
				s.pos = s.from
				s.to = tgt.pos + Vector2(0, -30)
				s.tower = tgt
				s.dur = 1.0
				s.arc = 120.0
				s.dmg = float(th["stun"])
				shots.append(s)
				_ev({"t": "sfx", "n": "launch", "p": e.pos})
	if d.has("blink"):
		e.ab_cd -= dt
		if e.ab_cd <= 0.0:
			e.ab_cd = float(d["blink"]["every"])
			var nd := minf(e.dist + float(d["blink"]["dist"]), exit_dist[e.path] - 90.0)
			if nd > e.dist + 10.0:
				_ev({"t": "fx", "n": "blink", "p": e.pos})
				if e.blocker != null:
					e.blocker.target = null
					e.blocker = null
				e.dist = nd
				_place_enemy(e)
				_ev({"t": "fx", "n": "blink", "p": e.pos})
				_ev({"t": "sfx", "n": "teleport", "p": e.pos})
	if d.has("warcry"):
		e.ab_cd -= dt
		if e.ab_cd <= 0.0:
			var wc: Dictionary = d["warcry"]
			e.ab_cd = float(wc["every"])
			e.attacking = 0.9
			for o in enemies:
				if o.alive and o.pos.distance_to(e.pos) <= float(wc["r"]):
					o.haste_t = float(wc["t"])
					o.haste_k = float(wc["haste"])
			e.hp = minf(e.max_hp, e.hp + e.max_hp * float(wc["heal"]))
			_ev({"t": "fx", "n": "warcry_e", "p": e.pos, "r": float(wc["r"])})
			_ev({"t": "sfx", "n": "roar", "p": e.pos})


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
		if e.burn_t > 0.0:
			_stat_for(e.burn_src, "burn", e.burn_dps * dt)
		if e.poison_t > 0.0:
			_stat_for(e.poison_src, "poison", e.poison_dps * dt)
		if e.bleed_t > 0.0:
			_stat_for(e.bleed_src, "bleed", e.bleed_dps * dt)
		_dot_number(e, dot * dt, "burn" if e.burn_t > 0.0 else ("poison" if e.poison_t > 0.0 else "bleed"))
		if e.hp <= 0.0:
			_src = e.burn_src if e.burn_t > 0.0 else (e.poison_src if e.poison_t > 0.0 else e.bleed_src)
			_kill(e, true)
			_src = null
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
	var n := int(round(e.dot_acc * SHOW))
	if n > 0:
		_ev({"t": "dmg", "p": e.pos, "a": n, "c": e.dot_kind, "id": e.id, "fly": e.flying, "dot": true})
		e.dot_acc -= n / SHOW
	e.dot_tick = 0.0


## Applies a branch's on-hit status effects (burn, slow, poison, stun, bleed).
func _apply_status(e: Enemy, fx: Dictionary) -> void:
	if not e.alive or fx.is_empty():
		return
	if fx.has("burn"):
		e.burn_dps = maxf(e.burn_dps if e.burn_t > 0.0 else 0.0, float(fx["burn"][0]))
		e.burn_t = float(fx["burn"][1])
		e.burn_src = _src
	if fx.has("slow"):
		e.slow_k = float(fx["slow"][0]) * (0.6 if e.boss else 1.0)
		e.slow_t = float(fx["slow"][1])
		_stat_unique("slowed", e.id)
	if fx.has("poison"):
		e.poison_dps = float(fx["poison"][0])
		e.poison_t = float(fx["poison"][1])
		e.shred = float(fx["poison"][2])
		e.poison_src = _src
	if fx.has("stun") and not e.flying:
		e.stun_t = maxf(e.stun_t, float(fx["stun"]) * (0.35 if e.boss else 1.0))
		_stat_unique("stunned", e.id)
	if fx.has("bleed") and e.def.get("mat", "flesh") != "armor":
		e.bleed_dps = float(fx["bleed"][0])
		e.bleed_t = float(fx["bleed"][1])
		e.bleed_src = _src


func _hit_unit(u: Unit, dmg: float, attacker: Enemy = null) -> void:
	if not u.alive:
		return
	if u.shield > 0.0:
		# hero bulwark: soak the blow, send part of it back
		var soak := minf(u.shield, dmg)
		u.shield -= soak
		dmg -= soak
		if attacker != null:
			_damage(attacker, soak * float(hd["skills"]["bulwark"]["reflect"]) if hd["skills"].has("bulwark") else 0.0, "true",
					(attacker.pos - u.pos).normalized(), "thorns")
		_ev({"t": "fx", "n": "block", "p": u.pos})
		if dmg <= 0.0:
			return
	if attacker != null and u.tower != null and u.tower.level >= 3 and u.tower.bd.has("reflect"):
		_src = u.tower
		_damage(attacker, dmg * float(u.tower.bd["reflect"]), "true", (attacker.pos - u.pos).normalized(), "thorns")
		_src = null
	u.hp -= dmg * (1.0 - u.armor)
	if u == hero:
		hero_power(dmg * 0.5)
		hero_stats["taken"] = float(hero_stats.get("taken", 0.0)) + dmg * (1.0 - u.armor)
	elif u.tower != null:
		_stat_for(u.tower, "taken", dmg * (1.0 - u.armor))
	elif u.kind == "merc":
		_spell = "merc"
		_stat("taken", dmg * (1.0 - u.armor))
		_spell = ""
	if u.hp <= 0.0:
		u.alive = false
		_release_target(u)
		if u.kind == "soldier":
			u.respawn_t = float(defs["towers"]["barracks"]["respawn"]) * (0.65 if has_mod("barracks_respawn") else 1.0)
		elif u.kind == "hero":
			u.respawn_t = hero_respawn()
		_ev({"t": "fx", "n": "fall", "p": u.pos})
		_ev({"t": "sfx", "n": "hermit_die" if u.kind == "hermit" else "unit_die", "p": u.pos})
		if u.kind == "hermit":
			_ev({"t": "hermit", "n": "fell", "p": u.pos})
	else:
		if rng.randf() < 0.5:
			_ev({"t": "sfx", "n": "clash", "p": u.pos})


func _release_target(u: Unit) -> void:
	if u.target != null and u.target.blocker == u:
		u.target.blocker = null
	u.target = null


## Hero skills charge from what the hero does: a share of the damage it deals
## (and heals, or takes while holding the line). Each learned skill has its own
## meter; the first costs 100 power, the second 150.
func hero_power(amount: float) -> void:
	var k := float(defs["rules"].get("hero_power_rate", 0.35))
	for id in skill_pw:
		if hero_skill_rank(id) > 0:
			skill_pw[id] = minf(hero_skill_cost(id), float(skill_pw[id]) + amount * k)


func hero_skill_cost(id: String) -> float:
	return float(hd["skills"][id].get("cost", 100)) * (STAR_POWER if hero_star else 1.0)


## Seconds until a fallen commander stands up again (a starred one: half).
func hero_respawn() -> float:
	return float(hd["respawn"]) * (STAR_RESPAWN if hero_star else 1.0)


## The learned skill closest to being ready: [id, fill 0..1] or ["", 0].
func next_skill() -> Array:
	var best := ""
	var bf := -1.0
	for id in skill_pw:
		if hero_skill_rank(id) <= 0:
			continue
		var f := float(skill_pw[id]) / hero_skill_cost(id)
		if f > bf:
			bf = f
			best = id
	return [best, maxf(bf, 0.0)]


func _hero_hit_xp(e: Enemy, dealt: float) -> void:
	hero_power(dealt)
	_give_xp((dealt + (float(e.def["gold"]) * 3.0 if not e.alive else 0.0)) * float(defs["rules"]["hero_xp_rate"]))


func is_ranged_hero() -> bool:
	return String(hd.get("role", "melee")) != "melee"


## The hero is "in the fight": blocking an enemy, or shooting at one recently.
func _hero_engaged() -> bool:
	return hero.alive and (hero.target != null or hero.attacking > 0.0 or hero.atk_cd > -0.5 and _hero_target() != null)


func _step_hero_skills(dt: float) -> void:
	var h := hero
	if h.shield_t > 0.0:
		h.shield_t -= dt
		if h.shield_t <= 0.0:
			h.shield = 0.0
	if not h.alive:
		return
	var engaged := _hero_engaged()
	for id in hd["skills"]:
		var r := hero_skill_rank(id)
		if r <= 0 or float(skill_pw[id]) < hero_skill_cost(id):
			continue
		var sk: Dictionary = hd["skills"][id]
		_hero_dmg = true
		var used := _use_hero_skill(id, sk, r - 1, engaged)
		_hero_dmg = false
		if used:
			skill_pw[id] = 0.0
			_ev({"t": "hero_skill", "id": id, "name": sk["name"], "p": h.pos})


## Fires one hero skill at rank index ri; false when there is nothing to use it on.
func _use_hero_skill(id: String, sk: Dictionary, ri: int, engaged: bool) -> bool:
	var h := hero
	match id:
		"warcry":
			if not engaged:
				return false
			for u in units:
				if u.alive and u.pos.distance_to(h.pos) <= float(sk["r"]):
					var hb := u.hp
					u.hp = minf(u.max_hp, u.hp + float(sk["heal"][ri]))
					hero_stats["healed"] = float(hero_stats.get("healed", 0.0)) + u.hp - hb
					u.buff_t = float(sk["t"])
					u.buff_k = float(sk["buff"][ri])
			_ev({"t": "fx", "n": "warcry", "p": h.pos, "r": float(sk["r"])})
			_ev({"t": "sfx", "n": "warcry", "p": h.pos})
		"bulwark":
			if not engaged or h.hp >= h.max_hp * 0.6:
				return false
			h.shield = float(sk["absorb"][ri])
			h.shield_t = float(sk["t"])
			_ev({"t": "fx", "n": "bulwark", "p": h.pos})
			_ev({"t": "sfx", "n": "shield_up", "p": h.pos})
		"pierce":
			var best: Enemy = null
			for e in enemies:
				if _hittable(e) and _aim_pos(e).distance_to(h.pos) <= float(hd["range"]) + 30.0:
					if best == null or e.hp > best.hp:
						best = e
			if best == null:
				return false
			var s := _hero_shot(best, "hero_pierce", float(sk["dmg"][ri]), "true")
			s.dur *= 0.6
			h.attacking = 0.35
			_ev({"t": "fx", "n": "pierce", "p": h.pos + Vector2(0, -30)})
			_ev({"t": "sfx", "n": "fire_shot", "p": h.pos})
		"volley":
			var c := _densest_spot(float(hd["range"]) + 60.0, float(sk["r"]))
			if c.x < -9000.0:
				return false
			h.attacking = 0.35
			_hero_volley(c, int(sk["n"][ri]), float(sk["dmg"][ri]), float(sk["r"]))
			_ev({"t": "fx", "n": "volley", "p": c})
		"chain":
			var first := _hero_target()
			if first == null:
				return false
			h.attacking = 0.35
			var pts: Array = [h.pos + Vector2(h.facing * 10.0, -40)]
			var hit: Array[Enemy] = []
			var cur := first
			var amount := float(sk["dmg"][ri])
			for i in int(sk["jumps"][ri]) + 1:
				if cur == null:
					break
				hit.append(cur)
				pts.append(_aim_pos(cur) + Vector2(0, -14))
				var dealt := _damage(cur, amount, "magic", (cur.pos - h.pos).normalized(), "storm")
				_hero_hit_xp(cur, dealt)
				_ev({"t": "hit", "n": "storm", "p": pts[pts.size() - 1], "m": cur.def.get("mat", "flesh")})
				amount *= 0.85
				var nxt: Enemy = null
				var bdist := 130.0
				for o in enemies:
					if _hittable(o) and not hit.has(o) and o.pos.distance_to(cur.pos) < bdist:
						bdist = o.pos.distance_to(cur.pos)
						nxt = o
				cur = nxt
			_ev({"t": "chain", "pts": pts, "big": true})
			_ev({"t": "sfx", "n": "thunder", "p": h.pos})
		"frost":
			var rr := float(sk["r"])
			var any := false
			for e in enemies:
				if _hittable(e) and not e.flying and e.pos.distance_to(h.pos) <= rr:
					any = true
			if not any:
				return false
			h.attacking = 0.35
			for e in enemies:
				if _hittable(e) and not e.flying and e.pos.distance_to(h.pos) <= rr:
					var dealt := _damage(e, float(sk["dmg"][ri]), "magic", (e.pos - h.pos).normalized(), "frost")
					_hero_hit_xp(e, dealt)
					if e.alive:
						e.stun_t = maxf(e.stun_t, float(sk["stun"][ri]) * (0.4 if e.boss else 1.0))
						e.slow_t = maxf(e.slow_t, float(sk["stun"][ri]) + 2.0)
						e.slow_k = maxf(e.slow_k, 0.4)
			_ev({"t": "fx", "n": "icering", "p": h.pos, "r": rr})
			_ev({"t": "sfx", "n": "freeze", "p": h.pos})
		"sanctuary":
			var hurt := false
			for u in units:
				if u.alive and u.hp < u.max_hp * 0.9 and u.pos.distance_to(h.pos) <= float(sk["r"]):
					hurt = true
			if not hurt:
				return false
			h.attacking = 0.35
			for u in units:
				if u.alive and u.pos.distance_to(h.pos) <= float(sk["r"]):
					var before := u.hp
					var hb := u.hp
					u.hp = minf(u.max_hp, u.hp + float(sk["heal"][ri]))
					hero_stats["healed"] = float(hero_stats.get("healed", 0.0)) + u.hp - hb
					u.buff_t = float(sk["t"])
					u.buff_k = float(sk["buff"])
					_give_xp((u.hp - before) * 0.6 * float(defs["rules"]["hero_xp_rate"]))
			_ev({"t": "fx", "n": "sanctuary", "p": h.pos, "r": float(sk["r"])})
			_ev({"t": "sfx", "n": "heal", "p": h.pos})
		"revive":
			var raised := 0
			for u in units:
				if u.kind == "soldier" and not u.alive and u.tower != null and towers.has(u.tower) \
						and u.tower.pos.distance_to(h.pos) <= float(sk["r"]):
					u.alive = true
					u.max_hp = maxf(u.max_hp, 1.0)
					u.hp = u.max_hp * float(sk["hp"][ri])
					u.respawn_t = 0.0
					u.pos = u.tower.rally + Vector2(rng.randf_range(-10, 10), rng.randf_range(-6, 6))
					u.home = u.pos
					raised += 1
					_ev({"t": "fx", "n": "revive", "p": u.pos})
			if raised == 0:
				return false
			h.attacking = 0.35
			_ev({"t": "sfx", "n": "level_up", "p": h.pos})
		_:
			return false
	return true


## Centre of the largest crowd within reach of the hero (x < -9000 when none).
func _densest_spot(reach: float, r: float) -> Vector2:
	var best := Vector2(-9999, -9999)
	var best_n := 0
	for e in enemies:
		if not _hittable(e) or _aim_pos(e).distance_to(hero.pos) > reach:
			continue
		var n := 0
		for o in enemies:
			if _hittable(o) and _aim_pos(o).distance_to(_aim_pos(e)) <= r:
				n += 1
		if n > best_n:
			best_n = n
			best = _aim_pos(e)
	return best


func _hero_volley(c: Vector2, n: int, dmg: float, r: float) -> void:
	var inside: Array[Enemy] = []
	for e in enemies:
		if _hittable(e) and _aim_pos(e).distance_to(c) <= r + 12.0:
			inside.append(e)
	for i in n:
		var s := Shot.new()
		s.src = _src
		s.kind = "rain"
		s.hero = true
		s.delay = float(i) / n * 0.7
		s.dur = 0.4
		if not inside.is_empty():
			var e: Enemy = inside[i % inside.size()]
			s.target = e
			s.to = _predict(e, s.delay + s.dur)
		else:
			var ang := rng.randf() * TAU
			s.to = c + Vector2(cos(ang), sin(ang)) * sqrt(rng.randf()) * r
		s.from = s.to + Vector2(-40, -380)
		s.pos = s.from
		s.dmg = dmg
		s.splash = 14.0
		s.angle = (s.to - s.from).angle()
		shots.append(s)
	_ev({"t": "sfx", "n": "rain", "p": c})


## Ranged heroes: nearest-to-the-gate enemy in range (flyers too).
func _hero_target() -> Enemy:
	if not is_ranged_hero() or not hero.alive:
		return null
	var best: Enemy = null
	var rng_r := float(hd["range"])
	for e in enemies:
		if not _hittable(e) or (e.flying and not hd.get("air", false)):
			continue
		if _aim_pos(e).distance_to(hero.pos + Vector2(0, -20)) > rng_r:
			continue
		if best == null or e.dist / exit_dist[e.path] > best.dist / exit_dist[best.path]:
			best = e
	return best


func _hero_shot(e: Enemy, kind: String, dmg: float, dtype: String) -> Shot:
	var s := Shot.new()
	s.src = _src
	s.kind = kind
	s.hero = true
	s.dtype = dtype
	s.from = hero.pos + Vector2(hero.facing * 10.0, -30)
	s.pos = s.from
	s.target = e
	s.dmg = dmg
	s.to = _aim_pos(e) + Vector2(0, -12)
	s.dur = maxf(0.12, s.from.distance_to(s.to) / 560.0)
	s.arc = 10.0 if kind == "hero_arrow" else 0.0
	s.angle = (s.to - s.from).angle()
	shots.append(s)
	return s


## Ranged hero turn: walk to its post; heal a hurt ally (healer) or shoot.
func _step_ranged_hero(u: Unit, dt: float) -> void:
	if u.moving_order or u.pos.distance_to(u.home) > 3.0:
		_move_unit(u, u.home, dt)
		if u.pos.distance_to(u.home) <= 3.0:
			u.moving_order = false
		return
	u.atk_cd -= dt
	heal_cd -= dt
	if hd.has("heal") and heal_cd <= 0.0:
		var hl: Dictionary = hd["heal"]
		var best: Unit = null
		for o in units:
			if o.alive and o.hp < o.max_hp * float(hl["below"]) and o.pos.distance_to(u.pos) <= float(hl["r"]):
				if best == null or o.hp / o.max_hp < best.hp / best.max_hp:
					best = o
		if best != null:
			heal_cd = float(hl["every"])
			var amt := float(hl["amt"]) + float(hl["grow"]) * (hero_level - 1)
			var before := best.hp
			best.hp = minf(best.max_hp, best.hp + amt)
			hero_stats["healed"] = float(hero_stats.get("healed", 0.0)) + best.hp - before
			_give_xp((best.hp - before) * 0.6 * float(defs["rules"]["hero_xp_rate"]))
			hero_power(best.hp - before)
			u.attacking = 0.3
			u.facing = 1 if best.pos.x >= u.pos.x else -1
			_ev({"t": "heal_beam", "from": u.pos + Vector2(u.facing * 10.0, -40), "to": best.pos + Vector2(0, -18),
					"p": best.pos, "a": int(round((best.hp - before) * SHOW))})
			if rng.randf() < 0.5:
				_ev({"t": "sfx", "n": "heal", "p": best.pos})
			u.atk_cd = maxf(u.atk_cd, 0.4)
			return
	var e := _hero_target()
	if e == null:
		u.idle_t += dt
		if u.idle_t > 1.0:
			u.hp = minf(u.max_hp, u.hp + u.regen * dt)
		return
	u.idle_t = 0.0
	u.facing = 1 if e.pos.x >= u.pos.x else -1
	u.aim = (_aim_pos(e) - u.pos).normalized()
	if u.atk_cd > 0.0:
		return
	u.atk_cd = u.rate
	u.attacking = 0.3
	var amt := rng.randf_range(u.dmg.x, u.dmg.y) * (1.0 + u.buff_k if u.buff_t > 0.0 else 1.0)
	_hero_shot(e, String(hd["proj"]), amt, String(hd["dtype"]))
	_ev({"t": "sfx", "n": {"hero_arrow": "bow", "hero_bolt": "zap", "hero_holy": "heal"}.get(String(hd["proj"]), "bow"), "p": u.pos})


func _step_units(dt: float) -> void:
	_step_hero_skills(dt)
	for u in units:
		u.attacking = maxf(0.0, u.attacking - dt)
		u.buff_t = maxf(0.0, u.buff_t - dt)
		if not u.alive:
			if u.kind == "militia" or u.kind == "merc" or u.kind == "hermit":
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
		if u == hero and is_ranged_hero():
			_step_ranged_hero(u, dt)
			continue
		if u.kind == "hermit":
			_step_hermit(u, dt)
			continue
		_melee_targeting(u, dt)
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
					_unit_strike(u, e, Vector2(-side, 0))
			u.idle_t = 0.0
		else:
			if u.pos.distance_to(u.home) > 3.0:
				_move_unit(u, u.home, dt)
			else:
				u.moving_order = false
				u.idle_t += dt
				if u.regen > 0.0 and u.idle_t > 1.0:
					u.hp = minf(u.max_hp, u.hp + u.regen * dt)


# ---------------------------------------------------------------- hermit healer
# Rarely, a hooded hermit steps out of a roadside farmhouse. He mends a
# wounded commander or soldier a little; if nobody needs him, he runs onto the
# road and throws himself in front of a monster: he deals no damage, but the
# monster stops to cut him down.

func hermit_rule(k: String) -> float:
	return float(defs["rules"]["hermit"][k])


func _step_hermit_spawn(dt: float) -> void:
	var hr: Dictionary = defs["rules"]["hermit"]
	var houses: Array = level.get("houses", [])
	if houses.is_empty() or state != State.RUNNING or hermits_out >= int(hr["max"]) or wave < int(hr["min_wave"]):
		return
	for u in units:
		if u.kind == "hermit" and u.alive:
			return   # one at a time
	if hermit_t < 0.0:
		hermit_t = float(hr["first"])
	hermit_t -= dt
	if hermit_t > 0.0:
		return
	hermit_t = float(hr["every"])
	if rng.randf() >= float(hr["chance"]):
		return
	# step out of the house with something to do nearby
	var best := -1
	for i in houses.size():
		var hp2 := Vector2(houses[i][0], houses[i][1])
		if _hermit_patient(hp2, float(hr["look"])) != null or _hermit_victim(hp2, float(hr["look"])) != null:
			best = i
			break
	if best >= 0:
		spawn_hermit(Vector2(houses[best][0], houses[best][1]))


func spawn_hermit(door: Vector2) -> Unit:
	var hr: Dictionary = defs["rules"]["hermit"]
	var u := Unit.new()
	u.id = _nid()
	u.kind = "hermit"
	u.pos = door + Vector2(0, 14)
	u.home = u.pos
	u.max_hp = float(hr["hp"])
	u.hp = u.max_hp
	u.dmg = Vector2i(0, 0)
	u.speed = float(hr["speed"])
	u.engage = 0.0
	u.pulses = int(hr["pulses"])
	u.respawn_t = 0.0
	u.idle_t = 0.0
	u.life_t = -1.0
	units.append(u)
	hermits_out += 1
	hermit_stats["count"] = int(hermit_stats["count"]) + 1
	_ev({"t": "hermit", "n": "out", "p": u.pos})
	_ev({"t": "sfx", "n": "hermit_out", "p": u.pos})
	return u


## The most wounded commander or fighting man (below the "low" share of health) near p.
func _hermit_patient(p: Vector2, r: float) -> Unit:
	var best: Unit = null
	var best_k := hermit_rule("low")
	for o in units:
		if o.alive and o.kind != "hermit" and o.pos.distance_to(p) <= r:
			var k := o.hp / o.max_hp
			if k < best_k:
				best_k = k
				best = o
	return best


## The nearest monster on foot that nobody holds, near p.
func _hermit_victim(p: Vector2, r: float) -> Enemy:
	var best: Enemy = null
	var bd := r
	for e in enemies:
		if e.alive and e.blocker == null and _blockable(e):
			var d := e.pos.distance_to(p)
			if d < bd:
				bd = d
				best = e
	return best


func _step_hermit(u: Unit, dt: float) -> void:
	u.atk_cd = maxf(0.0, u.atk_cd - dt)
	var look := hermit_rule("look")
	# 1) mend the wounded while he still has strength for it
	if u.pulses > 0 and u.mode != "sacrifice":
		var pat := _hermit_patient(u.pos, look)
		if pat != null:
			u.mode = "heal"
			u.idle_t = 0.0
			var at := pat.pos + Vector2(-26.0 if u.pos.x < pat.pos.x else 26.0, 6)
			if u.pos.distance_to(pat.pos) > hermit_rule("heal_range"):
				u.home = at
				_move_unit(u, at, dt)
			else:
				u.home = u.pos
				u.facing = 1 if pat.pos.x >= u.pos.x else -1
				if u.atk_cd <= 0.0:
					u.atk_cd = hermit_rule("heal_rate")
					u.attacking = 0.45
					u.pulses -= 1
					var before := pat.hp
					pat.hp = minf(pat.max_hp, pat.hp + pat.max_hp * hermit_rule("heal"))
					hermit_stats["healed"] = float(hermit_stats["healed"]) + pat.hp - before
					_ev({"t": "heal_beam", "from": u.pos + Vector2(u.facing * 8.0, -36), "to": pat.pos + Vector2(0, -18),
							"p": pat.pos, "a": int(round((pat.hp - before) * SHOW))})
					_ev({"t": "sfx", "n": "hermit_heal", "p": pat.pos})
			return
	# 2) nobody to mend: throw himself in front of a monster
	if u.target == null or not u.target.alive or (u.target.blocker != null and u.target.blocker != u):
		u.target = _hermit_victim(u.pos, look)
	if u.target != null:
		var e := u.target
		if u.mode != "sacrifice":
			u.mode = "sacrifice"
			_ev({"t": "hermit", "n": "charge", "p": u.pos})
		var spot := e.pos + Vector2((-1.0 if u.pos.x < e.pos.x else 1.0) * 18.0 * float(e.def["size"]), 2)
		if u.pos.distance_to(spot) > 6.0:
			_move_unit(u, spot, dt)
		else:
			u.facing = 1 if e.pos.x >= u.pos.x else -1
			if e.blocker == null:
				e.blocker = u
				hermit_stats["saved"] = float(hermit_stats["saved"]) + 1.0
			u.attacking = 0.3 if fmod(time, 1.2) < 0.3 else 0.0   # raises his staff, no blow lands
		u.idle_t = 0.0
		return
	# 3) nothing to do: back inside after a while
	u.mode = "home"
	u.idle_t += dt
	if u.idle_t > hermit_rule("wander"):
		var door: Vector2 = _hermit_door(u)
		if u.pos.distance_to(door) > 4.0:
			u.home = door
			_move_unit(u, door, dt)
		else:
			u.alive = false
			_ev({"t": "hermit", "n": "in", "p": u.pos})


func _hermit_door(u: Unit) -> Vector2:
	var houses: Array = level.get("houses", [])
	var best := u.pos
	var bd := INF
	for h in houses:
		var hp2 := Vector2(h[0], h[1]) + Vector2(0, 14)
		if hp2.distance_to(u.pos) < bd:
			bd = hp2.distance_to(u.pos)
			best = hp2
	return best


func _unit_strike(u: Unit, e: Enemy, dir: Vector2) -> void:
	var amt := rng.randf_range(u.dmg.x, u.dmg.y) * (1.0 + u.buff_k if u.buff_t > 0.0 else 1.0)
	if u.kind != "hero" and e.def.has("dodge") and rng.randf() < float(e.def["dodge"]):
		_ev({"t": "miss", "p": e.pos, "id": e.id})
		return
	var bd := branch_def(u.tower) if u.tower != null else {}
	_hero_dmg = u.kind == "hero"
	_src = u.tower
	if _hero_dmg:
		_ev({"t": "slash", "p": u.pos, "f": u.facing, "to": _aim_pos(e)})
	_spell = "merc" if u.kind == "merc" else ""
	var dealt := _damage(e, amt, "phys", dir, "melee")
	_spell = ""
	_hero_dmg = false
	if not bd.is_empty():
		_apply_status(e, bd)
		if bd.has("whirl") and rng.randf() < float(bd["whirl"]):
			_ev({"t": "fx", "n": "whirl", "p": u.pos})
			for o in enemies:
				if o != e and _hittable(o) and not o.flying and o.pos.distance_to(u.pos) < 46.0:
					_damage(o, amt, "phys", (o.pos - u.pos).normalized(), "melee")
					_apply_status(o, bd)
	_src = null
	if u.kind == "hero":
		_hero_hit_xp(e, dealt)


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


# ---------------------------------------------------------------- melee rules
# One set of rules for every melee unit (soldiers, militia, mercenaries, the
# melee commander and anything melee added later):
#  1. Reach is 1.5x the unit's base engage distance, measured from its post.
#  2. Beyond that, a zone a third wider: an enemy that stays inside it for
#     2 seconds (stopped in a fight, stunned, slowed...) is attacked as well.
#  3. An enemy slipping past toward the castle unblocked is more urgent than
#     the one in hand: the unit lets go and catches it (no faster than every
#     1.5 s, so it does not dither between two).
const MELEE_REACH_MUL := 1.5
const LINGER_MUL := 4.0 / 3.0
const LINGER_TIME := 2.0
const SWITCH_CD := 1.5


func melee_reach(u: Unit) -> float:
	return u.engage * MELEE_REACH_MUL


func linger_reach(u: Unit) -> float:
	return melee_reach(u) * LINGER_MUL


func _blockable(e: Enemy) -> bool:
	return _hittable(e) and not e.flying and not e.def.get("unblockable", false)


## Road left before the castle: smaller is more urgent.
func _left_to_go(e: Enemy) -> float:
	return exit_dist[e.path] - e.dist


func _melee_targeting(u: Unit, dt: float) -> void:
	u.switch_cd = maxf(0.0, u.switch_cd - dt)
	if u.target != null and (not _hittable(u.target) or u.target.pos.distance_to(u.home) > linger_reach(u) + 30.0):
		_release_target(u)
	if u.moving_order:
		return
	if u.target == null:
		u.target = _find_melee_target(u)
		if u.target == null:
			u.target = _linger_target(u, dt)
		if u.target != null:
			u.linger_e = null
			u.linger_t = 0.0
			u.switch_cd = SWITCH_CD
	elif u.switch_cd <= 0.0:
		# rule 3: someone is getting away toward the castle
		var cur := u.target
		var run: Enemy = null
		for e in enemies:
			if e == cur or e.blocker != null or not _blockable(e):
				continue
			if e.pos.distance_to(u.home) > melee_reach(u):
				continue
			if _left_to_go(e) < _left_to_go(cur) - 15.0 and (run == null or _left_to_go(e) < _left_to_go(run)):
				run = e
		if run != null:
			_release_target(u)
			u.target = run
			u.switch_cd = SWITCH_CD
	if u.target != null and u.target.blocker == null:
		u.target.blocker = u   # whoever fights it holds it


## Rule 2: the nearest enemy loitering just outside reach for 2 seconds.
func _linger_target(u: Unit, dt: float) -> Enemy:
	var near: Enemy = null
	var nd := linger_reach(u)
	for e in enemies:
		if _blockable(e):
			var d := e.pos.distance_to(u.home)
			if d <= nd:
				nd = d
				near = e
	if near == null:
		u.linger_e = null
		u.linger_t = 0.0
		return null
	if near != u.linger_e:
		u.linger_e = near
		u.linger_t = 0.0
	u.linger_t += dt
	return near if u.linger_t >= LINGER_TIME else null


func _find_melee_target(u: Unit) -> Enemy:
	var best: Enemy = null
	var best_score := INF
	for e in enemies:
		if not _blockable(e):
			continue
		var d := e.pos.distance_to(u.home)
		if d > melee_reach(u):
			continue
		# Prefer unblocked enemies, then the one closest to the castle.
		var score := (0.0 if e.blocker == null else 10000.0) + _left_to_go(e)
		if score < best_score:
			best_score = score
			best = e
	return best


func _step_towers(dt: float) -> void:
	for t in towers:
		_src = t
		_step_tower(t, dt)
	_src = null


func _step_tower(t: Tower, dt: float) -> void:
	t.shot_t = maxf(0.0, t.shot_t - dt)
	if t.stun_t > 0.0:
		t.stun_t -= dt
		t.has_target = false
		return
	if t.level >= 3:
		_step_specials(t, dt)
	if t.kind == "barracks":
		return
	var td: Dictionary = defs["towers"][t.kind]
	if t.kind == "archer" or t.kind == "wall":
		_step_archers(t, td, dt)
		return
	t.cd -= dt
	if t.cd > 0.35:
		return
	var e := _find_tower_target(t, tower_range(t), td["air"])
	t.has_target = e != null
	if e == null:
		return
	t.aim = (e.pos - t.pos).normalized()
	if t.cd > 0.0:
		return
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
	s.src = _src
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
			s.src = _src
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
				s.src = _src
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


## Timed skill attacks of evolved towers (volley, ice lock, static field,
## poison cloud, barrage). Each waits, ready, until something is in range.
func _step_specials(t: Tower, dt: float) -> void:
	for sd in skill_defs(t):
		if not sd.has("special"):
			continue
		var id: String = sd["id"]
		var r := skill_rank(t, id)
		if r <= 0:
			continue
		t.spec_cd[id] = float(t.spec_cd.get(id, 0.0)) - dt
		if t.spec_cd[id] > 0.0:
			continue
		var sp: Dictionary = sd["special"]
		var rng_r := tower_range(t)
		var lead := _find_tower_target(t, rng_r, t.kind != "catapult")
		if lead == null:
			t.spec_cd[id] = 0.0
			continue
		t.spec_cd[id] = _sp(sp, "every", r)
		t.shot_t = 0.35
		t.aim = (lead.pos - t.pos).normalized()
		var bd := t.bd
		var dr: Array = tval(t, "dmg") if t.kind != "barracks" else [0, 0]
		match sp["kind"]:
			"volley":
				var n := int(_sp(sp, "n", r))
				var tg := _tower_targets(t, rng_r, true, n)
				for i in n:
					var e: Enemy = tg[i % tg.size()]
					var s := Shot.new()
					s.src = _src
					s.kind = bd.get("proj", "arrow")
					s.dtype = "phys"
					s.fx = bd
					s.from = t.pos + Vector2(((i % 3) - 1) * 13.0, float(tval(t, "muzzle")))
					s.pos = s.from
					s.target = e
					s.delay = i * 0.07
					s.dmg = rng.randf_range(dr[0], dr[1]) * tower_dmg_mul(t)
					s.dur = s.from.distance_to(_aim_pos(e)) / 620.0
					s.arc = 26.0
					shots.append(s)
				_ev({"t": "sfx", "n": "fire_shot", "p": t.pos})
				_ev({"t": "sfx", "n": "bow", "p": t.pos})
			"lock":
				var dur := _sp(sp, "t", r) * (0.35 if lead.boss else 1.0)
				lead.frozen_t = maxf(lead.frozen_t, dur)
				lead.stun_t = maxf(lead.stun_t, dur)
				lead.attacking = 0.0
				_damage(lead, _sp(sp, "dmg", r), "magic", Vector2.ZERO, "frost")
				_ev({"t": "fx", "n": "icelock", "p": _aim_pos(lead), "from": t.pos + Vector2(0, -100)})
				_ev({"t": "sfx", "n": "ice_hit", "p": lead.pos})
			"static":
				for e in enemies:
					if _hittable(e) and e.pos.distance_to(t.pos) <= rng_r:
						_damage(e, _sp(sp, "dmg", r) * tower_dmg_mul(t), "magic", (e.pos - t.pos).normalized(), "storm")
						e.stun_t = maxf(e.stun_t, float(sp["stun"]) * (0.3 if e.boss else 1.0))
						_ev({"t": "hit", "n": "storm", "p": _aim_pos(e) + Vector2(0, -12), "m": e.def.get("mat", "flesh")})
				_ev({"t": "fx", "n": "static", "p": t.pos, "r": rng_r})
				_ev({"t": "sfx", "n": "thunder", "p": t.pos})
			"cloud":
				var z := Zone.new()
				z.pos = _predict(lead, 0.6)
				z.kind = "poison"
				z.dps = _sp(sp, "dps", r)
				z.t = float(sp["t"])
				z.max_t = z.t
				z.r = float(sp["r"])
				zones.append(z)
				_ev({"t": "sfx", "n": "poison_hit", "p": z.pos})
			"barrage":
				var n := int(_sp(sp, "n", r))
				var tg := _tower_targets(t, rng_r, false, n)
				if tg.is_empty():
					tg.append(lead)
				for i in n:
					var e: Enemy = tg[i % tg.size()]
					var s := Shot.new()
					s.src = _src
					s.kind = sp["proj"]
					s.dtype = "blast"
					s.fx = bd
					s.delay = i * 0.16
					s.dur = 1.0
					s.to = _predict(e, s.dur + s.delay) + Vector2(rng.randf_range(-14, 14), rng.randf_range(-8, 8))
					s.from = t.pos + Vector2(rng.randf_range(-6, 6), float(tval(t, "muzzle")))
					s.pos = s.from
					s.arc = 130.0
					s.splash = float(tval(t, "splash"))
					s.dmg = rng.randf_range(dr[0], dr[1]) * tower_dmg_mul(t)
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
		var got := _damage(cur, amount, "magic", (cur.pos - pts[pts.size() - 2]).normalized(), "storm")
		if i > 0:
			_stat("chain", got)
		_ev({"t": "hit", "n": "storm", "p": pts[pts.size() - 1], "m": cur.def.get("mat", "flesh")})
		amount *= float(ch[1])
		var nxt: Enemy = null
		var bdist := float(ch[2])
		for o in enemies:
			if _hittable(o) and not hit.has(o) and o.pos.distance_to(cur.pos) < bdist:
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
		if not _hittable(e) or (e.flying and not air):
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
		if not _hittable(e) or (e.flying and not air) or e.dist < 20.0:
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
		if s.target != null and _hittable(s.target):
			s.to = _aim_pos(s.target) + Vector2(0, -12)
		elif s.unit != null and s.unit.alive:
			s.to = s.unit.pos + Vector2(0, -14)
		var prev := s.pos
		s.pos = s.from.lerp(s.to, k) + Vector2(0, -s.arc * 4.0 * k * (1.0 - k))
		if s.pos.distance_squared_to(prev) > 0.01:
			s.angle = (s.pos - prev).angle()
		if k >= 1.0:
			_hero_dmg = s.hero
			_src = s.src
			_impact(s)
			_hero_dmg = false
			_src = null
			s.dur = -1.0   # mark done
	for z in zones:
		z.t -= dt
		for e in enemies:
			if _hittable(e) and not e.flying and e.pos.distance_to(z.pos) <= z.r:
				e.hp -= z.dps * dt
				e.last_hit = time
				_stat_for(z.src, "zone", z.dps * dt)
				if z.spell != "":
					_spell = z.spell
					_stat("dmg", z.dps * dt)
				_dot_number(e, z.dps * dt, "burn" if z.kind == "fire" else "poison")
				if z.kind == "fire":
					e.burn_t = maxf(e.burn_t, 0.4)
					e.burn_dps = maxf(e.burn_dps, 0.0)
				else:
					e.shred = maxf(e.shred, 0.2)
					e.poison_t = maxf(e.poison_t, 0.4)
				if e.hp <= 0.0:
					_src = z.src
					_kill(e, true)
					_src = null
				_spell = ""


func _impact(s: Shot) -> void:
	var dir := Vector2.from_angle(s.angle)
	match s.kind:
		"sling":
			if s.unit != null and s.unit.alive:
				_hit_unit(s.unit, s.dmg)
				_ev({"t": "hit", "n": "sling", "p": s.pos, "m": "flesh", "a": s.angle})
				_ev({"t": "sfx", "n": "clash", "p": s.pos})
		"giant_rock":
			_ev({"t": "hit", "n": "boulder", "p": s.to, "m": "ground"})
			_ev({"t": "sfx", "n": "crusher_hit", "p": s.to})
			if s.tower != null and towers.has(s.tower):
				s.tower.stun_t = s.dmg
				_ev({"t": "tower_stun", "id": s.tower.id, "p": s.tower.pos, "d": s.dmg})
		"arrow", "bolt", "fire_arrow", "ice_arrow", "hero_arrow", "hero_bolt", "hero_holy", "hero_pierce":
			if s.target != null and _hittable(s.target):
				var e := s.target
				var dealt := _damage(e, s.dmg, s.dtype, dir, {"fire_arrow": "fire", "ice_arrow": "frost",
						"hero_holy": "holy", "hero_pierce": "true"}.get(s.kind, ""))
				if s.hero:
					_hero_hit_xp(e, dealt)
				_apply_status(e, s.fx)
				_ev({"t": "hit", "n": s.kind, "p": s.pos, "m": e.def.get("mat", "flesh"), "a": s.angle})
				match s.kind:
					"bolt", "hero_bolt", "hero_holy": _ev({"t": "sfx", "n": "zap_hit", "p": s.pos})
					"hero_pierce": _ev({"t": "sfx", "n": "crusher_hit", "p": s.pos})
					"fire_arrow": _ev({"t": "sfx", "n": "fire_hit", "p": s.pos})
					"ice_arrow": _ev({"t": "sfx", "n": "ice_hit", "p": s.pos})
					_: _ev({"t": "sfx", "n": "arrow_armor" if e.def.get("mat", "") == "armor" else "arrow_hit", "p": s.pos})
			elif s.kind == "arrow" or s.kind == "hero_arrow" or s.kind == "fire_arrow" or s.kind == "ice_arrow":
				_ev({"t": "fx", "n": "stuck", "p": s.to, "a": s.angle})
		"stone", "firepot", "boulder", "flask":
			_ev({"t": "hit", "n": s.kind, "p": s.to, "m": "ground"})
			_ev({"t": "sfx", "n": {"stone": "explosion", "firepot": "naphtha_hit", "boulder": "crusher_hit", "flask": "poison_hit"}[s.kind], "p": s.to})
			for e in enemies:
				if _hittable(e) and not e.flying and e.pos.distance_to(s.to) <= s.splash:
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
				z.src = _src
				zones.append(z)
		"rain", "fire_rain":
			var fire := s.kind == "fire_rain"
			var tint := "fire" if fire else ""
			var hit := false
			if s.target != null and _hittable(s.target):
				var e := s.target
				var dealt := _damage(e, s.dmg, "phys", dir, tint)
				if s.hero:
					_hero_hit_xp(e, dealt)
				_apply_status(e, s.fx)
				_ev({"t": "hit", "n": "fire_arrow" if fire else "arrow", "p": s.pos, "m": e.def.get("mat", "flesh"), "a": s.angle})
				hit = true
			# a little collateral for anything standing right where it lands
			for e in enemies:
				if _hittable(e) and e != s.target and _aim_pos(e).distance_to(s.to) <= s.splash * 0.6:
					_damage(e, s.dmg * 0.5, "phys", dir, tint)
					_apply_status(e, s.fx)
					hit = true
			if not hit:
				_ev({"t": "fx", "n": "stuck", "p": s.to, "a": s.angle})
			if fire:
				_ev({"t": "sfx", "n": "fire_hit", "p": s.to})


## Damage types: phys (armour), blast (half the armour), magic (magic
## resistance), true (nothing reduces it). Returns the damage that landed.
func _damage(e: Enemy, amount: float, dtype: String, dir := Vector2.ZERO, tint := "") -> float:
	if not _hittable(e):
		return 0.0
	var red := 0.0
	match dtype:
		"phys": red = float(e.def["armor"])
		"blast": red = float(e.def["armor"]) * 0.5
		"magic": red = float(e.def["mres"])
	red = maxf(0.0, red - e.shred)
	# critical hits: any tower, soldier or the commander, never thorns or spells
	var crit := false
	if (_src != null or _hero_dmg) and tint != "thorns" and amount > 0.0 and rng.randf() < crit_chance():
		crit = true
		amount *= crit_mul()
	var dealt := amount * (1.0 - red)
	e.hp -= dealt
	e.last_hit = time
	_stat("dmg", dealt)
	if crit:
		_stat("crit", 1.0)
	# floating number: the damage that actually landed, coloured by its source
	_ev({"t": "dmg", "p": e.pos, "a": maxi(1, int(round(dealt * SHOW))), "c": tint if tint != "" else dtype,
			"id": e.id, "fly": e.flying, "big": crit or dealt >= 40.0 or dealt >= e.max_hp * 0.25, "hero": _hero_dmg, "crit": crit})
	e.hit_flash = 0.12
	e.hit_dir = dir
	if e.hp <= 0.0:
		_kill(e, true)
	return dealt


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
		_stat("kills", 1.0)
		_ev({"t": "gold", "a": g, "p": e.pos})
		if e.def.has("split"):
			var sp: Array = e.def["split"]
			for i in int(sp[1]):
				var m := _spawn(sp[0], e.path, maxf(0.0, e.dist + (i - 1) * 14.0))
				m.lane = clampf(e.lane + (i - 1) * 9.0, -14.0, 14.0)
				_place_enemy(m)
			_ev({"t": "fx", "n": "split", "p": e.pos})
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
		if (u.kind == "militia" or u.kind == "merc" or u.kind == "hermit") and not u.alive:
			units.remove_at(i)
	for u in units:
		if u.target != null and not u.target.alive:
			u.target = null


# ---------------------------------------------------------------- helpers

func _make_hero() -> void:
	var h: Dictionary = hd
	hero = Unit.new()
	hero.skin = String(h.get("sprite", "hero"))
	hero.id = _nid()
	hero.kind = "hero"
	hero.pos = hero_start
	hero.home = hero_start
	hero.rate = float(h["rate"])
	hero.speed = float(h["speed"])
	hero.engage = float(h["engage"])
	_apply_hero_stats(false)
	hero.hp = hero.max_hp
	units.append(hero)


## Hero stats for the current level; a level-up also restores full health.
func _apply_hero_stats(heal: bool) -> void:
	var h: Dictionary = hd
	var g: Dictionary = h["grow"]
	var k := 1.2 if has_mod("fort_hero") else 1.0
	var lv := hero_level - 1
	hero.max_hp = (float(h["hp"]) + float(g["hp"]) * lv) * k
	var d0 := (float(h["dmg"][0]) + float(g["dmg"]) * lv) * k
	var d1 := (float(h["dmg"][1]) + float(g["dmg"]) * lv) * k
	hero.dmg = Vector2i(roundi(d0), roundi(d1))
	hero.armor = minf(0.6, float(h["armor"]) + float(g["armor"]) * lv)
	hero.regen = float(h["regen"]) * (1.0 + 0.08 * lv)
	if heal and hero.alive:
		hero.hp = hero.max_hp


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


# ---------------------------------------------------------------- battle record

func crit_chance() -> float:
	return CRIT_CHANCE + (0.05 if has_mod("crit_chance") else 0.0) + (0.05 if has_mod("crit_master") else 0.0)


func crit_mul() -> float:
	return CRIT_MUL + (0.5 if has_mod("crit_dmg") else 0.0) + (0.25 if has_mod("crit_master") else 0.0)


## Adds to the record of whoever is attacking right now (a tower or the commander).
func _stat(key: String, amount: float) -> void:
	if _spell != "":
		var ss: Dictionary = spell_stats.get(_spell, {})
		ss[key] = float(ss.get(key, 0.0)) + amount
		spell_stats[_spell] = ss
	elif _hero_dmg:
		hero_stats[key] = float(hero_stats.get(key, 0.0)) + amount
	elif _src != null:
		_src.stats[key] = float(_src.stats.get(key, 0.0)) + amount


func _stat_for(t: Tower, key: String, amount: float) -> void:
	if t != null:
		t.stats[key] = float(t.stats.get(key, 0.0)) + amount


## Counts each enemy once ("slowed", "stunned"), however often it is hit.
func _stat_unique(key: String, id: int) -> void:
	var st: Dictionary = hero_stats if _hero_dmg else (_src.stats if _src != null else {})
	if _spell != "":
		if not spell_stats.has(_spell):
			spell_stats[_spell] = {}
		st = spell_stats[_spell]
	if not st.has(key):
		st[key] = {}
	(st[key] as Dictionary)[id] = true


## A tower's (or with null, the commander's) record for display: numbers
## already in shown units, unique counts as counts.
func stats_of(t: Tower) -> Dictionary:
	return _shown(hero_stats if t == null else t.stats)


## A gold spell's record (damage, kills, casts, gold spent) in shown units.
func spell_stats_of(id: String) -> Dictionary:
	var out := _shown(spell_stats.get(id, {}))
	return out


func _shown(st: Dictionary) -> Dictionary:
	var out := {}
	for k in st:
		if st[k] is Dictionary:
			out[k] = (st[k] as Dictionary).size()
		elif k == "kills" or k == "crit" or k == "casts" or k == "spent":
			out[k] = int(st[k])
		else:
			out[k] = int(round(float(st[k]) * SHOW))
	return out


func _ev(e: Dictionary) -> void:
	events.append(e)


func _nid() -> int:
	_next_id += 1
	return _next_id
