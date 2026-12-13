extends Node
## Sound effects through a small player pool (with per-sound throttling so a
## big fight never turns into noise) and a looping music player.

const POOL := 14
const VOL := {
	"bow": -13.0, "arrow_hit": -16.0, "zap": -11.0, "zap_hit": -13.0, "launch": -9.0, "explosion": -7.0,
	"clash0": -15.0, "clash1": -15.0, "clash2": -15.0, "die": -12.0, "wolf_die": -14.0, "crow_die": -14.0,
	"unit_die": -10.0, "boss": -2.0, "boss_die": -2.0, "build": -6.0, "upgrade": -6.0, "sell": -8.0,
	"coin": -20.0, "horn": -5.0, "leak": -6.0, "rain": -5.0, "reinforce": -5.0, "rally": -9.0,
	"hero_move": -9.0, "heal": -14.0, "click": -10.0, "open": -12.0, "deny": -8.0, "star": -4.0,
	"victory": -3.0, "defeat": -3.0,
}
const MIN_GAP := {"bow": 0.07, "arrow_hit": 0.06, "clash": 0.08, "die": 0.06, "coin": 0.09, "zap": 0.09,
	"zap_hit": 0.08, "explosion": 0.12, "launch": 0.15}
const MUSIC_DB := -9.0

var _players: Array[AudioStreamPlayer] = []
var _started: Array[float] = []
var _streams := {}
var _last := {}
var _music: AudioStreamPlayer
var _music_name := ""
var played := 0           # for tests


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
		_started.append(0.0)
	_music = AudioStreamPlayer.new()
	add_child(_music)
	for n in VOL:
		var s: AudioStream = load("res://assets/audio/%s.wav" % n)
		if s != null:
			_streams[n] = s


func play(name: String, pitch_var := 0.05, vol_add := 0.0) -> void:
	if not Profile.sfx_on:
		return
	if name == "clash":
		name = "clash%d" % (randi() % 3)
	if not _streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	var key := "clash" if name.begins_with("clash") else name
	if now - float(_last.get(key, -10.0)) < float(MIN_GAP.get(key, 0.03)):
		return
	_last[key] = now
	var best := 0
	for i in POOL:
		if not _players[i].playing:
			best = i
			break
		if _started[i] < _started[best]:
			best = i
	var p := _players[best]
	p.stream = _streams[name]
	p.volume_db = float(VOL.get(name, -8.0)) + vol_add
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()
	_started[best] = now
	played += 1


func music(name: String) -> void:
	if name == _music_name and _music.playing:
		return
	_music_name = name
	if not Profile.music_on or name == "":
		_music.stop()
		return
	var s: AudioStreamOggVorbis = load("res://assets/audio/%s.ogg" % name)
	s.loop = true
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	var tw := create_tween()
	tw.tween_property(_music, "volume_db", MUSIC_DB, 1.2)


func refresh_music() -> void:
	var n := _music_name
	_music_name = ""
	if Profile.music_on:
		music(n)
	else:
		_music.stop()
		_music_name = n
