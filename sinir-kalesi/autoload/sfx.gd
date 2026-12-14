extends Node
## Sound mixing for battle-heavy scenes.
##
## - Three buses: SFX (compressor, so big fights stay controlled), Music and
##   Ambience, all into Master with a limiter (no clipping, ever).
## - Per-sound minimum gap and maximum simultaneous voices: forty archers
##   never become forty overlapping twangs.
## - Variants are picked at random (bow0..2, hurt0..2...) with small pitch
##   jitter, so repeated actions do not sound machine-gunned.
## - When many sounds are playing, new ones are attenuated (density ducking).

const POOL := 20
const VOL := {
	"bow": -14.0, "bow_draw": -24.0, "arrow_hit": -16.0, "arrow_armor": -19.0, "zap": -12.0, "zap_hit": -14.0,
	"fire_shot": -14.0, "fire_hit": -13.0, "ice_shot": -14.0, "ice_hit": -14.0, "thunder": -8.0,
	"flask_throw": -16.0, "poison_hit": -12.0, "launch": -11.0, "explosion": -8.0, "crusher_hit": -6.0,
	"naphtha_hit": -8.0, "clash": -16.0, "hurt": -20.0, "die": -15.0, "ogre_die": -8.0, "wolf_die": -15.0,
	"crow_die": -15.0, "step_heavy": -14.0, "unit_die": -11.0, "boss": -3.0, "boss_die": -3.0, "build": -7.0,
	"upgrade": -7.0, "evolve": -4.0, "sell": -9.0, "coin": -21.0, "horn": -6.0, "leak": -7.0, "rain": -6.0,
	"reinforce": -6.0, "rally": -10.0, "hero_move": -10.0, "heal": -15.0, "click": -11.0, "open": -13.0,
	"deny": -9.0, "star": -5.0, "freeze": -6.0, "victory": -4.0, "defeat": -4.0,
	"level_up": -5.0, "warcry": -7.0, "shield_up": -9.0, "roar": -6.0, "burrow": -11.0, "raise": -9.0,
	"teleport": -8.0, "sling": -15.0, "hero_unlock": -3.0, "hermit_heal": -13.0, "hermit_die": -14.0,
	"hermit_out": -16.0,
}
const VARIANTS := {"bow": 3, "arrow_hit": 2, "clash": 3, "hurt": 3, "die": 3}
const MIN_GAP := {"bow": 0.06, "bow_draw": 0.2, "arrow_hit": 0.05, "arrow_armor": 0.08, "clash": 0.08, "die": 0.09,
	"hurt": 0.2, "coin": 0.09, "zap": 0.09, "zap_hit": 0.08, "explosion": 0.12, "launch": 0.15, "fire_hit": 0.1,
	"ice_hit": 0.1, "thunder": 0.25, "poison_hit": 0.15, "crusher_hit": 0.2, "naphtha_hit": 0.2, "step_heavy": 0.25,
	"fire_shot": 0.07, "ice_shot": 0.07, "sling": 0.12, "burrow": 0.3, "raise": 0.5, "roar": 0.6}
const MAX_VOICES := {"bow": 3, "arrow_hit": 3, "arrow_armor": 2, "clash": 3, "hurt": 2, "die": 3, "coin": 2,
	"explosion": 2, "thunder": 2, "fire_hit": 2, "ice_hit": 2, "step_heavy": 1, "bow_draw": 1}
const MUSIC_DB := -11.0
const AMB_DB := -17.0

var _players: Array[AudioStreamPlayer] = []
var _started: Array[float] = []
var _key: Array[String] = []
var _streams := {}
var _last := {}
var _music: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _music_name := ""
var _amb_name := ""
var played := 0           # for tests


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for i in POOL:
		var p := AudioStreamPlayer.new()
		p.bus = "SFX"
		add_child(p)
		_players.append(p)
		_started.append(0.0)
		_key.append("")
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	add_child(_music)
	_amb = AudioStreamPlayer.new()
	_amb.bus = "Ambience"
	add_child(_amb)
	for n in VOL:
		var count := int(VARIANTS.get(n, 0))
		var names: Array = [n] if count == 0 else range(count).map(func(i): return "%s%d" % [n, i])
		for nm in names:
			var path := "res://assets/audio/%s.wav" % nm
			if ResourceLoader.exists(path):
				_streams[nm] = load(path)


func _setup_buses() -> void:
	if AudioServer.get_bus_index("SFX") != -1:
		return
	var master := AudioServer.get_bus_index("Master")
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(master, lim)
	for bus in ["SFX", "Music", "Ambience"]:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, bus)
		AudioServer.set_bus_send(i, "Master")
	var comp := AudioEffectCompressor.new()
	comp.threshold = -14.0
	comp.ratio = 3.0
	comp.attack_us = 2000.0
	comp.release_ms = 180.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("SFX"), comp)


## Online, while I look at another player's map my own battle stays quiet;
## the buttons still click.
var world_muted := false
const UI_SOUNDS := ["click", "deny", "star", "coin", "victory", "defeat"]

func play(name: String, pitch_var := 0.05, vol_add := 0.0) -> void:
	if not Profile.sfx_on:
		return
	if world_muted and not UI_SOUNDS.has(name):
		return
	var key := name
	if VARIANTS.has(name):
		name = "%s%d" % [name, randi() % int(VARIANTS[name])]
	if not _streams.has(name):
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(_last.get(key, -10.0)) < float(MIN_GAP.get(key, 0.03)):
		return
	var active := 0
	var same := 0
	for i in POOL:
		if _players[i].playing:
			active += 1
			if _key[i] == key:
				same += 1
	if same >= int(MAX_VOICES.get(key, 4)):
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
	p.volume_db = float(VOL.get(key, -8.0)) + vol_add - maxf(0.0, active - 6) * 0.6
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()
	_started[best] = now
	_key[best] = key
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


## Looping background ambience for a map theme ("" stops it).
func ambience(theme: String) -> void:
	if theme == _amb_name and _amb.playing:
		return
	_amb_name = theme
	if theme == "" or not Profile.sfx_on:
		_amb.stop()
		return
	var path := "res://assets/audio/amb_%s.ogg" % theme
	if not ResourceLoader.exists(path):
		_amb.stop()
		return
	var s: AudioStreamOggVorbis = load(path)
	s.loop = true
	_amb.stream = s
	_amb.volume_db = -40.0
	_amb.play()
	create_tween().tween_property(_amb, "volume_db", AMB_DB, 2.0)


func refresh_music() -> void:
	var n := _music_name
	_music_name = ""
	if Profile.music_on:
		music(n)
	else:
		_music.stop()
		_music_name = n
	if not Profile.sfx_on:
		_amb.stop()
