class_name NameRules
extends RefCounted
## Commander names and chat: no insults, no slurs, no keyboard mashing.
## The same rules run on the server (server/src/names.js); both are checked
## against server/test/names.json.

## Matched anywhere in the normalized text (long, unambiguous stems).
const BAD_ANY := [
	"orospu", "orosbu", "orspu", "siktir", "sikeyim", "sikerim", "sikiyim", "siksok", "yarrak", "yarak",
	"dalyarak", "amcik", "aminakoy", "aminako", "amkoy", "ananisik", "ananizi", "gavat", "gotveren", "gotlek",
	"pezevenk", "kahpe", "ibne", "kaltak", "fahise", "godos", "yavsak", "serefsiz", "pust", "kavat", "sokuk",
	"salak", "gerizekali", "aptal", "dangalak", "embesil",
	"fuck", "shit", "bitch", "cunt", "nigger", "nigga", "whore", "slut", "porn", "hitler", "pussy", "penis",
	"vagina", "asshole", "faggot", "retard",
]
## Matched only as a whole word (short ones that hide inside real names).
const BAD_WORD := ["am", "amk", "amq", "aq", "mk", "oc", "got", "sik", "sikim", "sikis", "sikik", "pic", "mal",
	"bok", "nazi", "rape", "dick", "cock", "sex", "seks", "ass", "fag", "fuk"]
const SAFE := ["kapust", "salaka"]
const KEY_ROWS := ["qwertyuiop", "asdfghjkl", "zxcvbnm", "1234567890"]
const VOWELS := "aeıioöuüâîû"
const MAP := {"0": "o", "1": "i", "!": "i", "|": "i", "3": "e", "4": "a", "@": "a", "5": "s", "$": "s", "7": "t",
	"ı": "i", "ğ": "g", "ü": "u", "ş": "s", "ö": "o", "ç": "c", "â": "a", "à": "a", "î": "i", "ì": "i", "û": "u", "ù": "u"}


## Turkish-aware lower case: I -> ı, İ -> i.
static func lower_tr(s: String) -> String:
	return s.replace("I", "ı").replace("İ", "i").to_lower()


static func normalize(s: String) -> String:
	var out := ""
	for c in lower_tr(s):
		out += String(MAP.get(c, c))
	return out


static func _is_letter(c: String) -> bool:
	return c.to_lower() != c.to_upper() or "ıİşŞğĞ".contains(c)


static func _is_digit(c: String) -> bool:
	return c >= "0" and c <= "9"


static func _az_only(s: String) -> String:
	var out := ""
	for c in s:
		if c >= "a" and c <= "z":
			out += c
		else:
			out += " "
	return out


static func _collapse(s: String) -> String:
	var out := ""
	for c in s:
		if out.is_empty() or out[out.length() - 1] != c:
			out += c
	return out


## "" when the text is clean, otherwise the bad stem found.
static func bad_word(text: String) -> String:
	var n := _az_only(normalize(text))
	var glued := _collapse(n.replace(" ", ""))
	for w in n.split(" ", false):
		if BAD_WORD.has(w) or BAD_WORD.has(_collapse(w)):
			return w
	for b: String in BAD_ANY:
		if not glued.contains(b):
			continue
		var safe := false
		for s: String in SAFE:
			if glued.contains(s) and s.contains(b):
				safe = true
		if not safe:
			return b
	return ""


static func clean(raw: String) -> String:
	var s := ""
	for c in raw:
		if c.unicode_at(0) >= 32 and c != "<" and c != ">" and c.unicode_at(0) != 127:
			s += c
	while s.contains("  "):
		s = s.replace("  ", " ")
	s = s.strip_edges()
	return s.substr(0, 16)


## "" when the name is fine, otherwise the reason (Turkish).
static func problem(raw: String) -> String:
	var s := clean(raw)
	if s.length() < 3:
		return "Ad en az 3 karakter olmalı."
	var letters := 0
	for c in s:
		if not (_is_letter(c) or _is_digit(c) or " _.-".contains(c)):
			return "Adda yalnızca harf, rakam, boşluk, - _ . olabilir."
		if _is_letter(c):
			letters += 1
	if letters < 2:
		return "Adda en az 2 harf olmalı."
	if bad_word(s) != "":
		return "Bu ad uygun değil. Lütfen başka bir ad seç."
	var low := lower_tr(s)
	var word := ""
	for c in low + " ":
		if _is_letter(c):
			word += c
			continue
		if word.length() >= 3:
			var why := _gibberish(word)
			if why != "":
				return why
		word = ""
	var flat := ""
	for c in normalize(s):
		if (c >= "a" and c <= "z") or _is_digit(c):
			flat += c
	for row: String in KEY_ROWS:
		for i in row.length() - 3:
			var seq: String = row.substr(i, 4)
			if flat.contains(seq) or flat.contains(seq.reverse()):
				return "Klavye dizisi ad olamaz."
	return ""


static func _gibberish(w: String) -> String:
	var vowels := 0
	var run := 0
	var distinct := {}
	for i in w.length():
		var c := w[i]
		distinct[c] = true
		if VOWELS.contains(c):
			vowels += 1
			run = 0
		else:
			run += 1
			if run >= 5:
				return "Bu ad anlamsız görünüyor."
		if i >= 2 and w[i - 1] == c and w[i - 2] == c:
			return "Aynı harf art arda üç kez olamaz."
	if vowels == 0:
		return "Bu ad anlamsız görünüyor (sesli harf yok)."
	if w.length() >= 5 and float(vowels) / w.length() < 0.2:
		return "Bu ad anlamsız görünüyor."
	if w.length() >= 6 and distinct.size() <= 2:
		return "Bu ad anlamsız görünüyor."
	return ""


## Chat: bad words become stars, the rest stays.
static func clean_chat(raw: String) -> String:
	var s := ""
	for c in raw:
		s += " " if c.unicode_at(0) < 32 else c
	var out: Array[String] = []
	for w in s.strip_edges().split(" ", false):
		out.append("*".repeat(mini(6, w.length())) if bad_word(w) != "" else w)
	return " ".join(out).substr(0, 140)


## Turkish genitive: "Atakan" -> "Atakan'ın", "Melih" -> "Melih'in", "Elif" -> "Elif'in", "Ali" -> "Ali'nin".
static func genitive(name: String) -> String:
	var low := lower_tr(name.strip_edges())
	var last_v := "e"
	for i in range(low.length() - 1, -1, -1):
		if VOWELS.contains(low[i]):
			last_v = low[i]
			break
	var suf: String = {"a": "ın", "ı": "ın", "â": "ın", "e": "in", "i": "in", "î": "in",
			"o": "un", "u": "un", "û": "un", "ö": "ün", "ü": "ün"}.get(last_v, "in")
	var ends_vowel := low.length() > 0 and VOWELS.contains(low[low.length() - 1])
	var ends_digit := low.length() > 0 and _is_digit(low[low.length() - 1])
	if ends_digit:
		return name + "'in"
	return name + "'" + ("n" if ends_vowel else "") + suf


## Turkish dative: "Melih" -> "Melih'e", "Atakan" -> "Atakan'a", "Ali" -> "Ali'ye".
static func dative(name: String) -> String:
	var low := lower_tr(name.strip_edges())
	var last_v := "e"
	for i in range(low.length() - 1, -1, -1):
		if VOWELS.contains(low[i]):
			last_v = low[i]
			break
	var back := "aıouâû".contains(last_v)
	var ends_vowel := low.length() > 0 and VOWELS.contains(low[low.length() - 1])
	if low.length() > 0 and _is_digit(low[low.length() - 1]):
		return name + "'e"
	return name + "'" + ("y" if ends_vowel else "") + ("a" if back else "e")
