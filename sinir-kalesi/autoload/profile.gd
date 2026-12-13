extends Node
## Player progress and settings, saved atomically to user://.

signal changed

const VERSION := 2
const AD_CAPS := {"second_chance": 6, "war_funds": 12, "boost": 30, "freeze": 15}

var stars := {}            # "1" -> 0..3
var heroic := {}           # "1" -> true once the heroic challenge is won (+1 star)
var hero_xp := 0           # the commander's experience, kept between battles
var difficulty := "normal" # easy | normal | hard
var seen := {}             # enemy kinds already introduced
var owned := {}            # upgrade id -> true
var music_on := true
var sfx_on := true
var ads := {"day": "", "counts": {}}
var battles := 0

var _store: SaveStore


func _ready() -> void:
	_store = SaveStore.new("user://sinir_kalesi.json")
	var d := _store.load()
	if not d.is_empty():
		from_dict(d)


func to_dict() -> Dictionary:
	return {"v": VERSION, "stars": stars, "owned": owned, "music_on": music_on, "sfx_on": sfx_on,
		"ads": ads, "battles": battles, "heroic": heroic, "hero_xp": hero_xp, "difficulty": difficulty,
		"seen": seen}


func from_dict(d: Dictionary) -> void:
	stars = d.get("stars", {})
	if int(d.get("v", VERSION)) < 2:
		# the three first battles are now levels 1, 4 and 10 of a 12-level campaign
		var old := stars.duplicate()
		stars = {}
		for k in old:
			stars[{"1": "1", "2": "4", "3": "10"}.get(str(k), str(k))] = old[k]
	owned = d.get("owned", {})
	heroic = d.get("heroic", {})
	hero_xp = int(d.get("hero_xp", 0))
	difficulty = String(d.get("difficulty", "normal"))
	seen = d.get("seen", {})
	# saves from before the tiered upgrades: map the old single upgrades over
	var old := {"sharp_arrows": "archer_dmg", "iron_mail": "barracks_hp", "fire_stone": "catapult_splash",
			"wise_seal": "mage_dmg", "war_chest": "fort_gold"}
	for k in old:
		if owned.has(k):
			if owned[k]:
				owned[old[k]] = true
			owned.erase(k)
	music_on = d.get("music_on", true)
	sfx_on = d.get("sfx_on", true)
	ads = d.get("ads", {"day": "", "counts": {}})
	battles = int(d.get("battles", 0))


func save() -> void:
	_store.save(to_dict())
	changed.emit()


func wipe() -> void:
	from_dict({})
	_store.wipe()
	changed.emit()


func level_stars(n: int) -> int:
	return int(stars.get(str(n), 0))


func level_unlocked(n: int) -> bool:
	return n == 1 or level_stars(n - 1) > 0 or level_stars(n) > 0


## The heroic challenge opens once the level is won with three stars.
func heroic_unlocked(n: int) -> bool:
	return level_stars(n) >= 3


func heroic_won(n: int) -> bool:
	return bool(heroic.get(str(n), false))


func record_result(n: int, s: int, was_heroic := false) -> void:
	battles += 1
	if was_heroic:
		if s > 0:
			heroic[str(n)] = true
	elif s > level_stars(n):
		stars[str(n)] = s
	save()


## Experience the commander earned in a battle (won or lost) is kept.
func add_hero_xp(xp: int) -> void:
	hero_xp += maxi(0, xp)
	save()


func total_stars() -> int:
	var t := 0
	for k in stars:
		t += int(stars[k])
	for k in heroic:
		if heroic[k]:
			t += 1
	return t


## Upgrade tiers by id: {"line": line id, "i": tier index, "cost": stars}.
func upgrade_tiers() -> Dictionary:
	var out := {}
	var ups: Dictionary = GameData.defs()["upgrades"]
	for line in ups:
		var tiers: Array = ups[line]["tiers"]
		for i in tiers.size():
			out[tiers[i]["id"]] = {"line": line, "i": i, "cost": int(tiers[i]["cost"])}
	return out


func spent_stars() -> int:
	var t := 0
	var tiers := upgrade_tiers()
	for k in owned:
		if owned[k] and tiers.has(k):
			t += int(tiers[k]["cost"])
	return t


func free_stars() -> int:
	return total_stars() - spent_stars()


## Tiers are bought in order: the second needs the first, the third the second.
func can_buy_upgrade(id: String) -> bool:
	var tiers := upgrade_tiers()
	if owned.get(id, false) or not tiers.has(id) or free_stars() < int(tiers[id]["cost"]):
		return false
	var i: int = tiers[id]["i"]
	if i > 0:
		var prev: String = GameData.defs()["upgrades"][tiers[id]["line"]]["tiers"][i - 1]["id"]
		return owned.get(prev, false)
	return true


func buy_upgrade(id: String) -> bool:
	if not can_buy_upgrade(id):
		return false
	owned[id] = true
	save()
	return true


func reset_upgrades() -> void:
	owned = {}
	save()


func mods() -> Dictionary:
	return owned.duplicate()


func _today() -> String:
	return Time.get_date_string_from_system(true)


func ads_left(placement: String) -> int:
	if ads.get("day", "") != _today():
		ads = {"day": _today(), "counts": {}}
	return int(AD_CAPS.get(placement, 0)) - int(ads["counts"].get(placement, 0))


func record_ad(placement: String) -> void:
	ads_left(placement)
	ads["counts"][placement] = int(ads["counts"].get(placement, 0)) + 1
	save()
