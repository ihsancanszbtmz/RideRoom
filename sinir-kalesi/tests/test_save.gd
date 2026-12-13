extends RefCounted

var t


func test_profile_save_survives_restart() -> void:
	# Profile.to_dict() -> disk -> a fresh store reads it back (as after an app restart).
	var P: GDScript = load("res://autoload/profile.gd")
	var a: Node = P.new()
	a.stars = {"1": 3, "2": 2}
	a.hero_xp = 1234
	a.owned = {"archer_dmg": true}
	var st := SaveStore.new("user://test_profile_roundtrip.json")
	st.wipe()
	t.check(st.save(a.to_dict()), "save written")
	st.save(a.to_dict())   # second save: rename over an existing file
	var d := SaveStore.new("user://test_profile_roundtrip.json").load()
	t.check(not d.is_empty(), "save loads back")
	var b: Node = P.new()
	b.from_dict(d)
	t.eq(int(b.stars.get("1", 0)), 3, "stars kept")
	t.eq(b.hero_xp, 1234, "hero xp kept")
	t.check(b.owned.has("archer_dmg"), "upgrades kept")
	st.wipe()
	a.free()
	b.free()
