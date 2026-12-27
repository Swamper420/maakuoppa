extends RefCounted
## Writes parts of the dugout into packed arrays: trunks, boxes, lathes, tubes, sheets, leaf cards.
## Every vertex: position, normal, uv, tint, layer of assets/color.jpg, a tag (stash slot, see shaders/dugout.gdshader) and frost.

enum { BIRCH, MOSS, BOARDS, DOOR, RUST, EARTH, LITTER, WOOL, HIDE, PINE, END, PAPER, FROST, TIN, LEATHER, CARD }
## metres covered by one tile
const TILE := [0.7, 0.5, 0.9, 1.1, 0.5, 1.0, 0.8, 0.9, 0.7, 0.7, 1.0, 0.4, 0.5, 0.4, 0.4, 0.3]

var pos := PackedVector3Array()
var nor := PackedVector3Array()
var uv := PackedVector2Array()
var col := PackedColorArray()
var tag := PackedVector2Array()       # layer, tag
var ice := PackedFloat32Array()
var idx := PackedInt32Array()

var rng := RandomNumberGenerator.new()
var layer := 0
var tint := Color.WHITE
var mark := 0.0
var frost := 0.0


func _init() -> void:
	rng.seed = 11


func use(l: int, t := Color.WHITE, f := 0.0) -> void:
	layer = l
	tint = t
	frost = f


func v(p: Vector3, n: Vector3, t: Vector2) -> int:
	pos.append(p)
	nor.append(n)
	uv.append(t)
	col.append(tint)
	tag.append(Vector2(layer, mark))
	ice.append(frost)
	return pos.size() - 1


func quad(a: int, b: int, c: int, d: int) -> void:
	idx.append_array([a, b, c, a, c, d])


## A trunk or pole from a to b. arc: which part of it is built (radians to either side of `face`), PI for all of it.
func trunk(a: Vector3, b: Vector3, r0: float, r1: float, sides := 9, segs := 8, wobble := 0.012, face := Vector3.ZERO, arc := PI, ends := true) -> void:
	var along := (b - a).normalized()
	var up := face if face != Vector3.ZERO else (Vector3.UP if absf(along.y) < 0.9 else Vector3.RIGHT)
	up = (up - along * up.dot(along)).normalized()
	var side := along.cross(up)
	var len := a.distance_to(b)
	var tile: float = TILE[layer]
	var u0 := rng.randf()
	var v0 := rng.randf()
	var ph := rng.randf() * TAU
	var full := arc > PI - 0.01
	var start := pos.size()
	for j in segs + 1:
		var t := j / float(segs)
		var bend := (up * sin(t * 3.7 + ph) + side * sin(t * 5.1 + ph * 2.0)) * wobble
		var c := a.lerp(b, t) + bend
		var r := lerpf(r0, r1, t) * (1.0 + 0.05 * sin(t * 23.0 + ph) + 0.03 * sin(t * 61.0 + ph))
		for i in sides + 1:
			var ang := lerpf(-arc, arc, i / float(sides))
			var n := up * cos(ang) + side * sin(ang)
			v(c + n * r * (1.0 + 0.035 * sin(ang * 3.0 + ph + t * 4.0)), n, Vector2(u0 + ang * r0 / tile, v0 + t * len / tile))
	for j in segs:
		for i in sides:
			var q := start + j * (sides + 1) + i
			quad(q, q + sides + 1, q + sides + 2, q + 1)
	if ends and full:
		var keep := [layer, tint]
		use(END, Color(0.75, 0.72, 0.68), frost)
		for e: int in [0, 1]:
			var c := a if e == 0 else b
			var n := -along if e == 0 else along
			var bend := (up * sin(e * 3.7 + ph) + side * sin(e * 5.1 + ph * 2.0)) * wobble
			var r := r0 if e == 0 else r1
			var m := v(c + bend, n, Vector2(0.5, 0.5))
			var first := pos.size()
			for i in sides + 1:
				var ang := TAU * i / sides
				var o := up * cos(ang) + side * sin(ang)
				v(c + bend + o * r, n, Vector2(0.5 + cos(ang) * 0.46, 0.5 + sin(ang) * 0.46))
			for i in sides:
				if e == 1: idx.append_array([m, first + i + 1, first + i])
				else: idx.append_array([m, first + i, first + i + 1])
		layer = keep[0]
		tint = keep[1]


## A box with softened edges. grain: the axis along which wood runs (0 x, 1 y, 2 z).
func box(x: Transform3D, size: Vector3, grain := 0, bevel := 0.004) -> void:
	var h := size * 0.5
	bevel = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.6)
	var tile: float = TILE[layer]
	var o := Vector2(rng.randf(), rng.randf())
	for axis in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = s
			var ua := (axis + 1) % 3
			var va := (axis + 2) % 3
			if va == grain:
				var k := ua; ua = va; va = k
			var ids := []
			for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
				var p := Vector3.ZERO
				p[axis] = h[axis] * s
				p[ua] = c.x * (h[ua] - bevel)
				p[va] = c.y * (h[va] - bevel)
				ids.append(v(x * p, (x.basis * n).normalized(), o + Vector2(p[ua], p[va] + axis * 0.31) / tile))
			var flip := (x.basis * n).dot((pos[ids[1]] - pos[ids[0]]).cross(pos[ids[2]] - pos[ids[0]])) > 0.0
			if flip: quad(ids[0], ids[3], ids[2], ids[1])
			else: quad(ids[0], ids[1], ids[2], ids[3])
	# the bevels, one strip per edge
	for axis in 3:
		var b := (axis + 1) % 3
		var c := (axis + 2) % 3
		for sb: float in [-1.0, 1.0]:
			for sc: float in [-1.0, 1.0]:
				var nb := Vector3.ZERO; nb[b] = sb
				var nc := Vector3.ZERO; nc[c] = sc
				var ids := []
				for q: Array in [[-1.0, 0], [1.0, 0], [1.0, 1], [-1.0, 1]]:
					var p := Vector3.ZERO
					p[axis] = q[0] * (h[axis] - bevel)
					p[b] = sb * (h[b] if q[1] == 0 else h[b] - bevel)
					p[c] = sc * (h[c] - bevel if q[1] == 0 else h[c])
					ids.append(v(x * p, (x.basis * (nb if q[1] == 0 else nc)).normalized(), o + Vector2(p[axis], p[b] + p[c]) / tile))
				var out := x.basis * (nb + nc)
				var turned := out.dot((pos[ids[1]] - pos[ids[0]]).cross(pos[ids[2]] - pos[ids[0]])) > 0.0
				if turned: quad(ids[0], ids[3], ids[2], ids[1])
				else: quad(ids[0], ids[1], ids[2], ids[3])


## Turned about the y axis of x. rows: (radius, height), from the bottom up; doubled rows make creases.
func lathe(x: Transform3D, rows: Array, sides := 14) -> void:
	var tile: float = TILE[layer]
	var run := 0.0
	for j in rows.size() - 1:
		var a: Vector2 = rows[j]
		var b: Vector2 = rows[j + 1]
		if a.is_equal_approx(b):
			continue
		var d := (b - a).normalized()
		var first := pos.size()
		for i in sides + 1:
			var ang := TAU * i / sides
			var o := Vector3(cos(ang), 0, sin(ang))
			var n := (x.basis * (o * d.y - Vector3.UP * d.x)).normalized()
			v(x * (o * a.x + Vector3.UP * a.y), n, Vector2(ang * maxf(a.x, b.x) / tile, run / tile))
			v(x * (o * b.x + Vector3.UP * b.y), n, Vector2(ang * maxf(a.x, b.x) / tile, (run + a.distance_to(b)) / tile))
		run += a.distance_to(b)
		for i in sides:
			var q := first + i * 2
			idx.append_array([q, q + 3, q + 1, q, q + 2, q + 3])


func tube(path: PackedVector3Array, r: float, sides := 6, r1 := -1.0) -> void:
	var tile: float = TILE[layer]
	var start := pos.size()
	var run := 0.0
	var last := path.size() - 1
	var up := Vector3.UP
	for j in path.size():
		var along := (path[mini(j + 1, last)] - path[maxi(j - 1, 0)]).normalized()
		if absf(along.dot(up)) > 0.95: up = Vector3.RIGHT if absf(along.x) < 0.9 else Vector3.BACK
		up = (up - along * up.dot(along)).normalized()
		var side := along.cross(up)
		if j > 0: run += path[j].distance_to(path[j - 1])
		var rr := r if r1 < 0.0 else lerpf(r, r1, j / float(last))
		for i in sides + 1:
			var ang := TAU * i / sides
			var n := up * cos(ang) + side * sin(ang)
			v(path[j] + n * rr, n, Vector2(ang * r / tile, run / tile))
	for j in last:
		for i in sides:
			var q := start + j * (sides + 1) + i
			quad(q, q + sides + 1, q + sides + 2, q + 1)


## A surface from f(u, v) -> Vector3, u and v 0..1. tone(u, v) -> Color changes the tint, or null.
func sheet(nu: int, nv: int, f: Callable, uv_size: Vector2, tone: Variant = null, flip := false, rime: Variant = null) -> void:
	var start := pos.size()
	var o := Vector2(rng.randf(), rng.randf())
	var keep := tint
	var e := 0.004
	for j in nv + 1:
		for i in nu + 1:
			var a := i / float(nu)
			var b := j / float(nv)
			var p: Vector3 = f.call(a, b)
			var du: Vector3 = f.call(minf(a + e, 1.0), b) - f.call(maxf(a - e, 0.0), b)
			var dv: Vector3 = f.call(a, minf(b + e, 1.0)) - f.call(a, maxf(b - e, 0.0))
			var n := dv.cross(du).normalized() * (-1.0 if flip else 1.0)
			if tone != null: tint = keep * (tone as Callable).call(a, b)
			if rime != null: frost = (rime as Callable).call(a, b)
			v(p, n, o + Vector2(a, b) * uv_size / TILE[layer])
	tint = keep
	for j in nv:
		for i in nu:
			var q := start + j * (nu + 1) + i
			if flip: quad(q, q + nu + 1, q + nu + 2, q + 1)
			else: quad(q, q + 1, q + nu + 2, q + nu + 1)


## A flat piece of the branch atlas. x: base at the origin, growing along +Y, facing +Z. rect in atlas uv.
func leaf(x: Transform3D, w: float, h: float, rect: Rect2, droop := 0.0) -> void:
	var first := pos.size()
	var n := x.basis.z.normalized()
	for j in 3:
		var t := j / 2.0
		for i in 2:
			var p := Vector3((i - 0.5) * w, t * h, -droop * t * t * h)
			v(x * p, n, rect.position + rect.size * Vector2(i, 1.0 - t))
	for j in 2:
		var q := first + j * 2
		quad(q, q + 1, q + 3, q + 2)


func triangles() -> int: return idx.size() / 3


func commit(light: Array = []) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nor
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = tag
	a[Mesh.ARRAY_INDEX] = idx
	var c := col.duplicate()
	var l := PackedFloat32Array()
	l.resize(pos.size() * 4)
	for i in pos.size():
		if light.size() > 0:
			c[i].a = light[i].w
			l[i * 4] = light[i].x
			l[i * 4 + 1] = light[i].y
			l[i * 4 + 2] = light[i].z
		else:
			c[i].a = 1.0
		l[i * 4 + 3] = ice[i]
	a[Mesh.ARRAY_COLOR] = c
	var plain := ArrayMesh.new()
	plain.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	var st := SurfaceTool.new()
	st.create_from(plain, 0)
	st.generate_tangents()
	var b := st.commit_to_arrays()
	b[Mesh.ARRAY_CUSTOM0] = l
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, b, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
