extends SceneTree
## Balance report: bot results over several random seeds per level.
func _initialize() -> void:
	for n in [1, 2, 3]:
		var line := "level %d:" % n
		for seed_v in [1, 2, 3, 4, 5, 6, 7, 8]:
			var b := BattleBot.play(n, true, {}, seed_v)
			line += " %s%d" % ["W" if b.state == Battle.State.WON else "L", b.lives]
		print(line)
	quit()
