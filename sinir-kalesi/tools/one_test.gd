extends SceneTree
## Runs one test file: --file=test_names.gd
var failures: Array[String] = []
var current := ""
var asserts := 0
func _initialize() -> void:
	var f := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--file="):
			f = a.substr(7)
	var script: GDScript = load("res://tests/" + f)
	var inst: Object = script.new()
	inst.set("t", self)
	for m in script.get_script_method_list():
		var name: String = m["name"]
		if name.begins_with("test_"):
			current = name
			var before := failures.size()
			inst.call(name)
			print(("  ok   " if failures.size() == before else "  FAIL ") + current)
	print("%d doğrulama, %d hata" % [asserts, failures.size()])
	for fl in failures:
		print("  - " + fl)
	quit()
func check(cond: bool, msg: String = "") -> void:
	asserts += 1
	if not cond:
		failures.append("%s: %s" % [current, msg])
func eq(a: Variant, b: Variant, msg: String = "") -> void:
	check(a == b, "%s (beklenen %s, gelen %s)" % [msg, str(b), str(a)])
func near(a: float, b: float, tol: float, msg: String = "") -> void:
	check(absf(a - b) <= tol, "%s (beklenen ~%s, gelen %s)" % [msg, str(b), str(a)])
