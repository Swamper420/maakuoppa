extends Node
## What being this man is like: breath, trembling, the edges of his sight, snow on his face. No figures anywhere.
## Three draw calls at most: breath, thrown snow, and one mesh for everything that covers the view.

const Veil := preload("res://player/veil.gd")

var player: CharacterBody3D
var veil: Node3D
var plume: GPUParticles3D
var spray: GPUParticles3D
var breathing := 0.0             # 0..1 of the cycle, in first
var _phase := 0                  # 0 in, 1 out
var _puff := 0.0
var _t := 0.0
var _jolt := 0.0
var _jolt_dir := Vector3.ZERO
var _calm := 0.0
var _ko := 0.0
var _density := 0.8
var _still := false
var _tr := Vector3.ZERO


func _ready() -> void:
	veil = Veil.new(); veil.name = "Veil"; veil.player = player; add_child(veil)
	plume = _particles(48, 2.3, preload("res://player/shaders/breath.gdshader"), Vector2(0.5, 0.5), Vector3(0, 0.05, 0), 0.9)
	plume.name = "Plume"
	spray = _particles(160, 1.1, preload("res://player/shaders/clump.gdshader"), Vector2(0.045, 0.045), Vector3(0, -8.5, 0), 0.3)
	spray.name = "Spray"
	Settings.watch("gfx/particles", self, func(v: float) -> void: _density = v)
	Settings.watch("access/reduce_motion", self, func(v: bool) -> void: _still = v)


func _particles(n: int, life: float, shader: Shader, size: Vector2, gravity: Vector3, damp: float) -> GPUParticles3D:
	var g := GPUParticles3D.new()
	g.amount = n; g.lifetime = life; g.emitting = false; g.local_coords = false; g.top_level = true
	g.visibility_aabb = AABB(Vector3.ONE * -6.0, Vector3.ONE * 12.0)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; g.layers = Defs.R_VIEW
	var m := ParticleProcessMaterial.new()
	m.gravity = gravity; m.damping_min = damp; m.damping_max = damp * 1.3
	m.angle_min = 0.0; m.angle_max = 360.0
	if shader.resource_path.ends_with("breath.gdshader"):
		var c := Curve.new(); c.add_point(Vector2(0, 0.10)); c.add_point(Vector2(0.25, 0.42)); c.add_point(Vector2(1, 1.0))
		var ct := CurveTexture.new(); ct.curve = c; m.scale_curve = ct
		var gr := Gradient.new(); gr.offsets = PackedFloat32Array([0.0, 0.08, 0.4, 1.0])
		gr.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
		var gt := GradientTexture1D.new(); gt.gradient = gr; m.color_ramp = gt
	g.process_material = m
	var q := QuadMesh.new(); q.size = size
	var sm := ShaderMaterial.new(); sm.shader = shader; sm.set_shader_parameter("noise_tex", load("res://player/tex/noise.png")); q.material = sm
	g.draw_pass_1 = q
	add_child(g)
	return g


# ---------------------------------------------------------------- frame
func update(delta: float) -> void:
	_t += delta
	_jolt = maxf(_jolt - delta * 2.2, 0.0)
	if player.alive and Game.playing(): _breathe(delta)
	_ko = move_toward(_ko, 0.0 if player.alive else 1.0, delta * (4.0 if player.alive else 0.42))
	veil.update(delta, _ko)


func clear() -> void:
	_ko = 0.0; _jolt = 0.0; veil.clear()


func _breathe(delta: float) -> void:
	var b: RefCounted = player.body
	var work: float = b.exertion
	var secs := lerpf(4.8, 1.55, work) * lerpf(1.0, 1.7, b.dim()) * (1.15 if player.digger.buried > 0.5 else 1.0)
	breathing = breathing + delta / secs
	var muffled := 1.0 if player.twig() else 0.0
	var at: Vector3 = player.head() * Vector3(0, -0.095, -0.10)
	if breathing >= 1.0:
		breathing -= 1.0; _phase = 0
		Events.breath.emit(&"in", clampf(0.2 + work, 0.0, 1.0), at, muffled)
	elif breathing > 0.42 and _phase == 0:
		_phase = 1; _puff = 0.0
		Events.breath.emit(&"out", clampf(0.2 + work, 0.0, 1.0), at, muffled)
	if _phase == 1 and breathing < 0.80 and muffled == 0.0:
		var air: float = player._env.get("air", -14.0)
		var thick := smoothstep(6.0, -26.0, air) * (0.55 + 0.45 * work)
		_puff -= delta * lerpf(5.0, 11.0, work) * (0.4 + 0.6 * minf(_density, 1.5))
		if _puff <= 0.0:
			_puff += 1.0
			var d: Vector3 = player.look_dir() * (0.55 + 1.1 * work) + Vector3(0, -0.10, 0) + player.velocity * 0.75
			d += Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5) * 0.16
			var size := randf_range(0.7, 1.1) * (0.8 + 0.5 * work)
			_emit(plume, at + player.look_dir() * 0.05, d, size, Color(1, 1, 1, thick))


func _emit(g: GPUParticles3D, at: Vector3, vel: Vector3, size: float, col: Color) -> void:
	var a := randf() * TAU
	var x := Transform3D(Basis(Vector3.BACK, a).scaled(Vector3.ONE * size), at)
	g.emit_particle(x, vel, col, Color(a, randf(), 0, 0), GPUParticles3D.EMIT_FLAG_POSITION | GPUParticles3D.EMIT_FLAG_ROTATION_SCALE | GPUParticles3D.EMIT_FLAG_VELOCITY | GPUParticles3D.EMIT_FLAG_COLOR | GPUParticles3D.EMIT_FLAG_CUSTOM)


## Snow thrown by a hand, a knee, a body.
func clumps(at: Vector3, dir: Vector3, amount: float) -> void:
	var n := int(clampf(amount * 130.0, 3.0, 16.0) * minf(_density, 1.6))
	dir = dir.normalized() if dir.length() > 0.01 else Vector3.UP
	for k in n:
		var r := Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5)
		var big := randf() < 0.35
		_emit(spray, at + r * 0.16, dir * randf_range(0.6, 2.2) + Vector3(0, randf_range(0.5, 1.9), 0) + r * 1.1, randf_range(0.8, 1.7) if big else randf_range(0.2, 0.6), Color.WHITE)


# ---------------------------------------------------------------- shaking
func _n(seed_: float, hz: float) -> float:
	return sin(_t * hz * TAU + seed_) * 0.6 + sin(_t * hz * 1.71 * TAU + seed_ * 2.3) * 0.4


## Small unsteadiness of the head on the desktop, in radians.
func sway() -> Vector3:
	if _still: return Vector3.ZERO
	var k: float = player.body.tremble()
	var v: Vector3 = Vector3(_n(0.0, 1.1), _n(2.0, 0.9), _n(4.0, 0.7)) * (0.0012 + 0.0045 * k + 0.004 * player.body.exertion)
	v += Vector3(_n(1.0, 6.5), _n(3.0, 7.3), 0) * 0.0022 * player.body.shiver
	return v + _jolt_dir * _jolt * _jolt * 0.16


## Trembling of a hand, in the palm's own frame. It moves what he holds, so it moves the aim.
func tremor(i: int) -> Transform3D:
	var k: float = maxf(player.body.tremble(), player.body.shiver * 0.7)
	if _still or k < 0.01: return Transform3D.IDENTITY
	var s := i * 5.0
	return Transform3D(Basis.from_euler(Vector3(_n(s, 7.1), _n(s + 1.0, 8.3), _n(s + 2.0, 6.7)) * 0.014 * k), Vector3(_n(s + 3.0, 7.7), _n(s + 4.0, 8.9), 0) * 0.0022 * k)


func jolt(strength: float) -> void:
	_jolt = maxf(_jolt, strength); _jolt_dir = Vector3(randf() - 0.7, randf() - 0.5, randf() - 0.5) * 1.6


func hurt(amount: float, kind: StringName, from: Vector3) -> void:
	jolt(clampf(0.3 + amount, 0.0, 1.0))
	veil.flash = maxf(veil.flash, clampf(0.35 + amount * 0.6, 0.0, 0.9)) if kind != &"cold" else veil.flash
	if from != Vector3.ZERO: _jolt_dir.z = signf((from - player.head_position()).dot(player.head().basis.x)) * 0.7


func bite(_n_: int) -> void: jolt(0.10)
