extends Node3D
## The land: heights, the snow lying on it, its mesh in rings of detail and its collision. Data from tools/bake_land.py.
## One metre grid with vertices on whole metres. Every cell is split from (x, z) to (x + 1, z + 1), in the mesh, in height() and in Jolt.

const HALF := 256
const N := 513
const FAR_HALF := 768
const FAR_CELL := 16
const FAR_N := 97
const QUADS := 32              # per side of every piece
const SPLIT := [48.0, 104.0, 210.0]   # a piece of 2, 4, 8 m cells is replaced by finer ones when the eye is nearer than this
const FALLBACK := preload("shaders/snow_plain.gdshader")

var top: PackedFloat32Array
var depth: PackedFloat32Array
var color: PackedByteArray
var canopy: PackedByteArray
var lake: PackedByteArray
var far: PackedFloat32Array
var material: Material

var _pieces := {}              # Vector3i(level, i, j) -> MeshInstance3D
var _made: Array = []
var _faces: PackedInt32Array
var _skirted: PackedInt32Array
var _seen := Vector3.INF
var _maps := {}


func load_from(data: Resource) -> void:
	top = data.get_meta("height")
	depth = data.get_meta("depth")
	color = data.get_meta("color")
	canopy = data.get_meta("canopy")
	lake = data.get_meta("lake")
	far = data.get_meta("far")


func height(x: float, z: float) -> float:
	if absf(x) >= HALF or absf(z) >= HALF:
		return _far_height(x, z)
	var i := int(x + HALF)
	var j := int(z + HALF)
	var u := x + HALF - i
	var v := z + HALF - j
	var k := j * N + i
	var a := top[k]
	var d := top[k + N + 1]
	if u >= v:
		var b := top[k + 1]
		return a + u * (b - a) + v * (d - b)
	var c := top[k + N]
	return a + v * (c - a) + u * (d - c)


func _far_height(x: float, z: float) -> float:
	x = clampf((x + FAR_HALF) / FAR_CELL, 0, FAR_N - 1.001)
	z = clampf((z + FAR_HALF) / FAR_CELL, 0, FAR_N - 1.001)
	var i := int(x)
	var j := int(z)
	var k := j * FAR_N + i
	return lerpf(lerpf(far[k], far[k + 1], x - i), lerpf(far[k + FAR_N], far[k + FAR_N + 1], x - i), z - j)


func snow(x: float, z: float) -> float:
	if absf(x) >= HALF or absf(z) >= HALF:
		return .7
	var i := int(x + HALF)
	var j := int(z + HALF)
	var u := x + HALF - i
	var v := z + HALF - j
	var k := j * N + i
	var a := depth[k]
	var d := depth[k + N + 1]
	if u >= v:
		var b := depth[k + 1]
		return a + u * (b - a) + v * (d - b)
	var c := depth[k + N]
	return a + v * (c - a) + u * (d - c)


func tint(x: float, z: float) -> Color:
	x = clampf(x + HALF, 0, N - 1.001)
	z = clampf(z + HALF, 0, N - 1.001)
	var i := int(x)
	var j := int(z)
	var k := (j * N + i) * 4
	var u := x - i
	var v := z - j
	var out := Color()
	for c in 4:
		out[c] = lerpf(lerpf(color[k + c], color[k + 4 + c], u), lerpf(color[k + N * 4 + c], color[k + N * 4 + 4 + c], u), v) / 255.0
	return out


func cover(x: float, z: float) -> float:
	x = clampf(x + HALF, 0, N - 1.001)
	z = clampf(z + HALF, 0, N - 1.001)
	var i := int(x)
	var j := int(z)
	var k := j * N + i
	return lerpf(lerpf(canopy[k], canopy[k + 1], x - i), lerpf(canopy[k + N], canopy[k + N + 1], x - i), z - j) / 255.0


func on_lake(x: float, z: float) -> bool:
	return absf(x) < HALF and absf(z) < HALF and lake[int(z + HALF + .5) * N + int(x + HALF + .5)] > 0


func maps() -> Dictionary:
	if _maps.is_empty():
		_maps = {
			height = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RF, top.to_byte_array())),
			color = ImageTexture.create_from_image(Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, color)),
			origin = Vector2(-HALF, -HALF), cell = 1.0,
		}
	return _maps


# ---------------------------------------------------------------- mesh

func build(paint: Material) -> void:
	material = paint
	if material == null:
		var plain := ShaderMaterial.new()
		plain.shader = FALLBACK
		material = plain
	_topology()
	var jobs: Array[Vector3i] = []
	for level in 4:
		var side := 2 * HALF / (QUADS << level)
		for j in side:
			for i in side:
				jobs.append(Vector3i(level, i, j))
	_made.resize(jobs.size())
	if DisplayServer.get_name() != "headless":
		var task := WorkerThreadPool.add_group_task(func(n: int) -> void: _made[n] = _piece(jobs[n]), jobs.size(), 6)
		while not WorkerThreadPool.is_group_task_completed(task):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_group_task_completion(task)
		for n in jobs.size():
			var node := MeshInstance3D.new()
			node.mesh = _made[n]
			node.material_override = material
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.visible = false
			var size := float(QUADS << jobs[n].x)
			node.position = Vector3(jobs[n].y * size - HALF, 0, jobs[n].z * size - HALF)
			add_child(node)
			_pieces[jobs[n]] = node
		_beyond()
	_made.clear()
	_collision()


func _collision() -> void:
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = Defs.L_WORLD
	body.collision_mask = 0
	body.set_meta("surface", &"snow")
	var shape := HeightMapShape3D.new()
	shape.map_width = N
	shape.map_depth = N
	shape.map_data = top
	var node := CollisionShape3D.new()
	node.shape = shape
	body.add_child(node)
	add_child(body)


func _topology() -> void:
	var side := QUADS + 1
	_faces = PackedInt32Array()
	for j in QUADS:
		for i in QUADS:
			var a := j * side + i
			_faces.append_array([a, a + 1, a + side + 1, a, a + side + 1, a + side])
	_skirted = _faces.duplicate()
	# Hem: a second row of points below each edge, seen from outside.
	var hem := side * side
	for edge in 4:
		for i in QUADS:
			var p: int
			var q: int
			match edge:
				0: p = i + 1; q = i
				1: p = QUADS * side + i; q = QUADS * side + i + 1
				2: p = i * side; q = (i + 1) * side
				3: p = (i + 1) * side + QUADS; q = i * side + QUADS
			var a := hem + edge * side * 2 + i * 2
			_skirted.append_array([p, a, q, q, a, a + 1])


func _piece(job: Vector3i) -> ArrayMesh:
	var step := 1 << job.x
	var side := QUADS + 1
	var i0 := job.y * QUADS * step
	var j0 := job.z * QUADS * step
	var total := 2 * HALF
	var border := i0 == 0 or j0 == 0 or i0 + QUADS * step == total or j0 + QUADS * step == total
	var hem := job.x > 0 or border
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var count := side * side + (side * 8 if hem else 0)
	points.resize(count)
	normals.resize(count)
	colors.resize(count)
	var n := 0
	for j in side:
		var row := (j0 + j * step) * N
		for i in side:
			var x := i0 + i * step
			var k := row + x
			points[n] = Vector3(i * step, top[k], j * step)
			normals[n] = _normal(x, j0 + j * step)
			var c := k * 4
			colors[n] = Color8(color[c], color[c + 1], color[c + 2], color[c + 3])
			n += 1
	if hem:
		var drop := Vector3(0, .6 + step * .5, 0)
		for edge in 4:
			for i in QUADS:
				var p: int
				var q: int
				match edge:
					0: p = i + 1; q = i
					1: p = QUADS * side + i; q = QUADS * side + i + 1
					2: p = i * side; q = (i + 1) * side
					3: p = (i + 1) * side + QUADS; q = i * side + QUADS
				var a := side * side + edge * side * 2 + i * 2
				for s in 2:
					var from := p if s == 0 else q
					points[a + s] = points[from] - drop
					normals[a + s] = normals[from]
					colors[a + s] = colors[from]
	return _surface(points, normals, colors, _skirted if hem else _faces)


func _normal(x: int, z: int) -> Vector3:
	var l := top[z * N + maxi(x - 1, 0)]
	var r := top[z * N + mini(x + 1, N - 1)]
	var u := top[maxi(z - 1, 0) * N + x]
	var d := top[mini(z + 1, N - 1) * N + x]
	return Vector3((l - r) * .5, 1, (u - d) * .5).normalized()


func _surface(points: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, faces: PackedInt32Array) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = faces
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The hills behind the map in four pieces.
func _beyond() -> void:
	var hole := (FAR_HALF - HALF) / FAR_CELL
	var half := FAR_N / 2
	for part in 4:
		var i0 := half * (part % 2)
		var j0 := half * (part / 2)
		var points := PackedVector3Array()
		var normals := PackedVector3Array()
		var colors := PackedColorArray()
		var faces := PackedInt32Array()
		for j in half + 1:
			for i in half + 1:
				var x := i0 + i
				var z := j0 + j
				points.append(Vector3(x * FAR_CELL - FAR_HALF, far[z * FAR_N + x], z * FAR_CELL - FAR_HALF))
				var dx := far[z * FAR_N + maxi(x - 1, 0)] - far[z * FAR_N + mini(x + 1, FAR_N - 1)]
				var dz := far[maxi(z - 1, 0) * FAR_N + x] - far[mini(z + 1, FAR_N - 1) * FAR_N + x]
				normals.append(Vector3(dx, FAR_CELL * 2, dz).normalized())
				colors.append(Color(.5, .25, .42, 0))
				if i < half and j < half and not (x >= hole and x < FAR_N - 1 - hole and z >= hole and z < FAR_N - 1 - hole):
					var a := j * (half + 1) + i
					faces.append_array([a, a + 1, a + half + 2, a, a + half + 2, a + half + 1])
		var node := MeshInstance3D.new()
		node.mesh = _surface(points, normals, colors, faces)
		node.material_override = material
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)


## Shows the right pieces around the eye.
func follow(eye: Vector3) -> void:
	if _pieces.is_empty() or Vector2(eye.x - _seen.x, eye.z - _seen.z).length_squared() < 16:
		return
	_seen = eye
	for j in 2:
		for i in 2:
			_choose(Vector3i(3, i, j), eye, true)


func _choose(at: Vector3i, eye: Vector3, on: bool) -> void:
	var size := float(QUADS << at.x)
	var x := maxf(absf(eye.x + HALF - (at.y + .5) * size) - size * .5, 0)
	var z := maxf(absf(eye.z + HALF - (at.z + .5) * size) - size * .5, 0)
	var split: bool = on and at.x > 0 and x * x + z * z < SPLIT[at.x - 1] * SPLIT[at.x - 1]
	(_pieces[at] as MeshInstance3D).visible = on and not split
	if at.x > 0:
		for k in 4:
			var child := Vector3i(at.x - 1, at.y * 2 + k % 2, at.z * 2 + k / 2)
			# Whole branches that were off stay off.
			if split or (_pieces[child] as MeshInstance3D).visible or at.x > 1:
				_choose(child, eye, split)
