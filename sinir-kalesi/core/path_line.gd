class_name PathLine
extends RefCounted
## A road: control points smoothed with uniform Catmull-Rom (same as
## tools/levelgeo.py, so the baked map and the simulation agree).

const SAMPLES_PER_SEG := 12

var pts := PackedVector2Array()
var cum := PackedFloat32Array()
var length := 0.0


static func from_control(ctrl: Array) -> PathLine:
	var p := PathLine.new()
	var c: Array[Vector2] = []
	for q in ctrl:
		c.append(Vector2(float(q[0]), float(q[1])))
	var ext: Array[Vector2] = [c[0]]
	ext.append_array(c)
	ext.append(c[c.size() - 1])
	for i in range(1, ext.size() - 2):
		var p0 := ext[i - 1]
		var p1 := ext[i]
		var p2 := ext[i + 1]
		var p3 := ext[i + 2]
		for s in SAMPLES_PER_SEG:
			var t := float(s) / SAMPLES_PER_SEG
			var t2 := t * t
			var t3 := t2 * t
			p.pts.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t
					+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
					+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
	p.pts.append(c[c.size() - 1])
	p.cum.resize(p.pts.size())
	p.cum[0] = 0.0
	for i in range(1, p.pts.size()):
		p.cum[i] = p.cum[i - 1] + p.pts[i - 1].distance_to(p.pts[i])
	p.length = p.cum[p.cum.size() - 1]
	return p


func _seg(d: float) -> int:
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	return lo


func point_at(d: float) -> Vector2:
	if d <= 0.0:
		return pts[0] + (pts[1] - pts[0]).normalized() * d
	if d >= length:
		return pts[pts.size() - 1]
	var i := _seg(d)
	var span := cum[i + 1] - cum[i]
	var t := 0.0 if span <= 0.0 else (d - cum[i]) / span
	return pts[i].lerp(pts[i + 1], t)


func dir_at(d: float) -> Vector2:
	var i := _seg(clampf(d, 0.0, length - 0.01))
	var v := pts[i + 1] - pts[i]
	return v.normalized() if v.length_squared() > 0.0 else Vector2.RIGHT


## Returns [distance_along_path, distance_from_path].
func nearest(p: Vector2) -> Vector2:
	var best_d := INF
	var best_along := 0.0
	for i in pts.size() - 1:
		var a := pts[i]
		var b := pts[i + 1]
		var ab := b - a
		var l2 := ab.length_squared()
		var t := 0.0 if l2 == 0.0 else clampf((p - a).dot(ab) / l2, 0.0, 1.0)
		var q := a + ab * t
		var dd := p.distance_to(q)
		if dd < best_d:
			best_d = dd
			best_along = cum[i] + (cum[i + 1] - cum[i]) * t
	return Vector2(best_along, best_d)
