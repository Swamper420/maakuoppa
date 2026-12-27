extends Node3D
## Searchlight cones and lidar fans in the air, and light_at(). Machines owns the SpotLight3D; this is what the air and the
## falling snow show of it. All cones are one draw call, all fans another.

const MAX_CONES := 8
const SHEETS := 5
const MAX_FANS := 4
const SPACING := 0.075               # rad between the sheets of a fan
const SWEEP := 0.32                  # rad up and down
const RIM := 28

var cones: MultiMeshInstance3D
var fans: MultiMeshInstance3D
var cone_mat := ShaderMaterial.new()
var fan_mat := ShaderMaterial.new()
var lit: Array[ShaderMaterial] = []   # materials with spots.gdshaderinc
var enabled := true
var gentle := false                   # access/reduce_flashes
var _lamps: Array[Dictionary] = []    # {node, half, tan, cos, range}
var _fans: Array[Dictionary] = []     # {node, half, range, k}
var _at: PackedVector4Array = [Vector4(), Vector4(), Vector4(), Vector4()]
var _dir: PackedVector4Array = [Vector4(), Vector4(), Vector4(), Vector4()]
var _active := 0
var _lidar_on := false


func _ready() -> void:
	top_level = true
	cone_mat.shader = load("res://atmosphere/shaders/beam.gdshader")
	cone_mat.set_shader_parameter("noise_tex", load("res://atmosphere/textures/macro.png"))
	cone_mat.render_priority = 4
	cones = _multi("Beams", _cone_mesh(), MAX_CONES, cone_mat)
	fan_mat.shader = load("res://atmosphere/shaders/fan.gdshader")
	fan_mat.set_shader_parameter("noise_tex", load("res://atmosphere/textures/macro.png"))
	fan_mat.set_shader_parameter("crystal_tex", load("res://atmosphere/textures/snow_crystals.png"))
	fan_mat.render_priority = 4
	fans = _multi("Fans", _fan_mesh(), MAX_FANS * SHEETS, fan_mat)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set("lidar_a", Projection(Vector4(), Vector4(), Vector4(), Vector4()))
	RenderingServer.global_shader_parameter_set("lidar_b", Projection(Vector4(), Vector4(), Vector4(), Vector4()))


func _multi(n: String, mesh: Mesh, count: int, m: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = count
	mm.visible_instance_count = 0
	var i := MultiMeshInstance3D.new()
	i.name = n
	i.multimesh = mm
	i.material_override = m
	i.custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	i.visible = false
	add_child(i)
	return i


## Unit cone along -Z with a cap, once seen from outside (COLOR.r 0) and once from inside (1).
func _cone_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var c := PackedColorArray()
	for inner in 2:
		for i in RIM:
			var a0 := TAU * i / RIM
			var a1 := TAU * (i + 1) / RIM
			# circumscribed, so the solved cone always lies within the mesh
			var k := 1.0 / cos(PI / RIM)
			var p0 := Vector3(cos(a0) * k, sin(a0) * k, -1)
			var p1 := Vector3(cos(a1) * k, sin(a1) * k, -1)
			var tri := [Vector3.ZERO, p1, p0, Vector3(0, 0, -1), p0, p1]
			if inner:
				tri = [Vector3.ZERO, p0, p1, Vector3(0, 0, -1), p1, p0]
			for p: Vector3 in tri:
				v.append(p)
				c.append(Color(inner, 0, 0))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


func _fan_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	const A := 24
	const R := 5
	for j in R + 1:
		for i in A + 1:
			v.append(Vector3(i * 2.0 / A - 1.0, 0, float(j) / R))
	for j in R:
		for i in A:
			var a := j * (A + 1) + i
			idx.append_array([a, a + 1, a + A + 1, a + 1, a + A + 2, a + A + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func add_searchlight(node: Node3D, half_angle: float, reach: float) -> void:
	remove_searchlight(node)
	_lamps.append({node = node, half = half_angle, tan = tan(half_angle), cos = cos(half_angle), range = reach})


func remove_searchlight(node: Node3D) -> void:
	for i in range(_lamps.size() - 1, -1, -1):
		if not is_instance_valid(_lamps[i].node) or _lamps[i].node == node:
			_lamps.remove_at(i)


func lidar_fan(node: Node3D, on: bool, half_angle: float, reach: float) -> void:
	for f in _fans:
		if is_instance_valid(f.node) and f.node == node:
			f.on = on
			f.half = half_angle
			f.range = reach
			return
	if on:
		_fans.append({node = node, half = half_angle, range = reach, on = true, k = 0.0, t = float(_fans.size()) * 1.7})


static func _shines(l: Dictionary) -> bool:
	return is_instance_valid(l.node) and l.node.is_inside_tree() and l.node.is_visible_in_tree()


func light_at(p: Vector3) -> float:
	var best := 0.0
	for l in _lamps:
		if not _shines(l):
			continue
		var x: Transform3D = l.node.global_transform
		var d := p - x.origin
		var r := d.length()
		if r > l.range or r < 0.01:
			continue
		var c := d.dot(-x.basis.z.normalized()) / r
		if c <= l.cos:
			continue
		var k := smoothstep(l.cos, lerpf(l.cos, 1.0, 0.35), c) * (1.0 - smoothstep(0.75, 1.0, r / l.range))
		if k > best and k > 0.02:
			if Game.world and Game.world.has_method("sight"):
				k *= Game.world.sight(x.origin, p + Vector3(0, 0.05, 0))
			best = maxf(best, k)
	return best


func step(delta: float, eye: Vector3, drift: Vector3, t: float, ground_at: Callable) -> void:
	var n := 0
	if not _lamps.is_empty():
		var near := []
		for i in range(_lamps.size() - 1, -1, -1):
			if not is_instance_valid(_lamps[i].node):
				_lamps.remove_at(i)
			elif _shines(_lamps[i]):
				near.append([eye.distance_squared_to(_lamps[i].node.global_position), _lamps[i]])
		near.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		for e: Array in near:
			if n >= MAX_CONES:
				break
			var l: Dictionary = e[1]
			var x: Transform3D = l.node.global_transform.orthonormalized()
			var reach: float = l.range
			var w: float = l.tan * reach
			cones.multimesh.set_instance_transform(n, Transform3D(x.basis * Basis.from_scale(Vector3(w, w, reach)), x.origin))
			var fwd := -x.basis.z
			var foot := x.origin
			if fwd.y < -0.05:                        # where the axis meets the ground
				foot += fwd * minf(reach, maxf(x.origin.y - ground_at.call(x.origin), 0.0) / -fwd.y)
			cones.multimesh.set_instance_custom_data(n, Color(ground_at.call(foot), 0.45 if gentle else 1.0, 0, 0))
			if n < 4:
				_at[n] = Vector4(x.origin.x, x.origin.y, x.origin.z, reach)
				_dir[n] = Vector4(fwd.x, fwd.y, fwd.z, l.cos)
			n += 1
	if n > 0 or _active > 0:
		for m in lit:
			m.set_shader_parameter("spot_count", mini(n, 4))
			if n > 0:
				m.set_shader_parameter("spot_at", _at)
				m.set_shader_parameter("spot_dir", _dir)
		cones.multimesh.visible_instance_count = n if enabled else 0
		cones.visible = n > 0 and enabled
		cone_mat.set_shader_parameter("drift", drift)
	_active = n
	_step_fans(delta, eye, drift, t)


func _step_fans(delta: float, eye: Vector3, drift: Vector3, t: float) -> void:
	if _fans.is_empty() and not _lidar_on:
		return
	var n := 0
	var first: Projection
	var second: Projection
	var used := 0
	_fans.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return is_instance_valid(a.node) and (not is_instance_valid(b.node) or eye.distance_squared_to(a.node.global_position) < eye.distance_squared_to(b.node.global_position)))
	for i in range(_fans.size() - 1, -1, -1):
		var f := _fans[i]
		f.k = move_toward(f.k, 1.0 if f.on else 0.0, delta * 2.5)
		if not is_instance_valid(f.node) or (f.k <= 0.0 and not f.on):
			_fans.remove_at(i)
	for f in _fans:
		if used >= MAX_FANS or not _shines(f):
			continue
		f.t += delta * (0.45 if gentle else 1.0)
		var x: Transform3D = f.node.global_transform.orthonormalized()
		var el := sin(f.t * 0.85) * SWEEP - 0.10
		var k: float = f.k * (0.35 if gentle else 1.0)
		for s in SHEETS:
			fans.multimesh.set_instance_transform(n, x)
			fans.multimesh.set_instance_custom_data(n, Color(el + (s - SHEETS / 2) * SPACING, f.half, f.range, k))
			n += 1
		if used < 2:
			var fw := -x.basis.z
			var up := x.basis.y
			var o := x.origin
			var p := Projection(Vector4(o.x, o.y, o.z, f.range), Vector4(fw.x, fw.y, fw.z, f.half), Vector4(up.x, up.y, up.z, el),
				Vector4(2.2 * k, SPACING, SHEETS / 2, fmod(f.t * 0.6, 100.0)))
			if used == 0:
				first = p
			else:
				second = p
		used += 1
	var none := Projection(Vector4(), Vector4(), Vector4(), Vector4())
	RenderingServer.global_shader_parameter_set("lidar_a", first if used > 0 else none)
	RenderingServer.global_shader_parameter_set("lidar_b", second if used > 1 else none)
	_lidar_on = used > 0
	fans.multimesh.visible_instance_count = n if enabled else 0
	fans.visible = n > 0 and enabled
	fan_mat.set_shader_parameter("drift", drift)
	fan_mat.set_shader_parameter("t", fmod(t, 600.0))
