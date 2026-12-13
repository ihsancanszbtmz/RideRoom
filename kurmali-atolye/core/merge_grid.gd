class_name MergeGrid
extends RefCounted
## Tezgâh: sabit sayıda slot. 0 = boş, >0 = oyuncak makinesi seviyesi.

const EMPTY := 0

var cells: PackedInt32Array = PackedInt32Array()
var max_allowed: int = 12


func _init(size: int = 12, max_level: int = 12) -> void:
	cells.resize(size)
	cells.fill(EMPTY)
	max_allowed = max_level


func size() -> int:
	return cells.size()


func valid(i: int) -> bool:
	return i >= 0 and i < cells.size()


func get_level(i: int) -> int:
	return cells[i] if valid(i) else EMPTY


func set_level(i: int, level: int) -> void:
	if valid(i):
		cells[i] = level


func is_empty(i: int) -> bool:
	return get_level(i) == EMPTY


func first_empty() -> int:
	for i in cells.size():
		if cells[i] == EMPTY:
			return i
	return -1


func empty_count() -> int:
	return cells.count(EMPTY)


func max_level() -> int:
	var m := 0
	for v in cells:
		m = maxi(m, v)
	return m


## Birleştirilebilir bir çift var mı? (ipucu sistemi için)
func find_pair() -> Vector2i:
	for i in cells.size():
		if cells[i] == EMPTY or cells[i] >= max_allowed:
			continue
		for j in range(i + 1, cells.size()):
			if cells[j] == cells[i]:
				return Vector2i(i, j)
	return Vector2i(-1, -1)


## Sürükle-bırak sonucu. Dönen sözlük: {action: none|move|merge|swap, level: int}
func move_or_merge(from: int, to: int) -> Dictionary:
	if from == to or not valid(from) or not valid(to) or cells[from] == EMPTY:
		return {"action": "none", "level": 0}
	var a := cells[from]
	var b := cells[to]
	if b == EMPTY:
		cells[to] = a
		cells[from] = EMPTY
		return {"action": "move", "level": a}
	if a == b and a < max_allowed:
		cells[to] = a + 1
		cells[from] = EMPTY
		return {"action": "merge", "level": a + 1}
	cells[to] = a
	cells[from] = b
	return {"action": "swap", "level": a}
