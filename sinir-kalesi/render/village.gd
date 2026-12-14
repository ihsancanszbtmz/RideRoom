class_name Village
extends RefCounted
## The village inside the castle walls (the courtyard right of the gate).
## Each map lays its cottages, well and haystacks out differently; villagers
## stroll between doors, the well and the street. Every life the castle loses
## burns its share of the village: with 20 lives, losing 6 (30%) leaves about
## 30% of the houses burnt out and 30% of the villagers dead. Houses nearest
## the gate burn first; smoke keeps rising from the ruins. Purely visual.

const X0 := 1286.0         # courtyard, world units (the wall's inner face is at gate.x + 10)
const X1 := 1430.0
const COLS := [1318.0, 1398.0]
const ROW_STEP := 76.0

class House:
	var pos := Vector2.ZERO
	var v := 0               # sprite variant 0..2
	var burn_t := -1.0       # seconds since it caught fire (-1 = whole)
	var smoke_cd := 0.0

class Folk:
	var pos := Vector2.ZERO
	var to := Vector2.ZERO
	var v := "vil_a"
	var speed := 20.0
	var wait := 0.0
	var walked := 0.0
	var face := 1
	var dead_t := -1.0       # seconds since falling (-1 = alive)
	var panic := 0.0

var b: Battle
var gate := Vector2(1262, 360)
var houses: Array[House] = []
var props: Array = []          # [sprite, pos]
var folk: Array[Folk] = []
var spots: Array[Vector2] = [] # places villagers walk to
var ruin := 0.0                # share of the village destroyed, never goes back down
var rng := RandomNumberGenerator.new()


func _init(p_battle: Battle) -> void:
	b = p_battle
	if b.level.has("gate"):
		gate = Vector2(b.level["gate"][0], b.level["gate"][1])
	rng.seed = 7919 * int(b.level.get("id", 1)) + 13
	_lay_out()


## Houses on a two-column grid either side of the street that runs in from the
## gate; which slots get a cottage, a haystack or nothing changes per map.
func _lay_out() -> void:
	var y := 70.0
	while y <= 712.0:
		for cx in COLS:
			if y > gate.y - 40.0 and y < gate.y + 74.0:
				continue   # the street from the gate stays clear
			var roll := rng.randf()
			var p := Vector2(cx + rng.randf_range(-8, 8), y + rng.randf_range(-6, 6))
			if roll < 0.72:
				var h := House.new()
				h.pos = p
				h.v = rng.randi_range(0, 2)
				houses.append(h)
				spots.append(p + Vector2(-10 if h.v != 2 else -8, 8))
			elif roll < 0.84:
				props.append(["vhay", p + Vector2(0, -4)])
		y += ROW_STEP
	var wy := gate.y + 52.0 if gate.y + 52.0 < 690.0 else gate.y - 30.0
	props.append(["vwell", Vector2(1358, wy)])
	spots.append(Vector2(1338, wy + 6))
	spots.append(Vector2(1378, wy + 6))
	for x in [1296.0, 1340.0, 1390.0, 1424.0]:
		spots.append(Vector2(x, gate.y + rng.randf_range(-14, 14)))
	# houses nearest the gate burn first
	houses.sort_custom(func(p, q): return p.pos.distance_to(gate) < q.pos.distance_to(gate))
	var n := clampi(houses.size() + 3, 8, 12)
	for i in n:
		var f := Folk.new()
		f.v = ["vil_a", "vil_b", "vil_c", "vil_d"][i % 4]
		f.pos = spots[rng.randi_range(0, spots.size() - 1)] + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4))
		f.to = f.pos
		f.speed = rng.randf_range(15.0, 24.0)
		f.wait = rng.randf_range(0.0, 4.0)
		folk.append(f)


func houses_burnt() -> int:
	var n := 0
	for h in houses:
		if h.burn_t >= 0.0:
			n += 1
	return n


func folk_dead() -> int:
	var n := 0
	for f in folk:
		if f.dead_t >= 0.0:
			n += 1
	return n


## Lives were lost: burn and kill in proportion, nearest the gate first.
func on_leak() -> void:
	ruin = maxf(ruin, clampf(1.0 - float(b.lives) / float(maxi(1, b.max_lives)), 0.0, 1.0))
	var want_h := int(round(ruin * houses.size()))
	for h in houses:
		if houses_burnt() >= want_h:
			break
		if h.burn_t < 0.0:
			h.burn_t = 0.0
	var want_f := int(round(ruin * folk.size()))
	var alive: Array[Folk] = []
	for f in folk:
		if f.dead_t < 0.0:
			alive.append(f)
			f.panic = 4.0
	alive.sort_custom(func(p, q): return p.pos.distance_to(gate) < q.pos.distance_to(gate))
	var i := 0
	while folk_dead() < want_f and i < alive.size():
		alive[i].dead_t = 0.0
		i += 1


func step(dt: float, view: Node2D) -> void:
	for h in houses:
		if h.burn_t < 0.0:
			continue
		h.burn_t += dt
		h.smoke_cd -= dt
		if h.smoke_cd <= 0.0 and view.has_method("village_smoke"):
			var hot := h.burn_t < 9.0
			h.smoke_cd = 0.22 if hot else 0.7
			view.village_smoke(h.pos + Vector2(rng.randf_range(-12, 12), -34), hot)
	for f in folk:
		if f.dead_t >= 0.0:
			f.dead_t += dt
			continue
		f.panic = maxf(0.0, f.panic - dt)
		if f.wait > 0.0:
			f.wait -= dt
			continue
		var d := f.to - f.pos
		var sp := f.speed * (2.4 if f.panic > 0.0 else 1.0)
		if d.length() <= sp * dt:
			f.pos = f.to
			f.wait = 0.2 if f.panic > 0.0 else rng.randf_range(1.0, 4.5)
			_pick_target(f)
		else:
			f.pos += d.normalized() * sp * dt
			f.walked += sp * dt
			if absf(d.x) > 0.5:
				f.face = 1 if d.x > 0.0 else -1


func _pick_target(f: Folk) -> void:
	if f.panic > 0.0:
		# run from the gate, deeper into the courtyard
		f.to = Vector2(rng.randf_range(1380, X1), clampf(f.pos.y + rng.randf_range(-90, 90), 40, 700))
		return
	f.to = spots[rng.randi_range(0, spots.size() - 1)] + Vector2(rng.randf_range(-8, 8), rng.randf_range(-5, 5))
	f.to.x = clampf(f.to.x, X0, X1)


## Draws houses, props and villagers in depth order, then the fires on top.
func draw(ci: CanvasItem, time: float) -> void:
	var items: Array = []
	for h in houses:
		items.append([h.pos.y, 0, h])
	for p in props:
		items.append([p[1].y, 1, p])
	for f in folk:
		items.append([f.pos.y - (40.0 if f.dead_t >= 0.0 else 0.0), 2, f])
	items.sort_custom(func(p, q): return p[0] < q[0])
	for it in items:
		match it[1]:
			0:
				var h: House = it[2]
				var burnt := h.burn_t >= 1.2
				Atlas.draw(ci, "vhouse_%d%s" % [h.v, "_burnt" if burnt else ""], h.pos)
			1:
				Atlas.draw(ci, it[2][0], it[2][1])
			2:
				var f: Folk = it[2]
				if f.dead_t >= 0.0:
					var fall := clampf(f.dead_t / 0.35, 0.0, 1.0)
					if fall < 1.0:
						Atlas.draw(ci, f.v + "_w0", f.pos, f.face < 0, Color(1, 1, 1, 1.0 - fall))
					Atlas.draw(ci, f.v + "_dead", f.pos, f.face < 0, Color(1, 1, 1, fall))
				else:
					var fr := 0 if f.wait > 0.0 else int(f.walked / 5.0) % 4
					Atlas.draw(ci, "%s_w%d" % [f.v, fr], f.pos, f.face < 0)
	# flames: roaring at first, dying to embers after a while
	for h in houses:
		if h.burn_t < 0.0:
			continue
		var k := clampf(h.burn_t / 0.8, 0.0, 1.0) * clampf(1.0 - (h.burn_t - 8.0) / 4.0, 0.25, 1.0)
		for j in 3:
			var p := h.pos + Vector2(-14.0 + 14.0 * j, -26.0 - 4.0 * (j % 2))
			var fr := int(time * 12.0 + j * 2 + h.v) % 6
			Atlas.draw(ci, "glow", p + Vector2(0, -4), false, Color(1.0, 0.5, 0.15, 0.35 * k), 0.9)
			Atlas.draw(ci, "flame_%d" % fr, p, false, Color(1, 1, 1, 0.95 * k), 0.55 * k + 0.2)
