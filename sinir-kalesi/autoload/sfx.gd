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
## Commander lines: assets/audio_el/v_HERO_KEY.wav (see tools/gen_elevenlabs.py).
const VOICE_DB := -5.0
const VOICE_DUCK := -7.0   # music under a commander's line
const VOICE_KEYS := ["sel0", "sel1", "s0", "s1", "die", "win", "hi"]
const VOICE_GAP := {"sel": 5.0, "s0": 9.0, "s1": 9.0}   # seconds since the last line; others always speak
const AMB_DB := -17.0

var _players: Array[AudioStreamPlayer] = []
var _started: Array[float] = []
var _key: Array[String] = []
var _streams := {}
var _last := {}
var _music: AudioStreamPlayer
var _amb: AudioStreamPlayer
var _music_name := ""
var _music_tw: Tween
var _amb_name := ""
var played := 0           # for tests
var spoken: Array[String] = []   # for tests
var _voice: AudioStreamPlayer
var _voice_at := -100.0
var _sel_i := 0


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
	_voice = AudioStreamPlayer.new()
	_voice.bus = "Voice"
	_voice.volume_db = VOICE_DB
	add_child(_voice)
	for n in VOL:
		var count := int(VARIANTS.get(n, 0))
		var names: Array = [n] if count == 0 else range(count).map(func(i): return "%s%d" % [n, i])
		for nm in names:
			for dir in ["audio_el", "audio"]:   # the CC0 set is the fallback
				var path := "res://assets/%s/%s.wav" % [dir, nm]
				if ResourceLoader.exists(path):
					_streams[nm] = load(path)
					break
	for h in GameData.defs()["heroes"]:
		for k in VOICE_KEYS:
			var vp := "res://assets/audio_el/v_%s_%s.wav" % [h, k]
			if ResourceLoader.exists(vp):
				_streams["v_%s_%s" % [h, k]] = load(vp)


func _setup_buses() -> void:
	if AudioServer.get_bus_index("SFX") != -1:
		return
	var master := AudioServer.get_bus_index("Master")
	var lim := AudioEffectHardLimiter.new()
	lim.ceiling_db = -0.5
	AudioServer.add_bus_effect(master, lim)
	for bus in ["SFX", "Music", "Ambience", "Voice"]:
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
	# the music steps back by itself while the battle is loud
	var duck := AudioEffectCompressor.new()
	duck.sidechain = "SFX"
	duck.threshold = -24.0
	duck.ratio = 1.7
	duck.attack_us = 8000.0
	duck.release_ms = 400.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Music"), duck)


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


## A commander speaks: "sel" (alternates two lines), "s0"/"s1" (skills), "die",
## "win", "hi". Small talk keeps a distance so nobody chatters through a battle.
func voice(hero: String, key: String) -> void:
	if not Profile.voice_on or world_muted:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if VOICE_GAP.has(key) and (_voice.playing or now - _voice_at < float(VOICE_GAP[key])):
		return
	if key == "sel":
		_sel_i = 1 - _sel_i
		key = "sel%d" % _sel_i
	var id := "v_%s_%s" % [hero, key]
	if not _streams.has(id):
		return
	_voice.stream = _streams[id]
	_voice.play()
	_voice_at = now
	spoken.append(id)
	if _music.playing:
		_fade_music([[MUSIC_DB + VOICE_DUCK, 0.12], [MUSIC_DB + VOICE_DUCK, _voice.stream.get_length()], [MUSIC_DB, 0.6]])


func _fade_music(steps: Array) -> void:
	if _music_tw != null:
		_music_tw.kill()
	_music_tw = create_tween()
	for s in steps:
		_music_tw.tween_property(_music, "volume_db", s[0], s[1])


func music(name: String) -> void:
	if name == _music_name and _music.playing:
		return
	_music_name = name
	if not Profile.music_on or name == "":
		_music.stop()
		return
	var path := "res://assets/audio_el/%s.ogg" % name
	if not ResourceLoader.exists(path):
		path = "res://assets/audio/%s.ogg" % name
	var s: AudioStreamOggVorbis = load(path)
	s.loop = true
	_music.stream = s
	_music.volume_db = -40.0
	_music.play()
	_fade_music([[MUSIC_DB, 1.2]])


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
