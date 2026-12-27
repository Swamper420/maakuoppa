extends RefCounted
## Writes hard-surface parts into packed arrays, each vertex with its own bone, colour and finish, so that a whole
## machine is one draw call. After mesh_forge.gd in biathlon-vr, with seams for woven surfaces and shared bones.
## COLOR.rgb sRGB albedo, COLOR.a carbon weave. UV metres. UV2 metallic, roughness.
## CUSTOM0 (0..1): r lamp, g dent, b takes frost, a worn edge.

var bone := 0
var q := 1.0                      # scales the number of sides
var frame := Transform3D.IDENTITY # applied to everything
var weigh := Callable()           # optional (Vector3) -> [bone a, bone b, weight of b]
var dented := Callable()          # optional (Vector3) -> 0..1
var _v := PackedVector3Array()
var _n := PackedVector3Array()
var _c := PackedColorArray()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _x := PackedByteArray()
var _b := PackedInt32Array()
var _w := PackedFloat32Array()
var _i := PackedInt32Array()
var _color := Color.WHITE
var _fin := Vector2(0, 0.6)
var _lamp := 0.0
var _frost := 0.5
var edge := 0.0


func paint(color: Color, metallic := 0.0, roughness := 0.6, carbon := 0.0, frost := 0.5, lamp := 0.0) -> void:
	_color = Color(color, carbon)
	_fin = Vector2(metallic, roughness)
	_frost = frost
	_lamp = lamp


func tris() -> int:
	return _i.size() / 3


func sides(n: int, least := 4) -> int:
	return maxi(least, int(round(n * q)))


func _add(at: Vector3, normal: Vector3, uv: Vector2, worn := 0.0) -> void:
	var p := frame * at
	_v.append(p)
	_n.append((frame.basis * normal).normalized())
	_c.append(_color)
	_uv.append(uv)
	_uv2.append(_fin)
	var d: float = dented.call(p) if dented.is_valid() else 0.0
	_x.append_array([int(_lamp * 255.0), int(d * 255.0), int(_frost * 255.0), int(clampf(worn, 0, 1) * 255.0)])
	if weigh.is_valid():
		var w: Array = weigh.call(p)
		_b.append_array([w[0], w[1], 0, 0])
		_w.append_array([1.0 - w[2], w[2], 0.0, 0.0])
	elif d > 0.0:
		_b.append_array([bone, 6, 0, 0])       # bones.gd DENT
		_w.append_array([1.0 - d, d, 0.0, 0.0])
	else:
		_b.append_array([bone, 0, 0, 0])
		_w.append_array([1.0, 0.0, 0.0, 0.0])


## A superellipse ring: square 2 is round, 4 a softly chamfered box. taper narrows the bottom.
static func oval(center: Vector3, right: Vector3, up: Vector3, n := 12, square := 2.0, taper := 1.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n:
		var a := TAU * (i + 0.5) / n
		var x := cos(a)
		var y := sin(a)
		if square != 2.0:
			x = signf(x) * pow(absf(x), 2.0 / square)
			y = signf(y) * pow(absf(y), 2.0 / square)
		out.append(center + right * x * lerpf(taper, 1.0, y * 0.5 + 0.5) + up * y)
	return out


## Skins closed rings of equal size. hard: an edge at every ring. creased: an edge at every corner as well.
func loft(rings: Array, hard := false, capped := true, creased := false) -> void:
	var n: int = rings[0].size()
	var last := rings.size() - 1
	# which way is out
	var sgn := 0.0
	for j in last:
		var a: PackedVector3Array = rings[j]
		var b: PackedVector3Array = rings[j + 1]
		var mid := Vector3.ZERO
		for i in n:
			mid += a[i] + b[i]
		mid /= n * 2
		for i in n:
			var i1 := (i + 1) % n
			sgn += (a[i1] - a[i]).cross(b[i] - a[i]).dot(a[i] + b[i1] - mid * 2.0)
	sgn = -1.0 if sgn < 0.0 else 1.0
	var along := 0.0
	var run := PackedFloat32Array([0.0])
	for j in last:
		var s := 0.0
		for i in range(0, n, maxi(n / 4, 1)):
			s = maxf(s, rings[j][i].distance_to(rings[j + 1][i]))
		along += s
		run.append(along)
	var widest := 0
	var per := 0.0
	for j in last + 1:
		var s := 0.0
		for i in n:
			s += rings[j][i].distance_to(rings[j][(i + 1) % n])
		if s > per:
			per = s
			widest = j
	var arc := PackedFloat32Array([0.0])
	for i in n:
		arc.append(arc[i] + rings[widest][i].distance_to(rings[widest][(i + 1) % n]))
	if creased:
		for j in last:
			for i in n:
				var i1 := (i + 1) % n
				var a: Vector3 = rings[j][i]
				var b: Vector3 = rings[j][i1]
				var c: Vector3 = rings[j + 1][i1]
				var d: Vector3 = rings[j + 1][i]
				var nn := ((c - a).cross(d - b) * sgn)
				if nn.length_squared() < 1e-16:
					continue
				nn = nn.normalized()
				var f := _v.size()
				_add(a, nn, Vector2(arc[i], run[j])); _add(b, nn, Vector2(arc[i + 1], run[j]))
				_add(c, nn, Vector2(arc[i + 1], run[j + 1])); _add(d, nn, Vector2(arc[i], run[j + 1]))
				_tri(f, f + 1, f + 2, sgn); _tri(f, f + 2, f + 3, sgn)
	else:
		for j in (last if hard else 1):
			var span: Array = [j, j + 1] if hard else range(last + 1)
			var f := _v.size()
			for k: int in span:
				var before: PackedVector3Array = rings[j if hard else maxi(k - 1, 0)]
				var after: PackedVector3Array = rings[j + 1 if hard else mini(k + 1, last)]
				for c in n + 1:
					var i := c % n
					var around := before[(i + 1) % n] - before[(i + n - 1) % n] + after[(i + 1) % n] - after[(i + n - 1) % n]
					var nn := around.cross(after[i] - before[i]) * sgn
					_add(rings[k][i], nn.normalized() if nn.length_squared() > 1e-18 else Vector3.UP, Vector2(arc[c], run[k]), edge if k == 0 or k == last else 0.0)
			for k in span.size() - 1:
				for i in n:
					var a := f + k * (n + 1) + i
					_tri(a, a + 1, a + n + 2, sgn)
					_tri(a, a + n + 2, a + n + 1, sgn)
	if capped:
		_cap(rings[0], rings[0][0] - rings[1][0] if rings[0][0] != rings[1][0] else Vector3.UP, _mid(rings[0]) - _mid(rings[1]))
		_cap(rings[last], Vector3.UP, _mid(rings[last]) - _mid(rings[last - 1]))


func _mid(r: PackedVector3Array) -> Vector3:
	var m := Vector3.ZERO
	for p in r: m += p
	return m / r.size()


func _tri(a: int, b: int, c: int, sgn: float) -> void:
	# Godot's front faces are clockwise
	if sgn > 0.0: _i.append_array([a, c, b])
	else: _i.append_array([a, b, c])


func _cap(ring: PackedVector3Array, _unused: Vector3, out: Vector3) -> void:
	var n := ring.size()
	var nn := Vector3.ZERO
	for i in n:
		nn += ring[i].cross(ring[(i + 1) % n])
	if nn.length_squared() < 1e-16:
		return
	nn = nn.normalized()
	var s := 1.0
	if nn.dot(out) < 0.0:
		nn = -nn
		s = -1.0
	var f := _v.size()
	var x := nn.cross(Vector3.UP if absf(nn.y) < 0.8 else Vector3.RIGHT).normalized()
	var y := nn.cross(x)
	for p in ring:
		_add(p, nn, Vector2(p.dot(x), p.dot(y)))
	for i in range(1, n - 1):
		_tri(f, f + i, f + i + 1, s)


## A box with chamfered edges all round, in frame at, seen flat-shaded.
func box(at: Transform3D, size: Vector3, bevel := 0.004) -> void:
	var h := size * 0.5
	bevel = minf(bevel, minf(h.x, minf(h.y, h.z)) * 0.8)
	var rings: Array = []
	var rows: Array[Vector2] = [Vector2(-h.z, bevel), Vector2(-h.z + bevel, 0), Vector2(h.z - bevel, 0), Vector2(h.z, bevel)]
	var plain := q < 0.5 or maxf(size.x, maxf(size.y, size.z)) < 0.06
	if plain:
		rows = [Vector2(-h.z, 0), Vector2(h.z, 0)]
	for r in rows:
		var x := h.x - r.y
		var y := h.y - r.y
		var ring := PackedVector3Array()
		var pts: Array[Vector2] = [Vector2(x, y - bevel), Vector2(x - bevel, y), Vector2(bevel - x, y), Vector2(-x, y - bevel),
			Vector2(-x, bevel - y), Vector2(bevel - x, -y), Vector2(x - bevel, -y), Vector2(x, bevel - y)]
		if plain:
			pts = [Vector2(x, y), Vector2(-x, y), Vector2(-x, -y), Vector2(x, -y)]
		for p in pts:
			ring.append(at * Vector3(p.x, p.y, r.x))
		rings.append(ring)
	loft(rings, false, true, true)


## rows are (distance along -Y from at, radius): turned parts.
func lathe(at: Transform3D, rows: Array, n := 16, hard := true, capped := true) -> void:
	var rings: Array = []
	for r: Vector2 in rows:
		rings.append(oval(at * Vector3(0, -r.x, 0), at.basis.x * maxf(r.y, 0.0002), at.basis.z * maxf(r.y, 0.0002), sides(n, 5)))
	loft(rings, hard, capped)


## A hose or cable along a smooth path.
func tube(path: Array, radius: float, n := 8, per := 4, capped := true, r_end := -1.0) -> void:
	var c := PackedVector3Array()
	per = maxi(1, int(round(per * minf(q * 1.2, 1.0))))
	for i in path.size() - 1:
		for k in per:
			c.append(path[i].cubic_interpolate(path[i + 1], path[maxi(0, i - 1)], path[mini(i + 2, path.size() - 1)], k / float(per)))
	c.append(path[path.size() - 1])
	var rings: Array = []
	var side := Vector3.ZERO
	for i in c.size():
		var ahead := (c[mini(i + 1, c.size() - 1)] - c[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = ahead.cross(Vector3.RIGHT if absf(ahead.x) < 0.8 else Vector3.UP).normalized()
		side = (side - ahead * side.dot(ahead)).normalized()
		var r := radius if r_end < 0.0 else lerpf(radius, r_end, i / float(c.size() - 1))
		rings.append(oval(c[i], side * r, ahead.cross(side) * r, sides(n, 3)))
	loft(rings, false, capped)


## A round lamp or lens: a shallow dome facing dir.
func lens(center: Vector3, dir: Vector3, radius: float, bulge: float, n := 14, rows := 3) -> void:
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.8 else Vector3.RIGHT).normalized()
	var y := dir.cross(x)
	var rings: Array = []
	rows = maxi(1, int(round(rows * q)))
	for k in rows + 1:
		var a := PI * 0.5 * k / rows
		var r := maxf(cos(a) * radius, 0.0004)
		rings.append(oval(center + dir * sin(a) * bulge, x * r, y * r, sides(n, 5)))
	loft(rings, false, true)


## Repeat everything since `first` mirrored in x. map: bone -> bone.
func mirror(first_v: int, first_i: int, map: Dictionary) -> void:
	var off := _v.size() - first_v
	var end_v := _v.size()
	for i in range(first_v, end_v):
		_v.append(_v[i] * Vector3(-1, 1, 1))
		_n.append(_n[i] * Vector3(-1, 1, 1))
		_c.append(_c[i])
		_uv.append(_uv[i])
		_uv2.append(_uv2[i])
		for k in 4:
			_x.append(_x[i * 4 + k])
			_b.append(map.get(_b[i * 4 + k], _b[i * 4 + k]) if _w[i * 4 + k] > 0.0 else 0)
			_w.append(_w[i * 4 + k])
	for i in range(first_i, _i.size(), 3):
		_i.append_array([_i[i] + off, _i[i + 2] + off, _i[i + 1] + off])


func mark() -> Vector2i:
	return Vector2i(_v.size(), _i.size())


func commit(skinned := true) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _v
	a[Mesh.ARRAY_NORMAL] = _n
	a[Mesh.ARRAY_COLOR] = _c
	a[Mesh.ARRAY_TEX_UV] = _uv
	a[Mesh.ARRAY_TEX_UV2] = _uv2
	a[Mesh.ARRAY_CUSTOM0] = _x
	a[Mesh.ARRAY_INDEX] = _i
	if skinned:
		a[Mesh.ARRAY_BONES] = _b
		a[Mesh.ARRAY_WEIGHTS] = _w
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m
