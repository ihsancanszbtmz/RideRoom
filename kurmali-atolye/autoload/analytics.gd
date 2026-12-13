extends Node
## İnce analitik katmanı. Oyun kodu yalnızca log_event() çağırır;
## arka uç (Firebase / GameAnalytics) sonradan bu dosyada bağlanır.

const LOG_PATH := "user://analytics_debug.log"
const MAX_BUFFER := 200

var enabled := true
var buffer: Array[Dictionary] = []


func log_event(event_name: String, params: Dictionary = {}) -> void:
	if not enabled:
		return
	var entry := {"t": Time.get_unix_time_from_system(), "e": event_name, "p": params}
	buffer.append(entry)
	if buffer.size() > MAX_BUFFER:
		buffer.pop_front()
	if OS.is_debug_build():
		print("[analytics] ", event_name, " ", params)
	# TODO(Aşama 2 spike): seçilen arka uca gönder.


func count(event_name: String) -> int:
	return buffer.filter(func(e): return e["e"] == event_name).size()
