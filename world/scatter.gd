extends Node3D
## What lies about in the forest: boulders, stumps, fallen trunks, junipers, and the small growth that pokes through the snow and tells
## where to dig.

const STRIDE := 8                  # kind, x, z, y of the soil, yaw, size, squash, seed
enum { BOULDER, STUMP, LOG, JUNIPER }
const THING := preload("shaders/thing.gdshader")
const GROWTH := preload("shaders/growth.gdshader")
## Meshes near and far. Each is one unit wide.
const MODELS := {BOULDER: ["boulder_0", "boulder_1", "boulder_2", "boulder_3"], STUMP: ["stump_0", "stump_1"], LOG: ["log_0"]}
const TALL := {"boulder_0": .548, "boulder_1": .437, "boulder_2": .831, "boulder_3": .402, "stump_0": .360, "stump_1": .343, "log_0": .260}
const NEAR := 26.0
const FAR := 130.0
const CELL := 8.0
const CELLS := 60                  # over 480 m
const SPROUTS := 700
enum { LINGON, BILBERRY, GRASS, TWIG }

var data: PackedFloat32Array
var land: Node3D
var nav: RefCounted
var forest: Node3D
var forage: RefCounted
var _rows := PackedFloat32Array()
var _model: Array[String] = []
var _sticks_out := PackedFloat32Array()      # how much of it stands out of the snow
var _batches := {}                           # name + "_0" or "_1" -> MultiMeshInstance3D
var _sprouts: MultiMeshInstance3D
var _cells: Array[PackedFloat32Array] = []
var _marks := {}                             # cell -> rows, for the forage of this night
var _seen := Vector3.INF


func load_from(all: Resource) -> void:
	data = all.get_meta("props")


func _frame(i: int) -> Transform3D:
	var a := i * STRIDE
	var at := Vector3(data[a + 1], data[a + 3], data[a + 2])
	var size := data[a + 5]
	var turn := Basis(Vector3.UP, data[a + 4])
	match int(data[a]):
		BOULDER:
			var name := _model[i]
			var tall := size * 2.0 * lerpf(TALL[name], .62, .4) * data[a + 6] * 1.2
			return Transform3D(turn.scaled_local(Vector3(size * 2, tall / TALL[name], size * 2)), at - Vector3.UP * tall * .16)
		STUMP:
			# The scans flare out into roots: the stump itself is about half as wide.
			return Transform3D(turn.scaled_local(Vector3(size * 3.6, data[a + 6] / TALL[_model[i]], size * 3.6)), at - Vector3.UP * .05)
		LOG:
			var way := turn.x
			var half := data[a + 6] * .5
			var from := at - way * half
			var to := at + way * half
			from.y = land.height(from.x, from.z) - land.snow(from.x, from.z)
			to.y = land.height(to.x, to.z) - land.snow(to.x, to.z)
			var axis := (to - from).normalized()
			var side := axis.cross(Vector3.UP).normalized()
			var thick := size * 2 / .26
			return Transform3D(Basis(axis * data[a + 6], side.cross(axis) * thick, side * thick), (from + to) * .5 - Vector3.UP * size * .2)
	return Transform3D(turn.scaled(Vector3.ONE * size), at)


func build() -> void:
	var count := data.size() / STRIDE
	var wood := StaticBody3D.new()
	var rock := StaticBody3D.new()
	for body: StaticBody3D in [wood, rock]:
		body.collision_layer = Defs.L_WORLD
		body.collision_mask = 0
		body.set_meta("surface", &"wood" if body == wood else &"rock")
	var hulls := {}
	_rows.resize(count * 16)
	for i in count:
		var a := i * STRIDE
		var kind := int(data[a])
		var seed_ := data[a + 7]
		var name := ""
		if kind != JUNIPER:
			var names: Array = MODELS[kind]
			name = names[int(seed_ * 97.0) % names.size()]
			if kind == BOULDER and data[a + 5] > 1.3:
				name = "boulder_0"
		_model.append(name)
		var frame := _frame(i)
		var snow: float = land.snow(frame.origin.x, frame.origin.z)
		var top: float = [TALL.get(name, 1.0) * frame.basis.y.length()][0] + frame.origin.y - data[a + 3]
		_sticks_out.append(top - snow)
		var cap := clampf(.10 + snow * .22 + seed_ * .08, 0, .34) if kind != LOG else .10 + seed_ * .08
		if kind == STUMP:
			cap = minf(cap, data[a + 5] * 1.3)
		var b := frame.basis
		var row := [b.x.x, b.y.x, b.z.x, frame.origin.x, b.x.y, b.y.y, b.z.y, frame.origin.y, b.x.z, b.y.z, b.z.z, frame.origin.z, cap, fmod(seed_ * 13.7, 1.0), seed_, 0]
		if kind == JUNIPER:
			row[12] = .45 + seed_ * .3
		for k in 16:
			_rows[i * 16 + k] = row[k]
		if kind == JUNIPER:
			continue
		var node := CollisionShape3D.new()
		var size := data[a + 5]
		match kind:
			BOULDER:
				if not hulls.has(name):
					hulls[name] = _hull(name)
				var points: PackedVector3Array = hulls[name]
				var hull := ConvexPolygonShape3D.new()
				hull.points = Transform3D(b, Vector3.ZERO) * points
				node.shape = hull
				node.position = frame.origin
				rock.add_child(node)
				nav.add_boulder(Vector3(data[a + 1], data[a + 3] + size * .15, data[a + 2]), size * .86)
			STUMP:
				var foot := CylinderShape3D.new()
				foot.radius = size
				foot.height = data[a + 6] + .2
				node.shape = foot
				node.position = Vector3(data[a + 1], data[a + 3] + data[a + 6] * .5 - .1, data[a + 2])
				wood.add_child(node)
				if _sticks_out[i] > .3:
					nav.add_boulder(node.position, size + .1)
			LOG:
				var trunk := CylinderShape3D.new()
				trunk.radius = size * .9
				trunk.height = data[a + 6]
				node.shape = trunk
				node.transform = Transform3D(Basis(-b.y.normalized(), b.x.normalized(), b.z.normalized()), frame.origin + Vector3.UP * size)
				wood.add_child(node)
	add_child(wood)
	add_child(rock)
	await get_tree().process_frame
	if DisplayServer.get_name() == "headless":
		return
	var paint := ShaderMaterial.new()
	paint.shader = THING
	paint.set_shader_parameter("thing_color", preload("assets/things/color.png"))
	paint.set_shader_parameter("thing_detail", preload("assets/things/detail.png"))
	paint.set_shader_parameter("surface_detail", preload("assets/surfaces/detail.png"))
	for kind: int in MODELS:
		for name: String in MODELS[kind]:
			_batches[name + "_0"] = _batch(load("res://world/assets/things/%s_0.res" % name), paint, 40)
	for name: String in ["boulder_1", "stump_1", "log_0"]:
		_batches[name + "_1"] = _batch(load("res://world/assets/things/%s_1.res" % name), paint, 60)
	_batches["juniper"] = _batch(load("res://world/assets/trees/juniper.res"), null, 24)
	var green := ShaderMaterial.new()
	green.shader = GROWTH
	green.set_shader_parameter("growth_color", preload("assets/trees/growth_color.png"))
	green.set_shader_parameter("growth_shape", preload("assets/trees/growth_shape.png"))
	_sprouts = _batch(_tuft(), green, SPROUTS)
	var job := WorkerThreadPool.add_task(_sow)
	while not WorkerThreadPool.is_task_completed(job):
		await get_tree().process_frame
	WorkerThreadPool.wait_for_task_completion(job)


func _hull(name: String) -> PackedVector3Array:
	var mesh: Mesh = load("res://world/assets/things/%s_1.res" % name)
	var shape := mesh.create_convex_shape(true, true)
	return shape.points


func _batch(mesh: Mesh, paint: Material, size: int) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = size
	many.visible_instance_count = 0
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = AABB(Vector3(-FAR, -40, -FAR), Vector3(FAR * 2, 80, FAR * 2))
	add_child(node)
	return node


## Two crossed cards, one unit tall and half as wide, rooted at the bottom.
static func _tuft() -> ArrayMesh:
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for turn in 2:
		var side := Vector3(1, 0, 0) if turn == 0 else Vector3(.2, 0, 1).normalized()
		for k: Vector2 in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
			tool.set_uv(Vector2(k.x, 1 - k.y))
			tool.set_normal(side.cross(Vector3.UP))
			tool.add_vertex(side * (k.x - .5) * .5 + Vector3.UP * k.y)
	return tool.commit()


static func _sprout(out: PackedFloat32Array, at: Vector3, tall: float, wide: float, turn: float, kind: int, hue: float, frost: float) -> void:
	var c := cos(turn) * wide
	var s := sin(turn) * wide
	out.append_array([c, 0, s, at.x, 0, tall, 0, at.y, -s, 0, c, at.z, kind, hue, frost, 0])


## The small growth of the whole map, by what grows where. On a worker thread.
func _sow() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1941
	_cells.resize(CELLS * CELLS)
	for cz in CELLS:
		for cx in CELLS:
			var rows := PackedFloat32Array()
			for n in 7:
				# Plants stand together, so each throw of the dice is a clump.
				var mx := (cx + rng.randf()) * CELL - 240
				var mz := (cz + rng.randf()) * CELL - 240
				var snow: float = land.snow(mx, mz)
				if land.on_lake(mx, mz) or snow < .04:
					continue
				var shade: float = land.cover(mx, mz)
				var wet := mz > 80 and Vector2((mx + 130) / 60, (mz - 130) / 46).length() < 1.05
				# Deep snow buries everything.
				if rng.randf() > clampf(1.25 - snow * 1.15, .03, .9) + (.5 if wet else 0.0):
					continue
				var kind := GRASS if wet else BILBERRY
				if not wet and rng.randf() < (.55 if shade < .4 else .3):
					kind = TWIG
				var many := rng.randi_range(2, 7) if kind != TWIG else rng.randi_range(1, 2)
				for k in many:
					var x := mx + rng.randfn(0, .28)
					var z := mz + rng.randfn(0, .28)
					var tall := rng.randf_range(.12, .34) if kind != TWIG else rng.randf_range(.18, .5)
					_sprout(rows, Vector3(x, land.height(x, z) - .06, z), tall, tall * rng.randf_range(.9, 1.7), rng.randf() * TAU, kind, rng.randf(), rng.randf())
			_cells[cz * CELLS + cx] = rows


## Marks the food of the night the way the forest does: a few evergreen leaves over the berries, stems over the moss.
func dress() -> void:
	_marks.clear()
	_seen = Vector3.INF
	var rng := RandomNumberGenerator.new()
	for spot: Dictionary in forage.spots:
		rng.seed = spot.id
		var at: Vector3 = spot.pos
		var key := Vector2i(int((at.x + 240) / CELL), int((at.z + 240) / CELL))
		if not _marks.has(key):
			_marks[key] = PackedFloat32Array()
		var rows: PackedFloat32Array = _marks[key]
		var kind: int = {&"puolukka": LINGON, &"sammal": BILBERRY, &"mushroom": TWIG}[spot.kind]
		for n in (5 if kind == LINGON else 2):
			var x := at.x + rng.randfn(0, .20)
			var z := at.z + rng.randfn(0, .20)
			var tall := rng.randf_range(.10, .20)
			_sprout(rows, Vector3(x, land.height(x, z) - .04, z), tall, tall * rng.randf_range(1.0, 1.6), rng.randf() * TAU, kind, rng.randf(), rng.randf() * .8)
		_marks[key] = rows


func follow(eye: Vector3) -> void:
	if _batches.is_empty() or Vector2(eye.x - _seen.x, eye.z - _seen.z).length_squared() < 6.25:
		return
	_seen = eye
	var filled := {}
	for name: String in _batches:
		filled[name] = PackedFloat32Array()
	var list := PackedVector2Array()
	for i in _model.size():
		var dx := data[i * STRIDE + 1] - eye.x
		var dz := data[i * STRIDE + 2] - eye.z
		var d := dx * dx + dz * dz
		if d < FAR * FAR and (_sticks_out[i] > .02 or d < 144):
			list.append(Vector2(d, i))
	list.sort()
	for entry in list:
		var i := int(entry.y)
		var name := _model[i]
		if name == "":
			name = "juniper"
			if entry.x > 3000:
				continue
		elif entry.x < NEAR * NEAR:
			name += "_0"
		else:
			name = {"b": "boulder_1", "s": "stump_1", "l": "log_0"}[name[0]] + "_1"
		filled[name].append_array(_rows.slice(i * 16, i * 16 + 16))
	for name: String in _batches:
		_fill(_batches[name], filled[name], eye)
	var rows := PackedFloat32Array()
	var x0 := int((eye.x + 240) / CELL)
	var z0 := int((eye.z + 240) / CELL)
	for ring in 3:
		for z in range(z0 - ring, z0 + ring + 1):
			for x in range(x0 - ring, x0 + ring + 1):
				if maxi(absi(x - x0), absi(z - z0)) == ring and x >= 0 and z >= 0 and x < CELLS and z < CELLS:
					rows.append_array(_cells[z * CELLS + x])
					if _marks.has(Vector2i(x, z)):
						rows.append_array(_marks[Vector2i(x, z)])
	_fill(_sprouts, rows, eye)


func _fill(node: MultiMeshInstance3D, rows: PackedFloat32Array, eye: Vector3) -> void:
	var many := node.multimesh
	var n := mini(rows.size() / 16, many.instance_count)
	many.visible_instance_count = n
	node.visible = n > 0
	if n == 0:
		return
	node.position = eye
	rows.resize(many.instance_count * 16)
	for i in n:
		rows[i * 16 + 3] -= eye.x
		rows[i * 16 + 7] -= eye.y
		rows[i * 16 + 11] -= eye.z
	many.buffer = rows
