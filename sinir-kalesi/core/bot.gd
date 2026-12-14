class_name BattleBot
extends RefCounted
## A simple automatic player used by tests and the self-test mode to check
## that each level can be won (and is not trivial).

var b: Battle
var order: Array = []        # [spot, kind] in build order
var think := 0.0
var use_abilities := true
var kinds := ["archer", "barracks", "mage", "archer", "catapult", "barracks", "mage", "archer"]


func _init(battle: Battle, p_use_abilities := true) -> void:
	b = battle
	use_abilities = p_use_abilities
	var scored := []
	for i in b.spots.size():
		var s := b.spots[i]
		var cover := 0
		for pl in b.paths:
			for q in pl.pts:
				if q.distance_to(s) < 150.0:
					cover += 1
		scored.append([cover, i])
	scored.sort_custom(func(x, y): return x[0] > y[0])
	var usable: Array = kinds.filter(func(k): return b.tower_allowed(k))
	if usable.is_empty():
		usable = ["barracks"]
	var n := 0
	var gate_orders: Array = []
	for k in scored.size():
		var si: int = scored[k][1]
		if b.is_gate_spot(si):
			if b.tower_allowed("wall"):
				gate_orders.append([si, "wall"])
			continue
		order.append([si, usable[n % usable.size()]])
		n += 1
	# the gatehouse archers are a last line: the real towers come first
	order.append_array(gate_orders)


func update(dt: float) -> void:
	think -= dt
	if think > 0.0:
		return
	think = 0.4
	if b.state == Battle.State.PREP:
		_spend()
		b.call_wave()
		return
	_spend()
	if use_abilities:
		var e := _front_enemy()
		if e != null:
			if b.can_rain():
				b.cast_rain(e.pos)
			if b.can_reinforce():
				b.cast_reinforce(e.pos)
			if b.hero.alive and b.hero.target == null and b.hero.pos.distance_to(e.pos) > 140.0:
				b.move_hero(b.default_rally(e.pos.lerp(b.gate_pos(e.path), 0.3)))


func _spend() -> void:
	var want_towers := 4 + b.wave / 2
	var next_build: Array = []
	for o in order:
		if b.spot_tower[o[0]] == null:
			next_build = o
			break
	var cheapest: Battle.Tower = null
	for pass_i in 2:   # gatehouse archers are upgraded only once the real towers are done
		for t in b.towers:
			if (t.kind == "wall") != (pass_i == 1):
				continue
			if _next_cost(t) > 0 and (cheapest == null or _next_cost(t) < _next_cost(cheapest)):
				cheapest = t
		if cheapest != null:
			break
	if not next_build.is_empty() and (b.towers.size() < want_towers or cheapest == null):
		if b.gold >= b.tower_cost(next_build[1], 0):
			b.build(next_build[0], next_build[1])
	elif cheapest != null and b.gold >= _next_cost(cheapest):
		if cheapest.level < 2:
			b.upgrade(cheapest)
		elif cheapest.level == 2:
			b.evolve(cheapest, _branch_for(cheapest))
		else:
			b.buy_skill(cheapest, _skill_for(cheapest))
	elif use_abilities and next_build.is_empty() and cheapest == null:
		_spend_gold_spells()


## Nothing left to build or upgrade: spare gold goes into gold spells on the
## crowd at the front.
func _spend_gold_spells() -> void:
	var e := _front_enemy()
	if e == null:
		return
	for id in ["meteor", "bolt", "frost", "merc", "horn"]:
		if b.can_gold_spell(id):
			b.cast_gold_spell(id, e.pos)
			return


## Evolution choice: alternate the two branches between towers of a kind.
func _branch_for(t: Battle.Tower) -> String:
	var names: Array = b.defs["towers"][t.kind]["branches"].keys()
	return names[t.spot % names.size()]


func _next_cost(t: Battle.Tower) -> int:
	if t.level < 2:
		return b.upgrade_cost(t) if t.level < b.level_cap(t.kind) else -1
	if t.level == 2:
		if not b.defs["towers"][t.kind].has("branches"):
			return -1
		return b.evolve_cost(t.kind, _branch_for(t)) if b.evolve_allowed() else -1
	if not b.skills_allowed():
		return -1
	var i := _skill_for(t)
	return -1 if i < 0 else b.skill_cost(t, i)


## Skill to raise next: the cheaper of the two, -1 when both are maxed.
func _skill_for(t: Battle.Tower) -> int:
	var best := -1
	for i in b.skill_defs(t).size():
		var c := b.skill_cost(t, i)
		if c > 0 and (best < 0 or c < b.skill_cost(t, best)):
			best = i
	return best


func _front_enemy() -> Battle.Enemy:
	var best: Battle.Enemy = null
	for e in b.enemies:
		if best == null or b.exit_dist[e.path] - e.dist < b.exit_dist[best.path] - best.dist:
			best = e
	return best


## Runs a whole battle; returns the battle for inspection.
static func play(level_n: int, abilities := true, mods := {}, seed_value := 7, max_secs := 1800.0, opts := {}) -> Battle:
	var battle := Battle.new(GameData.defs(), GameData.level(level_n), mods, seed_value, opts)
	var bot := BattleBot.new(battle, abilities)
	var t := 0.0
	while t < max_secs and battle.state != Battle.State.WON and battle.state != Battle.State.LOST:
		bot.update(Battle.DT)
		battle.step()
		battle.events.clear()
		t += Battle.DT
	return battle


## Star upgrades a typical player would own after earning `stars` (priority order,
## tiers bought in sequence). Used by balance tests to model campaign progress.
const CAMPAIGN_PICKS := ["archer_dmg", "barracks_hp", "mage_dmg", "rain_more", "fort_gold", "crit_chance", "catapult_splash",
		"reinf_mail", "archer_rate", "barracks_dmg", "mage_rate", "rain_cd", "fort_cd", "catapult_dmg",
		"reinf_three", "wall_drill", "crit_dmg", "archer_range", "barracks_respawn", "rain_heavy", "fort_hero", "wall_veteran", "crit_master", "wall_watch"]


static func campaign_mods(stars: int, reached := 99) -> Dictionary:
	var defs := GameData.defs()
	var cost := {}
	for line in defs["upgrades"]:
		var tiers: Array = defs["upgrades"][line]["tiers"]
		for i in tiers.size():
			if Battle.upgrade_need(defs, line, i) <= reached:
				cost[tiers[i]["id"]] = int(tiers[i]["cost"])
	var owned := {}
	var left := stars
	for id in CAMPAIGN_PICKS:
		if cost.has(id) and int(cost[id]) <= left:
			owned[id] = true
			left -= int(cost[id])
	return owned


## Plays the campaign in order up to `last` the way a player would: stars buy
## upgrades and hero XP carries over. Returns one result dict per level.
static func campaign(last: int, seed_value := 7, opts := {}) -> Array:
	var out := []
	var stars := 0
	var xp := 0
	for n in range(1, last + 1):
		var o: Dictionary = opts.duplicate()
		o["hero_xp"] = xp
		var b := play(n, true, campaign_mods(stars, n), seed_value + n, 1800.0, o)
		var s := b.stars()
		out.append({"level": n, "won": b.state == Battle.State.WON, "lives": b.lives, "stars": s,
				"wave": b.wave, "waves": b.total_waves(), "hero_level": b.hero_level, "stars_in": stars, "gold": b.gold})
		stars += maxi(s, 2)     # a player replays a lost level until it is won
		xp += b.xp_gained
	return out
