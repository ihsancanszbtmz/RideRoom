class_name BattleView
extends Node2D
## Draws the whole battle from the single atlas in one _draw() pass:
## ground decals, y-sorted towers/units/enemies/falling bodies, projectiles,
## particles, frame effects, lightning and health bars. Text is drawn last so
## sprites stay batched.
##
## Effects are pooled plain arrays with hard caps; when the frame rate drops
## the emission rate halves automatically (quality scaling).

const FX_FRAMES := {"blast": 11, "dust": 7, "spark": 6, "heal": 4, "fburst": 8, "splash": 7}
const FX_TIME := {"blast": 0.72, "dust": 0.6, "spark": 0.32, "heal": 0.6, "fburst": 0.5, "splash": 0.6}
const MAX_PARTS := 420
const MAX_DECALS := 70
const MAX_STUCK := 80
const LIE_TIME := 1.9
const MAX_CORPSES := 12
const MAX_DMG := 48
const DMG_TIME := 0.85
## Free places tried for a new damage number, nearest first (in number widths / heights).
const DMG_PLACES: Array[Vector2] = [Vector2(0, 0), Vector2(-1, 0.1), Vector2(1, 0.1), Vector2(-0.5, -1), Vector2(0.5, -1),
	Vector2(-1.5, -0.9), Vector2(1.5, -0.9), Vector2(0, -2), Vector2(-1, -2), Vector2(1, -2)]
## Distance covered by one full walk cycle (two steps) in world units, so feet
## stay planted instead of skating. Anything not listed is a person: size x GAIT.
const GAIT := 36.0
const GAIT_OF := {"wolf": 92.0, "beetle": 34.0, "mite": 22.0, "ram": 46.0}
const CRIT_COLOR := Color(1.0, 0.1, 0.12)
const DMG_COLORS := {"phys": Color(1.0, 0.95, 0.84), "melee": Color(0.93, 0.88, 0.78),
	"magic": Color(0.86, 0.62, 1.0), "storm": Color(0.62, 0.86, 1.0), "fire": Color(1.0, 0.62, 0.2),
	"burn": Color(1.0, 0.48, 0.14), "frost": Color(0.62, 0.9, 1.0), "poison": Color(0.62, 1.0, 0.34),
	"bleed": Color(1.0, 0.34, 0.28), "holy": Color(1.0, 0.88, 0.42), "true": Color(1.0, 1.0, 1.0)}
const HEAL := Color(0.55, 1.0, 0.5)
const HOLY := Color(1.0, 0.86, 0.45)
const STUCK_TIME := 3.0
const FALL_TIME := 0.34
const BUILD_TIME := 0.55
const HUMANS := ["bandit", "shield", "shaman", "ogre", "warlord", "raider", "pikeman", "talisman", "slinger",
		"digger", "necro", "skeleton", "berserker", "troll", "brigand", "giant", "witch"]
const HEAVY := {"ogre": -6.0, "troll": -5.0, "ram": -8.0, "brigand": -4.0, "giant": 0.0, "warlord": 0.0}
const ARCANE := Color(0.72, 0.45, 1.0)
const GOLDEN := Color(1.0, 0.82, 0.35)
const BLOOD := Color(0.55, 0.06, 0.04, 0.95)
const SPARK := Color(1.0, 0.85, 0.45)
const EMBER := Color(1.0, 0.55, 0.18)
const ICE := Color(0.75, 0.92, 1.0)
const GAS := Color(0.5, 0.85, 0.3, 0.55)
const SMOKE := Color(0.32, 0.3, 0.3, 0.55)
const DUST := Color(0.62, 0.55, 0.43, 0.55)

var battle: Battle
var time := 0.0
var selected_spot := -1
var preview_kind := ""          # tower kind being previewed on selected_spot
var hero_selected := false
var show_rally_for: Battle.Tower = null
var aim_mode := ""              # "rain" | "reinforce" | "rally" while choosing a target
var aim_pos := Vector2(-999, -999)
var quality := 1.0              # 1 = full effects, 0.5 when the frame rate drops
var shake_request := 0.0        # read and cleared by the battle screen
var freeze_flash := 0.0         # read by the battle screen (screen-wide frost flash)

# particle: [sprite, pos, vel, t, life, s0, s1, color, grav, rot, spin, air]
var _parts: Array = []
var _decals: Array = []         # [sprite, pos, t, life, color, scale]
var _fx: Array = []             # [prefix, pos, t, scale, color]
var _falls: Array = []          # [sprite, pos, flip, t, kind, dir, fly, tint, size]
var _stuck: Array = []          # [pos, angle, t]
var _pops: Array = []           # [text, pos, t, color]
var _dmgs: Array = []           # [text, pos, t, color, size, drift, value, enemy id, pop t]
var _flag_t := {}               # flag key -> [planted time, position]
var _texts: Array = []          # per-frame text draw list, grouped by size
var _dmg_slot := {}             # enemy id -> [last time, slot] so rapid hits fan out
var _chains: Array = []         # [points, t]
var _beams: Array = []          # [from, to, t, colour, life, width]
var _pillars: Array = []        # [pos, t, colour]  rising light columns
var _hero_last := Vector2.ZERO
var _hero_moved_at := -1.0
var _slashes: Array = []        # [pos, facing, t, target]  the commander's glowing sword arcs
const SLASH_TIME := 0.26
const BLADE := Color(0.45, 0.8, 1.0)
var _builds := {}               # tower id -> [t, evolve branch]
var _steps := {}                # enemy id -> last walk frame (heavy footsteps)
var _font: Font
var _items: Array = []
var _emit_acc := 0.0
var _fps_low := 0.0
var _meteors: Array = []        # [target, t, fall time]  gold-spell fireballs in the air
var _spikes: Array = []         # [pos, t, life, scale]  frost-spell ice shards out of the ground
var village: Village            # the settlement inside the walls (built per battle)
var _village_for: Battle = null
var prof_draw_us := 0       # perf instrumentation (dev driver)
var prof_step_us := 0


func _ready() -> void:
	Atlas.ensure()
	_font = UiTheme.bold_font()


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


# ---------------------------------------------------------------- particles

func _part(spr: String, pos: Vector2, vel: Vector2, life: float, s0: float, s1: float, col: Color,
		grav := 0.0, spin := 0.0, air := true) -> void:
	if _parts.size() >= MAX_PARTS:
		return
	_parts.append([spr, pos, vel, 0.0, life, s0, s1, col, grav, randf() * TAU if spin != 0.0 else 0.0, spin, air])


func _burst(spr: String, pos: Vector2, n: int, speed: float, life: float, s0: float, s1: float, col: Color,
		grav := 0.0, spin := 0.0, up := 0.0) -> void:
	var cnt := maxi(1, int(round(n * quality)))
	for i in cnt:
		var a := randf() * TAU
		var v := Vector2(cos(a), sin(a) * 0.55) * speed * randf_range(0.45, 1.0) + Vector2(0, -up)
		_part(spr, pos, v, life * randf_range(0.7, 1.2), s0 * randf_range(0.8, 1.2), s1, col, grav, spin)


func _decal(spr: String, pos: Vector2, life: float, col := Color.WHITE, scale := 1.0) -> void:
	_decals.append([spr, pos, 0.0, life, col, scale])
	if _decals.size() > MAX_DECALS:
		_decals.pop_front()


func _fx_anim(prefix: String, pos: Vector2, scale := 1.0, col := Color.WHITE) -> void:
	_fx.append([prefix, pos, 0.0, scale, col])


## A layered explosion: white flash, ground shockwave, fireball, thrown earth,
## embers and smoke that hangs in the air. `k` scales the whole thing.
func _explode(p: Vector2, k: float, hot: bool, chunk := Color(0.62, 0.55, 0.46)) -> void:
	_part("flare", p + Vector2(0, -10 * k), Vector2.ZERO, 0.13, 0.9 * k, 1.9 * k, Color(1.0, 0.94, 0.75))
	_part("glow", p + Vector2(0, -8 * k), Vector2.ZERO, 0.45, 2.2 * k, 1.2 * k, Color(1.0, 0.6, 0.22, 0.75))
	_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.38, 0.15 * k, 1.05 * k, Color(1.0, 0.9, 0.7, 0.8), 0.0, 0.0, false)
	_fx_anim("dust", p + Vector2(0, 6), 1.5 * k)
	_fx_anim("blast", p + Vector2(0, 6), 0.95 * k)
	_burst("p_chunk", p, int(9 * k), 170.0 * k, 0.8, 1.0 * k, 0.7, chunk, 560.0, 11.0, 170.0)
	_burst("p_dot", p + Vector2(0, -8), int((12 if hot else 6) * k), 190.0 * k, 0.7, 0.55, 0.12, EMBER, 180.0, 0.0, 120.0)
	for i in int(4 * k * quality) + 1:
		_part("p_puff%d" % (i % 3), p + Vector2(randf_range(-16, 16) * k, -14 * k), Vector2(randf_range(-22, 22), randf_range(-46, -22)),
				randf_range(1.0, 1.7), 0.6 * k, 1.7 * k, Color(SMOKE, 0.5), -8.0, randf_range(-0.8, 0.8))


func _impact_by_material(mat: String, p: Vector2, dir: Vector2, strength := 1.0) -> void:
	match mat:
		"armor":
			for i in int(4 * strength * quality) + 1:
				var v := (dir.rotated(randf_range(-1.2, 1.2)) * -1.0 + Vector2(0, -0.4)) * randf_range(70, 150)
				_part("p_spark", p, v, 0.18, 0.6, 0.3, SPARK, 260.0)
		"feather":
			_burst("p_feather", p, int(4 * strength), 50.0, 0.9, 1.0, 0.8, Color.WHITE, 40.0, 4.0, 20.0)
		_:
			for i in int(3 * strength * quality) + 1:
				var v := (dir.rotated(randf_range(-0.7, 0.7)) + Vector2(0, -0.6)) * randf_range(40, 110)
				_part("p_drop", p, v, 0.45, 0.8, 0.5, BLOOD, 380.0)
			if randf() < 0.35 * strength:
				_decal("d_splat%d" % (randi() % 3), p + Vector2(randf_range(-6, 6), 12), 6.0, Color(1, 1, 1, 0.85), 0.7)


## Consumes simulation events: visual side (effects) only.
func on_event(e: Dictionary) -> void:
	match e["t"]:
		"fx":
			var n: String = e["n"]
			if n == "stuck":
				_stuck.append([e["p"], e.get("a", 0.0), 0.0])
				if _stuck.size() > MAX_STUCK:
					_stuck.pop_front()
				_burst("p_puff0", e["p"], 1, 10.0, 0.4, 0.25, 0.5, DUST)
			elif n == "fall":
				_impact_by_material("flesh", e["p"] + Vector2(0, -12), Vector2.UP, 1.5)
				_fx_anim("dust", e["p"], 0.8)
			else:
				_on_fx(n, e)
		"miss":
			_pops.append(["ıska", e["p"] + Vector2(randf_range(-8, 8), -50), 0.2, Color(0.82, 0.82, 0.78)])
		"level_up":
			var lp: Vector2 = e["p"]
			_burst("p_glint", lp + Vector2(0, -30), 18, 110.0, 1.0, 1.2, 0.2, GOLDEN, -40.0, 0.0, 60.0)
			_part("shock", lp + Vector2(0, 4), Vector2.ZERO, 0.6, 0.2, 1.4, Color(1, 0.85, 0.4, 0.8), 0.0, 0.0, false)
			_pops.append(["SEVİYE %d" % int(e["n"]), lp + Vector2(0, -64), 0.0, GOLDEN])
		"tower_stun":
			var tp: Vector2 = e["p"]
			_burst("p_chunk", tp + Vector2(0, -40), 12, 150.0, 0.8, 1.0, 0.7, Color(0.75, 0.7, 0.62), 480.0, 10.0, 120.0)
			_fx_anim("dust", tp + Vector2(0, -10), 1.4)
			shake_request = maxf(shake_request, 4.0)
		"built":
			_builds[e["id"]] = [0.0, e["evolve"]]
			var p: Vector2 = e["p"]
			_fx_anim("dust", p + Vector2(-18, 2), 1.1)
			_fx_anim("dust", p + Vector2(18, 4), 1.1)
			_burst("p_chunk", p + Vector2(0, -20), 8, 90.0, 0.7, 0.9, 0.7, Color(0.8, 0.7, 0.55), 420.0, 8.0, 120.0)
			if e["evolve"] != "":
				var col := _branch_color(e["evolve"])
				_burst("p_glint", p + Vector2(0, -50), 16, 120.0, 0.9, 1.2, 0.2, col, -30.0, 0.0, 40.0)
				_burst("p_dot", p + Vector2(0, -30), 24, 90.0, 1.2, 1.0, 0.2, col, -60.0, 0.0, 60.0)
				shake_request = maxf(shake_request, 3.0)
		"hit":
			_on_hit(e)
		"chain":
			_chains.append([e["pts"], -0.25 if e.get("big", false) else 0.0])   # the hero's bolt lingers
			if e.get("big", false):
				shake_request = maxf(shake_request, 3.0)
				for cp in e["pts"]:
					_burst("p_spark", cp, 4, 150.0, 0.25, 0.8, 0.2, Color(0.8, 0.9, 1.0), 0.0)
		"slash":
			_slashes.append([e["p"], int(e["f"]), 0.0, e["to"]])
			if _slashes.size() > 6:
				_slashes.pop_front()
			var tp: Vector2 = e["to"]
			_burst("p_spark", tp, 5, 170.0, 0.22, 0.8, 0.2, Color(0.75, 0.92, 1.0), 0.0)
			_burst("p_glint", tp, 2, 40.0, 0.3, 0.9, 0.1, BLADE)
		"heal_beam":
			_beams.append([e["from"], e["to"], 0.0, HEAL, 0.4, 7.0])
			var hp2: Vector2 = e["to"]
			_burst("p_glint", hp2, 5, 50.0, 0.7, 0.9, 0.2, HEAL, -50.0, 0.0, 30.0)
			_burst("p_glint", e["from"], 3, 30.0, 0.4, 0.7, 0.2, HOLY, -30.0)
			if int(e.get("a", 0)) > 0:
				_pops.append(["+%d" % int(e["a"]), hp2 + Vector2(randf_range(-6, 6), -20), 0.0, HEAL])
		"hero_skill":
			var sp: Vector2 = e["p"]
			_pops.append([UiTheme.upper(String(e["name"])) + "!", sp + Vector2(0, -78), 0.0, GOLDEN, 24])
			_part("shock", sp + Vector2(0, 2), Vector2.ZERO, 0.5, 0.2, 1.1, Color(1, 0.85, 0.4, 0.85), 0.0, 0.0, false)
			_burst("p_glint", sp + Vector2(0, -34), 10, 90.0, 0.7, 1.0, 0.2, GOLDEN, -40.0, 0.0, 40.0)
			if battle.hero_star:   # starred commander: a golden column and a second ring
				_pillars.append([sp, 0.0, GOLDEN])
				_part("shock", sp + Vector2(0, 2), Vector2.ZERO, 0.7, 0.3, 1.7, Color(1, 0.8, 0.3, 0.7), 0.0, 0.0, false)
				_burst("p_glint", sp + Vector2(0, -50), 14, 140.0, 0.9, 1.1, 0.2, Color(1, 0.95, 0.7), -60.0, 0.0, 60.0)
		"freeze":
			shake_request = maxf(shake_request, 4.0)
			freeze_flash = 1.0
			for en in battle.enemies:
				if en.alive:
					var ep := en.pos + (Vector2(0, -26) if en.flying else Vector2(0, -14))
					_burst("p_shard", ep, 6, 90.0, 0.6, 0.8, 0.3, ICE, 260.0, 10.0, 60.0)
					_burst("p_glint", ep, 4, 50.0, 0.8, 1.0, 0.2, ICE, -20.0, 0.0, 20.0)
		"gs":
			_on_gold_spell(e)
		"hermit":
			var hp3: Vector2 = e["p"]
			match String(e["n"]):
				"out":
					_pops.append(["MÜNZEVİ ŞİFACI", hp3 + Vector2(0, -70), 0.0, HEAL, 20])
					_fx_anim("dust", hp3 + Vector2(0, 6), 1.0)
					_burst("p_glint", hp3 + Vector2(0, -30), 10, 60.0, 0.9, 1.0, 0.2, HEAL, -40.0, 0.0, 30.0)
				"charge":
					_pops.append(["FEDA!", hp3 + Vector2(0, -64), 0.0, Color(1.0, 0.85, 0.6), 18])
				"fell":
					_burst("p_glint", hp3 + Vector2(0, -20), 12, 40.0, 1.2, 1.0, 0.2, HOLY, -60.0, 0.0, 20.0)
					_pillars.append([hp3, 0.0, HOLY])
				"in":
					_fx_anim("dust", hp3 + Vector2(0, 6), 0.9)
		"die":
			_on_die(e)
		"gold":
			if int(e["a"]) >= 15:
				_pops.append(["+%d" % e["a"], e["p"] + Vector2(0, -40), 0.0, UiTheme.GOLD])
		"dmg":
			_on_dmg(e)
		"leak":
			_pops.append(["-%d" % e["a"], e["p"] + Vector2(-20, -30), 0.0, Color("#ff6b5a")])
			_ensure_village()
			village.on_leak()
			var gp: Vector2 = village.gate + Vector2(30, 0)
			_burst("p_puff2", gp, int(8 * quality) + 2, 50.0, 1.4, 0.6, 1.6, SMOKE, -60.0, 0.5, 40.0)
			_burst("p_dot", gp, int(10 * quality) + 2, 120.0, 0.7, 0.7, 0.2, Color(1.0, 0.55, 0.15), -30.0, 0.0, 80.0)


const METEOR_FROM := Vector2(-260, -560)


## Gold spells: lightning from the sky, a falling fireball, a blizzard,
## mercenaries marching in, the war horn.
func _on_gold_spell(e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	match String(e["n"]):
		"meteor_fall":
			_meteors.append([p, 0.0, float(e["d"])])
		"meteor":
			shake_request = maxf(shake_request, 7.0)
			_explode(p, 2.1, true, Color(0.4, 0.31, 0.26))
			for i in 7:   # burning debris thrown to the edge of the crater
				var fa := TAU * (i + randf() * 0.6) / 7.0
				_fx_anim("fburst", p + Vector2(cos(fa), sin(fa) * 0.55) * randf_range(46, 84) + Vector2(0, 6), randf_range(0.6, 0.95))
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.5, 0.3, 2.0, Color(1.0, 0.6, 0.25, 0.9), 0.0, 0.0, false)
			_pillars.append([p, 0.0, Color(1.0, 0.55, 0.2)])
			_decal("d_crack", p + Vector2(0, 6), 9.0, Color.WHITE, 1.9)
		"bolt":
			shake_request = maxf(shake_request, 6.0)
			freeze_flash = maxf(freeze_flash, 0.35)
			_sky_bolt(p)
			_fx_anim("spark", p + Vector2(0, -6), 2.0)
			_burst("p_chunk", p, int(8 * quality) + 2, 150.0, 0.6, 0.8, 0.5, Color(0.4, 0.36, 0.32), 420.0, 8.0, 100.0)
			_pillars.append([p, 0.0, Color(0.6, 0.8, 1.0)])
			_burst("p_spark", p, int(18 * quality) + 4, 260.0, 0.35, 1.0, 0.2, Color(0.85, 0.93, 1.0), 0.0)
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.4, 0.2, 1.4, Color(0.7, 0.85, 1.0, 0.9), 0.0, 0.0, false)
			_decal("d_scorch", p + Vector2(0, 8), 6.0, Color(1, 1, 1, 0.8), 0.9)
		"frost":
			var r: float = e.get("r", 120.0)
			var life: float = float(e.get("t2", 3.0)) + 0.4
			_spikes.append([p, 0.0, life, 1.25])
			for i in int(9 * quality) + 3:   # a ring of shards out to the edge of the blast
				var ang := TAU * (i + randf() * 0.5) / (int(9 * quality) + 3)
				var d := r * randf_range(0.35, 0.9)
				_spikes.append([p + Vector2(cos(ang), sin(ang) * 0.55) * d, -randf() * 0.12, life - randf() * 0.6, randf_range(0.55, 0.95)])
			for en in battle.enemies:   # every frozen enemy gets its own clump
				if en.alive and not en.flying and en.pos.distance_to(p) <= r:
					_spikes.append([en.pos + Vector2(0, 2), -0.05, life, 0.8 + 0.3 * float(en.def["size"]) * 0.5])
			if _spikes.size() > 60:
				_spikes = _spikes.slice(_spikes.size() - 60)
			shake_request = maxf(shake_request, 4.0)
			freeze_flash = maxf(freeze_flash, 0.6)
			_decal("d_frost", p + Vector2(0, 6), 7.0, Color.WHITE, r / 34.0)
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.6, 0.3, r / 42.0, Color(0.7, 0.9, 1.0, 0.9), 0.0, 0.0, false)
			for i in int(10 * quality) + 4:
				var a := randf() * TAU
				var q := p + Vector2(cos(a), sin(a) * 0.6) * randf() * r
				_burst("p_shard", q + Vector2(0, -20), 2, 110.0, 0.7, 0.9, 0.3, ICE, 300.0, 10.0, 70.0)
				_part("p_glint", q + Vector2(0, -60), Vector2(randf_range(-30, 30), 120), 0.6, 1.0, 0.3, ICE)
		"merc":
			_pillars.append([p, 0.0, GOLDEN])
			shake_request = maxf(shake_request, 2.5)
			_burst("p_chunk", p, int(8 * quality) + 2, 120.0, 0.5, 0.8, 0.4, Color(0.5, 0.42, 0.32), 380.0, 8.0, 80.0)
			_burst("p_glint", p + Vector2(0, -30), 14, 100.0, 0.8, 1.0, 0.2, GOLDEN, -40.0, 0.0, 50.0)
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.5, 0.2, 1.3, Color(1, 0.8, 0.35, 0.85), 0.0, 0.0, false)
			_fx_anim("dust", p + Vector2(0, 10), 1.6)
		"horn":
			_pops.append(["SAVAŞ BORUSU!", p + Vector2(0, -80), 0.0, GOLDEN, 26])
			shake_request = maxf(shake_request, 2.0)
			_part("shock", p, Vector2.ZERO, 0.9, 0.5, 6.0, Color(1, 0.82, 0.4, 0.7), 0.0, 0.0, false)
			for t in battle.towers:
				_part("shock", t.pos + Vector2(0, 2), Vector2.ZERO, 0.7, 0.2, 1.3, Color(1, 0.8, 0.35, 0.9), 0.0, 0.0, false)
				_burst("p_glint", t.pos + Vector2(0, -40), 5, 70.0, 0.7, 1.0, 0.2, GOLDEN, -40.0)


## A forked bolt from the sky onto p: a jagged main trunk and two side branches.
func _sky_bolt(p: Vector2) -> void:
	var top := p + Vector2(randf_range(-60, 60), -430)
	var pts: Array = [top]
	for i in range(1, 6):
		var k := i / 6.0
		pts.append(top.lerp(p, k) + Vector2(randf_range(-26, 26), 0))
	pts.append(p)
	_chains.append([pts, -0.32])
	for j in 2:
		var from: Vector2 = pts[2 + j * 2]
		var to := from + Vector2(randf_range(40, 90) * (1 if j == 0 else -1), randf_range(50, 110))
		_chains.append([[from, from.lerp(to, 0.5) + Vector2(randf_range(-12, 12), 0), to], -0.2])


func _on_fx(n: String, e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	match n:
		"enrage":
			_burst("p_dot", p + Vector2(0, -24), 12, 90.0, 0.6, 0.8, 0.2, Color(1.0, 0.2, 0.1), -40.0, 0.0, 40.0)
			_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.4, 0.1, 0.7, Color(1, 0.25, 0.15, 0.8), 0.0, 0.0, false)
		"burrow":
			_fx_anim("dust", p, 1.2)
			_burst("p_chunk", p, 10, 110.0, 0.6, 0.8, 0.6, Color(0.55, 0.42, 0.3), 420.0, 8.0, 90.0)
			_decal("d_crack", p + Vector2(0, 4), 5.0, Color(1, 1, 1, 0.8), 0.6)
		"raise":
			_burst("p_chunk", p, 6, 70.0, 0.5, 0.6, 0.5, Color(0.5, 0.42, 0.32), 380.0, 8.0, 70.0)
			_burst("p_glint", p + Vector2(0, -10), 8, 40.0, 0.9, 1.0, 0.2, ARCANE, -50.0)
			_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.6, 0.1, 0.45, Color(0.7, 0.4, 1.0, 0.7), 0.0, 0.0, false)
		"blink":
			_burst("p_glint", p + Vector2(0, -30), 18, 120.0, 0.6, 1.2, 0.2, Color(0.55, 1.0, 0.5), -20.0, 0.0, 30.0)
			_burst("p_puff2", p + Vector2(0, -20), 6, 40.0, 1.0, 0.6, 1.5, Color(0.3, 0.5, 0.25, 0.6), -15.0)
			_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.45, 0.2, 1.0, Color(0.5, 1.0, 0.45, 0.8), 0.0, 0.0, false)
		"warcry", "warcry_e":
			var col := GOLDEN if n == "warcry" else Color(1.0, 0.3, 0.2)
			var r := float(e.get("r", 120.0))
			_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.55, 0.2, r / 64.0, Color(col, 0.85), 0.0, 0.0, false)
			_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.75, 0.1, r / 80.0, Color(col, 0.5), 0.0, 0.0, false)
			_burst("p_dot", p + Vector2(0, -30), 10, 80.0, 0.6, 0.7, 0.2, col, -40.0)
			shake_request = maxf(shake_request, 2.0)
		"pierce":
			_burst("p_glint", p, 12, 80.0, 0.5, 1.2, 0.2, Color(1.0, 0.95, 0.7), 0.0, 0.0, 20.0)
			_part("glow", p, Vector2.ZERO, 0.35, 1.4, 0.4, Color(1.0, 0.9, 0.5, 0.9), 0.0, 0.0, true)
		"volley":
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.9, 0.3, 1.3, Color(0.85, 1.0, 0.6, 0.7), 0.0, 0.0, false)
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.6, 1.3, 1.0, Color(0.85, 1.0, 0.6, 0.5), 0.0, 0.0, false)
		"icering":
			var r3 := float(e.get("r", 100.0))
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.5, 0.2, r3 / 60.0, Color(0.75, 0.92, 1.0, 0.95), 0.0, 0.0, false)
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.8, 0.1, r3 / 75.0, Color(1, 1, 1, 0.6), 0.0, 0.0, false)
			for i in 16:
				var ang := TAU * i / 16.0
				var q := p + Vector2(cos(ang), sin(ang) * 0.55) * r3 * 0.8
				_burst("p_shard", q, 2, 90.0, 0.7, 1.1, 0.5, Color.WHITE, 300.0, 10.0, 50.0)
			_burst("p_glint", p, 20, r3 * 1.6, 0.9, 1.0, 0.2, ICE, 0.0, 0.0, 10.0)
			_decal("d_frost", p + Vector2(0, 6), 1.8, Color(1, 1, 1, 0.7), r3 / 40.0)
			freeze_flash = maxf(freeze_flash, 0.35)
			shake_request = maxf(shake_request, 3.0)
		"sanctuary":
			var r4 := float(e.get("r", 140.0))
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 0.7, 0.2, r4 / 62.0, Color(HEAL, 0.9), 0.0, 0.0, false)
			_part("shock", p + Vector2(0, 4), Vector2.ZERO, 1.0, r4 / 62.0, r4 / 70.0, Color(HOLY, 0.6), 0.0, 0.0, false)
			_part("glow", p + Vector2(0, -10), Vector2.ZERO, 0.9, 0.5, r4 / 30.0, Color(0.7, 1.0, 0.55, 0.35), 0.0, 0.0, false)
			_pillars.append([p, 0.0, HOLY])
			for u in battle.units:
				if u.alive and u.pos.distance_to(p) <= r4:
					_fx_anim("heal", u.pos + Vector2(0, -16), 1.0)
					_burst("p_glint", u.pos + Vector2(0, -20), 4, 40.0, 0.9, 0.9, 0.2, HEAL, -60.0)
		"revive":
			_pillars.append([p, 0.0, Color(1.0, 0.95, 0.75)])
			_burst("p_glint", p + Vector2(0, -20), 14, 70.0, 1.0, 1.1, 0.2, HOLY, -80.0, 0.0, 30.0)
			_part("shock", p + Vector2(0, 2), Vector2.ZERO, 0.6, 0.1, 0.7, Color(HOLY, 0.9), 0.0, 0.0, false)
		"bulwark":
			_burst("p_glint", p + Vector2(0, -24), 14, 70.0, 0.8, 1.1, 0.2, Color(0.7, 0.85, 1.0), -30.0)
			_part("shock", p + Vector2(0, -18), Vector2.ZERO, 0.5, 0.2, 0.6, Color(0.7, 0.85, 1.0, 0.9), 0.0, 0.0, true)
		"block":
			for i in 3:
				_part("p_spark", p + Vector2(0, -22), Vector2.from_angle(randf() * TAU) * randf_range(60, 120), 0.18,
						0.6, 0.3, Color(0.75, 0.9, 1.0), 200.0)
		"whirl":
			_part("shock", p + Vector2(0, -6), Vector2.ZERO, 0.3, 0.2, 0.75, Color(1, 0.9, 0.85, 0.75), 0.0, 0.0, false)
			_burst("p_spark", p + Vector2(0, -14), 6, 140.0, 0.2, 0.6, 0.2, SPARK)
		"icelock":
			var from: Vector2 = e.get("from", p + Vector2(0, -80))
			_chains.append([[from, p], 0.0])
			_burst("p_shard", p, 14, 120.0, 0.7, 1.2, 0.6, Color.WHITE, 300.0, 10.0, 70.0)
			_burst("p_glint", p, 8, 60.0, 0.9, 1.0, 0.1, ICE)
			_part("shock", p + Vector2(0, 10), Vector2.ZERO, 0.5, 0.1, 0.8, Color(0.7, 0.9, 1.0, 0.8), 0.0, 0.0, false)
			_decal("d_frost", p + Vector2(0, 8), 3.5, Color.WHITE, 1.2)
		"static":
			var r2 := float(e.get("r", 150.0))
			_part("shock", p, Vector2.ZERO, 0.35, 0.3, r2 / 64.0, Color(0.6, 0.8, 1.0, 0.7), 0.0, 0.0, false)
			_burst("p_spark", p + Vector2(0, -60), 10, 180.0, 0.25, 0.7, 0.2, Color(0.8, 0.9, 1.0))
		"split":
			_burst("p_chunk", p + Vector2(0, -8), 10, 120.0, 0.6, 0.8, 0.6, Color(0.2, 0.2, 0.24), 420.0, 10.0, 90.0)
			_burst("p_drop", p + Vector2(0, -8), 6, 80.0, 0.5, 0.7, 0.4, Color(0.4, 0.5, 0.2, 0.9), 380.0)
		_:
			if FX_FRAMES.has(n):
				_fx_anim(n, p)


## Where a floating number is right now (it rises quickly, then hangs).
func _dmg_pos(d: Array) -> Vector2:
	var k: float = d[2] / DMG_TIME
	return d[1] + Vector2(d[5] * k, -30.0 * (1.0 - pow(1.0 - minf(k * 1.6, 1.0), 3.0)))


func _dmg_size(txt: String, fs: int) -> Vector2:
	return Vector2(txt.length() * fs * 0.6 + 4.0, fs * 0.92)


## A place for a new number of the given size near `want` that covers no other
## number; INF when the whole neighbourhood is taken.
func _dmg_place(want: Vector2, sz: Vector2) -> Vector2:
	for o in DMG_PLACES:
		var c := want + Vector2(o.x * sz.x, o.y * sz.y)
		var free := true
		for d in _dmgs:
			if d[2] > DMG_TIME * 0.75:
				continue
			var q := _dmg_pos(d)
			var os := _dmg_size(d[0], d[4])
			if absf(q.x - c.x) * 2.0 < sz.x + os.x and absf(q.y - c.y) * 2.0 < sz.y + os.y:
				free = false
				break
		if free:
			return c
	return Vector2.INF


## Floating damage number above the enemy that was hit: one per hit, each in a
## free place beside the others. When there is no room left, the hit is added to
## that enemy's newest number of the same colour, so the digits stay readable.
func _on_dmg(e: Dictionary) -> void:
	var id := int(e["id"])
	var kind: String = e["c"]
	var amount := int(e["a"])
	var col: Color = DMG_COLORS.get(kind, DMG_COLORS["phys"])
	if e.get("crit", false):
		_on_crit(e, amount)
		return
	var dot: bool = e.get("dot", false)
	var size := 14 if dot else (22 if e.get("big", false) else 18)
	if e.get("hero", false):
		size += 4
		col = col.lerp(Color(1.0, 0.95, 0.75), 0.35)
	var merge: Array = []
	for d in _dmgs:
		if d[7] == id and d[3] == col and d[2] < (0.45 if dot else 0.3):
			merge = d
	var at := Vector2.INF
	if merge.is_empty() or not dot:   # burn / poison ticks always run together
		var top := -62.0 if e.get("fly", false) else -48.0
		at = _dmg_place(e["p"] + Vector2(randf_range(-3, 3), top), _dmg_size(str(amount), size))
	if at == Vector2.INF:
		if not merge.is_empty():
			merge[6] += amount
			merge[0] = str(merge[6])
			merge[8] = 0.0   # re-pop; its age keeps running, so it still fades on time
			merge[4] = mini(25, merge[4] + 1)
			return
		if dot:
			return   # a full screen has no room for small ticks of a new enemy
		at = e["p"] + Vector2(randf_range(-16, 16), -84.0)
	_dmgs.append([str(amount), at, 0.0, col, size, 0.0, amount, id, 0.0])
	var cap := MAX_DMG if quality >= 1.0 else MAX_DMG / 2
	if _dmgs.size() > cap:
		_dmgs.remove_at(0)


## A critical hit: a large red number with a bang, never merged with others,
## and a short red flash on the enemy.
func _on_crit(e: Dictionary, amount: int) -> void:
	var top := -92.0 if e.get("fly", false) else -78.0   # above the ordinary numbers
	var size := 31 if e.get("hero", false) else 28
	var p := _dmg_place(e["p"] + Vector2(randf_range(-6, 6), top), _dmg_size("%d!" % amount, size))
	if p == Vector2.INF:
		p = e["p"] + Vector2(randf_range(-26, 26), top - 34.0)
	_dmgs.append(["%d!" % amount, p, 0.0, CRIT_COLOR, size, 0.0, amount, -1, 0.0])
	var cap := MAX_DMG if quality >= 1.0 else MAX_DMG / 2
	if _dmgs.size() > cap:
		_dmgs.remove_at(0)
	var at: Vector2 = e["p"] + Vector2(0, -22 if not e.get("fly", false) else -40)
	_part("glow", at, Vector2.ZERO, 0.22, 0.6, 1.1, Color(1.0, 0.2, 0.1, 0.8), 0.0, 0.0, true)
	if quality >= 1.0:
		_burst("p_glint", at, 6, 120.0, 0.3, 0.9, 0.2, Color(1.0, 0.35, 0.2), 0.0, 0.0, 10.0)


func _branch_color(b: String) -> Color:
	return {"fire": Color(1, 0.55, 0.2), "frost": Color(0.6, 0.85, 1.0), "guard": Color(0.85, 0.9, 1.0),
		"blade": Color(1.0, 0.4, 0.3), "storm": Color(0.6, 0.8, 1.0), "venom": Color(0.6, 1.0, 0.4),
		"naphtha": Color(1.0, 0.5, 0.15), "crusher": Color(0.9, 0.85, 0.7)}.get(b, Color.WHITE)


func _on_hit(e: Dictionary) -> void:
	var p: Vector2 = e["p"]
	var mat: String = e.get("m", "flesh")
	var dir := Vector2.from_angle(float(e.get("a", 0.0)))
	match e["n"]:
		"arrow", "sling", "hero_arrow":
			_impact_by_material(mat, p, dir)
		"hero_bolt":
			_fx_anim("spark", p, 1.1, Color(0.6, 0.85, 1.0))
			_burst("p_glint", p, 5, 70.0, 0.4, 0.8, 0.1, Color(0.6, 0.85, 1.0), 0.0)
		"hero_holy":
			_fx_anim("spark", p, 1.0, HOLY)
			_burst("p_glint", p, 4, 60.0, 0.5, 0.8, 0.1, HOLY, -30.0)
		"hero_pierce":
			_fx_anim("spark", p, 1.6, Color(1.0, 0.95, 0.7))
			_burst("p_spark", p, 10, 200.0, 0.3, 0.9, 0.2, Color(1.0, 0.9, 0.6), 0.0)
			_part("shock", p, Vector2.ZERO, 0.35, 0.2, 0.9, Color(1, 0.95, 0.75, 0.9), 0.0, 0.0, true)
			_impact_by_material(mat, p, dir, 1.6)
			shake_request = maxf(shake_request, 3.0)
		"fire_arrow":
			_part("flare", p, Vector2.ZERO, 0.1, 0.3, 0.6, Color(1.0, 0.8, 0.4))
			_fx_anim("fburst", p + Vector2(0, 6), 0.75)
			_burst("p_dot", p, 6, 80.0, 0.5, 0.45, 0.1, EMBER, -40.0)
			_impact_by_material(mat, p, dir, 0.5)
		"ice_arrow":
			_burst("p_shard", p, 7, 110.0, 0.5, 1.0, 0.6, Color.WHITE, 300.0, 10.0, 60.0)
			_burst("p_glint", p, 3, 30.0, 0.5, 0.9, 0.1, ICE)
			_part("shock", p + Vector2(0, 10), Vector2.ZERO, 0.3, 0.05, 0.4, Color(0.7, 0.9, 1.0, 0.6))
		"bolt":
			_part("flare", p, Vector2.ZERO, 0.12, 0.35, 0.8, Color(0.85, 0.7, 1.0))
			_fx_anim("spark", p, 1.1)
			_burst("p_glint", p, 4, 70.0, 0.4, 0.7, 0.1, ARCANE)
		"storm":
			_part("flare", p, Vector2.ZERO, 0.1, 0.4, 0.8, Color(0.8, 0.92, 1.0))
			_fx_anim("spark", p, 1.0, Color(0.7, 0.85, 1.0))
			_burst("p_spark", p, 5, 140.0, 0.2, 0.7, 0.2, Color(0.8, 0.9, 1.0), 0.0)
		"stone", "boulder", "firepot":
			var big: bool = e["n"] == "boulder"
			var bk := 1.25 if big else 0.95
			if e["n"] == "firepot":
				_explode(p, 1.0, true)
			else:   # a stone: earth and rubble thrown up, no fire
				_part("flare", p + Vector2(0, -4), Vector2.ZERO, 0.1, 0.5 * bk, 1.0 * bk, Color(1.0, 0.95, 0.8, 0.9))
				_part("shock", p + Vector2(0, 6), Vector2.ZERO, 0.4, 0.15, 1.0 * bk, Color(1.0, 0.94, 0.8, 0.75), 0.0, 0.0, false)
				_fx_anim("dust", p + Vector2(0, 8), 1.7 * bk)
				_burst("p_chunk", p, 15 if big else 10, 175.0 * bk, 0.8, 1.2 * bk, 0.8, Color(0.72, 0.66, 0.57), 560.0, 11.0, 180.0)
				_burst("p_puff1", p + Vector2(0, 0), 7, 70.0 * bk, 1.0, 0.5 * bk, 1.5 * bk, DUST, -10.0, 0.0, 30.0)
			_decal("d_crack" if big else "d_scorch", p + Vector2(0, 8), 7.0)
			shake_request = maxf(shake_request, 5.5 if big else 3.0)
		"flask":
			_fx_anim("splash", p + Vector2(0, 6))
			_burst("p_puff2", p, 6, 40.0, 1.4, 0.6, 1.6, GAS, -12.0)
			_burst("p_shard", p, 5, 90.0, 0.4, 0.7, 0.5, Color(0.8, 1.0, 0.7), 300.0, 10.0, 40.0)
			_decal("d_goo", p + Vector2(0, 8), 4.5)


func _on_die(e: Dictionary) -> void:
	var k: String = e["k"]
	var p: Vector2 = e["p"]
	var cause: String = e.get("c", "")
	var mat: String = e.get("m", "flesh")
	var dir: Vector2 = e.get("d", Vector2.ZERO)
	if dir == Vector2.ZERO:
		dir = Vector2(-float(e["f"]), 0)
	var tint := Color(0.82, 0.8, 0.78)
	match cause:
		"burn":
			tint = Color(0.52, 0.44, 0.4)
			_burst("p_dot", p + Vector2(0, -16), 10, 70.0, 0.9, 0.6, 0.1, EMBER, -50.0, 0.0, 30.0)
			_burst("p_puff0", p + Vector2(0, -18), 4, 20.0, 1.3, 0.5, 1.3, SMOKE, -30.0)
		"frost":
			tint = Color(0.7, 0.88, 1.15)
			_burst("p_shard", p + Vector2(0, -16), 12, 130.0, 0.6, 1.1, 0.6, Color.WHITE, 340.0, 10.0, 80.0)
		"poison":
			tint = Color(0.6, 0.78, 0.5)
			_burst("p_puff2", p + Vector2(0, -12), 5, 30.0, 1.4, 0.5, 1.4, GAS, -15.0)
	var size := float(battle.defs["enemies"][k]["size"]) if battle != null else 1.0
	_impact_by_material(mat, p + Vector2(0, -14 * size), dir, 1.6)
	if e.get("fly", false):
		_falls.append([k + "_w2", p + Vector2(0, -26), e["f"] < 0, 0.0, k, dir, true, tint, size])
		_burst("p_feather", p + Vector2(0, -26), 6, 60.0, 1.1, 1.0, 0.8, Color.WHITE, 40.0, 5.0, 30.0)
		return
	var spr := k + "_h" if HUMANS.has(k) else k + "_dead"
	_falls.append([spr, p, e["f"] < 0, 0.0, k, dir, false, tint, size])
	if size >= 1.4:
		_fx_anim("dust", p + Vector2(dir.x * 30 * size, 0), 1.0 + size * 0.4)
		shake_request = maxf(shake_request, 2.0 * size)


func step_visuals(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	_step_visuals(dt)
	prof_step_us += Time.get_ticks_usec() - t0


func _ensure_village() -> void:
	if _village_for != battle:
		_village_for = battle
		village = Village.new(battle)


## Smoke from a burning (hot) or smouldering house.
func village_smoke(p: Vector2, hot: bool) -> void:
	if not hot and quality < 1.0 and randf() < 0.5:
		return
	var c := Color(0.22, 0.2, 0.19, 0.6) if hot else Color(0.35, 0.33, 0.32, 0.4)
	_part("p_puff2", p, Vector2(randf_range(-6, 10), randf_range(-38, -26)), randf_range(2.0, 3.0),
		0.5, 1.8 if hot else 1.3, c, -4.0, randf_range(-0.6, 0.6))
	if hot and randf() < 0.5:
		_part("p_dot", p + Vector2(0, 8), Vector2(randf_range(-20, 20), randf_range(-70, -40)), 0.8,
			0.5, 0.1, Color(1.0, 0.6, 0.2), -20.0)


func _step_visuals(dt: float) -> void:
	for m in _meteors:
		m[1] += dt
		var k: float = clampf(m[1] / m[2], 0.0, 1.0)
		var mp: Vector2 = m[0] + METEOR_FROM * (1.0 - k)
		_part("flame", mp + Vector2(randf_range(-9, 9), randf_range(-9, 9)), Vector2(randf_range(-20, 0), -60), 0.38, 1.7, 0.5, Color.WHITE)
		if randf() < 0.7 * quality + 0.3:
			_part("p_dot", mp, Vector2(randf_range(-30, 30), randf_range(-30, 10)), 0.45, 1.1, 0.2, Color(1.0, 0.55, 0.15))
		if randf() < 0.35 * quality:
			_part("p_puff1", mp, Vector2(randf_range(-10, 10), -10), 0.8, 0.5, 1.2, SMOKE, -20.0)
	_meteors = _meteors.filter(func(m): return m[1] < m[2])
	for sp in _spikes:
		sp[1] += dt
		if sp[1] >= sp[2]:   # the ice shatters
			_burst("p_shard", sp[0] + Vector2(0, -14), int(5 * quality) + 1, 120.0, 0.6, 1.0, 0.4, Color.WHITE, 380.0, 10.0, 80.0)
	_spikes = _spikes.filter(func(sp): return sp[1] < sp[2])
	if battle != null:
		_ensure_village()
		village.step(dt, self)
	# quality scaling from the real frame rate
	var fps := Engine.get_frames_per_second()
	_fps_low = _fps_low + dt if fps > 0 and fps < 45 else maxf(0.0, _fps_low - dt * 0.5)
	quality = 0.5 if _fps_low > 1.0 else 1.0
	for f in _fx:
		f[2] += dt
	_fx = _fx.filter(func(f): return f[2] < FX_TIME[f[0]])
	for f in _falls:
		f[3] += dt
	_falls = _falls.filter(func(f): return f[3] < FALL_TIME + LIE_TIME + 0.8)
	# keep the field readable: the oldest bodies start fading once too many lie around
	var extra := _falls.size() - MAX_CORPSES
	for f in _falls:
		if extra <= 0:
			break
		if f[3] < FALL_TIME + LIE_TIME:
			f[3] = FALL_TIME + LIE_TIME
		extra -= 1
	for s in _stuck:
		s[2] += dt
	_stuck = _stuck.filter(func(s): return s[2] < STUCK_TIME)
	for p in _pops:
		p[2] += dt
	for d in _dmgs:
		d[2] += dt
		d[8] += dt
	_dmgs = _dmgs.filter(func(d): return d[2] < DMG_TIME)
	if _dmg_slot.size() > 200:
		_dmg_slot.clear()
	_pops = _pops.filter(func(p): return p[2] < 1.1)
	for c in _chains:
		c[1] += dt
	_chains = _chains.filter(func(c): return c[1] < 0.24)
	for bm in _beams:
		bm[2] += dt
	_beams = _beams.filter(func(bm): return bm[2] < bm[4])
	for sl in _slashes:
		sl[2] += dt
	_slashes = _slashes.filter(func(sl): return sl[2] < SLASH_TIME)
	for pl in _pillars:
		pl[1] += dt
	_pillars = _pillars.filter(func(pl): return pl[1] < 0.9)
	for d in _decals:
		d[2] += dt
	_decals = _decals.filter(func(d): return d[2] < d[3])
	for id in _builds.keys():
		_builds[id][0] += dt
		if _builds[id][0] > 1.2:
			_builds.erase(id)
	var alive: Array = []
	for p in _parts:
		p[3] += dt
		if p[3] >= p[4]:
			continue
		p[2].y += p[8] * dt
		p[2] *= 1.0 - minf(0.9, dt * 1.5)
		p[1] += p[2] * dt
		p[9] += p[10] * dt
		alive.append(p)
	_parts = alive
	if battle != null:
		_emit(dt)


## Continuous emitters: burning / poisoned enemies, tower ambience,
## projectile trails, fire zones, heavy footsteps.
func _emit(dt: float) -> void:
	var b := battle
	_emit_acc += dt
	var tick := _emit_acc >= 0.05
	if tick:
		_emit_acc = 0.0
	var q := quality
	for e in b.enemies:
		var top := Vector2(0, -16.0 * float(e.def["size"])) + (Vector2(0, -26) if e.flying else Vector2.ZERO)
		if tick and e.burn_t > 0.0 and randf() < 0.8 * q:
			_part("flame", e.pos + top + Vector2(randf_range(-6, 6), randf_range(-6, 8)), Vector2(0, -30), 0.4,
					0.55 * float(e.def["size"]), 0.2, Color.WHITE, -20.0)
		if tick and e.poison_t > 0.0 and randf() < 0.35 * q:
			_part("p_bubble", e.pos + top + Vector2(randf_range(-7, 7), 0), Vector2(0, -24), 0.7, 0.8, 1.2,
					Color(0.6, 1.0, 0.45, 0.85))
		if tick and e.slow_t > 0.0 and randf() < 0.25 * q:
			_part("p_glint", e.pos + top + Vector2(randf_range(-9, 9), randf_range(-9, 9)), Vector2.ZERO, 0.4, 0.8, 0.1, ICE)
		if tick and e.bleed_t > 0.0 and randf() < 0.3 * q:
			_part("p_drop", e.pos + top + Vector2(randf_range(-4, 4), 4), Vector2(randf_range(-10, 10), 0), 0.4,
					0.6, 0.4, BLOOD, 300.0)
		# heavy footsteps: dust puffs (and a light tremor for the boss)
		if HEAVY.has(e.kind) and e.blocker == null and e.stun_t <= 0.0 and not e.under:
			var fr := _gait(e.anim * 22.0, e.kind, float(e.def["size"])) / 4   # one plant per half cycle
			if _steps.get(e.id, -1) != fr:
				_steps[e.id] = fr
				_part("p_puff1", e.pos + Vector2(e.facing * 8.0, 2), Vector2(randf_range(-15, 15), -6), 0.6,
						0.3, 0.7, DUST, 0.0, 0.0, false)
				Sfx.play("step_heavy", 0.08, HEAVY[e.kind])
				if e.kind == "warlord" or e.kind == "giant":
					shake_request = maxf(shake_request, 1.2)
	if _steps.size() > 64:
		_steps.clear()
	for s in b.shots:
		if s.delay > 0.0:
			continue
		match s.kind:
			"fire_arrow":
				if randf() < 0.9 * q:
					_part("p_dot", s.pos, Vector2(randf_range(-10, 10), -10), 0.3, 0.5, 0.1, EMBER, -30.0)
			"ice_arrow":
				if randf() < 0.5 * q:
					_part("p_glint", s.pos, Vector2.ZERO, 0.3, 0.6, 0.1, ICE)
			"bolt":
				if randf() < 0.8 * q:
					_part("p_dot", s.pos, Vector2(randf_range(-12, 12), randf_range(-12, 12)), 0.3, 0.7, 0.1,
							Color(0.7, 0.5, 1.0, 0.8))
			"firepot":
				if randf() < 0.95 * q:
					_part("flame", s.pos + Vector2(randf_range(-3, 3), -2), Vector2(0, -14), 0.3, 0.8, 0.25, Color.WHITE)
				if randf() < 0.6 * q:
					_part("p_dot", s.pos, Vector2(randf_range(-20, 20), randf_range(-20, 5)), 0.4, 0.5, 0.1, EMBER, 60.0)
				if tick:
					_part("p_puff0", s.pos, Vector2(0, -10), 0.8, 0.45, 1.1, SMOKE)
			"stone", "boulder":
				if tick and randf() < 0.8 * q:
					_part("p_puff0", s.pos, Vector2(0, -4), 0.45, 0.25, 0.7, Color(0.75, 0.7, 0.62, 0.35))
			"hero_arrow", "hero_pierce":
				if b.hero_star and randf() < 0.8 * q:
					_part("p_glint", s.pos, Vector2(randf_range(-6, 6), randf_range(-6, 6)), 0.5, 0.9, 0.08, GOLDEN)
				if randf() < 0.95 * q:
					_part("p_glint", s.pos, Vector2(randf_range(-8, 8), randf_range(-8, 8)), 0.35, 0.7, 0.1,
							Color(1.0, 0.92, 0.55) if s.kind == "hero_pierce" else Color(0.75, 1.0, 0.55))
			"hero_bolt":
				if b.hero_star and randf() < 0.8 * q:
					_part("p_glint", s.pos, Vector2(randf_range(-10, 10), randf_range(-10, 10)), 0.5, 0.9, 0.08, GOLDEN)
				if randf() < 0.95 * q:
					_part("p_glint", s.pos, Vector2(randf_range(-14, 14), randf_range(-14, 14)), 0.35, 0.8, 0.1, Color(0.6, 0.85, 1.0))
			"hero_holy":
				if randf() < 0.9 * q:
					_part("p_glint", s.pos, Vector2(randf_range(-10, 10), randf_range(-14, 4)), 0.4, 0.8, 0.1, HOLY)
			"fire_rain":
				if randf() < 0.7 * q:
					_part("p_dot", s.pos, Vector2(randf_range(-10, 10), -10), 0.3, 0.5, 0.1, EMBER, -30.0)
			"flask":
				if randf() < 0.6 * q:
					_part("p_drop", s.pos, Vector2(randf_range(-8, 8), 10), 0.4, 0.55, 0.3, Color(0.55, 0.95, 0.35), 200.0)
				if tick:
					_part("p_puff0", s.pos, Vector2(0, -6), 0.6, 0.3, 0.8, GAS)
	for z in b.zones:
		if tick and randf() < 0.95 * q:
			var a := randf() * TAU
			var r := sqrt(randf()) * z.r
			_part("flame", z.pos + Vector2(cos(a) * r, sin(a) * r * 0.45), Vector2(0, -24), 0.5, 0.75, 0.25, Color.WHITE, -10.0)
		if tick and randf() < 0.3 * q:
			_part("p_puff0", z.pos + Vector2(randf_range(-z.r, z.r) * 0.6, -10), Vector2(0, -26), 1.2, 0.5, 1.4, SMOKE)
	if not tick:
		return
	for t in b.towers:
		var m: Dictionary = Atlas.meta.get(_tower_sprite(t), {})
		for em in m.get("emit", []):
			var p: Vector2 = t.pos + Vector2(em[0], em[1])
			match em[2]:
				"flame":
					if randf() < 0.85 * q:
						_part("flame", p + Vector2(randf_range(-2, 2), 2), Vector2(0, -18), 0.45, 0.55, 0.2, Color.WHITE, -10.0)
					if randf() < 0.2 * q:
						_part("p_dot", p, Vector2(randf_range(-12, 12), -40), 0.9, 0.35, 0.1, EMBER, -10.0)
				"flame_small":
					if randf() < 0.6 * q:
						_part("flame", p, Vector2(0, -14), 0.4, 0.35, 0.15, Color.WHITE)
				"ember":
					if randf() < 0.12 * q:
						_part("p_dot", p, Vector2(randf_range(-6, 6), -20), 1.0, 0.3, 0.1, EMBER, -8.0)
				"frost":
					if randf() < 0.12 * q:
						_part("p_glint", p + Vector2(randf_range(-6, 6), randf_range(-6, 6)), Vector2.ZERO, 0.6, 0.8, 0.1, ICE)
					if randf() < 0.08 * q:
						_part("p_dot", p, Vector2(randf_range(-8, 8), -12), 1.4, 0.35, 0.1, Color(0.85, 0.95, 1.0, 0.8), 6.0)
				"bubble":
					if randf() < 0.4 * q:
						_part("p_bubble", p + Vector2(randf_range(-8, 8), 0), Vector2(0, -14), 0.8, 0.7, 1.1,
								Color(0.6, 1.0, 0.45, 0.9))
				"gas":
					if randf() < 0.12 * q:
						_part("p_puff2", p, Vector2(randf_range(-6, 6), -16), 1.8, 0.35, 1.1, GAS, -4.0)
				"smoke":
					if randf() < 0.15 * q:
						_part("p_puff0", p, Vector2(randf_range(-4, 4), -20), 1.8, 0.3, 1.0, SMOKE, -4.0)


func clear_visuals() -> void:
	_fx.clear()
	_falls.clear()
	_stuck.clear()
	_pops.clear()
	_dmgs.clear()
	_dmg_slot.clear()
	_parts.clear()
	_decals.clear()
	_chains.clear()
	_beams.clear()
	_pillars.clear()
	_slashes.clear()
	_builds.clear()
	_village_for = null
	_meteors.clear()
	_spikes.clear()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if battle == null:
		return
	var t0 := Time.get_ticks_usec()
	_draw_all()
	prof_draw_us += Time.get_ticks_usec() - t0


func _draw_all() -> void:
	var b := battle
	# ---- ground layer
	for i in b.spots.size():
		if b.spot_tower[i] == null:
			var hl := i == selected_spot
			if b.is_gate_spot(i):
				# an empty gatehouse tower: a soft gold marker on its roof
				var pa := 0.35 + 0.2 * sin(time * 2.5 + i) + (0.3 if hl else 0.0)
				Atlas.draw(self, "ring", b.spots[i] + Vector2(0, -2), false, Color(1.0, 0.85, 0.45, pa), 0.34)
				Atlas.draw(self, "ic_archer", b.spots[i] + Vector2(0, -4), false, Color(1, 1, 1, 0.45 + (0.4 if hl else 0.0)), 0.28)
				continue
			Atlas.draw(self, "spot", b.spots[i], false, Color(1.3, 1.2, 0.95) if hl else Color.WHITE)
	for d in _decals:
		var a: float = clampf((d[3] - d[2]) / 1.0, 0.0, 1.0) * clampf(d[2] / 0.08, 0.0, 1.0)
		var dc: Color = d[4]
		Atlas.draw(self, d[0], d[1], false, Color(dc, dc.a * a), d[5])
	if village != null and _village_for == b:
		village.draw(self, time)
	if b.horn_t > 0.0:   # war horn: a pulsing golden ring under every tower
		var ha := (0.45 + 0.25 * sin(time * 6.0)) * clampf(b.horn_t / 1.0, 0.0, 1.0)
		for t in b.towers:
			Atlas.draw(self, "glow", t.pos + Vector2(0, -4), false, Color(1.0, 0.75, 0.3, ha * 0.6), 1.2)
			Atlas.draw(self, "ring", t.pos + Vector2(0, 2), false, Color(1.0, 0.85, 0.4, ha), 0.5)
	for m in _meteors:   # the shadow of the falling fireball grows on the ground
		var mk: float = clampf(m[1] / m[2], 0.0, 1.0)
		Atlas.draw(self, "shadow", m[0], false, Color(1, 1, 1, 0.3 + 0.5 * mk), 0.6 + 1.2 * mk)
		Atlas.draw(self, "ring", m[0], false, Color(1.0, 0.5, 0.2, 0.7 * (1.0 - mk) + 0.2), 1.3)
	for sp in _spikes:   # ice bursts out fast, then melts away in its last half-second
		var grow := clampf(sp[1] / 0.14, 0.0, 1.0)
		var fade := clampf((sp[2] - sp[1]) / 0.5, 0.0, 1.0)
		var sc: float = sp[3] * (0.35 + 0.65 * grow) * (1.0 + 0.12 * (1.0 - grow))
		Atlas.draw(self, "ice_spike", sp[0], false, Color(1, 1, 1, 0.92 * fade), sc)
	for z in b.zones:
		var za := clampf(z.t / 0.6, 0.0, 1.0)
		if z.kind == "poison":
			Atlas.draw(self, "d_goo", z.pos, false, Color(0.7, 1.0, 0.6, 0.75 * za), z.r / 30.0)
			Atlas.draw(self, "glow", z.pos, false, Color(0.4, 0.9, 0.25, 0.3 * za), z.r / 26.0)
		else:
			Atlas.draw(self, "d_scorch", z.pos, false, Color(1, 1, 1, za), z.r / 34.0)
			Atlas.draw(self, "glow", z.pos, false, Color(1.0, 0.45, 0.1, 0.35 * za), z.r / 26.0)
	for f in _falls:
		if f[3] >= FALL_TIME and not f[6]:
			_draw_fall(f)
	for s in _stuck:
		var a2: float = clampf((STUCK_TIME - s[2]) / 0.8, 0.0, 1.0)
		Atlas.draw(self, "stuck", s[0], cos(s[1]) < 0.0, Color(1, 1, 1, a2))
	for p in _parts:
		if not p[11]:
			_draw_part(p)
	_draw_rings()
	# shadows and frost under slowed enemies
	for e in b.enemies:
		if e.under:
			Atlas.draw(self, "mound_%d" % (int(e.anim) % 2), e.pos, e.facing < 0)
			continue
		var sc := float(e.def["size"]) * (0.55 if e.flying else 0.66)
		Atlas.draw(self, "shadow", e.pos + (Vector2(6, 4) if e.flying else Vector2(2, 1)), false,
				Color(1, 1, 1, 0.5 if e.flying else 0.8), sc)
		if e.slow_t > 0.0 and not e.flying:
			Atlas.draw(self, "d_frost", e.pos + Vector2(0, 2), false, Color(1, 1, 1, clampf(e.slow_t, 0, 0.9)),
					0.6 * float(e.def["size"]))
	for u in b.units:
		if u.alive:
			Atlas.draw(self, "shadow", u.pos + Vector2(2, 1), false, Color(1, 1, 1, 0.8), 0.72 if u.kind == "hero" else 0.6)
			if u.buff_t > 0.0:
				Atlas.draw(self, "glow", u.pos + Vector2(0, -4), false,
						Color(1.0, 0.75, 0.3, 0.35 + 0.15 * sin(time * 6.0 + u.id)), 0.7)
	if hero_selected and b.hero.alive:
		Atlas.draw(self, "sel", b.hero.pos, false, Color(1, 1, 1, 0.75 + 0.25 * sin(time * 6.0)), 0.9)
	# ---- y-sorted bodies
	_items.clear()
	for t in b.towers:
		_items.append([t.pos.y, 0, t])
	for u in b.units:
		if u.alive:
			_items.append([u.pos.y, 1, u])
	for e in b.enemies:
		if not e.flying and not e.under:
			_items.append([e.pos.y, 2, e])
	for f in _falls:
		if f[3] < FALL_TIME and not f[6]:
			_items.append([f[1].y, 3, f])
	_items.sort_custom(func(x, y): return x[0] < y[0])
	for it in _items:
		match it[1]:
			0: _draw_tower(it[2])
			1: _draw_unit(it[2])
			2: _draw_enemy(it[2])
			3: _draw_fall(it[2])
	for f in _falls:
		if f[6]:
			_draw_fall(f)
	for e in b.enemies:
		if e.flying:
			_draw_enemy(e)
	# ---- projectiles
	for s in b.shots:
		if s.delay > 0.0:
			continue
		_draw_shot(s)
	# ---- air particles, frame effects, lightning
	for p in _parts:
		if p[11]:
			_draw_part(p)
	for f in _fx:
		var prefix: String = f[0]
		var n: int = FX_FRAMES[prefix]
		var fi := mini(n - 1, int(f[2] / FX_TIME[prefix] * n))
		Atlas.draw(self, "%s_%d" % [prefix, fi], f[1], false, f[4], f[3])
	for c in _chains:
		_draw_chain(c[0], c[1])
	for m in _meteors:
		var mk2: float = clampf(m[1] / m[2], 0.0, 1.0)
		var mp2: Vector2 = m[0] + METEOR_FROM * (1.0 - mk2)
		Atlas.draw_seg(self, "beam", mp2 + METEOR_FROM.normalized() * 120.0, mp2, 30.0, Color(1.0, 0.45, 0.12, 0.45))
		Atlas.draw(self, "glow", mp2, false, Color(1.0, 0.5, 0.15, 0.8), 2.4)
		for j in 5:   # tongues of fire streaming back along its path
			var back := METEOR_FROM.normalized().rotated(0.34 * (j - 2))
			Atlas.draw_rot(self, "flame_%d" % (int(time * 18.0 + j * 2) % 6), mp2 - back * 6.0, back.angle() + PI * 0.5, Color.WHITE,
					2.3 - 0.3 * absf(j - 2))
		Atlas.draw_rot(self, "meteor", mp2, time * 5.0, Color.WHITE, 2.1)
	for bm in _beams:
		var ba: float = clampf(1.0 - bm[2] / bm[4], 0.0, 1.0)
		var bc: Color = bm[3]
		Atlas.draw_seg(self, "beam", bm[0], bm[1], bm[5] * 2.2, Color(bc, 0.35 * ba))
		Atlas.draw_seg(self, "beam", bm[0], bm[1], bm[5], Color(Color.WHITE.lerp(bc, 0.4), 0.9 * ba))
		Atlas.draw(self, "glow", bm[1], false, Color(bc, 0.6 * ba), 0.6)
	for sl in _slashes:
		_draw_slash(sl)
	for pl in _pillars:
		var pk: float = pl[1] / 0.9
		var pa := sin(pk * PI)
		var pc: Color = pl[2]
		var base: Vector2 = pl[0]
		Atlas.draw_seg(self, "beam", base + Vector2(0, 6), base + Vector2(0, -150 - 60 * pk), 46.0, Color(pc, 0.3 * pa))
		Atlas.draw_seg(self, "beam", base + Vector2(0, 6), base + Vector2(0, -140 - 60 * pk), 16.0, Color(1, 1, 1, 0.75 * pa))
		Atlas.draw(self, "glow", base, false, Color(pc, 0.55 * pa), 1.4)
	if aim_mode != "" and aim_pos.x > -900:
		var r := 72.0 if aim_mode == "rain" else 40.0
		if aim_mode.begins_with("gs:"):
			r = float(b.gs_def(aim_mode.substr(3)).get("r", 40.0))
		Atlas.draw(self, "ring", aim_pos, false, Color(1, 0.85, 0.5, 0.85), r / 64.0)
	# ---- health bars
	for e in b.enemies:
		if e.hp < e.max_hp and not e.under:
			var w := 24.0 * (1.6 if e.boss else (1.3 if float(e.def["size"]) > 1.3 else 1.0))
			var top := (84.0 if e.boss else (66.0 if float(e.def["size"]) > 1.3 else 48.0))
			if e.flying:
				top = 50.0
			var col := Color("#d8402e")
			if e.poison_t > 0.0:
				col = Color("#7cc43a")
			elif e.burn_t > 0.0:
				col = Color("#f08a24")
			elif e.slow_t > 0.0:
				col = Color("#5aa8e6")
			_bar(e.pos + Vector2(-w / 2, -top), w, e.hp / e.max_hp, col)
	for u in b.units:
		if u.alive and u.hp < u.max_hp:
			_bar(u.pos + Vector2(-10, -54 if u.kind == "hero" else -46), 20.0, u.hp / u.max_hp, Color("#5cc23c"))
	_draw_skill_meter()
	# ---- damage numbers and text pops (font: drawn last). Every font size and
	# outline lives in its own glyph texture, so all outlines are drawn first and
	# then all fills, each grouped by size: a handful of batches, not one per number.
	_texts.clear()
	for d in _dmgs:
		var k: float = d[2] / DMG_TIME
		var fs: int = d[4] + (5 if d[8] < 0.08 else 0)   # brief pop when the number appears or grows
		if d[3] == CRIT_COLOR and d[2] < 0.12:
			fs += 10 - int(d[2] * 60.0)               # a crit slams in large, then settles
		var a4 := clampf((1.0 - k) / 0.35, 0.0, 1.0)
		_texts.append([fs, _dmg_pos(d) - Vector2(60, 0), d[0], d[3], a4, 120])
	for p in _pops:
		var a3: float = clampf(1.0 - (p[2] - 0.6) / 0.5, 0.0, 1.0)
		var ps: int = p[4] if p.size() > 4 else 20
		_texts.append([ps, p[1] + Vector2(0, -24 * p[2]), p[0], p[3], a3, 60 if ps <= 20 else 320])
	if _texts.is_empty():
		return
	_texts.sort_custom(func(x, y): return x[0] < y[0])
	for tx in _texts:
		draw_string_outline(_font, tx[1], tx[2], HORIZONTAL_ALIGNMENT_CENTER, tx[5], tx[0], 5,
				Color(0.08, 0.04, 0.02, 0.9 * tx[4]))
	for tx in _texts:
		draw_string(_font, tx[1], tx[2], HORIZONTAL_ALIGNMENT_CENTER, tx[5], tx[0], Color(tx[3], tx[4]))


func _draw_part(p: Array) -> void:
	var k: float = p[3] / p[4]
	var s: float = lerpf(p[5], p[6], k)
	var col: Color = p[7]
	var a := col.a * clampf((1.0 - k) * 2.2, 0.0, 1.0)
	var spr: String = p[0]
	if spr == "flame":
		spr = "flame_%d" % mini(5, int(k * 6.0))
	if p[10] != 0.0:
		Atlas.draw_rot(self, spr, p[1], p[9], Color(col, a), s)
	else:
		Atlas.draw(self, spr, p[1], false, Color(col, a), s)


func _draw_fall(f: Array) -> void:
	var t: float = f[3]
	var k := clampf(t / FALL_TIME, 0.0, 1.0)
	var ease_k := 1.0 - pow(1.0 - k, 3.0)
	var fade := clampf(1.0 - (t - FALL_TIME - LIE_TIME) / 0.8, 0.0, 1.0)
	var tint: Color = f[7]
	var dir: Vector2 = f[5]
	var col := Color(1, 1, 1).lerp(tint, k)
	col.a = fade
	if f[6]:
		# flyer: drops out of the sky spinning, then lies flat
		if t < FALL_TIME * 1.5:
			var kk := clampf(t / (FALL_TIME * 1.5), 0.0, 1.0)
			Atlas.draw_rot(self, f[0], f[1] + Vector2(dir.x * 10 * kk, 26 * kk * kk), kk * 4.0, col)
		else:
			Atlas.draw(self, f[4] + "_dead", f[1] + Vector2(dir.x * 10, 26), f[2], col)
		return
	if HUMANS.has(f[4]):
		var side := signf(dir.x) if absf(dir.x) > 0.1 else (1.0 if f[2] else -1.0)
		var ang := side * 1.48 * ease_k
		var bounce := sin(clampf((t - FALL_TIME) / 0.18, 0.0, 1.0) * PI) * 0.06 if t > FALL_TIME else 0.0
		Atlas.draw_rot(self, f[0], f[1] + Vector2(side * 5.0 * ease_k * f[8], 0), ang - side * bounce, col, 1.0, f[2])
	else:
		Atlas.draw_ex(self, f[0], f[1], f[2], col, 1.0, lerpf(1.25, 1.0, ease_k))


func _draw_shot(s: Battle.Shot) -> void:
	var dir := Vector2.from_angle(s.angle)
	match s.kind:
		"arrow", "rain", "fire_arrow", "ice_arrow", "fire_rain":
			var spr: String = {"rain": "arrow", "fire_rain": "fire_arrow"}.get(s.kind, s.kind)
			Atlas.draw_rot(self, spr, s.pos - dir * 8.0, s.angle, Color(1, 1, 1, 0.22))
			Atlas.draw_rot(self, spr, s.pos, s.angle)
			if s.kind == "fire_arrow" or s.kind == "fire_rain":
				Atlas.draw(self, "glow", s.pos + dir * 8.0, false, Color(1, 0.5, 0.15, 0.6), 0.4)
		"bolt":
			# arcane bolt: bright core with a fading streak behind it
			Atlas.draw_seg(self, "beam", s.pos - dir * 26.0, s.pos, 10.0, Color(0.65, 0.45, 1.0, 0.45))
			Atlas.draw_seg(self, "beam", s.pos - dir * 14.0, s.pos, 4.0, Color(0.95, 0.9, 1.0, 0.9))
			Atlas.draw(self, "glow", s.pos, false, Color(0.75, 0.55, 1.0, 0.8), 0.85)
			Atlas.draw(self, "bolt", s.pos, false, Color.WHITE, 1.2)
		"sling":
			Atlas.draw_rot(self, "stone", s.pos, s.t * 14.0, Color(0.9, 0.85, 0.8), 0.6)
		"hero_arrow":
			# the huntress's arrow: a long green-gold streak, unlike any tower arrow
			Atlas.draw_seg(self, "beam", s.pos - dir * 54.0, s.pos, 9.0, Color(0.55, 1.0, 0.45, 0.28))
			Atlas.draw_seg(self, "beam", s.pos - dir * 30.0, s.pos, 3.5, Color(1.0, 1.0, 0.8, 0.85))
			Atlas.draw(self, "glow", s.pos, false, Color(0.7, 1.0, 0.5, 0.55), 0.55)
			Atlas.draw_rot(self, "arrow", s.pos, s.angle, Color(1.0, 1.0, 0.85), 1.35)
		"hero_pierce":
			Atlas.draw_seg(self, "beam", s.pos - dir * 60.0, s.pos, 14.0, Color(1.0, 0.85, 0.4, 0.4))
			Atlas.draw_seg(self, "beam", s.pos - dir * 40.0, s.pos, 5.0, Color(1.0, 1.0, 0.9, 0.95))
			Atlas.draw(self, "glow", s.pos, false, Color(1.0, 0.85, 0.45, 0.85), 0.9)
			Atlas.draw_rot(self, "arrow", s.pos, s.angle, Color(1.0, 0.95, 0.75), 1.5)
		"hero_bolt":
			Atlas.draw_seg(self, "beam", s.pos - dir * 30.0, s.pos, 12.0, Color(0.4, 0.7, 1.0, 0.45))
			Atlas.draw_seg(self, "beam", s.pos - dir * 16.0, s.pos, 5.0, Color(0.9, 0.97, 1.0, 0.95))
			Atlas.draw(self, "glow", s.pos, false, Color(0.45, 0.75, 1.0, 0.85), 0.95)
			Atlas.draw(self, "bolt", s.pos, false, Color(0.75, 0.9, 1.0), 1.1)
		"hero_holy":
			Atlas.draw_seg(self, "beam", s.pos - dir * 24.0, s.pos, 10.0, Color(1.0, 0.85, 0.4, 0.4))
			Atlas.draw(self, "glow", s.pos, false, Color(1.0, 0.85, 0.45, 0.9), 0.8)
			Atlas.draw(self, "p_glint", s.pos, false, Color(1, 1, 0.9), 1.2)
		"stone", "boulder", "firepot", "flask", "giant_rock":
			var k := clampf(s.t / s.dur, 0.0, 1.0)
			var big: float = {"stone": 1.7, "boulder": 2.0, "firepot": 1.45, "flask": 1.3, "giant_rock": 2.6}[s.kind]
			# ground shadow tracks the flight so the arc reads clearly
			Atlas.draw(self, "shadow", s.from.lerp(s.to, k) + Vector2(0, 40 * (1.0 - k)), false,
					Color(1, 1, 1, 0.3 + 0.35 * k), 0.3 * big)
			match s.kind:
				"firepot":
					Atlas.draw(self, "glow", s.pos, false, Color(1, 0.45, 0.1, 0.65), 1.1)
				"flask":
					Atlas.draw(self, "glow", s.pos, false, Color(0.45, 1.0, 0.3, 0.55), 0.9)
			Atlas.draw_rot(self, "boulder" if s.kind == "giant_rock" else s.kind, s.pos,
					s.t * (5.0 if s.kind == "boulder" or s.kind == "giant_rock" else 8.0), Color.WHITE, big)
			if s.kind == "firepot":
				Atlas.draw(self, "flame_%d" % (int(time * 14.0 + s.from.x) % 6), s.pos + Vector2(0, -6), false,
						Color.WHITE, 0.9)


func _draw_chain(pts: Array, t: float) -> void:
	var a := clampf(1.0 - t / 0.24, 0.0, 1.0)
	var flick := 0.6 + 0.4 * absf(sin(time * 60.0))
	for i in pts.size() - 1:
		var p0: Vector2 = pts[i]
		var p1: Vector2 = pts[i + 1]
		var prev := p0
		var nrm := (p1 - p0).orthogonal().normalized()
		var n := 5
		for j in range(1, n + 1):
			var q := p0.lerp(p1, float(j) / n)
			if j < n:
				q += nrm * randf_range(-9, 9)
			Atlas.draw_seg(self, "beam", prev, q, 12.0, Color(0.55, 0.75, 1.0, 0.55 * a * flick))
			Atlas.draw_seg(self, "beam", prev, q, 5.0, Color(0.95, 0.98, 1.0, a))
			prev = q
		Atlas.draw(self, "glow", p1, false, Color(0.6, 0.8, 1.0, 0.6 * a), 0.6)


## Above the commander: the icon of the skill closest to ready and its power bar.
## A full bar glows red and pulses until the skill fires.
func _draw_skill_meter() -> void:
	var b := battle
	if not b.hero.alive:
		return
	var ns: Array = b.next_skill()
	if ns[0] == "":
		return
	var k: float = ns[1]
	var full := k >= 1.0
	var top := b.hero.pos + Vector2(-20, -74)
	var pulse := 0.5 + 0.5 * sin(time * 9.0)
	var icon: String = b.hd["skills"][ns[0]].get("icon", "ic_hero")
	var w := 42.0
	var p := top + Vector2(13, -4)
	if full:   # ready: a red glow throbs behind the icon and the bar
		Atlas.draw(self, "glow", top, false, Color(1.0, 0.1, 0.05, 0.75 + 0.25 * pulse), 1.3 + 0.45 * pulse)
		Atlas.draw(self, "glow", p + Vector2(w * 0.5, 4), false, Color(1.0, 0.15, 0.05, 0.55 + 0.35 * pulse), 1.2)
		Atlas.rect(self, Rect2(p - Vector2(4, 4), Vector2(w + 8, 16)), Color(1.0, 0.12, 0.06, 0.35 + 0.45 * pulse))
		Atlas.draw(self, "ring", top, false, Color(1.0, 0.25, 0.15, 0.6 + 0.4 * pulse), 0.24 + 0.05 * pulse)
	Atlas.draw(self, "medal", top, false, Color.WHITE, 0.24)
	Atlas.draw(self, icon, top, false, Color.WHITE, 0.32)
	if b.hero_star:
		Atlas.draw(self, "glow", top + Vector2(-10, -11), false, Color(1, 0.85, 0.4, 0.7), 0.35)
		Atlas.draw(self, "ic_star", top + Vector2(-10, -11), false, Color.WHITE, 0.3)
	Atlas.rect(self, Rect2(p - Vector2(1.5, 1.5), Vector2(w + 3, 11)), Color(0.78, 0.6, 0.3, 0.95))   # brass rim
	Atlas.rect(self, Rect2(p, Vector2(w, 8)), Color(0.07, 0.05, 0.04, 0.95))
	var col := Color(1.0, 0.22 + 0.4 * pulse, 0.12) if full else Color(0.98, 0.74, 0.25)
	Atlas.rect(self, Rect2(p, Vector2(w * clampf(k, 0.0, 1.0), 8)), col)
	Atlas.rect(self, Rect2(p, Vector2(w * clampf(k, 0.0, 1.0), 3)), Color(1, 1, 1, 0.28))   # sheen
	for t in [0.25, 0.5, 0.75]:
		Atlas.rect(self, Rect2(p + Vector2(w * t, 0), Vector2(1, 8)), Color(0, 0, 0, 0.35))


func _draw_slash(sl: Array) -> void:
	var k: float = sl[2] / SLASH_TIME
	var f: float = float(sl[1])
	var c: Vector2 = sl[0] + Vector2(f * 8.0, -28)
	var head := clampf(k * 1.8, 0.0, 1.0)          # the blade sweeps down...
	var tail := clampf((k - 0.25) * 1.6, 0.0, 1.0)  # ...and the glowing wake follows
	var a0 := -2.1
	var a1 := 0.65
	var n := 9
	var prev := Vector2.ZERO
	for i in n + 1:
		var u := lerpf(tail, head, float(i) / n)
		var ang := lerpf(a0, a1, u)
		var q := c + Vector2(cos(ang) * f, sin(ang)) * 36.0
		if i > 0:
			var fade := (0.35 + 0.65 * float(i) / n) * (1.0 - k * 0.55)
			Atlas.draw_seg(self, "beam", prev, q, 26.0, Color(GOLDEN if battle.hero_star else BLADE, 0.38 * fade))
			Atlas.draw_seg(self, "beam", prev, q, 11.0, Color(BLADE.lightened(0.3), 0.85 * fade))
			Atlas.draw_seg(self, "beam", prev, q, 4.0, Color(1, 1, 1, fade))
		prev = q
	Atlas.draw(self, "glow", prev, false, Color(BLADE, 0.8 * (1.0 - k)), 0.75)
	Atlas.draw(self, "glow", prev, false, Color(1, 1, 1, 0.6 * (1.0 - k)), 0.3)


func _bar(p: Vector2, w: float, k: float, col: Color) -> void:
	Atlas.rect(self, Rect2(p - Vector2(1, 1), Vector2(w + 2, 5)), Color(0.08, 0.05, 0.03, 0.9))
	Atlas.rect(self, Rect2(p, Vector2(w * clampf(k, 0.0, 1.0), 3)), col)


func _draw_rings() -> void:
	var b := battle
	if selected_spot >= 0:
		var t: Battle.Tower = b.spot_tower[selected_spot]
		var kind := preview_kind if t == null else t.kind
		if kind != "":
			var r := b.tower_range(t) if t != null else float(b.defs["towers"][kind]["range"][0])
			Atlas.draw(self, "ring", b.spots[selected_spot], false, Color(1.0, 0.92, 0.6, 0.9), r / 64.0)
	if show_rally_for != null and is_instance_valid_tower(show_rally_for):
		var tr := b.tower_range(show_rally_for)
		Atlas.draw(self, "ring", show_rally_for.pos, false, Color(0.6, 0.85, 1.0, 0.9), tr / 64.0)
	for t in b.towers:
		if t.kind != "barracks":
			continue
		var walking := false
		for u in t.units:
			walking = walking or (u.alive and u.moving_order)
		if walking or selected_spot == t.spot or aim_mode == "rally":
			_draw_flag("flag", t.rally, t.id)
		else:
			_flag_t.erase(t.id)
	if b.hero.alive and b.hero.moving_order:
		_draw_flag("flag_hero", b.hero.home, -1)
	else:
		_flag_t.erase(-1)


## A flag planted where units were ordered to go; it drops in, then waves.
func _draw_flag(spr: String, p: Vector2, key: int) -> void:
	if not _flag_t.has(key) or _flag_t[key][1] != p:
		_flag_t[key] = [time, p]
	var age: float = time - float(_flag_t[key][0])
	var drop := clampf(age / 0.18, 0.0, 1.0)
	Atlas.draw(self, "shadow", p + Vector2(4, 1), false, Color(1, 1, 1, 0.5 * drop), 0.35)
	var sy := 1.0 + 0.04 * sin(time * 6.0)
	Atlas.draw_ex(self, spr, p + Vector2(0, -26.0 * (1.0 - drop)), false, Color(1, 1, 1, drop), 1.0, sy)


func is_instance_valid_tower(t: Battle.Tower) -> bool:
	return battle.towers.has(t)


func _tower_sprite(t: Battle.Tower) -> String:
	var base := "t_%s_%s" % [t.kind, t.branch] if t.level >= 3 else "t_%s_%d" % [t.kind, t.level]
	if t.kind == "catapult":
		var fired := t.cd > float(battle.tval(t, "rate")) - 0.9
		return base + ("_1" if fired else "_0")
	return base


func _draw_tower(t: Battle.Tower) -> void:
	if t.kind == "wall":
		_draw_wall(t)
		return
	var name := _tower_sprite(t)
	var flip := t.kind == "catapult" and t.aim.x < 0.0
	var hl := t.spot == selected_spot
	var mod := Color(1.15, 1.1, 1.0) if hl else Color.WHITE
	var bt: Array = _builds.get(t.id, [])
	if not bt.is_empty():
		var k := clampf(bt[0] / BUILD_TIME, 0.0, 1.0)
		if k < 1.0:
			# scaffold first, then the tower rises out of it with a small overshoot
			Atlas.draw(self, "scaffold", t.pos, false, Color(1, 1, 1, 1.0 - k * k))
			var rise := 1.0 + 2.70158 * pow(k - 1.0, 3) + 1.70158 * pow(k - 1.0, 2)
			Atlas.draw_ex(self, name, t.pos, flip, Color(1.4, 1.3, 1.1, k), lerpf(1.08, 1.0, k), maxf(0.05, rise))
			return
		var glow_k := clampf(1.0 - (bt[0] - BUILD_TIME) / 0.6, 0.0, 1.0)
		mod = mod.lerp(Color(1.6, 1.5, 1.25), glow_k * 0.6)
		if bt[1] != "":
			var col := _branch_color(bt[1])
			Atlas.draw_ex(self, "pillar", t.pos + Vector2(0, 10), false, Color(col, 0.7 * glow_k), 1.6, 1.6)
	if t.stun_t > 0.0:
		mod = mod * Color(0.7, 0.68, 0.66)
	Atlas.draw(self, name, t.pos, flip, mod)
	var m: Dictionary = Atlas.meta.get(name, {})
	if t.stun_t > 0.0:
		var top := Vector2(0, float(m.get("top", -70.0)) - 18.0)
		for i in 3:
			var a := time * 4.0 + i * TAU / 3.0
			Atlas.draw(self, "p_dot", t.pos + top + Vector2(cos(a) * 14, sin(a) * 4), false, Color(1, 0.95, 0.75, 0.95), 0.5)
	match t.kind:
		"archer":
			_draw_archers(t, float(m.get("top", -60.0)))
		"mage":
			_draw_mage_top(t, m)


## Wall archers stand on the painted gatehouse tower: no tower sprite, a
## brazier for each level above I and a flash of light when they arrive.
func _draw_wall(t: Battle.Tower) -> void:
	var bt: Array = _builds.get(t.id, [])
	if not bt.is_empty():
		var k := clampf(float(bt[0]) / 0.8, 0.0, 1.0)
		Atlas.draw(self, "glow", t.pos + Vector2(0, -14), false, Color(1.0, 0.85, 0.5, 0.8 * (1.0 - k)), 1.2)
	for i in t.level:
		var bp := t.pos + Vector2(-20.0 + 40.0 * i, 6.0)
		Atlas.draw(self, "glow", bp + Vector2(0, -6), false, Color(1.0, 0.6, 0.2, 0.45 + 0.15 * sin(time * 9.0 + i)), 0.45)
		Atlas.draw(self, "flame_%d" % (int(time * 12.0 + i * 3) % 6), bp, false, Color(1, 1, 1, 0.9), 0.32)
	if t.spot == selected_spot:
		Atlas.draw(self, "ring", t.pos + Vector2(0, -2), false, Color(1.0, 0.92, 0.6, 0.8), 0.4)
	_draw_archers(t, -4.0)


const ARCHER_X := {1: [0.0], 2: [-9.0, 9.0], 3: [-13.0, 13.0, 0.0]}


## 1, 2 or 3 archers on the roof, centred; each turns to its own target,
## draws and looses on its own rhythm. The middle one stands a step forward.
func _draw_archers(t: Battle.Tower, top: float) -> void:
	var kind := "base" if t.level < 3 else t.branch
	var n := clampi(battle.tower_count(t), 1, 3)
	var xs: Array = ARCHER_X[n]
	for i in n:
		var aim: Vector2 = t.sub_aim[i] if i < t.sub_aim.size() else t.aim
		var shot: float = t.sub_shot[i] if i < t.sub_shot.size() else 0.0
		var cd: float = t.sub_cd[i] if i < t.sub_cd.size() else 1.0
		var st := "idle"
		if shot > 0.16:
			st = "loose"
		elif t.has_target and (cd < 0.32 or shot > 0.0):
			st = "nock" if cd > 0.2 and shot <= 0.0 else "draw"
		var off := Vector2(xs[i], 2.0 if (n == 3 and i == 2) else -1.0)
		Atlas.draw(self, "archer_%s_%s" % [kind, st], t.pos + Vector2(0, top) + off, aim.x < 0.0)


func _draw_mage_top(t: Battle.Tower, m: Dictionary) -> void:
	var charge := clampf(1.0 - t.cd / 0.4, 0.0, 1.0) if t.has_target else 0.0
	for em in m.get("emit", []):
		var p: Vector2 = t.pos + Vector2(em[0], em[1])
		match em[2]:
			"orb", "orb_small":
				var pulse := 0.5 + 0.2 * sin(time * 3.0 + t.id) + 0.5 * charge + (0.4 if t.shot_t > 0.2 else 0.0)
				Atlas.draw(self, "glow", p, false, Color(0.7, 0.5, 1.0, clampf(pulse, 0, 1) * 0.7),
						0.6 if em[2] == "orb_small" else 0.8)
			"crystal":
				var bob := sin(time * 2.0 + t.id) * 3.0
				Atlas.draw(self, "glow", p + Vector2(0, bob), false, Color(0.7, 0.5, 1.0, 0.35 + 0.5 * charge), 0.9 + 0.4 * charge)
				Atlas.draw(self, "crystal", p + Vector2(0, bob + 10))
			"arc":
				var a := 0.35 + 0.65 * charge
				Atlas.draw(self, "glow", p, false, Color(0.6, 0.8, 1.0, a * (0.6 + 0.4 * sin(time * 30.0 + em[0]))), 0.5)
				if randf() < 0.25 + 0.6 * charge:
					var q := p + Vector2(randf_range(-14, 14), randf_range(-12, 4))
					Atlas.draw_seg(self, "beam", p, q, 4.0, Color(0.85, 0.93, 1.0, a))


## Walk frame (0..7) after `dist` world units on foot.
func _gait(dist: float, kind: String, size: float) -> int:
	return int(dist / float(GAIT_OF.get(kind, GAIT * size)) * 8.0) % 8


## Attack frames in the order a blow really happens: the weapon goes back just
## before it lands (a0), lands with the damage (a1) and swings through (a2).
func _blow_frame(attacking: float, next_in: float) -> String:
	if attacking > 0.0:
		return "_a1" if attacking > 0.13 else "_a2"
	return "_a0" if next_in > 0.0 and next_in < 0.26 else ""


func _draw_unit(u: Battle.Unit) -> void:
	var base := u.skin if u.kind == "hero" and u.skin != "" else u.kind
	if u.kind == "soldier":
		base = u.tower.branch if u.tower.level >= 3 else "soldier%d" % (u.tower.level + 1)
	var moving := u.target == null and u.pos.distance_to(u.home) > 3.0 or (u.target != null and u.attacking <= 0.0 and u.pos.distance_to(u.target.pos) > 30.0)
	if u.kind == "hero":
		# the commander walks only when it really moves: a ranged commander standing
		# at range with a target used to play its walk cycle between shots
		if u.pos.distance_squared_to(_hero_last) > 0.01:
			_hero_moved_at = time
		_hero_last = u.pos
		moving = time - _hero_moved_at < 0.12
	var blow := _blow_frame(u.attacking, u.atk_cd if u.target != null and not moving else 0.0)
	if u.kind == "hero" and battle.is_ranged_hero() and not moving and u.idle_t < 0.6 and u.attacking <= 0.0:
		blow = "_a0"   # hold the draw between shots
	var fr := base + blow
	if blow == "":
		fr = base + ("_w%d" % _gait(u.anim * 20.0 + u.id * 7.0, base, 1.0) if moving else "_i0")
	var mod := Color.WHITE
	if (u.kind == "militia" or u.kind == "merc") and u.life_t < 3.0:
		mod.a = 0.5 + 0.5 * absf(sin(time * 8.0))
	var lunge := Vector2(u.facing * 4.0 * sin(clampf(u.attacking / 0.3, 0.0, 1.0) * PI), 0) if u.attacking > 0.0 and not battle.is_ranged_hero() or u.attacking > 0.0 and u.kind != "hero" else Vector2.ZERO
	var star := u.kind == "hero" and battle.hero_star
	if star:   # starred commander: a slow golden aura at the feet
		var ap := 0.5 + 0.5 * sin(time * 3.0)
		Atlas.draw(self, "glow", u.pos + Vector2(0, -6), false, Color(1.0, 0.75, 0.25, 0.55 + 0.25 * ap), 1.05 + 0.2 * ap)
		Atlas.draw(self, "ring", u.pos + Vector2(0, 2), false, Color(1.0, 0.85, 0.4, 0.6 + 0.3 * ap), 0.3)
		Atlas.draw(self, "ring", u.pos + Vector2(0, 2), false, Color(1.0, 0.95, 0.7, 0.35 * (1.0 - ap)), 0.3 + 0.12 * ap)
	var breath := 1.0 + (0.012 * sin(time * 2.6 + u.id) if fr.ends_with("_i0") else 0.0)
	Atlas.draw_ex(self, fr, u.pos + lunge, u.facing < 0, mod, 1.0, breath)
	if star:
		Atlas.draw(self, "glow", u.pos + Vector2(0, -26), false, Color(1.0, 0.85, 0.45, 0.16), 0.75)
	if u.shield > 0.0:
		var sa := clampf(u.shield / 80.0, 0.35, 1.0)
		Atlas.draw(self, "glow", u.pos + Vector2(0, -20), false, Color(0.55, 0.75, 1.0, 0.3 * sa), 1.1)
		Atlas.draw(self, "ring", u.pos + Vector2(0, -20), false, Color(0.75, 0.9, 1.0, (0.5 + 0.2 * sin(time * 4.0)) * sa), 0.42)


func _draw_enemy(e: Battle.Enemy) -> void:
	var blocked := e.blocker != null
	var fr: String
	if e.hit_flash > 0.05 and e.attacking <= 0.0 and (not e.boss or e.hit_flash > 0.09):
		fr = e.kind + "_h"   # flinch on the frames right after a hit
	elif e.flying:
		fr = e.kind + "_w%d" % (int(time * (15.0 if e.kind == "crow" else 11.0) * maxf(0.3, e.speed_mul()) + e.id) % 8)
	elif e.attacking > 0.0 or blocked:
		var blow := _blow_frame(e.attacking, e.atk_cd if e.stun_t <= 0.0 else 0.0)
		fr = e.kind + (blow if blow != "" else "_i0")
	elif e.stun_t > 0.0:
		fr = e.kind + "_i0"
	else:
		fr = e.kind + "_w%d" % _gait(e.anim * 22.0, e.kind, float(e.def["size"]))
	var mod := Color.WHITE
	if e.frozen_t > 0.0:
		mod = Color(0.62, 0.86, 1.45)
	elif e.burn_t > 0.0:
		mod = Color(1.25, 0.82 + 0.1 * sin(time * 20.0 + e.id), 0.62)
	elif e.poison_t > 0.0:
		mod = Color(0.78, 1.12, 0.68)
	elif e.slow_t > 0.0:
		mod = Color(0.72, 0.9, 1.35)
	if e.enraged or e.haste_t > 0.0:
		mod = mod * Color(1.3, 0.78, 0.7)
	if e.hit_flash > 0.0:
		mod = Color(1.3, 1.2, 1.15) if e.boss else Color(1.75, 1.6, 1.5)
	var kick := e.hit_dir * 3.0 * (e.hit_flash / 0.12) * (0.5 if e.boss else 1.0)
	var pos := e.pos + kick + (Vector2(0, -26) if e.flying else Vector2.ZERO)
	if e.spawn_t > 0.0:
		# rising out of the ground: sinks in from below and fades in
		var k := clampf(e.spawn_t / 0.9, 0.0, 1.0)
		mod = Color(0.8, 0.7, 1.0, 1.0 - k)
		pos.y += 16.0 * k
		fr = e.kind + "_h"
	if e.def.has("regen") and e.hp < e.max_hp and battle.time - e.last_hit > 2.0 and e.burn_t <= 0.0 \
			and e.poison_t <= 0.0:
		Atlas.draw(self, "glow", e.pos + Vector2(0, -20), false, Color(0.4, 1.0, 0.4, 0.25 + 0.1 * sin(time * 5.0)), 0.9)
	if fr.ends_with("_i0"):
		Atlas.draw_ex(self, fr, pos, e.facing < 0, mod, 1.0, 1.0 + 0.012 * sin(time * 2.6 + e.id))
	else:
		Atlas.draw(self, fr, pos, e.facing < 0, mod)
	if e.stun_t > 0.0:
		var top := Vector2(0, -34.0 * float(e.def["size"]))
		for i in 3:
			var a := time * 5.0 + i * TAU / 3.0
			Atlas.draw(self, "p_dot", e.pos + top + Vector2(cos(a) * 9, sin(a) * 3), false, Color(1, 0.95, 0.75, 0.9), 0.4)
