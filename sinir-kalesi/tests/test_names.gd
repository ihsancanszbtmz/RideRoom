extends RefCounted
## Commander names: the game and the server use the same rules (one list of
## examples, server/test/names.json, checks both).

var t


func _cases() -> Dictionary:
	var f := FileAccess.open("res://server/test/names.json", FileAccess.READ)
	if f == null:
		return {}
	return JSON.parse_string(f.get_as_text())


func test_good_names_pass() -> void:
	var c := _cases()
	t.check(c.has("ok"), "examples found")
	for n in c.get("ok", []):
		t.eq(NameRules.problem(n), "", "'%s' is a fine name" % n)


func test_bad_names_are_refused() -> void:
	for n in _cases().get("bad", []):
		t.check(NameRules.problem(n) != "", "'%s' is refused" % n)


func test_gibberish_says_why() -> void:
	t.check(NameRules.problem("ssjjsjs").contains("anlamsız"), "keyboard mashing")
	t.check(NameRules.problem("orospu").contains("uygun değil"), "insult")


func test_chat_masks_bad_words() -> void:
	t.eq(NameRules.clean_chat("selam amk naber"), "selam *** naber", "masked")
	t.eq(NameRules.clean_chat("iyi oyunlar"), "iyi oyunlar", "clean text stays")


func test_turkish_suffixes() -> void:
	t.eq(NameRules.genitive("Atakan"), "Atakan'ın", "Atakan")
	t.eq(NameRules.genitive("Melih"), "Melih'in", "Melih")
	t.eq(NameRules.genitive("Ali"), "Ali'nin", "Ali")
	t.eq(NameRules.genitive("Onur"), "Onur'un", "Onur")
	t.eq(NameRules.genitive("Gönül"), "Gönül'ün", "Gönül")
	t.eq(NameRules.genitive("Ayşe"), "Ayşe'nin", "Ayşe")
	t.eq(NameRules.dative("Melih"), "Melih'e", "to Melih")
	t.eq(NameRules.dative("Atakan"), "Atakan'a", "to Atakan")
	t.eq(NameRules.dative("Ali"), "Ali'ye", "to Ali")
	t.eq(NameRules.dative("Kerem"), "Kerem'e", "to Kerem")
