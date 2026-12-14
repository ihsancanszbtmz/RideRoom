extends SceneTree
## Plays the 12-level campaign with one commander: --hero=ID
func _initialize() -> void:
	var id := "alp"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--hero="):
			id = a.get_slice("=", 1)
	var k := 1.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--k="):
			k = float(a.get_slice("=", 1))
	var hd: Dictionary = GameData.defs()["heroes"][id]
	hd["dmg"] = [hd["dmg"][0] * k, hd["dmg"][1] * k]
	hd["grow"]["dmg"] = float(hd["grow"]["dmg"]) * k
	for sid in hd["skills"]:
		var sk: Dictionary = hd["skills"][sid]
		if sk.has("dmg"):
			sk["dmg"] = sk["dmg"].map(func(x): return float(x) * k)
	var last := GameData.LEVEL_COUNT
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--last="):
			last = int(a.get_slice("=", 1))
	var seed := 11
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			seed = int(a.get_slice("=", 1))
	var res := BattleBot.campaign(last, seed, {"hero": id, "gated": not OS.get_cmdline_user_args().has("--free")})
	var line := "%s k=%.2f:" % [id, k]
	for r in res:
		line += " %d:%s/%d(L%d,%dg)" % [r["level"], "W" if r["won"] else "x", r["lives"], r["hero_level"], r["gold"]]
	print(line)
	quit()
