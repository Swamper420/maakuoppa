extends MeshInstance3D
## A mechanical field watch over the left cuff, and a small dial thermometer on its strap. One mesh, one draw call; the hands are
## real slivers of steel turned in the vertex shader. Frame of the sleeve: +Y away from the back of the wrist, +Z to the elbow.

const TILT := 0.98                # radians round the wrist from the watch to the thermometer

var _mat := ShaderMaterial.new()
var _said := Vector4.INF
var _wrist := 0


func _init() -> void:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_strap(st)
	_case(st, 0.0186, 0.0095, 0, false); _face(st, 0.0166, 0.0082, 2, false)
	_hand(st, 0.0088, 0.0021, 0.0089, 1, 4, false); _hand(st, 0.0138, 0.0015, 0.0094, 2, 4, false); _hand(st, 0.0145, 0.0005, 0.0098, 3, 5, false)
	_case(st, 0.0118, 0.0060, 0, true); _face(st, 0.0104, 0.0049, 3, true); _hand(st, 0.0088, 0.0011, 0.0055, 4, 5, true)
	mesh = st.commit()
	_mat.shader = preload("res://player/shaders/watch.gdshader")
	for t: String in ["dial", "leather"]: _mat.set_shader_parameter(t, load("res://player/tex/%s.png" % t))
	_mat.set_shader_parameter("noise_tex", load("res://player/tex/noise.png"))
	_mat.set_shader_parameter("tilt", Basis(Vector3.BACK, -TILT))
	_mat.set_shader_parameter("flip", 0.0)
	material_override = _mat; layers = Defs.R_VIEW; cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3.ONE * -0.08, Vector3.ONE * 0.16)


func set_hand(i: int) -> void:
	if i == _wrist: return
	_wrist = i
	_mat.set_shader_parameter("flip", 1.0 if i == 1 else 0.0)


func _v(st: SurfaceTool, p: Vector3, n: Vector3, uv: Vector2, turn: int, part: int, side: bool) -> void:
	st.set_color(Color(turn * 0.1, part * 0.1, 1.0 if side else 0.0)); st.set_normal(n); st.set_uv(uv); st.add_vertex(p)


func _quad(st: SurfaceTool, a: Array, turn: int, part: int, side: bool) -> void:       # four [pos, normal, uv], clockwise from outside
	for i in [0, 1, 2, 0, 2, 3]: _v(st, a[i][0], a[i][1], a[i][2], turn, part, side)


## A ring turned on a lathe: case, bezel sloping to the glass, inner wall down to the dial.
func _case(st: SurfaceTool, r: float, h: float, part: int, side: bool) -> void:
	var prof := [Vector2(r * 0.86, -0.004), Vector2(r, 0.0), Vector2(r * 1.03, h * 0.45), Vector2(r, h * 0.8), Vector2(r * 0.95, h), Vector2(r * 0.90, h), Vector2(r * 0.89, h * 0.82)]
	var n := 40
	for k in prof.size() - 1:
		var a: Vector2 = prof[k]; var b: Vector2 = prof[k + 1]; var e := (b - a).normalized(); var nn := Vector2(e.y, -e.x)
		for i in n:
			var q := []
			for s: Array in [[a, i], [b, i], [b, i + 1], [a, i + 1]]:
				var t := float(s[1]) / n * TAU; var c := Vector3(cos(t), 0, sin(t)); q.append([c * s[0].x + Vector3(0, s[0].y, 0), c * nn.x + Vector3(0, nn.y, 0), Vector2(t, s[0].y * 40.0)])
			_quad(st, q, 0, part, side)
	if not side:       # crown towards the hand, lugs for the strap
		_box(st, Vector3(0, h * 0.42, -r - 0.0022), Vector3(0.0026, 0.0024, 0.0022), 0, 0, side)
		for x: float in [-1.0, 1.0]:
			for z: float in [-1.0, 1.0]: _box(st, Vector3(x * r * 0.92, h * 0.25, z * r * 0.66), Vector3(0.0042, 0.0022, 0.0014), 0, 0, side)


func _box(st: SurfaceTool, c: Vector3, h: Vector3, turn: int, part: int, side: bool) -> void:
	for ax in 3:
		for s: float in [-1.0, 1.0]:
			var n := Vector3.ZERO; n[ax] = s; var u := Vector3.ZERO; u[(ax + 1) % 3] = 1.0; var w := n.cross(u)
			var q := []
			for m: Vector2 in [Vector2(-1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2(1, -1)]: q.append([c + (n + u * m.x - w * m.y) * h, n, m * 0.2])
			_quad(st, q, turn, part, side)


## The dial. 12 points away from the body when the forearm lies across it: -X. 3 is towards the hand.
func _face(st: SurfaceTool, r: float, y: float, part: int, side: bool) -> void:
	var n := 40
	for i in n:
		for t: float in [-1.0, float(i), float(i + 1)]:
			var a := t / n * TAU; var d := Vector2.ZERO if t < 0.0 else Vector2(cos(a), sin(a))
			_v(st, Vector3(d.x * r, y, d.y * r), Vector3.UP, Vector2(0.5 - d.y * 0.5, 0.5 + d.x * 0.5), 0, part, side)


func _hand(st: SurfaceTool, len: float, w: float, y: float, turn: int, part: int, side: bool) -> void:
	var a := Vector3(len * 0.18, y, -w * 0.5); var b := Vector3(len * 0.18, y, w * 0.5); var c := Vector3(-len * 0.9, y, w * 0.42); var d := Vector3(-len * 0.9, y, -w * 0.42)
	var up := [[a, Vector3.UP, Vector2.ZERO], [b, Vector3.UP, Vector2.ZERO], [c, Vector3.UP, Vector2.ZERO], [d, Vector3.UP, Vector2.ZERO]]
	_quad(st, up, turn, part, side)
	for p: Vector3 in [d, c, Vector3(-len, y, 0)]: _v(st, p, Vector3.UP, Vector2.ZERO, turn, part, side)


func _strap(st: SurfaceTool) -> void:
	var n := 40
	for i in n:
		for s: Array in [[0.0545, 1.0], [0.0520, -1.0]]:
			var q := []
			for m: Array in [[i, -1.0], [i, 1.0], [i + 1, 1.0], [i + 1, -1.0]]:
				var a := float(m[0]) / n * TAU; var d := Vector3(sin(a), cos(a) * 0.965, 0); q.append([d * s[0] + Vector3(0, 0, m[1] * 0.0082), d * s[1], Vector2(m[1] * 0.12, float(m[0]) / n * 6.0)])
			if s[1] > 0.0: q.reverse()
			_quad(st, q, 0, 1, false)
		var e := []
		for z: float in [-0.0082, 0.0082]:
			e = []
			for m: Array in [[i, 0.0520], [i, 0.0545], [i + 1, 0.0545], [i + 1, 0.0520]]:
				var a := float(m[0]) / n * TAU; e.append([Vector3(sin(a), cos(a) * 0.965, 0) * m[1] + Vector3(0, 0, z), Vector3(0, 0, signf(z)), Vector2(0.1, float(m[0]) / n * 6.0)])
			if z > 0.0: e.reverse()
			_quad(st, e, 0, 1, false)


func update(clock: float, air: float) -> void:
	var t := Vector4(fposmod(clock, 12.0) / 12.0 * TAU, fposmod(clock, 1.0) * TAU, floorf(fposmod(Time.get_ticks_msec() * 0.001, 60.0) * 5.0) / 300.0 * TAU, deg_to_rad(-135.0 + (clampf(air, -50.0, 10.0) + 50.0) * 4.5))
	if t.is_equal_approx(_said): return
	_said = t; _mat.set_shader_parameter("turn", t)
