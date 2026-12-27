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
const SPRIGS := 24                 # berry patches drawn at once
const FIRST_TALL := .10             # what shows of the first patch, seen from 27 cm above the snow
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
var _patches := {}                           # id of a spot -> row of its sprigs
var _sprigs: MultiMeshInstance3D
var _plant := AABB()                         # one patch as modelled, metres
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
	var plant := _sprig()
	_plant = plant.get_aabb()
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
	_batches["juniper"] = _batch(load("res://world/assets/trees/juniper.res"), forest._leaves, 24)      # same twigs and shader as the trees
	var green := ShaderMaterial.new()
	green.shader = GROWTH
	green.set_shader_parameter("growth_color", preload("assets/trees/growth_color.png"))
	green.set_shader_parameter("growth_shape", preload("assets/trees/growth_shape.png"))
	_sprouts = _batch(_tuft(), green, SPROUTS)
	var berries := green.duplicate()
	berries.set_shader_parameter("reach", 24.0)
	_sprigs = _batch(plant, berries, SPRIGS)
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


## One patch of lingonberry standing out of the snow, a metre across: low shoots with thick oval leaves in two rows, and clusters of
## frozen berries nodding from their tips. All of it modelled; the vertex colour says so: red 0, green 1 on leaves, blue which leaf.
static func _sprig() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 61
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 63:
		# They come up in tufts, close enough together to make one dark spot from across a clearing.
		var a := (n % 7) * TAU / 6 + .4 * sin((n % 7) * 5.0)
		var r := (0.0 if n % 7 == 6 else .27 + .07 * sin((n % 7) * 3.1))
		var root := Vector3(cos(a) * r + rng.randfn(0, .042), -.05, sin(a) * r + rng.randfn(0, .042))
		a = atan2(root.z, root.x)
		r = Vector2(root.x, root.z).length()
		var tall := rng.randf_range(.15, .25) * (1.2 - r)
		var tip := Vector3.UP * tall + Vector3(cos(a), 0, sin(a)) * (r * .35 + rng.randf() * .05) + Vector3(rng.randfn(0, .03), 0, rng.randfn(0, .03))
		var way := tip.normalized()
		var side := way.cross(Vector3(cos(a * 1.7), .2, sin(a * 1.7))).normalized()
		var leaves := rng.randi_range(8, 11)
		for k in leaves:
			var t := .22 + .78 * k / leaves
			var out := (side * (1 if k % 2 else -1) + way.cross(side) * rng.randfn(0, .7) + way * .45).normalized()
			_leaf(tool, root + tip * t, out, way, rng.randf_range(.032, .046), rng.randf())
		tool.set_color(Color(0, 1, .95))
		var thin := side * .0016
		for p: Vector3 in [root - thin, root + thin, root + tip]:
			tool.set_normal(way.cross(side))
			tool.set_uv(Vector2(.5, 1))
			tool.add_vertex(p)
		if n % 2 == 0:
			continue
		var bunch := root + tip * 1.02 + Vector3(cos(a), -.4, sin(a)) * .018
		for b in rng.randi_range(3, 6):
			_berry(tool, bunch + Vector3(rng.randfn(0, .012), rng.randfn(0, .010), rng.randfn(0, .012)), rng.randf_range(.0065, .0085))
	for b in 10:                                         # and a few that fell on the snow
		var a := rng.randf() * TAU
		var r := rng.randf_range(.12, .46)
		_berry(tool, Vector3(cos(a) * r, .004, sin(a) * r), .007)
	return tool.commit()


static func _leaf(tool: SurfaceTool, at: Vector3, out: Vector3, up: Vector3, long: float, which: float) -> void:
	var wide := out.cross(up).normalized() * long * .29
	var normal := wide.cross(out).normalized()
	if normal.y < 0:
		normal = -normal
	tool.set_color(Color(0, 1, which))
	# Folded along the middle, the rim bent down.
	var rim := [at, at + out * long * .42 + wide, at + out * long * .8 + wide * .72, at + out * long, at + out * long * .8 - wide * .72, at + out * long * .42 - wide]
	var middle := at + out * long * .5 + normal * long * .10
	for tri: Array in [[rim[0], rim[1], middle], [rim[1], rim[2], middle], [rim[2], rim[4], middle], [rim[4], rim[5], middle], [rim[5], rim[0], middle]]:
		for p: Vector3 in tri:
			tool.set_normal((normal + (p - middle) * 9.0).normalized())
			tool.set_uv(Vector2(.5, .4))
			tool.add_vertex(p)


static func _berry(tool: SurfaceTool, at: Vector3, r: float) -> void:
	tool.set_color(Color.BLACK)
	var ring := func(k: float, y: float) -> Vector3: return Vector3(cos(k * TAU / 5) * .894, y, sin(k * TAU / 5) * .894)
	for k in 5:
		for tri: Array in [[Vector3.UP, ring.call(k, .447), ring.call(k + 1, .447)], [ring.call(k, .447), ring.call(k + .5, -.447), ring.call(k + 1, .447)],
				[ring.call(k + 1, .447), ring.call(k + .5, -.447), ring.call(k + 1.5, -.447)], [Vector3.DOWN, ring.call(k + 1.5, -.447), ring.call(k + .5, -.447)]]:
			for p: Vector3 in tri:
				tool.set_normal(p.normalized())
				tool.set_uv(Vector2(.5, .5 - p.y * .5))
				tool.add_vertex(at + p * r)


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


## Marks the food of the night the way the forest does: evergreen leaves with a few frozen berries over a patch, stems over the moss.
func dress() -> void:
	_marks.clear()
	_patches.clear()
	_seen = Vector3.INF
	var rng := RandomNumberGenerator.new()
	for spot: Dictionary in forage.spots:
		rng.seed = spot.id
		var at: Vector3 = spot.pos
		if spot.kind == &"puolukka":
			# A plant leans with the land under it, and stands the same distance out of deep and shallow snow.
			var size := rng.randf_range(.85, 1.05) + .10 * (int(spot.amount) - 2)
			var first: bool = spot.id == 9999
			if first:
				size = .72                           # he wakes with his face 60 cm from this one
			var turn := rng.randf() * TAU
			var x_way := Vector3(cos(turn), 0, sin(turn))
			var z_way := Vector3(-sin(turn), 0, cos(turn))
			x_way.y = (land.height(at.x + x_way.x * .4, at.z + x_way.z * .4) - land.height(at.x - x_way.x * .4, at.z - x_way.z * .4)) / .8
			z_way.y = (land.height(at.x + z_way.x * .4, at.z + z_way.z * .4) - land.height(at.x - z_way.x * .4, at.z - z_way.z * .4)) / .8
			x_way *= size
			z_way *= size
			var tall := size if first else rng.randf_range(.9, 1.15) * size
			# The first is snowed in to the tips of its shoots, so that it is below the eyes of a man lying down.
			var foot: float = land.height(at.x, at.z) - (maxf(0, _plant.end.y * tall - FIRST_TALL) if first else 0.0)
			_patches[spot.id] = PackedFloat32Array([x_way.x, 0, z_way.x, at.x, x_way.y, tall, z_way.y, foot, x_way.z, 0, z_way.z, at.z, LINGON, rng.randf() * .7, rng.randf() * .12, 0])
			continue
		var key := Vector2i(int((at.x + 240) / CELL), int((at.z + 240) / CELL))
		if not _marks.has(key):
			_marks[key] = PackedFloat32Array()
		var rows: PackedFloat32Array = _marks[key]
		var kind: int = {&"sammal": BILBERRY, &"mushroom": TWIG}[spot.kind]
		for n in 4:
			var x := at.x + rng.randfn(0, .20)
			var z := at.z + rng.randfn(0, .20)
			var tall := rng.randf_range(.14, .26)
			_sprout(rows, Vector3(x, land.height(x, z) - .04, z), tall, tall * rng.randf_range(1.0, 1.6), rng.randf() * TAU, kind, rng.randf(), rng.randf() * .8)
		_marks[key] = rows


## The patch has been dug up: its leaves and berries are gone.
func bare(id: int) -> void:
	if _patches.erase(id):
		_show_patches(_seen)


func _show_patches(eye: Vector3) -> void:
	if _sprigs == null or eye == Vector3.INF:
		return
	var rows := PackedFloat32Array()
	for id: int in _patches:
		var row: PackedFloat32Array = _patches[id]
		if absf(row[3] - eye.x) < 28 and absf(row[11] - eye.z) < 28:
			rows.append_array(row)
	_fill(_sprigs, rows, eye)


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
	_show_patches(eye)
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
