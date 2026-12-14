extends SceneTree
## Hero share of the damage in one level: --level=N
func _initialize() -> void:
	var n := 8
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			n = int(a.get_slice("=", 1))
	for id in ["alp", "sena", "kerem", "ayla"]:
		var b := BattleBot.play(n, true, BattleBot.campaign_mods(3 * (n - 1), n), 30 + n, 1800.0,
				{"hero": id, "gated": true, "hero_xp": 6000})
		var tow := 0
		for t in b.towers:
			tow += int(b.stats_of(t).get("dmg", 0)) + int(b.stats_of(t).get("burn", 0)) + int(b.stats_of(t).get("zone", 0))
		var h := b.stats_of(null)
		print("%s L%d lives=%d hero_dmg=%d towers=%d share=%.0f%% kills=%d taken=%d deaths?" % [id, b.hero_level, b.lives,
				int(h.get("dmg", 0)), tow, 100.0 * float(h.get("dmg", 0)) / maxf(1.0, float(tow + int(h.get("dmg", 0)))),
				int(h.get("kills", 0)), int(h.get("taken", 0))])
	quit()
