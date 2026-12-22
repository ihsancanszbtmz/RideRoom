extends SceneTree
## Bağımlılıksız test çalıştırıcı. Kullanım:
##   godot --headless --path . --script res://tests/run_tests.gd
##   ... -- --only=heroes,melee   (yalnızca test_heroes.gd ve test_melee.gd; paralel koşmak için)
## tests/ altındaki test_*.gd dosyalarındaki test_* fonksiyonlarını çalıştırır.

var failures: Array[String] = []
var current := ""
var asserts := 0


func _initialize() -> void:
	var files := DirAccess.get_files_at("res://tests")
	var total := 0
	var only := PackedStringArray()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = a.substr(7).split(",")
	for f in files:
		if not (f.begins_with("test_") and f.ends_with(".gd")):
			continue
		if not only.is_empty() and not only.has(f.trim_prefix("test_").trim_suffix(".gd")):
			continue
		var script: GDScript = load("res://tests/" + f)
		var inst: Object = script.new()
		inst.set("t", self)
		for m in script.get_script_method_list():
			var name: String = m["name"]
			if not name.begins_with("test_"):
				continue
			total += 1
			current = "%s::%s" % [f, name]
			var before := failures.size()
			inst.call(name)
			print(("  ok   " if failures.size() == before else "  FAIL ") + current)
	print("\n%d test, %d doğrulama, %d hata" % [total, asserts, failures.size()])
	for fl in failures:
		print("  - " + fl)
	quit(1 if failures.size() > 0 else 0)


func check(cond: bool, msg: String = "") -> void:
	asserts += 1
	if not cond:
		failures.append("%s: %s" % [current, msg])


func eq(a: Variant, b: Variant, msg: String = "") -> void:
	check(a == b, "%s (beklenen %s, gelen %s)" % [msg, str(b), str(a)])


func near(a: float, b: float, tol: float, msg: String = "") -> void:
	check(absf(a - b) <= tol, "%s (beklenen ~%s, gelen %s)" % [msg, str(b), str(a)])
