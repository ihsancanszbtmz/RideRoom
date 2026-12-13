extends Node
## Oyunun yaşam döngüsü: modeli yükler/kaydeder, zamanı ilerletir, UI'a sinyal yayar.

signal coins_changed(coins: float)
signal grid_changed
signal merged(slot: int, level: int, new_toy: bool)
signal box_bought(slot: int, level: int)
signal wound(slot: int)
signal turbo_changed(seconds: float)
signal offline_ready(info: Dictionary)
signal reset_done

const BALANCE_PATH := "res://data/balance/workshop_tin.json"
const AUTOSAVE_SECONDS := 30.0

var balance: Balance
var model: GameModel
var store := SaveStore.new("user://save.json")
var pending_offline: Dictionary = {}
var _autosave_left := AUTOSAVE_SECONDS
var _was_turbo := false


func _ready() -> void:
	balance = Balance.load_from(BALANCE_PATH)
	_load_or_new()


func now() -> float:
	return Time.get_unix_time_from_system()


func _load_or_new() -> void:
	model = GameModel.new(balance)
	var d := store.load()
	if d.is_empty():
		model.new_game(now())
		Analytics.log_event("first_open")
	else:
		model.from_dict(d)
		_check_offline()
	model.last_seen_unix = now()
	Analytics.log_event("session_start", {"highest": model.highest_level})


func _check_offline() -> void:
	var info := model.offline_reward(now())
	if info["seconds"] >= balance.num("offline_min_seconds", 60.0) and info["coins"] > 0.0:
		pending_offline = info
		offline_ready.emit(info)


func _process(delta: float) -> void:
	model.tick(delta)
	coins_changed.emit(model.coins)
	var turbo_on := model.turbo_seconds > 0.0
	if turbo_on or _was_turbo:
		turbo_changed.emit(model.turbo_seconds)
	_was_turbo = turbo_on
	_autosave_left -= delta
	if _autosave_left <= 0.0:
		save_now()


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_WM_CLOSE_REQUEST:
			save_now()
		NOTIFICATION_APPLICATION_RESUMED:
			if pending_offline.is_empty():
				_check_offline()


func save_now() -> void:
	_autosave_left = AUTOSAVE_SECONDS
	if pending_offline.is_empty():
		model.last_seen_unix = now()
	store.save(model.to_dict())


# --- Oyuncu aksiyonları ----------------------------------------------------------

func buy_box() -> int:
	var idx := model.buy_box()
	if idx >= 0:
		var lvl := model.grid.get_level(idx)
		box_bought.emit(idx, lvl)
		grid_changed.emit()
	return idx


func move(from: int, to: int) -> Dictionary:
	var res := model.move(from, to)
	if res["action"] == "merge":
		Analytics.log_event("merge", {"level": res["level"]})
		if res["new_toy"]:
			Analytics.log_event("toy_unlocked", {"workshop": balance.data.get("id"), "level": res["level"]})
		merged.emit(to, res["level"], res["new_toy"])
		save_now()
	if res["action"] != "none":
		grid_changed.emit()
	return res


func wind(slot: int) -> void:
	if model.wind(slot):
		wound.emit(slot)


func turbo_available() -> bool:
	return model.turbo_room() and (model.free_turbo_available or AdService.can_show("turbo"))


func request_turbo() -> void:
	if not model.turbo_room():
		return
	if model.free_turbo_available:
		model.free_turbo_available = false
		_grant_turbo("free")
		return
	AdService.show_rewarded("turbo", _grant_turbo.bind("ad"))


func _grant_turbo(source: String) -> void:
	model.add_turbo(balance.num("turbo_seconds_per_ad", 300.0))
	Analytics.log_event("turbo", {"source": source})
	turbo_changed.emit(model.turbo_seconds)
	save_now()


func claim_offline(doubled: bool) -> void:
	if pending_offline.is_empty():
		return
	var info := pending_offline
	if doubled:
		AdService.show_rewarded("offline_double", _apply_offline.bind(info, 2.0))
	else:
		_apply_offline(info, 1.0)


func _apply_offline(info: Dictionary, mult: float) -> void:
	if pending_offline.is_empty():
		return
	model.grant(info["coins"] * mult)
	Analytics.log_event("offline_collected", {"seconds": int(info["seconds"]), "x": mult})
	pending_offline = {}
	model.last_seen_unix = now()
	save_now()


# --- Hata ayıklama (yalnızca prototip/test sürümünde) -----------------------------

func debug_reset() -> void:
	store.wipe()
	pending_offline = {}
	_load_or_new()
	reset_done.emit()
	grid_changed.emit()


## Saati ileri almadan offline akışını test etmek için.
func debug_simulate_offline(seconds: float) -> void:
	model.last_seen_unix = now() - seconds
	pending_offline = {}
	_check_offline()
