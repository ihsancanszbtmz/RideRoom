extends SceneTree
## Finds, level by level, the enemy-health multiplier at which the bot (playing
## the campaign in order with its stars and commander experience) ends near a
## target number of lives. Prints "n hp lives" lines; data/levels/*.json "hp"
## is updated by hand from them.
##   godot --headless --script res://tools/tune_levels.gd -- --hero=alp --from=1 --to=12

const TARGET := {1: 16, 2: 15, 3: 14}   # later levels: DEFAULT_TARGET
const DEFAULT_TARGET := 12


func _initialize() -> void:
	var hero := "alp"
	var from := 1
	var to := GameData.LEVEL_COUNT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero="):
			hero = a.get_slice("=", 1)
		elif a.begins_with("--from="):
			from = int(a.get_slice("=", 1))
		elif a.begins_with("--to="):
			to = int(a.get_slice("=", 1))
	var stars := 0
	var xp := 0
	for n in range(1, to + 1):
		var lv: Dictionary = GameData.level(n)
		var base := float(lv.get("hp", 1.0))
		var o := {"hero": hero, "gated": true, "hero_xp": xp}
		var mods := BattleBot.campaign_mods(stars, n)
		var pick := base
		var res: Battle = null
		if n >= from:
			var tgt := int(TARGET.get(n, DEFAULT_TARGET))
			var lo := base * 0.6
			var hi := base * 3.0
			for it in 7:
				var m := (lo + hi) * 0.5
				var b := _run(n, m, mods, o)
				var lives := b.lives if b.state == Battle.State.WON else -1
				if lives > tgt:
					lo = m
				else:
					hi = m
			pick = snappedf(lo, 0.01)   # the strongest health the bot still beats above target
		res = _run(n, pick, mods, o)
		print("%d %.2f %s/%d gold=%d L%d" % [n, pick, "W" if res.state == Battle.State.WON else "x", res.lives, res.gold, res.hero_level])
		stars += maxi(res.stars(), 2)
		xp += res.xp_gained
	quit()


func _run(n: int, m: float, mods: Dictionary, o: Dictionary) -> Battle:
	var lv: Dictionary = GameData.level(n).duplicate()
	lv["hp"] = m
	var b := Battle.new(GameData.defs(), lv, mods, 7 + n, o)
	var bot := BattleBot.new(b, true)
	var t := 0.0
	while t < 1800.0 and b.state != Battle.State.WON and b.state != Battle.State.LOST:
		bot.update(Battle.DT)
		b.step()
		b.events.clear()
		t += Battle.DT
	return b
