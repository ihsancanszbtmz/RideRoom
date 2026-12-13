class_name BattleView
extends Node2D
## Draws the whole battle from the single atlas in one _draw() pass:
## ground decals, y-sorted towers/units/enemies, projectiles, effects and
## health bars. Text (gold popups) is drawn last so sprites stay batched.

const FX_FRAMES := {"blast": 6, "dust": 5, "spark": 4, "heal": 4}
const FX_TIME := {"blast": 0.55, "dust": 0.5, "spark": 0.3, "heal": 0.6}
const CORPSE_TIME := 2.6
const STUCK_TIME := 3.0
const MAX_STUCK := 80

var battle: Battle
var time := 0.0
var selected_spot := -1
var preview_kind := ""          # tower kind being previewed on selected_spot
var hero_selected := false
var show_rally_for: Battle.Tower = null
var aim_mode := ""              # "rain" | "reinforce" | "rally" while choosing a target
var aim_pos := Vector2(-999, -999)

var _fx: Array = []             # [prefix, pos, t]
var _corpses: Array = []        # [sprite, pos, flip, t]
var _stuck: Array = []          # [pos, angle, t]
var _pops: Array = []           # [text, pos, t, color]
var _font: Font
var _items: Array = []


func _ready() -> void:
	Atlas.ensure()
	_font = UiTheme.bold_font()


func _process(delta: float) -> void:
	time += delta
	queue_redraw()


## Consumes simulation events: visual side (effects) only.
func on_event(e: Dictionary) -> void:
	match e["t"]:
		"fx":
			var n: String = e["n"]
			if n == "stuck":
				_stuck.append([e["p"], e.get("a", 0.0), 0.0])
				if _stuck.size() > MAX_STUCK:
					_stuck.pop_front()
			elif n == "fall":
				_fx.append(["dust", e["p"], 0.0])
			else:
				_fx.append([n, e["p"], 0.0])
		"die":
			var k: String = e["k"]
			_corpses.append([k + "_dead", e["p"], e["f"] < 0, 0.0])
			_fx.append(["dust", e["p"], 0.0])
		"gold":
			if int(e["a"]) >= 15:
				_pops.append(["+%d" % e["a"], e["p"] + Vector2(0, -36), 0.0, UiTheme.GOLD])
		"leak":
			_pops.append(["-%d" % e["a"], e["p"] + Vector2(-20, -30), 0.0, Color("#ff6b5a")])


func step_visuals(dt: float) -> void:
	for f in _fx:
		f[2] += dt
	_fx = _fx.filter(func(f): return f[2] < FX_TIME[f[0]])
	for c in _corpses:
		c[3] += dt
	_corpses = _corpses.filter(func(c): return c[3] < CORPSE_TIME)
	for s in _stuck:
		s[2] += dt
	_stuck = _stuck.filter(func(s): return s[2] < STUCK_TIME)
	for p in _pops:
		p[2] += dt
	_pops = _pops.filter(func(p): return p[2] < 1.1)


func clear_visuals() -> void:
	_fx.clear()
	_corpses.clear()
	_stuck.clear()
	_pops.clear()


func _draw() -> void:
	if battle == null:
		return
	var b := battle
	# ---- ground layer
	for i in b.spots.size():
		if b.spot_tower[i] == null:
			var hl := i == selected_spot
			Atlas.draw(self, "spot", b.spots[i], false, Color(1.25, 1.15, 0.9) if hl else Color.WHITE)
	for c in _corpses:
		var a: float = clampf(1.0 - (c[3] - CORPSE_TIME * 0.6) / (CORPSE_TIME * 0.4), 0.0, 1.0)
		if Atlas.has(c[0]):
			Atlas.draw(self, c[0], c[1], c[2], Color(1, 1, 1, a))
	for s in _stuck:
		var a2: float = clampf((STUCK_TIME - s[2]) / 0.8, 0.0, 1.0)
		Atlas.draw(self, "stuck", s[0], cos(s[1]) < 0.0, Color(1, 1, 1, a2))
	_draw_rings()
	# shadows
	for e in b.enemies:
		var sc := float(e.def["size"]) * (0.55 if e.flying else 0.62)
		Atlas.draw(self, "shadow", e.pos + (Vector2(4, 4) if e.flying else Vector2.ZERO), false,
				Color(1, 1, 1, 0.55 if e.flying else 0.8), sc)
	for u in b.units:
		if u.alive:
			Atlas.draw(self, "shadow", u.pos, false, Color(1, 1, 1, 0.8), 0.7 if u.kind == "hero" else 0.55)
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
		if not e.flying:
			_items.append([e.pos.y, 2, e])
	_items.sort_custom(func(x, y): return x[0] < y[0])
	for it in _items:
		match it[1]:
			0: _draw_tower(it[2])
			1: _draw_unit(it[2])
			2: _draw_enemy(it[2])
	for e in b.enemies:
		if e.flying:
			_draw_enemy(e)
	# ---- projectiles
	for s in b.shots:
		if s.delay > 0.0:
			continue
		match s.kind:
			"arrow", "rain":
				Atlas.draw_rot(self, "arrow", s.pos, s.angle)
			"bolt":
				Atlas.draw(self, "glow", s.pos, false, Color(0.75, 0.55, 1.0, 0.7), 0.7)
				Atlas.draw(self, "bolt", s.pos)
			"stone":
				var k := clampf(s.t / s.dur, 0.0, 1.0)
				Atlas.draw(self, "shadow", s.from.lerp(s.to, k) + Vector2(0, 30 * (1.0 - k)), false,
						Color(1, 1, 1, 0.5), 0.3)
				Atlas.draw_rot(self, "stone", s.pos, s.t * 8.0)
	# ---- effects
	for f in _fx:
		var prefix: String = f[0]
		var n: int = FX_FRAMES[prefix]
		var fi := mini(n - 1, int(f[2] / FX_TIME[prefix] * n))
		Atlas.draw(self, "%s_%d" % [prefix, fi], f[1])
	if aim_mode != "" and aim_pos.x > -900:
		var r := 72.0 if aim_mode == "rain" else 40.0
		Atlas.draw(self, "ring", aim_pos, false, Color(1, 0.85, 0.5, 0.85), r / 64.0)
	# ---- health bars
	for e in b.enemies:
		if e.hp < e.max_hp:
			var w := 22.0 * (1.6 if e.boss else (1.25 if float(e.def["size"]) > 1.3 else 1.0))
			var top := (64.0 if e.boss else (54.0 if float(e.def["size"]) > 1.3 else 40.0))
			if e.flying:
				top = 34.0
			_bar(e.pos + Vector2(-w / 2, -top), w, e.hp / e.max_hp, Color("#d8402e"))
	for u in b.units:
		if u.alive and u.hp < u.max_hp:
			_bar(u.pos + Vector2(-10, -46 if u.kind == "hero" else -40), 20.0, u.hp / u.max_hp, Color("#5cc23c"))
	# ---- text pops (font: drawn last)
	for p in _pops:
		var a3: float = clampf(1.0 - (p[2] - 0.6) / 0.5, 0.0, 1.0)
		var pos: Vector2 = p[1] + Vector2(0, -24 * p[2])
		draw_string_outline(_font, pos, p[0], HORIZONTAL_ALIGNMENT_CENTER, 60, 20, 5, Color(0.1, 0.06, 0.03, a3))
		draw_string(_font, pos, p[0], HORIZONTAL_ALIGNMENT_CENTER, 60, 20, Color(p[3], a3))


func _bar(p: Vector2, w: float, k: float, col: Color) -> void:
	Atlas.rect(self, Rect2(p - Vector2(1, 1), Vector2(w + 2, 5)), Color(0.08, 0.05, 0.03, 0.9))
	Atlas.rect(self, Rect2(p, Vector2(w * clampf(k, 0.0, 1.0), 3)), col)


func _draw_rings() -> void:
	var b := battle
	if selected_spot >= 0:
		var t: Battle.Tower = b.spot_tower[selected_spot]
		var kind := preview_kind if t == null else t.kind
		var lvl := 0 if t == null else t.level
		if kind != "":
			var r := float(b.defs["towers"][kind]["range"][lvl])
			Atlas.draw(self, "ring", b.spots[selected_spot], false, Color(1.0, 0.92, 0.6, 0.9), r / 64.0)
	if show_rally_for != null and is_instance_valid_tower(show_rally_for):
		var tr := b.tower_range(show_rally_for)
		Atlas.draw(self, "ring", show_rally_for.pos, false, Color(0.6, 0.85, 1.0, 0.9), tr / 64.0)
	for t in b.towers:
		if t.kind == "barracks" and (selected_spot == t.spot or aim_mode == "rally"):
			Atlas.draw(self, "flag", t.rally)


func is_instance_valid_tower(t: Battle.Tower) -> bool:
	return battle.towers.has(t)


func _draw_tower(t: Battle.Tower) -> void:
	var name := "t_%s_%d" % [t.kind, t.level]
	var flip := false
	if t.kind == "catapult":
		var rate := float(battle.defs["towers"]["catapult"]["rate"][t.level])
		var fired := t.cd > rate - 0.9
		name = "t_catapult_%d_%d" % [t.level, 1 if fired else 0]
		flip = t.aim.x < 0.0
	var hl := t.spot == selected_spot
	Atlas.draw(self, name, t.pos, flip, Color(1.18, 1.12, 1.0) if hl else Color.WHITE)
	if t.kind == "archer":
		var top: float = Atlas.meta[name]["top"]
		var fr := "archer_1" if t.shot_t > 0.12 else "archer_0"
		Atlas.draw(self, fr, t.pos + Vector2(0, top), t.aim.x < 0.0)
	elif t.kind == "mage":
		var top2: float = Atlas.meta[name]["top"]
		var pulse := 0.55 + 0.25 * sin(time * 3.0 + t.id) + (0.4 if t.shot_t > 0.0 else 0.0)
		Atlas.draw(self, "glow", t.pos + Vector2(0, top2 + 4), false, Color(0.7, 0.5, 1.0, clampf(pulse, 0, 1) * 0.6), 0.9)
		if t.level == 2:
			var bob := sin(time * 2.0 + t.id) * 3.0
			Atlas.draw(self, "crystal", t.pos + Vector2(0, top2 - 8 + bob))


func _unit_frame(base: String, moving: bool, anim: float, attacking: float) -> String:
	if attacking > 0.0:
		return base + ("_a1" if attacking > 0.15 else "_a0")
	if moving:
		return base + "_w%d" % (int(anim) % 4)
	return base + "_w0"


func _draw_unit(u: Battle.Unit) -> void:
	var base := u.kind
	if u.kind == "soldier":
		base = "soldier%d" % (u.tower.level + 1)
	var moving := u.target == null and u.pos.distance_to(u.home) > 3.0 or (u.target != null and u.attacking <= 0.0 and u.pos.distance_to(u.target.pos) > 30.0)
	var fr := _unit_frame(base, moving, u.anim, u.attacking)
	var mod := Color.WHITE
	if u.kind == "militia" and u.life_t < 3.0:
		mod.a = 0.5 + 0.5 * absf(sin(time * 8.0))
	Atlas.draw(self, fr, u.pos, u.facing < 0, mod)


func _draw_enemy(e: Battle.Enemy) -> void:
	var blocked := e.blocker != null
	var fr: String
	if e.flying:
		fr = e.kind + "_w%d" % (int(time * 9.0 + e.id) % 4)
	elif e.attacking > 0.0:
		fr = e.kind + ("_a1" if e.attacking > 0.15 else "_a0")
	elif blocked:
		fr = e.kind + "_w0"
	else:
		fr = e.kind + "_w%d" % (int(e.anim) % 4)
	var mod := Color(1.6, 1.35, 1.3) if e.hit_flash > 0.0 else Color.WHITE
	var pos := e.pos + (Vector2(0, -26) if e.flying else Vector2.ZERO)
	Atlas.draw(self, fr, pos, e.facing < 0, mod)
