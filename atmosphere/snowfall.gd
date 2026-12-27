extends Node3D
## Falling flakes, diamond dust and blown powder: two MultiMeshes whose vertex shaders do all the work, and a small map of
## the canopy around the player that keeps snow from falling under dense spruces.

const CAPACITY := 22000
const CURTAINS := 28
const GRID := 32                    # canopy cells per side
const STEP := 1.5                   # m
const DUST := 1400

var flakes: MultiMeshInstance3D
var gusts: MultiMeshInstance3D
var mat := ShaderMaterial.new()
var gust_mat := ShaderMaterial.new()
var density := 0.8
var particles := 0.8
var snowfall := 0.0
var wind := 0.0
var ice := 0.0
var fall := 1.0
var _drift := Vector3.ZERO
var _scroll := 0.0
var _canopy := PackedByteArray()
var _canopy_img: Image
var _canopy_tex: ImageTexture
var _at := Vector2i(1 << 20, 0)
var _todo: Array[Vector2i] = []


func _ready() -> void:
	mat.shader = load("res://atmosphere/shaders/snowfall.gdshader")
	mat.set_shader_parameter("flake_tex", load("res://atmosphere/textures/flakes.png"))
	mat.render_priority = 2
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	flakes = _multi("Flakes", q, CAPACITY, mat)
	gust_mat.shader = load("res://atmosphere/shaders/gust.gdshader")
	gust_mat.set_shader_parameter("noise_tex", load("res://atmosphere/textures/macro.png"))
	gust_mat.render_priority = 1
	var strip := PlaneMesh.new()
	strip.orientation = PlaneMesh.FACE_Z
	strip.size = Vector2.ONE
	strip.subdivide_width = 11
	gusts = _multi("Gusts", strip, CURTAINS, gust_mat)
	_canopy.resize(GRID * GRID)
	_canopy_img = Image.create_from_data(GRID, GRID, false, Image.FORMAT_R8, _canopy)
	_canopy_tex = ImageTexture.create_from_image(_canopy_img)
	mat.set_shader_parameter("canopy_tex", _canopy_tex)
	gust_mat.set_shader_parameter("canopy_tex", _canopy_tex)


func _multi(n: String, mesh: Mesh, count: int, m: Material) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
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


func refresh() -> void:
	var n := int(minf((12500.0 * pow(snowfall, 0.75) if snowfall > 0.0 else 0.0) * density, CAPACITY))
	var dust := n == 0 and ice > 0.05
	if dust:
		n = int(DUST * ice * density)
	mat.set_shader_parameter("ice", 1.0 if dust else 0.0)
	flakes.multimesh.visible_instance_count = n
	flakes.visible = n > 0
	var k := smoothstep(0.35, 0.95, wind)
	var c := int(minf(ceilf(18.0 * k * particles), CURTAINS))
	gusts.multimesh.visible_instance_count = c
	gusts.visible = c > 0
	gust_mat.set_shader_parameter("strength", 0.34 * k)


func step(delta: float, wind_now: Vector3, eye: Vector3, t: float, ground_y: float) -> void:
	if not flakes.visible and not gusts.visible:
		return
	_follow_canopy(eye)
	var v := wind_now * 0.75 + Vector3(0, -(fall if snowfall > 0.0 else 0.12), 0)
	_drift += v * delta
	if _drift.length_squared() > 4e7:
		_drift = Vector3.ZERO
	mat.set_shader_parameter("drift", _drift)
	mat.set_shader_parameter("velocity", v)
	mat.set_shader_parameter("t", t)
	if gusts.visible:
		_scroll += wind_now.length() * delta
		gust_mat.set_shader_parameter("scroll", _scroll)
		gust_mat.set_shader_parameter("wind_dir", Vector3(wind_now.x, 0, wind_now.z).normalized())
		gust_mat.set_shader_parameter("ground_y", ground_y)
		gust_mat.set_shader_parameter("t", t)


## 48 m around the player, addressed toroidally, a few cells per frame.
func _follow_canopy(eye: Vector3) -> void:
	if Game.world == null or not Game.world.has_method("canopy"):
		return
	var c := Vector2i(roundi(eye.x / STEP), roundi(eye.z / STEP))
	if c != _at:
		var h := GRID / 2
		var far := absi(c.x - _at.x) >= GRID or absi(c.y - _at.y) >= GRID
		for dz in range(-h, h):
			for dx in range(-h, h):
				var p := c + Vector2i(dx, dz)
				var o := p - _at
				if far or o.x < -h or o.x >= h or o.y < -h or o.y >= h:
					_todo.append(p)
		_at = c
	if _todo.is_empty():
		return
	for i in mini(_todo.size(), 40):
		var p: Vector2i = _todo.pop_back()
		var x := p.x * STEP
		var z := p.y * STEP
		_canopy[posmod(p.y, GRID) * GRID + posmod(p.x, GRID)] = int(clampf(Game.world.canopy(Vector3(x, eye.y, z)), 0.0, 1.0) * 255.0)
	_canopy_img.set_data(GRID, GRID, false, Image.FORMAT_R8, _canopy)
	_canopy_tex.update(_canopy_img)
