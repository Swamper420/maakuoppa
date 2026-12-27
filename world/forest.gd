extends Node3D
## Every tree: one list, drawn as cards everywhere, as meshes near the eye and as shadow cards around it. Also trunk collision and the
## grid that sight(), path() and trees_near() read.

const STRIDE := 10            # x, z, height, girth, kind, yaw, snow load, hue, radius of the foot, y of the soil
const CELL := 8.0
const CELLS := 64             # over the map of 512 m
const KINDS := 8
const FADE := 4.0
const NEAR := [14, 22, 44, 84]            # full models by gfx/forest
const REACH := [20.0, 24.0, 34.0, 46.0]
const SHADES := [0, 70, 130, 200]         # shadow cards by gfx/shadows
## Crown per kind: radius as a share of girth, bare part of the trunk, how much of the view it takes.
const CROWN := [.185, .150, .215, .125, .150, .165, .150, .10]
const BARE := [.03, .19, .01, .05, .52, .34, .30, .30]
const DENSE := [.80, .72, .80, .80, .42, .45, .22, .10]

## Mesh, row in the atlas of views, and half width of the card at the top, the middle and the root as a share of the baked cell.
const LOOKS := [
	[0, 0, Vector3(.16, .56, .74)], [1, 1, Vector3(.16, .54, .65)], [2, 2, Vector3(.14, .59, .90)], [0, 0, Vector3(.16, .56, .74)],
	[1, 1, Vector3(.16, .54, .65)], [1, 1, Vector3(.16, .54, .65)], [3, 3, Vector3(.30, .92, 1.0)], [3, 3, Vector3(.30, .92, 1.0)],
]
const ROWS := 4

const TREE := preload("shaders/tree.gdshader")
const TREE_FAR := preload("shaders/tree_far.gdshader")

var data: PackedFloat32Array
var count := 0
var cells: Array[PackedInt32Array] = []      # trees whose trunk stands in the cell
var _rows := PackedFloat32Array()            # MultiMesh rows of 16 floats
var _tiles: Array[MultiMeshInstance3D] = []
var _near: Array[MultiMesh] = []
var _shade: MultiMeshInstance3D
var _leaves := ShaderMaterial.new()
var _views := ShaderMaterial.new()
var _casting := ShaderMaterial.new()
var _seen := Vector3.INF
var _level := 2
var _shadows := 2
var _distance := 260.0


func load_from(all: Resource) -> void:
	data = all.get_meta("trees")
	count = data.size() / STRIDE
	cells.resize(CELLS * CELLS)
	for i in count:
		var cx := clampi(int((data[i * STRIDE] + 256) / CELL), 0, CELLS - 1)
		var cz := clampi(int((data[i * STRIDE + 1] + 256) / CELL), 0, CELLS - 1)
		cells[cz * CELLS + cx].append(i)


static func rows(from: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := from.size() / STRIDE
	out.resize(n * 16)
	for i in n:
		var a := i * STRIDE
		var b := i * 16
		var girth := from[a + 3]
		var c := cos(from[a + 5]) * girth
		var s := sin(from[a + 5]) * girth
		out[b] = c
		out[b + 2] = s
		out[b + 3] = from[a]
		out[b + 5] = from[a + 2]
		out[b + 7] = from[a + 9] - .06
		out[b + 8] = -s
		out[b + 10] = c
		out[b + 11] = from[a + 1]
		out[b + 12] = from[a + 6]
		out[b + 13] = from[a + 7]
		out[b + 14] = from[a + 4]
	return out


func build(outer: PackedFloat32Array) -> void:
	if DisplayServer.get_name() != "headless":
		_leaves.shader = TREE
		_leaves.set_shader_parameter("branch_color", preload("assets/trees/branch_color.png"))
		_leaves.set_shader_parameter("branch_shape", preload("assets/trees/branch_shape.png"))
		for paint: ShaderMaterial in [_views, _casting]:
			paint.shader = TREE_FAR
			paint.set_shader_parameter("views_color", preload("assets/trees/views_color.png"))
			paint.set_shader_parameter("views_shape", preload("assets/trees/views_shape.png"))
			paint.set_shader_parameter("kinds", float(ROWS))
			paint.set_shader_parameter("span", LOOKS.map(func(l: Array) -> Vector3: return l[2]))
			paint.set_shader_parameter("row", PackedInt32Array(LOOKS.map(func(l: Array) -> int: return l[1])))
		_casting.set_shader_parameter("cast", true)
		var task := WorkerThreadPool.add_task(func() -> void: _rows = rows(data))
		while not WorkerThreadPool.is_task_completed(task):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(task)
		_plant(_rows, 128.0, _card(2))
		await get_tree().process_frame
		_plant(rows(outer), 248.0, _card(1))
		for kind in KINDS:
			_near.append(_batch(load("res://world/assets/trees/tree_%d.res" % LOOKS[kind][0]), _leaves, NEAR[3], AABB(Vector3(-60, -30, -60), Vector3(120, 90, 120))).multimesh)
		_shade = _batch(_card(2), _casting, SHADES[3], AABB(Vector3(-60, -30, -60), Vector3(120, 90, 120)))
		_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		Settings.watch("gfx/forest", self, func(v: int) -> void: _level = v; _seen = Vector3.INF)
		Settings.watch("gfx/shadows", self, func(v: int) -> void: _shadows = v; _seen = Vector3.INF; _shade.visible = v > 0)
		Settings.watch("gfx/view_distance", self, _reach_out)
	await _trunks()


func _reach_out(metres: float) -> void:
	_distance = metres
	_views.set_shader_parameter("view_end", metres)
	for node in _tiles:
		node.visibility_range_end = metres + node.get_meta("size")


func _plant(from: PackedFloat32Array, size: float, mesh: Mesh) -> void:
	var sorted := {}
	for i in from.size() / 16:
		var key := Vector2i(floori(from[i * 16 + 3] / size), floori(from[i * 16 + 11] / size))
		if not sorted.has(key):
			sorted[key] = PackedFloat32Array()
		sorted[key].append_array(from.slice(i * 16, i * 16 + 16))
	for key: Vector2i in sorted:
		var buffer: PackedFloat32Array = sorted[key]
		var middle := Vector3((key.x + .5) * size, 0, (key.y + .5) * size)
		for i in buffer.size() / 16:
			buffer[i * 16 + 3] -= middle.x
			buffer[i * 16 + 11] -= middle.z
		var node := _batch(mesh, _views, buffer.size() / 16, AABB(Vector3(-size * .5 - 4, -4, -size * .5 - 4), Vector3(size + 8, 70, size + 8)))
		node.multimesh.buffer = buffer
		node.position = middle
		node.set_meta("size", size * .71)
		node.visibility_range_end_margin = 0
		_tiles.append(node)


## A strip as wide as a baked cell. The shader narrows each row to the outline of the tree.
static func _card(rows_: int) -> ArrayMesh:
	var strip := SurfaceTool.new()
	strip.begin(Mesh.PRIMITIVE_TRIANGLES)
	for row in rows_ + 1:
		var v := row / float(rows_)
		for u in 2:
			strip.set_normal(Vector3.BACK)
			strip.set_uv(Vector2(u, v))
			strip.add_vertex(Vector3((u - .5) * .52, 1.025 - v * 1.04, 2.0 - rows_))
	for row in rows_:
		for k: int in [0, 1, 2, 1, 3, 2]:
			strip.add_index(row * 2 + k)
	return strip.commit()


func _batch(mesh: Mesh, paint: Material, size: int, box: AABB) -> MultiMeshInstance3D:
	var many := MultiMesh.new()
	many.transform_format = MultiMesh.TRANSFORM_3D
	many.use_custom_data = true
	many.mesh = mesh
	many.instance_count = size
	var node := MultiMeshInstance3D.new()
	node.multimesh = many
	node.material_override = paint
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.custom_aabb = box
	add_child(node)
	return node


## The nearest trees get their full models. Only works after a metre and a half of movement.
func follow(eye: Vector3) -> void:
	if _near.is_empty() or Vector2(eye.x - _seen.x, eye.z - _seen.z).length_squared() < 2.25:
		return
	_seen = eye
	var span: float = maxf(REACH[_level] + 3.0, 50.0 if _shadows > 0 else 0.0)
	var close := PackedVector2Array()
	for i in _around(eye, span):
		var d := Vector2(data[i * STRIDE] - eye.x, data[i * STRIDE + 1] - eye.z).length_squared()
		if d < span * span:
			close.append(Vector2(d, i))
	close.sort()
	var budget: int = NEAR[_level]
	var reach: float = REACH[_level]
	if close.size() > budget:
		reach = minf(reach, sqrt(close[budget].x) - 1.7)
	_views.set_shader_parameter("near_end", maxf(reach - 1.5, 5))
	var filled: Array[PackedFloat32Array] = []
	filled.resize(KINDS)
	var shades := PackedFloat32Array()
	var limit: int = SHADES[_shadows]
	var used := 0
	for entry in close:
		var i := int(entry.y)
		var row := _rows.slice(i * 16, i * 16 + 16)
		row[3] -= eye.x
		row[7] -= eye.y
		row[11] -= eye.z
		if used < budget and entry.x < (reach + 1.7) * (reach + 1.7):
			filled[int(data[i * STRIDE + 4])].append_array(row)
			used += 1
		if limit > 0:
			shades.append_array(row)
			limit -= 1
	for kind in KINDS:
		_fill(_near[kind], filled[kind], NEAR[3])
	for node in get_children():
		if node is MultiMeshInstance3D and (node.multimesh in _near or node == _shade):
			node.position = eye
	_fill(_shade.multimesh, shades, SHADES[3])


func _fill(many: MultiMesh, buffer: PackedFloat32Array, size: int) -> void:
	many.visible_instance_count = buffer.size() / 16
	if buffer.size() > 0:
		buffer.resize(size * 16)
		many.buffer = buffer


func _around(at: Vector3, radius: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var x0 := clampi(int((at.x - radius + 256) / CELL), 0, CELLS - 1)
	var x1 := clampi(int((at.x + radius + 256) / CELL), 0, CELLS - 1)
	for cz in range(clampi(int((at.z - radius + 256) / CELL), 0, CELLS - 1), clampi(int((at.z + radius + 256) / CELL), 0, CELLS - 1) + 1):
		for cx in range(x0, x1 + 1):
			out.append_array(cells[cz * CELLS + cx])
	return out


func near(at: Vector3, radius: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in _around(at, radius):
		var p := Vector3(data[i * STRIDE], data[i * STRIDE + 9], data[i * STRIDE + 1])
		if Vector2(p.x - at.x, p.z - at.z).length_squared() < radius * radius:
			out.append(p)
	return out


## One static body per 32 m with a cylinder per trunk. The shapes are shared by width and height.
func _trunks() -> void:
	var shapes := {}
	var step := 4
	for j in range(0, CELLS, step):
		for i in range(0, CELLS, step):
			var body := StaticBody3D.new()
			body.collision_layer = Defs.L_TRUNK
			body.collision_mask = 0
			body.set_meta("surface", &"wood")
			body.position = Vector3((i + step * .5) * CELL - 256, 0, (j + step * .5) * CELL - 256)
			var empty := true
			for cz in range(j, j + step):
				for cx in range(i, i + step):
					for t in cells[cz * CELLS + cx]:
						var a := t * STRIDE
						if data[a + 2] < 2.6:
							continue
						var radius := snappedf(maxf(data[a + 8] * .94, .04), .02)
						var tall := snappedf(data[a + 2] * .82, 1.0)
						var key := Vector2(radius, tall)
						if not shapes.has(key):
							var shape := CylinderShape3D.new()
							shape.radius = radius
							shape.height = tall
							shapes[key] = shape
						var at := Vector3(data[a], data[a + 9] + tall * .5 - .3, data[a + 1]) - body.position
						PhysicsServer3D.body_add_shape(body.get_rid(), shapes[key].get_rid(), Transform3D(Basis.IDENTITY, at))
						empty = false
			if empty:
				body.free()
			else:
				add_child(body)
		if j % 16 == 0:
			await get_tree().process_frame
	set_meta("shapes", shapes)       # the server only keeps their RIDs
