extends MultiMeshInstance3D
## Snow dust, crumbs, steam and smoke. One draw call, a ring of instances, each written once when it is born; the flight is
## computed in the vertex shader. Long effects are emitters that drop a new instance now and then.

const CAP := 384
enum Kind { POWDER, CRUMBS, STEAM, SMOKE, TRICKLE }

var mat := ShaderMaterial.new()
var amount := 0.8                   # gfx/particles
var t := 0.0
var alive := 0
var _next := 0
var _until := 0.0                   # the last instance dies here
var _emitters: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	name = "Powder"
	mat.shader = load("res://atmosphere/shaders/puff.gdshader")
	mat.set_shader_parameter("puff_tex", load("res://atmosphere/textures/puff.png"))
	mat.render_priority = 3
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = q
	multimesh.instance_count = CAP
	for i in CAP:
		multimesh.set_instance_custom_data(i, Color(-100, 0.01, 0, 0))
	material_override = mat
	custom_aabb = AABB(Vector3.ONE * -5000.0, Vector3.ONE * 10000.0)
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	visible = false
	top_level = true


func clear() -> void:
	_emitters.clear()
	for i in CAP:
		multimesh.set_instance_custom_data(i, Color(-100, 0.01, 0, 0))
	visible = false


func _one(kind: int, pos: Vector3, vel: Vector3, ground: float, drag: float, lift: float, s0: float, s1: float, life: float, opacity: float, late := 0.0) -> void:
	multimesh.set_instance_transform(_next, Transform3D(vel, Vector3(ground, drag, lift), Vector3(s0, s1, _rng.randf()), pos))
	multimesh.set_instance_custom_data(_next, Color(t + late, life, kind, opacity))
	_next = (_next + 1) % CAP
	_until = maxf(_until, t + late + life)
	visible = true


func _count(n: float) -> int:
	n *= amount
	return int(n) + int(_rng.randf() < n - int(n))


func _cone(dir: Vector3, spread: float) -> Vector3:
	return (dir + Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * spread)


## amount 0..1: a stroke of the hand is about 0.4, a bolt 0.3, a man falling 1.
func burst(pos: Vector3, dir: Vector3, a: float, ground: float) -> void:
	a = clampf(a, 0.05, 2.0)
	var d := dir.normalized() if dir.length() > 0.01 else Vector3.UP
	var speed := clampf(dir.length(), 0.6, 4.0)
	for i in _count(2.0 + 5.0 * a):
		_one(Kind.POWDER, pos + _cone(Vector3.ZERO, 0.04 + 0.05 * a), _cone(d, 0.35) * speed * _rng.randf_range(0.4, 1.1), ground, 3.2, -0.25,
			0.03 + 0.04 * a, _rng.randf_range(0.10, 0.24) * (0.7 + a), _rng.randf_range(0.8, 1.9), 0.42)
	for i in _count(2.0 + 5.0 * a):
		_one(Kind.CRUMBS, pos + _cone(Vector3.ZERO, 0.03), _cone(d, 0.3) * speed * _rng.randf_range(0.7, 1.5), ground, 0.9, -3.6,
			0.03 + 0.02 * a, 0.10 + 0.07 * a, _rng.randf_range(0.5, 0.9), 0.95)


func emitter(kind: int, at: Variant, dir: Vector3, seconds: float, rate: float) -> void:
	for e in _emitters:                         # called again for the same source: go on
		if e.kind == kind and e.at is Node3D and at is Node3D and e.at == at:
			e.left = maxf(e.left, seconds)
			return
	if _emitters.size() < 12:
		_emitters.append({kind = kind, at = at, dir = dir, left = seconds, total = seconds, rate = rate, acc = 1.0, ground = INF})


func step(delta: float, wind: Vector3, ground_at: Callable) -> void:
	t += delta
	if t > 4000.0 and _emitters.is_empty() and t > _until:      # keep float precision
		t = 0.0
		_until = 0.0
		clear()
	for i in range(_emitters.size() - 1, -1, -1):
		var e := _emitters[i]
		e.left -= delta
		if e.left <= 0.0 or (e.at is Object and not is_instance_valid(e.at)):
			_emitters.remove_at(i)
			continue
		e.acc += delta * e.rate * amount * (0.35 + 0.65 * minf(e.left / maxf(e.total * 0.6, 0.01), 1.0))
		if e.acc < 1.0:
			continue
		var p: Vector3 = e.at.global_position if e.at is Node3D else e.at
		var g: float = ground_at.call(p)
		while e.acc >= 1.0:
			e.acc -= 1.0
			match e.kind:
				Kind.STEAM:
					var d: Vector3 = e.dir
					_one(Kind.STEAM, p, _cone(d, 0.10 * maxf(d.length(), 0.5)) * _rng.randf_range(0.8, 1.2), g, 1.8, _rng.randf_range(0.5, 0.95), 0.04, _rng.randf_range(0.45, 0.95), _rng.randf_range(2.2, 4.2), 0.34)
				Kind.SMOKE:
					var d: Vector3 = e.dir
					_one(Kind.SMOKE, p, _cone(d, 0.14 * maxf(d.length(), 0.5)) * _rng.randf_range(0.7, 1.2), g, 1.6, _rng.randf_range(0.6, 1.1), 0.06, _rng.randf_range(0.6, 1.25), _rng.randf_range(3.0, 5.5), 0.62)
				Kind.TRICKLE:
					var o := Vector3(_rng.randfn(0.0, 0.10), 0, _rng.randfn(0.0, 0.10))
					_one(Kind.TRICKLE, p + o, Vector3(0, -0.4, 0), p.y - 2.3, 1.4, -4.2, 0.02, _rng.randf_range(0.05, 0.10), 0.75, 0.9)
					if _rng.randf() < 0.45:
						_one(Kind.POWDER, p + o, Vector3(0, -0.5, 0), p.y - 2.3, 1.6, -0.7, 0.02, _rng.randf_range(0.09, 0.2), 1.7, 0.28)
	if not visible:
		return
	if t > _until and _emitters.is_empty():
		visible = false
		return
	mat.set_shader_parameter("t", t)
	mat.set_shader_parameter("wind", wind * 0.55)
