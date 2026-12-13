extends SceneTree
## Balance report: the bot plays the campaign in order (stars buy upgrades, hero
## XP carries over) over several seeds and difficulties.
func _initialize() -> void:
	var diffs: Array = ["normal"]
	var seeds: Array = [1, 2, 3, 4]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--diff="):
			diffs = a.substr(7).split(",")
		if a.begins_with("--seeds="):
			seeds = Array(a.substr(8).split(",")).map(func(x): return int(x))
	for d in diffs:
		printerr("== difficulty ", d)
		var rows := {}
		for seed_v in seeds:
			for r in BattleBot.campaign(GameData.LEVEL_COUNT, seed_v * 11, {"difficulty": d}):
				var n: int = r["level"]
				if not rows.has(n):
					rows[n] = "L%02d (★in %2d, hero %d):" % [n, r["stars_in"], r["hero_level"]]
				rows[n] += " %s%2d %d/%d" % ["W" if r["won"] else "L", r["lives"], r["wave"], r["waves"]]
		for n in rows:
			printerr(rows[n])
	quit()
