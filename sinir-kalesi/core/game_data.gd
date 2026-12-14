class_name GameData
extends RefCounted
## Loads the JSON content (unit stats and levels) once.

const LEVEL_COUNT := 12
static var _defs: Dictionary = {}
static var _levels: Dictionary = {}


static func defs() -> Dictionary:
	if _defs.is_empty():
		_defs = _load("res://data/defs.json")
	return _defs


static func level(n: int) -> Dictionary:
	if not _levels.has(n):
		_levels[n] = _load("res://data/levels/level_%02d.json" % n)
		var hs: Dictionary = _load("res://data/houses.json")
		_levels[n]["houses"] = hs.get(str(n), [])
	return _levels[n]


static func _load(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("missing data file: " + path)
		return {}
	var j := JSON.new()
	if j.parse(f.get_as_text()) != OK:
		push_error("bad json %s: %s" % [path, j.get_error_message()])
		return {}
	return j.data
