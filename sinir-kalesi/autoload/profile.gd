extends Node
## Player progress and settings, saved atomically to user://.

signal changed

const VERSION := 2
const AD_CAPS := {"second_chance": 6, "war_funds": 12, "boost": 30, "freeze": 15, "train": 8, "adfree": 12, "speed": 40, "gs_fast": 30}
const ADFREE_ADS := 6          # rewarded ads in a row for an hour without level-end ads
const ADFREE_SECS := 3600.0
const TRAIN_XP := 600          # experience one training ad gives the chosen commander
const SUB_GRACE := 3.0 * 86400.0   # a subscription seen by Google Play stays valid this long offline
## Subscription tiers: 1 no ads (+ free 2x), 2 + starred commanders, 3 + boosts without ads.
const SUB_NONE := 0
const SUB_ADFREE := 1
const SUB_HEROES := 2
const SUB_FULL := 3

var stars := {}            # "1" -> 0..3
var heroic := {}           # "1" -> true once the heroic challenge is won (+1 star)
var hero := "alp"          # the commander taken into battle
var hero_xps := {}         # commander id -> experience, kept between battles
## Experience of the chosen commander.
var hero_xp: int:
	get:
		return int(hero_xps.get(hero, 0))
	set(v):
		hero_xps[hero] = maxi(0, v)
var adfree_until := 0.0    # unix time: no level-end ads until then
var adfree_progress := 0   # ads watched toward the next ad-free hour
var tutorial_done := false
var tutorial_full := false # read to the end at least once (not skipped): one of the ways into online play
var tutorial_forced := false # the next level 1 shows the tutorial without a skip button
var sub_tier := 0          # highest active subscription Google Play reported
var sub_seen := 0.0        # unix time of that report
var difficulty := "normal" # easy | normal | hard
var seen := {}             # enemy kinds already introduced
var owned := {}            # upgrade id -> true
var music_on := true
var sfx_on := true
var voice_on := true
var ads := {"day": "", "counts": {}}
var battles := 0
# ---- online identity and leaderboard
var player_name := ""      # asked on first launch, editable in the settings
var player_id := ""        # random, made on first launch; the leaderboard row
var player_token := ""     # secret that proves the row is ours
var account := false       # the name has a password: progress lives in the cloud too
var play_secs := 0.0       # time spent in battles
var stars_secs := 0        # play time when the current star count was reached (leaderboard tie-break)
var level_secs := 0
var hero_secs := 0
var last_ranks := {}       # board -> rank last time we looked (for the up/down arrows)
var _best := {}            # stars / level / hero values the *_secs above belong to

var _store: SaveStore


func _ready() -> void:
	_store = SaveStore.new("user://sinir_kalesi.json")
	var d := _store.load()
	from_dict(d)   # an empty save still gets a player id



func to_dict() -> Dictionary:
	return {"v": VERSION, "stars": stars, "owned": owned, "music_on": music_on, "sfx_on": sfx_on, "voice_on": voice_on,
		"ads": ads, "battles": battles, "heroic": heroic, "hero": hero, "hero_xps": hero_xps,
		"difficulty": difficulty, "seen": seen, "adfree_until": adfree_until, "adfree_progress": adfree_progress,
		"tutorial_done": tutorial_done, "tutorial_full": tutorial_full, "tutorial_forced": tutorial_forced, "sub_tier": sub_tier, "sub_seen": sub_seen,
		"player_name": player_name, "player_id": player_id, "player_token": player_token, "play_secs": play_secs,
		"account": account,
		"stars_secs": stars_secs, "level_secs": level_secs, "hero_secs": hero_secs, "last_ranks": last_ranks, "best": _best}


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
	hero_xps = d.get("hero_xps", {}).duplicate()
	if d.has("hero_xp") and not hero_xps.has("alp"):
		hero_xps["alp"] = int(d["hero_xp"])   # one-commander saves: that was Alp
	hero = String(d.get("hero", "alp"))
	adfree_until = float(d.get("adfree_until", 0.0))
	adfree_progress = int(d.get("adfree_progress", 0))
	sub_tier = int(d.get("sub_tier", 0))
	sub_seen = float(d.get("sub_seen", 0.0))
	# an existing save has seen the first battle already
	tutorial_done = bool(d.get("tutorial_done", not d.get("stars", {}).is_empty()))
	tutorial_full = bool(d.get("tutorial_full", false))
	tutorial_forced = bool(d.get("tutorial_forced", false))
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
	voice_on = d.get("voice_on", true)
	ads = d.get("ads", {"day": "", "counts": {}})
	battles = int(d.get("battles", 0))
	player_name = String(d.get("player_name", ""))
	player_id = String(d.get("player_id", ""))
	player_token = String(d.get("player_token", ""))
	if player_id == "":
		player_id = _rand_id()
		player_token = _rand_id()
	account = bool(d.get("account", false))
	play_secs = float(d.get("play_secs", 0.0))
	stars_secs = int(d.get("stars_secs", 0))
	level_secs = int(d.get("level_secs", 0))
	hero_secs = int(d.get("hero_secs", 0))
	last_ranks = d.get("last_ranks", {})
	_best = d.get("best", {})


static func _rand_id() -> String:
	var cs := "abcdefghijkmnpqrstuvwxyz23456789"
	var s := ""
	for i in 20:
		s += cs[randi() % cs.length()]
	return s


## Keys that belong to this device, not to the commander: never sent to the
## cloud, never overwritten by it (the subscription is restored by the store).
const DEVICE_KEYS := ["music_on", "sfx_on", "voice_on", "ads", "sub_tier", "sub_seen", "adfree_until", "adfree_progress",
		"player_id", "player_token", "account", "last_ranks"]


func cloud_dict() -> Dictionary:
	var d := to_dict()
	for k in DEVICE_KEYS:
		d.erase(k)
	return d


## Takes the commander's progress from the cloud, keeping this device's own settings.
func apply_cloud(cd: Dictionary) -> void:
	var d := to_dict()
	for k in cd:
		if not DEVICE_KEYS.has(k):
			d[k] = cd[k]
	from_dict(d)


func save() -> void:
	_track_best()
	_store.save(to_dict())
	changed.emit()


func wipe() -> void:
	from_dict({})
	_store.wipe()
	changed.emit()


## Highest level won.
func best_level() -> int:
	var b := 0
	for k in stars:
		if int(stars[k]) > 0:
			b = maxi(b, int(k))
	return b


## The commander with the most points (experience): [id, points].
func best_hero() -> Array:
	var best := ["", 0]
	for k in hero_xps:
		if int(hero_xps[k]) > int(best[1]):
			best = [String(k), int(hero_xps[k])]
	return best


## Each board remembers the play time at which its value last went up: two
## players with 36 stars are ordered by who got there sooner.
func _track_best() -> void:
	var now := int(play_secs)
	var vals := {"stars": total_stars(), "level": best_level(), "hero": int(best_hero()[1])}
	for k in vals:
		if int(vals[k]) > int(_best.get(k, 0)):
			_best[k] = int(vals[k])
			match k:
				"stars": stars_secs = now
				"level": level_secs = now
				"hero": hero_secs = now


func set_player_name(n: String) -> void:
	player_name = n.strip_edges().left(16)
	save()


## Online play needs some footing: 2 stars on level 1, or 1 star and the
## tutorial read to the end. "" when allowed, otherwise what is missing.
func online_block() -> String:
	var s1 := level_stars(1)
	if s1 >= 2 or (s1 >= 1 and tutorial_full):
		return ""
	if s1 >= 1:
		return "tutorial"
	return "level1"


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


func xp_of(id: String) -> int:
	return int(hero_xps.get(id, 0))


## A commander joins once the level named by its "unlock" is won.
func hero_unlocked(id: String) -> bool:
	var need := int(GameData.defs()["heroes"][id].get("unlock", 0))
	return need <= 0 or level_stars(need) > 0


func choose_hero(id: String) -> void:
	if hero_unlocked(id):
		hero = id
		save()


func train_hero(id: String, xp: int) -> void:
	hero_xps[id] = xp_of(id) + xp
	save()


func adfree_left() -> float:
	return maxf(0.0, adfree_until - Time.get_unix_time_from_system())


func is_adfree() -> bool:
	return adfree_left() > 0.0


## The active subscription tier (0 = none). Google Play is asked at every start;
## the last answer is trusted for a few days when the phone is offline.
func sub() -> int:
	if sub_tier <= 0:
		return 0
	return sub_tier if Time.get_unix_time_from_system() - sub_seen < SUB_GRACE else 0


func set_sub(tier: int) -> void:
	var changed_tier := tier != sub_tier
	sub_tier = tier
	sub_seen = Time.get_unix_time_from_system()
	save()
	if changed_tier:
		Analytics.log_event("subscription", {"tier": tier})


## No level-end ads: a subscriber, or inside a watched ad-free hour.
func no_ads() -> bool:
	return sub() >= SUB_ADFREE or is_adfree()


func free_speed() -> bool:
	return sub() >= SUB_ADFREE


func star_heroes() -> bool:
	return sub() >= SUB_HEROES


func free_boost() -> bool:
	return sub() >= SUB_FULL


## One ad of the ad-free series watched; true when it completed the hour.
func add_adfree_ad() -> bool:
	adfree_progress += 1
	if adfree_progress >= ADFREE_ADS:
		adfree_progress = 0
		adfree_until = maxf(adfree_until, Time.get_unix_time_from_system()) + ADFREE_SECS
		save()
		return true
	save()
	return false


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


## Any tier can be bought in any order once the campaign has reached the
## level that opens it and enough stars are free.
func can_buy_upgrade(id: String) -> bool:
	var tiers := upgrade_tiers()
	if owned.get(id, false) or not tiers.has(id) or free_stars() < int(tiers[id]["cost"]):
		return false
	return Battle.upgrade_need(GameData.defs(), tiers[id]["line"], tiers[id]["i"]) <= reached_level()


## Is there a star upgrade the player could buy right now?
func any_upgrade_buyable() -> bool:
	for id in upgrade_tiers():
		if can_buy_upgrade(id):
			return true
	return false


## The furthest level the campaign has opened.
func reached_level() -> int:
	var n := 1
	while n < GameData.LEVEL_COUNT and level_unlocked(n + 1):
		n += 1
	return n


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
