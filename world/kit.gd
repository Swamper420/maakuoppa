extends RefCounted
## Puts beams, logs, cables, sheets and settled snow together into one mesh per place, so that a whole yard is one draw call.
## Sizes in metres, in the frame the caller works in. Tints are linear light and multiply pale scans, see shaders/built.gdshader.

enum { METAL, PLANK, BRICK, PLAIN, ROCK, BARK, SNOW, CONCRETE }
const SHADER := preload("shaders/built.gdshader")
const TILE: Array[float] = [2.0, 1.7, 1.5, 1.0, 2.0, .9, 2.0, 2.4]      # metres that one tile of the layer covers

static var _paint: ShaderMaterial

var settle := 1.0                  # 0 under a roof
var shade := 1.0                   # sky that reaches what is built next
var _points := PackedVector3Array()
var _normals := PackedVector3Array()
var _uv := PackedVector2Array()
var _uv2 := PackedVector2Array()
var _tints := PackedColorArray()
var _faces := PackedInt32Array()
var _n := 0                        # pieces so far: moves the texture from piece to piece


static func paint() -> ShaderMaterial:
	if _paint == null:
		_paint = ShaderMaterial.new()
		_paint.shader = SHADER
		_paint.set_shader_parameter("surface_color", preload("assets/surfaces/color.png"))
		_paint.set_shader_parameter("surface_detail", preload("assets/surfaces/detail.png"))
	return _paint


func triangles() -> int:
	return _faces.size() / 3


func mesh() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _points
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_TEX_UV] = _uv
	arrays[Mesh.ARRAY_TEX_UV2] = _uv2
	arrays[Mesh.ARRAY_COLOR] = _tints
	arrays[Mesh.ARRAY_INDEX] = _faces
	var out := ArrayMesh.new()
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return out


func _put(p: Vector3, n: Vector3, uv: Vector2, layer: int, tint: Color) -> int:
	_points.append(p)
	_normals.append(n)
	_uv.append(uv)
	_uv2.append(Vector2(layer, settle))
	_tints.append(Color(tint.r, tint.g, tint.b, shade))
	return _points.size() - 1


## Four corners, clockwise seen from the front. Grain runs from a to b.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, layer: int, tint: Color, both := false) -> void:
	var n := (c - a).cross(b - a).normalized()
	if n == Vector3.ZERO:
		n = (d - a).cross(c - a).normalized()
	_n += 1
	var k := 1.0 / TILE[layer]
	var o := Vector2(fmod(_n * .377, 1.0), fmod(_n * .239, 1.0))
	var u := (b - a).normalized()
	var v := n.cross(u)
	for side in (2 if both else 1):
		var i := _points.size()
		for p: Vector3 in [a, b, c, d]:
			_put(p, n if side == 0 else -n, o + Vector2((p - a).dot(u), (p - a).dot(v)) * k, layer, tint)
		_faces.append_array([i, i + 1, i + 2, i, i + 2, i + 3] if side == 0 else [i, i + 2, i + 1, i, i + 3, i + 2])


func box(at: Vector3, size: Vector3, layer: int, tint: Color, turn := Basis.IDENTITY) -> void:
	var h := size * .5
	for axis in 3:
		var p := (axis + 1) % 3
		var q := (axis + 2) % 3
		if size[p] < size[q]:
			var swap := p
			p = q
			q = swap
		for side: float in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[p] = h[p]
			var v := Vector3.ZERO
			v[q] = h[q]
			var m := n * h[axis]
			if u.cross(v).dot(n) > 0:
				v = -v
			quad(at + turn * (m - u - v), at + turn * (m + u - v), at + turn * (m + u + v), at + turn * (m - u + v), layer, tint)


## A trunk, pole, pipe or drum from a to b.
func rod(a: Vector3, b: Vector3, r0: float, r1: float, layer: int, tint: Color, sides := 7, ends := true, cut := Color(-1, 0, 0)) -> void:
	var axis := (b - a).normalized()
	var x := axis.cross(Vector3.UP if absf(axis.y) < .9 else Vector3.RIGHT).normalized()
	var y := axis.cross(x)
	_n += 1
	var o := fmod(_n * .377, 1.0)
	var k := 1.0 / TILE[layer]
	var long := a.distance_to(b) * k
	var round_ := maxf(roundf(TAU * maxf(r0, r1) * k * 2.0) * .5, .25)
	var along := layer != BARK                 # the grain of planks lies along u, that of bark along v
	var i := _points.size()
	for s in sides + 1:
		var t := TAU * s / sides
		var n := x * cos(t) + y * sin(t)
		var w := o + round_ * s / sides
		_put(a + n * r0, n, Vector2(o, w) if along else Vector2(w, o), layer, tint)
		_put(b + n * r1, n, Vector2(o + long, w) if along else Vector2(w, o + long), layer, tint)
	for s in sides:
		var j := i + s * 2
		_faces.append_array([j, j + 1, j + 3, j, j + 3, j + 2])
	if not ends:
		return
	var face := tint if cut.r < 0 else cut
	var skin := layer if cut.r < 0 else PLANK
	for end in 2:
		var m := a if end == 0 else b
		var r := r0 if end == 0 else r1
		var n := -axis if end == 0 else axis
		var c := _put(m, n, Vector2(o, o), skin, face)
		for s in sides:
			var t := TAU * s / sides
			_put(m + (x * cos(t) + y * sin(t)) * r, n, Vector2(o + cos(t) * r * 2, o + sin(t) * r * .4), skin, face)
		for s in sides:
			if end == 0:
				_faces.append_array([c, c + 1 + s, c + 1 + (s + 1) % sides])
			else:
				_faces.append_array([c, c + 1 + (s + 1) % sides, c + 1 + s])


## A wire that hangs down by sag in the middle.
func wire(a: Vector3, b: Vector3, r: float, sag := 0.0, tint := Color(.05, .055, .06), parts := 0) -> void:
	if parts == 0:
		parts = 1 if sag == 0.0 else 6
	var before := a
	for i in range(1, parts + 1):
		var t := i / float(parts)
		var p := a.lerp(b, t) - Vector3.UP * sag * 4.0 * t * (1.0 - t)
		rod(before, p, r, r, PLAIN, tint, 4, false)
		before = p


## Settled snow on something flat: at is the middle of its underside. Rounded towards the edges, never quite even.
## drift: runs out to nothing at the sides, for snow that lies on snow.
func snow(at: Vector3, size: Vector3, turn := Basis.IDENTITY, drift := false) -> void:
	var nx := clampi(ceili(size.x / .45), 3, 14)
	var nz := clampi(ceili(size.z / .45), 3, 14)
	var from := _points.size()
	var seed_ := at.x * 1.7 + at.z * 2.3
	var tops := PackedVector3Array()
	for j in nz + 1:
		for i in nx + 1:
			# Points crowd to the edges, where the curve is.
			var u := -cos(PI * i / nx) if nx < 8 and not drift else (i / float(nx) * 2 - 1)
			var v := -cos(PI * j / nz) if nz < 8 and not drift else (j / float(nz) * 2 - 1)
			var ex := (1.0 - absf(u)) * size.x * .5
			var ez := (1.0 - absf(v)) * size.z * .5
			var soft := minf(size.y * 1.3, minf(size.x, size.z) * .45)
			var k := sqrt(clampf(ex / soft, 0, 1)) * sqrt(clampf(ez / soft, 0, 1))
			if drift:
				k = smoothstep(0, 1, 1.0 - minf(sqrt(u * u + v * v), 1.0)) * 1.4 - .43
			var lump := .86 + .14 * sin(u * size.x * 1.9 + seed_) * sin(v * size.z * 1.6 + seed_ * 1.3)
			tops.append(Vector3(u * size.x * .5, size.y * (.30 + .70 * k) * lump, v * size.z * .5))
	var w := nx + 1
	for j in nz + 1:
		for i in w:
			var l := tops[j * w + maxi(i - 1, 0)]
			var r := tops[j * w + mini(i + 1, nx)]
			var u := tops[maxi(j - 1, 0) * w + i]
			var d := tops[mini(j + 1, nz) * w + i]
			var n := (d - u).cross(r - l).normalized()
			if i == 0 or i == nx or j == 0 or j == nz:
				n = (n + Vector3(signf(l.x) if i in [0, nx] else 0.0, 0, signf(u.z) if j in [0, nz] else 0.0) * .8).normalized()
			_put(at + turn * tops[j * w + i], turn * n, Vector2(tops[j * w + i].x, tops[j * w + i].z) * .5, SNOW, Color.WHITE)
	for j in nz:
		for i in nx:
			var a := from + j * w + i
			_faces.append_array([a, a + 1, a + w + 1, a, a + w + 1, a + w])
	# The broken edge.
	for edge in 4:
		var many := nx if edge < 2 else nz
		for i in many:
			var p: int
			var q: int
			match edge:
				0: p = i + 1; q = i
				1: p = nz * w + i; q = nz * w + i + 1
				2: p = i * w; q = (i + 1) * w
				3: p = (i + 1) * w + nx; q = i * w + nx
			var n: Vector3 = turn * [Vector3(0, 0, -1), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(1, 0, 0)][edge]
			var a := _points.size()
			for t: Vector3 in [tops[p], tops[q], Vector3(tops[q].x, 0, tops[q].z), Vector3(tops[p].x, 0, tops[p].z)]:
				_put(at + turn * t, n, Vector2(t.x + t.z, t.y) * .5, SNOW, Color.WHITE)
			_faces.append_array([a, a + 1, a + 2, a, a + 2, a + 3])


## A shallow bowl, open towards axis.
func dish(at: Vector3, axis: Vector3, r: float, deep: float, layer: int, tint: Color) -> void:
	axis = axis.normalized()
	var x := axis.cross(Vector3.UP).normalized()
	var y := axis.cross(x)
	for side in 2:
		var i := _points.size()
		var flip := 1.0 if side == 0 else -1.0
		_put(at, axis * flip, Vector2(.5, .5), layer, tint)
		for ring in 2:
			for s in 14:
				var t := TAU * s / 14
				var out := x * cos(t) + y * sin(t)
				var q := .55 if ring == 0 else 1.0
				_put(at + out * r * q + axis * deep * q * q, (axis - out * deep / r * q * 1.6).normalized() * flip, Vector2(.5 + cos(t) * q * .3, .5 + sin(t) * q * .3), layer, tint)
		for s in 14:
			var a := i + 1 + s
			var b := i + 1 + (s + 1) % 14
			var tri := [i, b, a, a, b, b + 14, a, b + 14, a + 14]
			for k in 3:
				_faces.append(tri[k * 3])
				_faces.append(tri[k * 3 + (1 if side == 0 else 2)])
				_faces.append(tri[k * 3 + (2 if side == 0 else 1)])


## An uneven disc, thick in the middle, standing across axis: torn earth, a slab, a heap seen from the side.
func clod(at: Vector3, axis: Vector3, r: float, deep: float, layer: int, tint: Color, rng: RandomNumberGenerator) -> void:
	axis = axis.normalized()
	var x := axis.cross(Vector3.UP).normalized()
	var y := axis.cross(x)
	var rim := PackedVector3Array()
	var waist: Array[PackedVector3Array] = [PackedVector3Array(), PackedVector3Array()]
	for s in 15:
		var out := x * cos(TAU * s / 15) + y * sin(TAU * s / 15)
		rim.append(at + out * r * rng.randf_range(.78, 1.18))
		for side in 2:
			waist[side].append(at + out * r * rng.randf_range(.42, .66) + axis * deep * (1 - side * 2) * rng.randf_range(.5, 1.1))
	for side in 2:
		var face := axis * (1 - side * 2)
		var i := _points.size()
		_put(at + face * deep * 1.1, face, Vector2.ZERO, layer, tint)
		for ring in 2:
			for s in 15:
				var p: Vector3 = (waist[side] if ring == 0 else rim)[s]
				var out := (p - at) - face * (p - at).dot(face)
				_put(p, (face * (.9 if ring == 0 else .25) + out / r).normalized(), Vector2((p - at).dot(x), (p - at).dot(y)) / TILE[layer], layer, tint * (1.0 if ring else .8))
		for s in 15:
			var a := i + 1 + s
			var b := i + 1 + (s + 1) % 15
			var tri := [i, b, a, a, b, b + 15, a, b + 15, a + 15]
			for k in 3:
				_faces.append_array([tri[k * 3], tri[k * 3 + 1 + side], tri[k * 3 + 2 - side]])


## Four legs with struts and diagonals, from y0 to y1. wide at the foot and at the top.
func lattice(y0: float, y1: float, wide0: float, wide1: float, bay: float, leg: float, brace: float, tint: Color, at := Vector3.ZERO) -> void:
	var corner := func(k: int, y: float) -> Vector3:
		var w := lerpf(wide0, wide1, (y - y0) / (y1 - y0)) * .5
		return at + Vector3([-w, w, w, -w][k % 4], y, [-w, -w, w, w][k % 4])
	for k in 4:
		rod(corner.call(k, y0), corner.call(k, y1), leg, leg * .8, METAL, tint, 5, false)
	var bays := roundi((y1 - y0) / bay)
	for i in bays:
		var a := lerpf(y0, y1, i / float(bays))
		var b := lerpf(y0, y1, (i + 1) / float(bays))
		for k in 4:
			rod(corner.call(k, b), corner.call(k + 1, b), brace, brace, METAL, tint, 3, false)
			rod(corner.call(k + (i % 2), a), corner.call(k + 1 - (i % 2), b), brace, brace, METAL, tint, 3, false)
