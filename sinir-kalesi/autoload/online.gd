extends Node
## Co-op rooms over a WebSocket to the room server.
##
## Up to 6 players fight one battle (10 people may sit in a room: the rest
## wait in the lobby or watch). Each player plays their own map on their own
## device; the room relays map snapshots, gold, spells and chat, starts every
## wave for all maps at once, and keeps the castle the players share (lives,
## one gate per player, the end of the battle).
##
## Two kinds of slot: a room slot (me, host, players[].s) that stays while a
## person is in the room, and a battle slot (bs, 1..n) that orders the maps
## of one battle top to bottom.

signal room_changed
signal started(info: Dictionary)          # my battle begins
signal watch_started(info: Dictionary)    # I am watching the running battle
signal message(m: Dictionary)             # in-battle: snap, wave, gold, ask, nope, spell, lives, wall, done, left, end, emote
signal chat_line(line: Dictionary)        # {name, text, color, sys}
signal failed(text: String)
signal closed

const MAX_PLAYERS := 6      # maps in one battle
const MAX_MEMBERS := 10     # people in a room
const CHAT_KEEP := 60

var ws: WebSocketPeer = null
var code := ""
var me := 0                 # my room slot
var host := 0               # the host's room slot
var players: Array = []     # [{s, name, hero, st, bs}]   st: lobby | match | result | watch
var started_flag := false   # the room's battle is running
var level := 1
var wave := 0
var back := 0               # of the last battle's players: how many are back in the lobby
var of := 0
var info := {}              # the last "start" / "watch" message
var chat_log: Array = []    # recent lines, kept across screens
var connected := false
var _was_open := false
var _ping_t := 0.0
var _create_busy := false


func in_room() -> bool:
	return ws != null


func is_host() -> bool:
	return me != 0 and me == host


func player(slot: int) -> Dictionary:
	for p in players:
		if int(p["s"]) == slot:
			return p
	return {}


func name_of(slot: int) -> String:
	var p := player(slot)
	return String(p.get("name", "%d. Oyuncu" % slot))


## My state in the room: lobby, match, result or watch ("" outside a room).
func my_state() -> String:
	return String(player(me).get("st", "")) if in_room() else ""


## My battle slot in the running battle (0 when I am not fighting).
func battle_slot() -> int:
	for p in info.get("players", []):
		if int(p.get("m", 0)) == me:
			return int(p["s"])
	return 0


func count(st: String) -> int:
	var n := 0
	for p in players:
		if String(p.get("st", "")) == st:
			n += 1
	return n


## Asks the server for a new room, then joins it.
func create_room() -> void:
	if _create_busy:
		return
	_create_busy = true
	var h := HTTPRequest.new()
	h.accept_gzip = not OS.has_feature("web")   # the browser already unpacks gzip
	h.timeout = 8.0
	add_child(h)
	h.request_completed.connect(func(result: int, rcode: int, _hd: PackedStringArray, data: PackedByteArray) -> void:
		h.queue_free()
		_create_busy = false
		if result != HTTPRequest.RESULT_SUCCESS or rcode != 200:
			failed.emit("Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.")
			return
		var d: Variant = JSON.parse_string(data.get_string_from_utf8())
		if d is Dictionary and d.has("code"):
			join(String(d["code"]))
		else:
			failed.emit("Oda kurulamadı."))
	if h.request(Net.server + "/api/room", PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, "{}") != OK:
		h.queue_free()
		_create_busy = false
		failed.emit("Sunucuya ulaşılamadı.")


## Joins a room; with watch, goes straight to watching its running battle.
func join(room_code: String, watch_now := false) -> void:
	leave()
	code = room_code.strip_edges().to_upper()
	if not RegEx.create_from_string("^[A-Z0-9]{4}$").search(code):
		failed.emit("Oda kodu 4 harf/rakam olmalı.")
		code = ""
		return
	ws = WebSocketPeer.new()
	ws.inbound_buffer_size = 1 << 21
	ws.outbound_buffer_size = 1 << 20
	var q := "?id=%s&name=%s&hero=%s%s" % [Profile.player_id, Profile.player_name.uri_encode(), Profile.hero,
			"&watch=1" if watch_now else ""]
	var err := ws.connect_to_url(Net.ws_url("/api/room/%s/ws%s" % [code, q]))
	if err != OK:
		ws = null
		failed.emit("Bağlantı kurulamadı.")
		return
	_was_open = false
	connected = false
	chat_log.clear()


func leave() -> void:
	if ws != null:
		ws.close(1000, "bye")
	ws = null
	code = ""
	me = 0
	host = 0
	players = []
	started_flag = false
	connected = false
	info = {}
	wave = 0


func send(m: Dictionary) -> void:
	if ws != null and ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
		ws.send_text(JSON.stringify(m))


func set_hero(id: String) -> void:
	send({"t": "hero", "hero": id})


func set_level(n: int) -> void:
	send({"t": "level", "level": n})


func start(lv: int, lives: int) -> void:
	send({"t": "start", "level": lv, "lives": lives})


func watch(on: bool) -> void:
	send({"t": "watch", "on": on})


## From the end screen (or from watching) back to the lobby.
func go_back() -> void:
	send({"t": "back"})


func say(text: String) -> void:
	var t := NameRules.clean_chat(text)
	if t != "":
		send({"t": "chat", "m": t})


## A line in the chat log that comes from the game, not a person.
func note(text: String, col := Color("#e8c66a")) -> void:
	_add_line({"name": "", "text": text, "color": col, "sys": true})


func _add_line(line: Dictionary) -> void:
	chat_log.append(line)
	while chat_log.size() > CHAT_KEEP:
		chat_log.pop_front()
	chat_line.emit(line)


func _process(delta: float) -> void:
	if ws == null:
		return
	ws.poll()
	var st := ws.get_ready_state()
	if st == WebSocketPeer.STATE_OPEN:
		if not _was_open:
			_was_open = true
			connected = true
		_ping_t += delta
		if _ping_t > 10.0:
			_ping_t = 0.0
			send({"t": "ping"})
		while ws != null and ws.get_available_packet_count() > 0:
			var txt := ws.get_packet().get_string_from_utf8()
			var m: Variant = JSON.parse_string(txt)
			if m is Dictionary:
				_on_message(m)
	elif st == WebSocketPeer.STATE_CLOSED:
		var was := _was_open
		ws = null
		connected = false
		if not was:
			failed.emit("Odaya bağlanılamadı.")
		closed.emit()


func _on_message(m: Dictionary) -> void:
	match String(m.get("t", "")):
		"you":
			me = int(m["s"])
		"room":
			host = int(m["host"])
			players = m["players"]
			started_flag = bool(m["started"])
			level = int(m["level"])
			wave = int(m.get("wave", 0))
			back = int(m.get("back", 0))
			of = int(m.get("of", 0))
			room_changed.emit()
		"err":
			failed.emit(String(m.get("m", "Hata")))
		"start":
			info = m
			started.emit(m)
		"watch":
			info = m
			watch_started.emit(m)
		"chat":
			var mine := int(m.get("s", 0)) == me
			_add_line({"name": String(m.get("name", "")), "text": String(m.get("m", "")),
					"color": Color("#9fe6ff") if mine else Color("#f2e6cf"), "sys": false})
		"pong":
			pass
		_:
			message.emit(m)
