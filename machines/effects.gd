extends Node3D
## Oil, black steam, sparks, smoke. A few emitters, made once and lent out.

const Puff := preload("res://machines/puff.gdshader")
const POOL := {&"steam": 3, &"oil": 3, &"sparks": 4, &"smoke": 4}

var _pool := {}
var _next := {}
var _hold: Array = []       # [emitter, unit, seconds left, kind]
var _scale := 0.8


func setup(wear: Texture2D) -> void:
	for kind: StringName in POOL:
		_pool[kind] = []
		_next[kind] = 0
		var pm := _process_for(kind)
		var mesh := _mesh_for(kind, wear)
		for i in int(POOL[kind]):
			var p := GPUParticles3D.new()
			p.process_material = pm
			p.draw_pass_1 = mesh
			p.emitting = false
			p.local_coords = false
			p.fixed_fps = 45
			p.interpolate = true
			p.visibility_aabb = AABB(Vector3(-6, -3, -6), Vector3(12, 14, 12))
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			p.amount = {&"steam": 40, &"oil": 90, &"sparks": 28, &"smoke": 26}[kind]
			p.lifetime = {&"steam": 3.2, &"oil": 0.9, &"sparks": 0.7, &"smoke": 6.0}[kind]
			p.one_shot = kind == &"sparks"
			p.explosiveness = 0.95 if kind == &"sparks" else 0.0
			p.top_level = true
			add_child(p)
			_pool[kind].append(p)
	Settings.watch("gfx/particles", self, func(v: float) -> void:
		_scale = v
		for k: StringName in _pool:
			for p: GPUParticles3D in _pool[k]:
				p.amount_ratio = clampf(v, 0.1, 1.0))


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p: Vector2 in points:
		c.add_point(p)
	var t := CurveTexture.new()
	t.width = 64
	t.curve = c
	return t


func _process_for(kind: StringName) -> ParticleProcessMaterial:
	var p := ParticleProcessMaterial.new()
	p.direction = Vector3(0, 0, -1)
	p.angle_min = -180.0
	p.angle_max = 180.0
	match kind:
		&"steam":
			p.spread = 24.0
			p.initial_velocity_min = 1.6
			p.initial_velocity_max = 3.4
			p.gravity = Vector3(0, 0.9, 0)
			p.damping_min = 1.6
			p.damping_max = 2.6
			p.scale_min = 0.7
			p.scale_max = 1.4
			p.scale_curve = _curve([Vector2(0, 0.10), Vector2(0.25, 0.45), Vector2(1, 1.0)])
			p.alpha_curve = _curve([Vector2(0, 0.0), Vector2(0.06, 1.0), Vector2(0.4, 0.6), Vector2(1, 0.0)])
		&"smoke":
			p.direction = Vector3.UP
			p.spread = 14.0
			p.initial_velocity_min = 0.25
			p.initial_velocity_max = 0.6
			p.gravity = Vector3(0.05, 0.16, 0.03)
			p.scale_min = 0.6
			p.scale_max = 1.1
			p.scale_curve = _curve([Vector2(0, 0.15), Vector2(1, 1.0)])
			p.alpha_curve = _curve([Vector2(0, 0.0), Vector2(0.12, 0.7), Vector2(1, 0.0)])
		&"oil":
			p.spread = 11.0
			p.initial_velocity_min = 3.0
			p.initial_velocity_max = 5.6
			p.gravity = Vector3(0, -9.81, 0)
			p.scale_min = 0.5
			p.scale_max = 1.3
			p.alpha_curve = _curve([Vector2(0, 1.0), Vector2(0.8, 1.0), Vector2(1, 0.0)])
		&"sparks":
			p.spread = 48.0
			p.initial_velocity_min = 2.0
			p.initial_velocity_max = 6.5
			p.gravity = Vector3(0, -9.81, 0)
			p.damping_min = 0.5
			p.damping_max = 2.0
			p.scale_min = 0.5
			p.scale_max = 1.0
			p.alpha_curve = _curve([Vector2(0, 1.0), Vector2(0.5, 0.7), Vector2(1, 0.0)])
	return p


func _mesh_for(kind: StringName, wear: Texture2D) -> Mesh:
	var q := QuadMesh.new()
	if kind == &"steam" or kind == &"smoke":
		q.size = Vector2.ONE * (1.1 if kind == &"steam" else 0.9)
		var s := ShaderMaterial.new()
		s.shader = Puff
		s.set_shader_parameter("wear", wear)
		s.set_shader_parameter("color", Color(0.045, 0.045, 0.05) if kind == &"steam" else Color(0.05, 0.05, 0.052))
		s.set_shader_parameter("density", 0.55 if kind == &"steam" else 0.32)
		q.material = s
		return q
	# drops and sparks are too small to show how they are turned
	var b := SphereMesh.new()
	b.radial_segments = 5
	b.rings = 2
	b.radius = 0.009 if kind == &"oil" else 0.004
	b.height = 0.03 if kind == &"oil" else 0.008
	var mat := StandardMaterial3D.new()
	if kind == &"oil":
		mat.albedo_color = Color(0.012, 0.011, 0.010)
		mat.roughness = 0.12
	else:
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(3.0, 3.3, 4.0)
	b.material = mat
	return b


func _take(kind: StringName) -> GPUParticles3D:
	var i: int = _next[kind]
	_next[kind] = (i + 1) % _pool[kind].size()
	var p: GPUParticles3D = _pool[kind][i]
	_hold = _hold.filter(func(h: Array) -> bool: return h[0] != p)
	return p


func _put(p: GPUParticles3D, at: Vector3, dir: Vector3) -> void:
	dir = dir.normalized()
	p.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.95 else Vector3.RIGHT), at)


## Boiling oil under pressure from the cut lines, black steam in the cold.
func oil(unit: Node3D, seconds: float) -> void:
	var at: Vector3 = unit.rig.umbilical()
	var out: Vector3 = (unit.rig.bone[11].basis.z + Vector3.UP * 0.5)
	var own := not (Game.atmosphere and Game.atmosphere.has_method("steam"))
	if not own:
		Game.atmosphere.steam(at, out, seconds + 1.5, true)
	for kind: StringName in [&"oil", &"steam"]:
		if kind == &"steam" and not own:
			continue
		var p := _take(kind)
		_put(p, at, out)
		p.restart()
		p.emitting = true
		_hold.append([p, unit, seconds, kind])
	Game.ask(Game.audio, &"play", [&"hydraulic_burst", at])


func sparks(at: Vector3, dir: Vector3, amount: float) -> void:
	var p := _take(&"sparks")
	_put(p, at, dir if dir.length_squared() > 0.01 else Vector3.UP)
	p.amount_ratio = clampf(amount * _scale * (0.4 if Settings.value("access/reduce_flashes") else 1.0), 0.1, 1.0)
	p.restart()
	p.emitting = true


func smoke(unit: Node3D, seconds: float) -> void:
	if Game.atmosphere and Game.atmosphere.has_method("steam"):
		Game.atmosphere.steam(unit, Vector3.UP, seconds, true)
		return
	var p := _take(&"smoke")
	_put(p, unit.pos + Vector3(0, 0.25, 0), Vector3.UP)
	p.restart()
	p.emitting = true
	_hold.append([p, unit, seconds, &"smoke"])


func step(dt: float) -> void:
	for i in range(_hold.size() - 1, -1, -1):
		var h: Array = _hold[i]
		h[2] -= dt
		var p: GPUParticles3D = h[0]
		if h[2] <= 0.0 or not is_instance_valid(h[1]) or not h[1].active:
			p.emitting = false
			_hold.remove_at(i)
		elif h[3] != &"smoke" and h[1].get("rig"):
			# the pump still runs in strokes
			_put(p, h[1].rig.umbilical(), h[1].rig.bone[11].basis.z + Vector3.UP * (0.4 + 0.3 * sin(h[2] * 17.0)))
			if h[3] == &"oil":
				p.amount_ratio = clampf((0.35 + 0.65 * absf(sin(h[2] * 9.0))) * _scale, 0.05, 1.0)


func stop_all() -> void:
	for h: Array in _hold:
		h[0].emitting = false
	_hold.clear()


func all() -> Array:
	var out := []
	for k: StringName in _pool:
		out.append_array(_pool[k])
	return out
