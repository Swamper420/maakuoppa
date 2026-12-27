extends Node3D
## Everything that covers his sight. One mesh on the head: movement tunnel (headset), the narrowing of a freezing man, frost
## at the rim, darkness. And one in the world: the snow he has pulled over his face, with a gap to look through.

const RINGS := 7
const SEGS := 48

var player: CharacterBody3D
var mat := ShaderMaterial.new()
var rim: MeshInstance3D
var burrow: MeshInstance3D
var twig: MeshInstance3D
var tunnel := 0.0                # target of the comfort vignette 0..1
var wall := 0.0                  # target: a wall holds his head back. Only the rim darkens, the middle stays clear
var blind := 0.0                 # target: his eyes are in something and there is no way out
var flash := 0.0                 # a blow: dark, then back
var _tunnel := 0.0
var _wall := 0.0
var _blind := 0.0
var dark := 0.0                  # what the middle of the view has lost, 0..1
var _frost := 0.0
var _at := Vector3.ZERO
var _yaw := 0.0


func _ready() -> void:
	rim = MeshInstance3D.new(); rim.name = "Rim"; add_child(rim); rim.top_level = true
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for r in RINGS + 1:
		for s in SEGS + 1: st.set_uv(Vector2(float(r) / RINGS, float(s) / SEGS)); st.add_vertex(Vector3.ZERO)
	for r in RINGS:
		for s in SEGS:
			var a := r * (SEGS + 1) + s; var b := a + SEGS + 1
			for i in [a, b, a + 1, a + 1, b, b + 1]: st.add_index(i)
	rim.mesh = st.commit()
	mat.shader = preload("res://player/shaders/veil.gdshader"); mat.render_priority = 88
	mat.set_shader_parameter("noise_tex", load("res://player/tex/noise.png"))
	rim.material_override = mat; rim.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rim.custom_aabb = AABB(Vector3.ONE * -3, Vector3.ONE * 6); rim.visible = false; rim.layers = Defs.R_VIEW
	burrow = MeshInstance3D.new(); burrow.name = "Burrow"; add_child(burrow); burrow.top_level = true
	burrow.mesh = _burrow_mesh()
	var bm := ShaderMaterial.new(); bm.shader = preload("res://player/shaders/burrow.gdshader")
	bm.set_shader_parameter("noise_tex", load("res://player/tex/noise.png"))
	burrow.material_override = bm; burrow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; burrow.layers = Defs.R_VIEW
	bm.render_priority = 85   # below captions and the pause panel
	burrow.custom_aabb = AABB(Vector3.ONE * -1.2, Vector3.ONE * 2.4); burrow.visible = false
	twig = MeshInstance3D.new(); twig.name = "Twig"; add_child(twig); twig.top_level = true; twig.mesh = _twig_mesh(); twig.visible = false
	var tm := ShaderMaterial.new(); tm.shader = preload("res://player/shaders/twig.gdshader"); tm.set_shader_parameter("noise_tex", load("res://player/tex/noise.png"))
	tm.render_priority = 86   # above the burrow shell, below rim and menus
	twig.material_override = tm; twig.layers = Defs.R_VIEW; twig.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Birch, 15 cm out of the mouth, 9 mm thick and thinning, a little crooked, hollow at the end.
func _twig_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14; var m := 18; var ring := func(k: int) -> Transform3D:
		var t := float(k) / m
		return Transform3D(Basis(Vector3.UP, 0.05 * sin(t * 5.0)) * Basis(Vector3.RIGHT, 0.06 * sin(t * 4.0 + 1.0)), Vector3(0.0022 * sin(t * 6.0), 0.0025 * sin(t * 4.3), -0.15 * t))
	for k in m + 1:
		var x: Transform3D = ring.call(k); var r := lerpf(0.0046, 0.0036, float(k) / m) * (1.0 + 0.14 * exp(-pow((float(k) / m - 0.55) * 22.0, 2.0)))
		for i in n + 1:
			var a := float(i) / n * TAU; var d := x.basis * Vector3(cos(a), sin(a), 0)
			st.set_color(Color(0, 0, 0)); st.set_normal(d); st.set_uv(Vector2(float(i) / n, 0.15 * k / m)); st.add_vertex(x.origin + d * r)
	for k in m:
		for i in n:
			var a := k * (n + 1) + i; var b := a + n + 1
			for q in [a, a + 1, b, a + 1, b + 1, b]: st.add_index(q)
	var e: Transform3D = ring.call(m); var base := (m + 1) * (n + 1)
	for i in n + 1:
		var a := float(i) / n * TAU
		st.set_color(Color(0.05, 0, 0)); st.set_normal(-e.basis.z); st.set_uv(Vector2(float(i) / n, 0.15)); st.add_vertex(e.origin + e.basis * Vector3(cos(a), sin(a), 0) * 0.0036)
	st.set_color(Color(1, 0, 0)); st.set_normal(-e.basis.z); st.set_uv(Vector2(0.5, 0.15)); st.add_vertex(e.origin)
	for i in n:
		for q in [base + i, base + i + 1, base + n + 1]: st.add_index(q)
	return st.commit()


## A shell of snow around the head, seen from inside. Vertices are directions; the shader makes the lumps and the gap.
func _burrow_mesh() -> ArrayMesh:
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nu := 72; var nv := 40
	for y in nv + 1:
		var e := lerpf(-PI * 0.495, PI * 0.495, float(y) / nv)
		for x in nu + 1:
			var a := float(x) / nu * TAU
			var d := Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))
			st.set_normal(-d); st.set_uv(Vector2(wrapf(a, -PI, PI) if x < nu else 0.0, e)); st.add_vertex(d)
	for y in nv:
		for x in nu:
			var a := y * (nu + 1) + x; var b := a + nu + 1
			for i in [a, a + 1, b, a + 1, b + 1, b]: st.add_index(i)
	return st.commit()


func clear() -> void:
	flash = 0.0; wall = 0.0; _wall = 0.0; blind = 0.0; _blind = 0.0; tunnel = 0.0; _tunnel = 0.0; _frost = 0.0


func blink() -> void: _blind = 1.0


func sync_head() -> void:
	if rim.visible: rim.global_transform = player.head()
	if twig.visible: twig.global_transform = player.head() * Transform3D(Basis(Vector3.UP, 0.10) * Basis(Vector3.RIGHT, 0.10), Vector3(0.012, -0.080, -0.055))
	if burrow.visible:
		_at = player.head_position()
		burrow.global_transform = Transform3D(Basis(Vector3.UP, _yaw), _at)


func update(delta: float, ko: float) -> void:
	var b: RefCounted = player.body
	var on := Game.playing() or Game.state in [Game.State.DEAD, Game.State.NIGHT_END]
	_tunnel = lerpf(_tunnel, tunnel, 1.0 - exp(-delta * (9.0 if tunnel > _tunnel else 5.0)))
	_wall = move_toward(_wall, wall, delta * 3.0)
	_blind = move_toward(_blind, blind, delta * (2.5 if blind > _blind else 7.0))
	flash = maxf(flash - delta * 1.6, 0.0)
	var dim: float = b.dim() if on else 0.0
	_frost = lerpf(_frost, (smoothstep(35.4, 32.5, b.core) * 0.8 + 0.2 * b.chill[&"nose"]) if on else 0.0, 1.0 - exp(-delta * 0.5))
	dark = maxf(_blind, maxf(flash, ko if on else 0.0))
	var show := _tunnel > 0.01 or _wall > 0.01 or dark > 0.005 or dim > 0.01 or _frost > 0.03
	if rim.visible != show: rim.visible = show
	if show:
		rim.global_transform = player.head()
		mat.set_shader_parameter("tunnel", _tunnel); mat.set_shader_parameter("dark", dark); mat.set_shader_parameter("wall", _wall)
		mat.set_shader_parameter("dim", dim); mat.set_shader_parameter("frost", _frost)
	if twig.visible != player.twig(): twig.visible = player.twig()
	# from the corner of the mouth, 8 cm under the eyes: only its far end is in sight, foreshortened
	if twig.visible: twig.global_transform = player.head() * Transform3D(Basis(Vector3.UP, 0.10) * Basis(Vector3.RIGHT, 0.10), Vector3(0.012, -0.080, -0.055))
	var bur: float = player.digger.buried
	if burrow.visible != (bur > 0.02): burrow.visible = bur > 0.02; _at = player.head_position(); _yaw = player.yaw
	if burrow.visible:
		_at = player.head_position()
		_yaw = lerp_angle(_yaw, player.yaw, 1.0 - exp(-delta * (0.6 if absf(angle_difference(_yaw, player.yaw)) < 0.7 else 2.5)))
		burrow.global_transform = Transform3D(Basis(Vector3.UP, _yaw), _at)
		(burrow.material_override as ShaderMaterial).set_shader_parameter("cover", bur)
