extends Node
## Online services: the global leaderboard (HTTP) and the server address.
##
## Boards (top 5 each, ties broken by who got there sooner in play time):
##   stars - stars owned, level - highest level won, hero - best commander's points.
## Everything fails quietly when offline: the game never waits on the network.

signal board_loaded(data: Dictionary)
signal ranks_changed(changes: Array)      # [[board, old_rank, new_rank], ...]
signal invited(from: String, room: String)
signal cloud_loaded                      # a newer save came down from the account
signal notice(text: String)              # a message for me (an admin changed my game)

var is_admin := false                    # this account may open the admin panel

const DEFAULT_SERVER := "https://sinirkalesi.icsteknoloji.net"
const BOARDS := ["stars", "level", "hero"]
const BOARD_NAMES := {"stars": "Yıldız", "level": "En Yüksek Bölüm", "hero": "Komutan Puanı"}

var server := DEFAULT_SERVER
var ranks := {}            # board -> my rank (0 = not on the board)
var board := {}            # last /api/board answer
var online := false        # the last request reached the server
var _busy := false
var _push_t := -1.0        # seconds until the cloud save is sent (-1: nothing to send)
var _beat_t := 2.0         # seconds until the next presence heartbeat
const PUSH_DELAY := 5.0
const BEAT_EVERY := 25.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--server="):
			server = a.substr(9)
	if OS.has_feature("web"):
		# the web build is served by the same worker: talk to wherever it came from
		var origin: Variant = JavaScriptBridge.eval("window.location.origin", true)
		if origin is String and String(origin).begins_with("http"):
			server = String(origin)
	Profile.changed.connect(func():
		if Profile.account and _push_t < 0.0:
			_push_t = PUSH_DELAY)


func _process(delta: float) -> void:
	if _push_t >= 0.0:
		_push_t -= delta
		if _push_t < 0.0:
			cloud_push()
	_beat_t -= delta
	if _beat_t <= 0.0:
		_beat_t = BEAT_EVERY
		heartbeat()


func ws_url(path: String) -> String:
	return server.replace("https://", "wss://").replace("http://", "ws://") + path


func platform() -> String:
	if OS.has_feature("web"):
		return "web"
	return OS.get_name().to_lower()


## Sends my progress; the answer carries my ranks, compared with the last ones seen.
func submit() -> void:
	if Profile.player_name.strip_edges().length() < 2:
		return
	var bh: Array = Profile.best_hero()
	var body := {
		"id": Profile.player_id, "token": Profile.player_token, "name": Profile.player_name,
		"stars": Profile.total_stars(), "stars_secs": Profile.stars_secs,
		"level": Profile.best_level(), "level_secs": Profile.level_secs,
		"hero_pts": int(bh[1]), "hero": bh[0], "hero_secs": Profile.hero_secs,
		"play_secs": int(Profile.play_secs), "platform": platform(),
	}
	_request("/api/score", HTTPClient.METHOD_POST, body, func(d: Dictionary) -> void:
		if d.has("ranks"):
			_set_ranks(d["ranks"]))


## Fetches the top 5 of every board and my ranks.
func load_board() -> void:
	_request("/api/board?id=" + Profile.player_id, HTTPClient.METHOD_GET, {}, func(d: Dictionary) -> void:
		board = d
		if d.has("ranks"):
			_set_ranks(d["ranks"])
		board_loaded.emit(d))


func _set_ranks(r: Dictionary) -> void:
	ranks = r
	var changes: Array = []
	for k in BOARDS:
		var now := int(r.get(k, 0))
		var was := int(Profile.last_ranks.get(k, 0))
		if now > 0 and was > 0 and now != was:
			changes.append([k, was, now])
	var dirty := false
	for k in BOARDS:
		if int(r.get(k, 0)) > 0 and int(Profile.last_ranks.get(k, 0)) != int(r.get(k, 0)):
			Profile.last_ranks[k] = int(r.get(k, 0))
			dirty = true
	if dirty:
		Profile.save()
	if not changes.is_empty():
		ranks_changed.emit(changes)


## Best place I hold on any board: [board, rank], or ["", 0].
func best_rank() -> Array:
	var best := ["", 0]
	for k in BOARDS:
		var r := int(ranks.get(k, 0))
		if r > 0 and (int(best[1]) == 0 or r < int(best[1])):
			best = [k, r]
	return best


# ---------------------------------------------------------------- accounts and cloud save

## POST that always answers: the server's reply, or {ok: false, offline: true, error}.
func call_api(path: String, body: Dictionary, done: Callable) -> void:
	var h := HTTPRequest.new()
	h.accept_gzip = not OS.has_feature("web")   # the browser already unpacks gzip
	h.timeout = 10.0
	add_child(h)
	h.request_completed.connect(h.queue_free.unbind(4))   # outside the lambda, which must not hold the node
	h.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, data: PackedByteArray) -> void:
		var parsed: Variant = JSON.parse_string(data.get_string_from_utf8()) if result == HTTPRequest.RESULT_SUCCESS else null
		online = result == HTTPRequest.RESULT_SUCCESS and code < 500
		if parsed is Dictionary:
			done.call(parsed)
		else:
			done.call({"ok": false, "offline": true, "error": "Sunucuya ulaşılamadı. İnternet bağlantını kontrol et."}))
	var err := h.request(server + path, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST,
			JSON.stringify(body))
	if err != OK:
		h.queue_free()
		done.call({"ok": false, "offline": true, "error": "Sunucuya ulaşılamadı."})


func _me() -> Dictionary:
	return {"id": Profile.player_id, "token": Profile.player_token}


func check_name(n: String, done: Callable) -> void:
	call_api("/api/check-name", {"name": n, "id": Profile.player_id}, done)


## Makes this device's commander an account: the name is reserved and the
## progress goes to the cloud.
func register(n: String, pw: String, done: Callable) -> void:
	var body := _me()
	body.merge({"name": n, "pass": pw, "save": JSON.stringify(Profile.cloud_dict()), "secs": int(Profile.play_secs)})
	call_api("/api/register", body, func(d: Dictionary) -> void:
		if d.get("ok", false):
			Profile.player_name = String(d["name"])
			Profile.account = true
			Profile.save()
			submit()
		done.call(d))


## Opens an account on this device. The save with more play time wins: a new
## phone takes the cloud's progress, a device that played longer keeps its own.
func login(n: String, pw: String, done: Callable) -> void:
	call_api("/api/login", {"name": n, "pass": pw}, func(d: Dictionary) -> void:
		if d.get("ok", false):
			Profile.player_id = String(d["id"])
			Profile.player_token = String(d["token"])
			Profile.player_name = String(d["name"])
			Profile.account = true
			is_admin = bool(d.get("admin", false))
			var took := _take_cloud(String(d.get("save", "")), int(d.get("secs", 0)))
			d["took_cloud"] = took
			Profile.save()
			if not took:
				cloud_push(true)
			submit()
		done.call(d))


func _take_cloud(txt: String, secs: int, forced := false) -> bool:
	if txt == "":
		return false
	var cd: Variant = JSON.parse_string(txt)
	if not (cd is Dictionary) or (cd as Dictionary).is_empty():
		return false
	if secs + 5 < int(Profile.play_secs) and not forced:
		return false
	Profile.apply_cloud(cd)
	return true


## On start: a longer save in the cloud (played on the web or another phone) comes down.
func cloud_pull() -> void:
	if not Profile.account:
		return
	call_api("/api/load", _me(), func(d: Dictionary) -> void:
		if not d.get("ok", false):
			if int(d.get("offline", 0)) == 0 and String(d.get("error", "")).contains("Oturum"):
				Profile.account = false   # the account is gone or the token changed: ask again
				Profile.save()
			return
		is_admin = bool(d.get("admin", false))
		var forced := bool(d.get("forced", false))
		var took := false
		if forced or int(d.get("secs", 0)) > int(Profile.play_secs) + 5:
			took = _take_cloud(String(d.get("save", "")), int(d.get("secs", 0)), forced)
		# the account's name is the server's (an admin may have changed it)
		var nm := String(d.get("name", ""))
		if nm != "" and nm != Profile.player_name:
			Profile.player_name = nm
			took = true
		if took:
			Profile.save()
			cloud_loaded.emit()
		var note := String(d.get("notice", ""))
		if note != "":
			notice.emit(note)
		if forced or note != "":
			call_api("/api/notice-ack", _me(), func(_r: Dictionary) -> void: pass))


## Admin panel: every player, one player's whole save, and an edit.
func admin_players(done: Callable) -> void:
	call_api("/api/admin/players", _me(), done)


func admin_player(target: String, done: Callable) -> void:
	var b := _me()
	b["target"] = target
	call_api("/api/admin/player", b, done)


func admin_edit(target: String, changes: Dictionary, done: Callable) -> void:
	var b := _me()
	b.merge(changes)
	b["target"] = target
	call_api("/api/admin/edit", b, done)


func cloud_push(force := false) -> void:
	_push_t = -1.0
	if not Profile.account:
		return
	var body := _me()
	body.merge({"save": JSON.stringify(Profile.cloud_dict()), "secs": int(Profile.play_secs), "force": force})
	call_api("/api/save", body, func(d: Dictionary) -> void:
		if String(d.get("error", "")) == "forced":
			cloud_pull())   # an admin's edit waits in the cloud: take it first


func rename(n: String, done: Callable) -> void:
	var body := _me()
	body["name"] = n
	call_api("/api/rename", body, func(d: Dictionary) -> void:
		if d.get("ok", false):
			Profile.player_name = String(d["name"])
			Profile.save()
		done.call(d))


# ---------------------------------------------------------------- friends and presence

## Where I am, so friends see it: menu, lobby, match or watch.
func my_state() -> String:
	if not Online.in_room():
		return "menu"
	match Online.my_state():
		"match": return "match"
		"watch": return "watch"
	return "lobby"


func heartbeat() -> void:
	if not Profile.account:
		return
	var body := _me()
	body.merge({"state": my_state(), "room": Online.code})
	call_api("/api/presence", body, func(d: Dictionary) -> void:
		for inv in d.get("invites", []):
			invited.emit(String(inv.get("from", "")), String(inv.get("room", ""))))


func friends(done: Callable) -> void:
	call_api("/api/friends", _me(), done)


func friend_add(n: String, done: Callable) -> void:
	var body := _me()
	body["name"] = n
	call_api("/api/friends/add", body, done)


func friend_remove(n: String, done: Callable) -> void:
	var body := _me()
	body["name"] = n
	call_api("/api/friends/remove", body, done)


func invite(n: String, done: Callable) -> void:
	var body := _me()
	body.merge({"name": n, "room": Online.code})
	call_api("/api/invite", body, done)


const STATE_NAMES := {"menu": "Çevrimiçi", "lobby": "Lobide", "match": "Maçta", "watch": "Maç izliyor", "off": "Çevrimdışı"}


func _request(path: String, method: int, body: Dictionary, done: Callable) -> void:
	var h := HTTPRequest.new()
	h.accept_gzip = not OS.has_feature("web")   # the browser already unpacks gzip
	h.timeout = 8.0
	add_child(h)
	h.request_completed.connect(h.queue_free.unbind(4))   # outside the lambda, which must not hold the node
	h.request_completed.connect(func(result: int, code: int, _headers: PackedStringArray, data: PackedByteArray) -> void:
		online = result == HTTPRequest.RESULT_SUCCESS and code == 200
		if not online:
			return
		var parsed: Variant = JSON.parse_string(data.get_string_from_utf8())
		if parsed is Dictionary:
			done.call(parsed))
	var headers := PackedStringArray(["Content-Type: application/json"])
	var err := h.request(server + path, headers, method, JSON.stringify(body) if method == HTTPClient.METHOD_POST else "")
	if err != OK:
		h.queue_free()
