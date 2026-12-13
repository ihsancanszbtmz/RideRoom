extends Node
## Player progress and settings, saved atomically to user://.

signal changed

const VERSION := 1
const AD_CAPS := {"second_chance": 6, "war_funds": 12}

var stars := {}            # "1" -> 0..3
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
		"ads": ads, "battles": battles}


func from_dict(d: Dictionary) -> void:
	stars = d.get("stars", {})
	owned = d.get("owned", {})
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
	return n == 1 or level_stars(n - 1) > 0


func record_result(n: int, s: int) -> void:
	battles += 1
	if s > level_stars(n):
		stars[str(n)] = s
	save()


func total_stars() -> int:
	var t := 0
	for k in stars:
		t += int(stars[k])
	return t


func spent_stars() -> int:
	var t := 0
	var ups: Dictionary = GameData.defs()["upgrades"]
	for k in owned:
		if owned[k] and ups.has(k):
			t += int(ups[k]["cost"])
	return t


func free_stars() -> int:
	return total_stars() - spent_stars()


func buy_upgrade(id: String) -> bool:
	var ups: Dictionary = GameData.defs()["upgrades"]
	if owned.get(id, false) or not ups.has(id) or free_stars() < int(ups[id]["cost"]):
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
