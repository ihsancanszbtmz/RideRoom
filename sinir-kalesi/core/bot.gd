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
	for k in scored.size():
		order.append([scored[k][1], kinds[k % kinds.size()]])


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
	for t in b.towers:
		if t.level < 3 and (cheapest == null or _next_cost(t) < _next_cost(cheapest)):
			cheapest = t
	if not next_build.is_empty() and (b.towers.size() < want_towers or cheapest == null):
		if b.gold >= b.tower_cost(next_build[1], 0):
			b.build(next_build[0], next_build[1])
	elif cheapest != null and b.gold >= _next_cost(cheapest):
		if cheapest.level < 2:
			b.upgrade(cheapest)
		else:
			b.evolve(cheapest, _branch_for(cheapest))


## Evolution choice: alternate the two branches between towers of a kind.
func _branch_for(t: Battle.Tower) -> String:
	var names: Array = b.defs["towers"][t.kind]["branches"].keys()
	return names[t.spot % names.size()]


func _next_cost(t: Battle.Tower) -> int:
	return b.upgrade_cost(t) if t.level < 2 else b.evolve_cost(t.kind, _branch_for(t))


func _front_enemy() -> Battle.Enemy:
	var best: Battle.Enemy = null
	for e in b.enemies:
		if best == null or b.exit_dist[e.path] - e.dist < b.exit_dist[best.path] - best.dist:
			best = e
	return best


## Runs a whole battle; returns the battle for inspection.
static func play(level_n: int, abilities := true, mods := {}, seed_value := 7, max_secs := 1800.0) -> Battle:
	var battle := Battle.new(GameData.defs(), GameData.level(level_n), mods, seed_value)
	var bot := BattleBot.new(battle, abilities)
	var t := 0.0
	while t < max_secs and battle.state != Battle.State.WON and battle.state != Battle.State.LOST:
		bot.update(Battle.DT)
		battle.step()
		battle.events.clear()
		t += Battle.DT
	return battle
