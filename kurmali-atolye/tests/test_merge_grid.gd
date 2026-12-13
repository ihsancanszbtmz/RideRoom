extends RefCounted
var t


func test_merge_same_level() -> void:
	var g := MergeGrid.new(12, 12)
	g.set_level(0, 3)
	g.set_level(5, 3)
	var r := g.move_or_merge(0, 5)
	t.eq(r["action"], "merge")
	t.eq(g.get_level(5), 4, "birleşen seviye")
	t.eq(g.get_level(0), 0, "kaynak boşalmalı")


func test_move_to_empty() -> void:
	var g := MergeGrid.new(12, 12)
	g.set_level(2, 1)
	t.eq(g.move_or_merge(2, 7)["action"], "move")
	t.eq(g.get_level(7), 1)
	t.check(g.is_empty(2))


func test_swap_different_levels() -> void:
	var g := MergeGrid.new(12, 12)
	g.set_level(0, 1)
	g.set_level(1, 2)
	t.eq(g.move_or_merge(0, 1)["action"], "swap")
	t.eq(g.get_level(0), 2)
	t.eq(g.get_level(1), 1)


func test_max_level_does_not_merge() -> void:
	var g := MergeGrid.new(12, 12)
	g.set_level(0, 12)
	g.set_level(1, 12)
	t.eq(g.move_or_merge(0, 1)["action"], "swap", "en üst seviye birleşmez")
	t.eq(g.max_level(), 12)


func test_invalid_moves() -> void:
	var g := MergeGrid.new(12, 12)
	g.set_level(0, 1)
	t.eq(g.move_or_merge(3, 4)["action"], "none", "boş kaynaktan")
	t.eq(g.move_or_merge(0, 0)["action"], "none", "aynı slot")
	t.eq(g.move_or_merge(0, 99)["action"], "none", "geçersiz hedef")


func test_find_pair_and_first_empty() -> void:
	var g := MergeGrid.new(4, 12)
	g.set_level(0, 2)
	g.set_level(1, 3)
	g.set_level(3, 2)
	t.eq(g.find_pair(), Vector2i(0, 3))
	t.eq(g.first_empty(), 2)
	t.eq(g.empty_count(), 1)
