extends Node3D
## Stand-in for world/ in tests: 128 m of land with the same maps, a lake, spruces as posts, a boulder, a pit for the dugout.
const HALF := 64
var noise := FastNoiseLite.new()
var _h := PackedFloat32Array()
var _c := PackedColorArray()
var _maps := {}
var _trunks := PackedVector2Array()
var _built := false
const N := HALF * 2 + 1


func pit_rect() -> Rect2: return Rect2(-23, 7, 6, 8)
func is_built() -> bool: return _built
func ground_maps() -> Dictionary: return _maps
func site(n: StringName) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, ground_height(-20, 10), 0) + Vector3(-20, 0, 10)) if n == &"dugout" else Transform3D.IDENTITY


func _raw(x: float, z: float) -> float:
	var h := noise.get_noise_2d(x, z) * 1.6 + noise.get_noise_2d(x * 4.0, z * 4.0 + 70.0) * 0.28
	h = lerpf(h, -0.9, _lake(x, z))
	if absf(x + 20.0) < 1.9 and z > 7.9 and z < 14.3: h -= 2.1
	return h


func _lake(x: float, z: float) -> float: return smoothstep(18.0, 23.0, x + 5.0 * noise.get_noise_2d(z * 1.4, 9.0))


func ground_data(x: float, z: float) -> Color:
	var l := _lake(x, z)
	var c := canopy(Vector3(x, 0, z))
	var d := (0.55 + 0.45 * noise.get_noise_2d(x * 1.7 + 40.0, z * 1.7)) * (1.0 - 0.75 * c)
	d = lerpf(d, 0.10, l)
	return Color(clampf(d / 1.4, 0.0, 1.0), smoothstep(0.4, 1.0, c) * 0.9, 0.45 * c, lerpf(0.12 * (1.0 - c), 0.62 + 0.36 * smoothstep(26.0, 34.0, x), l))


func canopy(p: Vector3) -> float:
	var m := 0.0
	for t in _trunks:
		m = maxf(m, 1.0 - smoothstep(0.6, 2.4, Vector2(p.x, p.z).distance_to(t)))
	return m


func snow_depth(x: float, z: float) -> float: return ground_data(x, z).r * 1.4


func ground_height(x: float, z: float) -> float:
	var i := clampi(floori(x) + HALF, 0, N - 2)
	var j := clampi(floori(z) + HALF, 0, N - 2)
	var fx := x - floorf(x)
	var fz := z - floorf(z)
	var a := _h[j * N + i]
	var d := _h[(j + 1) * N + i + 1]
	return a * (1 - fx) + _h[j * N + i + 1] * (fx - fz) + d * fz if fx >= fz else a * (1 - fz) + _h[(j + 1) * N + i] * (fz - fx) + d * fx


func build(snow: Material) -> void:
	noise.frequency = 0.03
	noise.seed = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 210:
		var p := Vector2(rng.randf_range(-60, 17), rng.randf_range(-60, 60))
		if p.length() > 3.5 and p.distance_to(Vector2(-20, 10)) > 6.0 and not (p.x > -3 and p.x < 5 and p.y < 5 and p.y > -9):
			_trunks.append(p)
	for z in range(-HALF, HALF + 1):
		for x in range(-HALF, HALF + 1):
			_h.append(_raw(x, z))
			_c.append(ground_data(x, z))
	if snow == null:
		_built = true
		return
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in N:
		for i in N:
			v.append(Vector3(i - HALF, _h[j * N + i], j - HALF))
			n.append(Vector3(_at(i - 1, j) - _at(i + 1, j), 2.0, _at(i, j - 1) - _at(i, j + 1)).normalized())
	for j in N - 1:
		for i in N - 1:
			var a := j * N + i
			idx.append_array([a, a + 1, a + N + 1, a, a + N + 1, a + N])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = _c
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var g := MeshInstance3D.new()
	g.mesh = m
	g.material_override = snow
	add_child(g)
	var hi := Image.create_from_data(N, N, false, Image.FORMAT_RF, _h.to_byte_array())
	var ci := Image.create_empty(N, N, false, Image.FORMAT_RGBA8)
	for j in N:
		for i in N:
			ci.set_pixel(i, j, _c[j * N + i])
	_maps = {height = ImageTexture.create_from_image(hi), color = ImageTexture.create_from_image(ci), origin = Vector2(-HALF, -HALF), cell = 1.0}
	var bark := _mat(Color(0.075, 0.062, 0.052))
	var needles := _mat(Color(0.018, 0.024, 0.017))
	for t in _trunks:
		var y := ground_height(t.x, t.y)
		var r := rng.randf_range(0.10, 0.19)
		_cyl(r * 0.5, r, 14.0, Vector3(t.x, y + 6.8, t.y), bark)
		for k in 4:
			_cyl(0.05, 2.3 - k * 0.45, 3.4, Vector3(t.x, y + 4.4 + k * 2.4, t.y), needles)
	_cyl(0.4, 0.7, 0.9, Vector3(1.8, ground_height(1.8, -4.5) + 0.2, -4.5), _mat(Color(0.16, 0.155, 0.15)))
	_built = true


func _at(i: int, j: int) -> float: return _h[clampi(j, 0, N - 1) * N + clampi(i, 0, N - 1)]


func _mat(c: Color) -> Material:
	var sh := Shader.new()
	sh.code = "shader_type spatial;\n#include \"res://atmosphere/lidar.gdshaderinc\"\nuniform vec3 c;varying vec3 w;varying vec3 n;void vertex(){w=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;n=(MODEL_MATRIX*vec4(NORMAL,0.)).xyz;}void fragment(){float k=fract(sin(dot(floor(w.xz*40.)+floor(w.y*9.),vec2(12.9,78.2)))*4e3);ALBEDO=c*(.7+.6*k);ROUGHNESS=.95;EMISSION=lidar_glow(w,normalize(n))*.4;}"
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("c", Vector3(c.r, c.g, c.b))
	return m


func _cyl(top: float, bottom: float, h: float, p: Vector3, m: Material) -> void:
	var mi := MeshInstance3D.new()
	var b := CylinderMesh.new()
	b.top_radius = top
	b.bottom_radius = bottom
	b.height = h
	b.radial_segments = 12
	b.rings = 1
	mi.mesh = b
	mi.position = p
	mi.material_override = m
	add_child(mi)


func sight(a: Vector3, b: Vector3) -> float:
	for t in _trunks:
		var p := Geometry2D.get_closest_point_to_segment(t, Vector2(a.x, a.z), Vector2(b.x, b.z))
		if p.distance_to(t) < 0.17: return 0.0
	return 1.0
