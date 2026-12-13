class_name SaveStore
extends RefCounted
## JSON kayıt. Atomik yazım: önce .tmp'ye yaz, eski kaydı .bak olarak sakla,
## sonra .tmp'yi asıl dosyanın yerine taşı. Asıl dosya bozuksa yedekten okur.

var path: String
var backup_path: String
var tmp_path: String


func _init(p: String = "user://save.json") -> void:
	path = p
	backup_path = p + ".bak"
	tmp_path = p + ".tmp"


func save(d: Dictionary) -> bool:
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if f == null:
		push_error("Kayıt açılamadı: %s" % error_string(FileAccess.get_open_error()))
		return false
	f.store_string(JSON.stringify(d))
	f.close()
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(backup_path)
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(abs_path, abs_bak)
	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:  # bazı platformlarda hedef varken rename başarısız olabilir
		DirAccess.remove_absolute(abs_path)
		err = DirAccess.rename_absolute(abs_tmp, abs_path)
	return err == OK


func load() -> Dictionary:
	for p in [path, backup_path]:
		if not FileAccess.file_exists(p):
			continue
		var json := JSON.new()
		if json.parse(FileAccess.get_file_as_string(p)) == OK \
				and json.data is Dictionary and (json.data.has("v") or json.data.has("version")):
			return json.data
		push_warning("Bozuk kayıt atlandı: %s" % p)
	return {}


func wipe() -> void:
	for p in [path, backup_path, tmp_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
