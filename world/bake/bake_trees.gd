extends SceneTree
## tools/run.sh --script res://world/bake/bake_trees.gd -- --out=/abs/dir
## Builds the near trees out of the branches of tools/bake_branches.py, one unit tall, and photographs each from eight sides for
## tree_far.gdshader. tools/finish_trees.py then packs the atlas. Grown out of biathlon-vr's baker (MIT, same author).
## COLOR: r light reaching this part, g sway, b 1 on needles, a 0 or, on a pillow of snow, how thick it is (.2 rim .. 1 middle).
const LEAF := 448.0 / 4096
const BARK := 128.0 / 4096
const FRAME := Vector2(.52, 1.04)
const CELL := Vector2i(256, 512)
const KINDS := 8
var rng := RandomNumberGenerator.new()
var tool: SurfaceTool
var bend := Vector3.ZERO        # how far the stem wanders, and its phase
var fine := Vector2i(5, 4)     # rows and columns of a pillow of snow


func _initialize() -> void:
	_run.call_deferred()


func _stem(h: float) -> Vector3:
	return Vector3(sin(h * 5.1 + bend.z) - sin(bend.z), 0, sin(h * 3.7 + bend.z * 2.0) - sin(bend.z * 2.0)) * bend.x * h


## One bough. used: share of the scanned bough from its tip that shows, short cards show less of it. pad: thickness of its snow.
func _bough(root: Vector3, yaw: float, pitch: float, length: float, sag: float, fold: float, roll: float, leaf: int, light: float, broad := 1.08, used := 1.0, pad := 0.0) -> void:
	const PARTS := 3
	var out := Vector3(cos(yaw), 0, sin(yaw))
	var side := Vector3(-out.z, 0, out.x)
	var width := length / used * 448 / 1024.0 * broad
	var lift := Basis(out, roll)
	var spine := func(t: float) -> Vector3:
		return root + out * length * t * cos(pitch) + Vector3.UP * length * (t * sin(pitch) - sag * t * t + sag * .55 * t * t * t)
	var rows: Array = []
	for i in PARTS + 1:
		var t := i / float(PARTS)
		var middle: Vector3 = spine.call(t)
		var drop := Vector3.UP * fold * width * sin(PI * minf(1, t * .8 + .15))
		rows.append([middle + lift * (-side * width * .5 - drop), middle, middle + lift * (side * width * .5 - drop)])
	for i in PARTS:
		for half in 2:
			var a: Vector3 = rows[i][half]
			var b: Vector3 = rows[i][half + 1]
			var c: Vector3 = rows[i + 1][half + 1]
			var d: Vector3 = rows[i + 1][half]
			var u0 := (leaf + half * .5) * LEAF + (.001 if half == 0 else 0.0)
			var u1 := (leaf + half * .5 + .5) * LEAF - (.001 if half == 1 else 0.0)
			var v0 := used * (1 - i / float(PARTS))
			var v1 := used * (1 - (i + 1) / float(PARTS))
			var normal := (b - a).cross(d - a).normalized()
			if normal.y < 0:
				normal = -normal
			for k: Array in [[a, u0, v0, i], [c, u1, v1, i + 1], [b, u1, v0, i], [a, u0, v0, i], [d, u0, v1, i + 1], [c, u1, v1, i + 1]]:
				var t: float = k[3] / float(PARTS)
				tool.set_uv(Vector2(k[1], k[2]))
				tool.set_color(Color(light * lerpf(.35, 1, t), t, 1, 0))
				# Rounded shading: the crown as a whole turns away from the light, not each card.
				tool.set_normal((normal + (k[0] - Vector3(0, k[0].y - .12, 0)).normalized() * .55).normalized())
				tool.add_vertex(k[0])
	if pad > 0:
		_pad(spine, lift * side, fold, width, length, leaf, used, light, pad)


## Snow that lies on a bough: a pillow that follows it, thick in the middle, gone at the rim. The shader frays the rim along the needles.
func _pad(spine: Callable, side: Vector3, fold: float, width: float, length: float, leaf: int, used: float, light: float, thick: float) -> void:
	var ROWS := fine.x
	var COLS := fine.y
	var from := rng.randf_range(.10, .26)
	var to := rng.randf_range(.86, .98)
	var phase := rng.randf() * TAU
	var points: Array[Vector3] = []
	var depth: Array[float] = []
	for i in ROWS + 1:
		var s := i / float(ROWS)
		var t := lerpf(from, to, s)
		var middle: Vector3 = spine.call(t)
		# The scanned boughs are widest a third of the way out.
		var wide := width * (.40 * sin(PI * clampf(s * .84 + .13, 0, 1)) + .03) * (1 + .22 * sin(s * 9 + phase))
		for j in COLS + 1:
			var x := j / float(COLS) * 2 - 1
			var arch := pow(1 - x * x, .75) * sin(PI * clampf(s * .9 + .05, 0, 1))
			var lumps := 1 + .34 * sin(s * 10 + phase + x * 2.1) + .24 * sin(x * 5 + phase * 3 + s * 4)
			points.append(middle + side * wide * x + Vector3.UP * (thick * length * arch * lumps * .8 - fold * wide * absf(x) * 1.55 + .0006))
			depth.append(clampf(.2 + .8 * pow(arch, .6), 0, 1))
	var normals: Array[Vector3] = []
	for i in ROWS + 1:
		for j in COLS + 1:
			var along := points[mini(i + 1, ROWS) * (COLS + 1) + j] - points[maxi(i - 1, 0) * (COLS + 1) + j]
			var across := points[i * (COLS + 1) + mini(j + 1, COLS)] - points[i * (COLS + 1) + maxi(j - 1, 0)]
			var n := along.cross(across).normalized()
			normals.append(n if n.y >= 0 else -n)
	for i in ROWS:
		for j in COLS:
			for k: Vector2i in [Vector2i(0, 0), Vector2i(1, 1), Vector2i(0, 1), Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1)]:
				var n := (i + k.x) * (COLS + 1) + j + k.y
				var s := (i + k.x) / float(ROWS)
				tool.set_uv(Vector2((leaf + .12 + .76 * (j + k.y) / float(COLS)) * LEAF, used * (1 - lerpf(from, to, s))))
				tool.set_color(Color(lerpf(light, 1, .5), lerpf(from, to, s), 1, depth[n]))
				tool.set_normal(normals[n])
				tool.add_vertex(points[n])


func _trunk(radius: float, top: float, bark: int, sides := 9, flare := 1.45, shade := .35) -> void:
	var heights := [-.03, .0, .012, .05, .18, .36, .56, .78, top]
	for i in heights.size() - 1:
		for s in sides:
			var corner := func(h: float, k: int) -> void:
				var r := radius * (1 - .90 * maxf(0, h) / top)
				var a := TAU * k / sides
				# Roots spread at the foot.
				r *= 1 + (flare - 1) * pow(clampf(1 - h / .05, 0, 1), 2) * (1 + .35 * sin(a * 3 + bend.z))
				tool.set_uv(Vector2(8 * LEAF + (bark + .02 + .96 * absf(1 - 2.0 * k / sides)) * BARK, h * 9))
				tool.set_color(Color(lerpf(.85, shade, clampf(h * 2.2, 0, 1)), 0, 0, 0))
				tool.set_normal(Vector3(cos(a), .0, sin(a)))
				tool.add_vertex(_stem(h) + Vector3(cos(a) * r, h, sin(a) * r))
			corner.call(heights[i], s)
			corner.call(heights[i], s + 1)
			corner.call(heights[i + 1], s + 1)
			corner.call(heights[i], s)
			corner.call(heights[i + 1], s + 1)
			corner.call(heights[i + 1], s)


func _begin(wander := 0.0) -> void:
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	bend = Vector3(wander, 0, rng.randf() * TAU)


func _spruce(low: float, boughs: int, reach: float, curve: float, snow: float, pads: float, droop := 0.0, used := 1.0, radius := .0115) -> ArrayMesh:
	_begin(.004)
	_trunk(radius, .97, 0)
	for i in boughs:
		var t := pow(i / float(boughs - 1), 1.12)
		var y := lerpf(low, .95, t)
		# Some boughs broke off, some outgrew their neighbours.
		var length := (reach * pow(1 - t, curve) + .024) * rng.randf_range(.62, 1.16)
		# Old boughs hang under their snow, young ones reach for the light.
		var pitch := lerpf(-.38 - droop, .62 - droop * 1.3, pow(t, 1.5)) + rng.randf_range(-.18, .18)
		_bough(_stem(y) + Vector3(0, y + rng.randf_range(-.01, .01), 0), i * 2.39996 + rng.randf_range(-.4, .4), pitch, length,
			lerpf(.34, .05, t), rng.randf_range(.45, .8), rng.randf_range(-.28, .28), rng.randi() % 3, lerpf(.58, 1, t), 1.42,
			used * lerpf(1.0, .72, t), snow * rng.randf_range(.7, 1.3) if rng.randf() < pads else 0.0)
	# Dead and shaded twigs close to the trunk keep the light out of the middle.
	for i in 14:
		var t := i / 13.0
		_bough(Vector3(0, lerpf(low + .03, .86, t), 0), i * 2.1, -.9, .11 * (1.15 - t) * reach / .185, .1, .1, PI / 2, rng.randi() % 3, .30, 2.0, .8)
	for b in 3:
		_bough(_stem(.925) + Vector3(0, .925, 0), b * TAU / 3, 1.25, .085, 0, .3, 0, b, 1, 1.0, .6, snow * .8 if b == 0 and droop > .1 else 0.0)
	return _finish()


## Bare below, a crown of clumps above. Old ones round off at the top.
func _pine(low: float, boughs: int, reach: float, age: float, radius: float) -> ArrayMesh:
	_begin(.018)
	_trunk(radius, .95, 1, 9, 1.35, .55)
	for i in boughs:
		var t := i / float(boughs - 1)
		var y := lerpf(low, .945, pow(t, .92))
		var dome := lerpf(1 - t, sqrt(maxf(1 - t * t, 0)), age) * lerpf(.62, 1, smoothstep(0, .25, t))
		var length := (reach * dome + .035) * rng.randf_range(.70, 1.18)
		var pitch := lerpf(.02, .80, t * t) + rng.randf_range(-.2, .25)
		var yaw := i * 2.39996 + rng.randf_range(-.5, .5)
		var leaf := 3 + rng.randi() % 2
		var root := _stem(y) + Vector3(0, y, 0)
		_bough(root, yaw, pitch, length, .10, rng.randf_range(.1, .3), rng.randf_range(-.3, .3), leaf, lerpf(.65, 1, t), 1.35, 1, .085 if rng.randf() < .55 else 0.0)
		# A second fan across the first gives the clump its body.
		_bough(root + Vector3(0, .004, 0), yaw + rng.randf_range(-.25, .25), pitch + .16, length * .9, .08, .15, rng.randf_range(.8, 1.3) * (1 if i % 2 else -1), 7 - leaf, lerpf(.5, .85, t), 1.15, .92)
	for i in 9:           # dead stubs below the crown
		_bough(_stem(low) + Vector3(0, lerpf(low * .45, low * 1.05, i / 8.0), 0), i * 2.6, rng.randf_range(-.35, .1), rng.randf_range(.03, .085), .1, .1, rng.randf_range(-1, 1), 6, .6, 1, .75)
	return _finish()


func _birch() -> ArrayMesh:
	_begin(.035)
	_trunk(.0095, .93, 2, 8, 1.25, .8)
	for i in 38:
		var t := i / 37.0
		var y := lerpf(.24, .92, t)
		var length := (.22 * pow(1 - t, .55) + .055) * rng.randf_range(.7, 1.2)
		_bough(_stem(y) + Vector3(0, y, 0), i * 2.4 + rng.randf_range(-.4, .4), lerpf(.55, 1.15, t), length, rng.randf_range(.15, .40), .22, rng.randf_range(-1.2, 1.2), 5, .95, 1.25)
	return _finish()


func _kelo() -> ArrayMesh:
	_begin(.022)
	_trunk(.0118, .93, 3, 9, 1.5, .9)
	for i in 20:
		var t := i / 19.0
		var y := lerpf(.26, .90, t)
		var length := (.13 * (1 - t * .6)) * rng.randf_range(.35, 1.2)
		_bough(_stem(y) + Vector3(0, y, 0), i * 2.4 + rng.randf_range(-.6, .6), rng.randf_range(-.25, .45), length, .1, .1, rng.randf_range(-1.4, 1.4), 6, 1, 1.1, rng.randf_range(.6, 1))
	return _finish()


## A juniper: a dozen dark plumes side by side, a metre tall.
func _juniper() -> ArrayMesh:
	_begin()
	for i in 15:
		var turn := i * 2.4
		var r := .16 * sqrt(i / 14.0)
		var tall := (1.0 - r * 2.2) * rng.randf_range(.75, 1.05)
		_bough(Vector3(cos(turn) * r, -.03, sin(turn) * r), turn, 1.45 - r * 1.7 + rng.randf_range(-.08, .08), tall, 0, .16, rng.randf_range(-.8, .8), 7, .85, .95, .92, .05 if i % 3 == 0 else 0.0)
	return _finish()


func _finish() -> ArrayMesh:
	tool.generate_tangents()
	tool.index()
	return tool.commit()


func _run() -> void:
	var out := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.substr(6)
	rng.seed = 88
	var meshes: Array[ArrayMesh] = [_spruce(.045, 104, .185, .82, .085, .36), _spruce(.19, 92, .150, .74, .085, .36)]
	fine = Vector2i(6, 6)
	meshes.append(_spruce(.03, 62, .225, .95, .10, .55, 0, .62, .010))
	meshes.append(_spruce(.05, 74, .125, .60, .17, .70, .42, .9))
	fine = Vector2i(5, 4)
	meshes.append_array([_pine(.52, 34, .165, 1.0, .0086), _pine(.30, 40, .175, .25, .0090), _birch(), _kelo()])
	for i in meshes.size():
		ResourceSaver.save(meshes[i], "res://world/assets/trees/tree_%d.res" % i, ResourceSaver.FLAG_COMPRESS)
		print("tree ", i, ": ", meshes[i].surface_get_array_index_len(0) / 3, " triangles, ", meshes[i].get_aabb())
	ResourceSaver.save(_juniper(), "res://world/assets/trees/juniper.res", ResourceSaver.FLAG_COMPRESS)
	# Two rows of the atlas at a time, at twice the size.
	var sheet := SubViewport.new()
	sheet.size = Vector2i(CELL.x * 8, CELL.y * 2) * 2
	sheet.own_world_3d = true
	sheet.transparent_bg = true
	sheet.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(sheet)
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.size = FRAME.y * 2
	camera.position = Vector3(FRAME.x * 4, -FRAME.y, 50)
	sheet.add_child(camera)
	for page in KINDS / 2:
		var materials: Array[ShaderMaterial] = []
		var nodes: Array[Node] = []
		for line in 2:
			for view in 8:
				var paint := ShaderMaterial.new()
				paint.shader = preload("res://world/shaders/tree.gdshader")
				paint.set_shader_parameter("branch_color", preload("res://world/assets/trees/branch_color.png"))
				paint.set_shader_parameter("branch_shape", preload("res://world/assets/trees/branch_shape.png"))
				materials.append(paint)
				var node := MeshInstance3D.new()
				node.mesh = meshes[page * 2 + line]
				node.material_override = paint
				node.rotation.y = -TAU * view / 8
				node.position = Vector3((view + .5) * FRAME.x, -(line + 1) * FRAME.y + .015, 0)
				sheet.add_child(node)
				nodes.append(node)
		for mode in [1, 2]:
			for paint in materials:
				paint.set_shader_parameter("bake_mode", mode)
			for i in 6:
				await process_frame
			var image := sheet.get_texture().get_image()
			image.convert(Image.FORMAT_RGBA8)
			image.save_png(out.path_join("views_%d_%d.png" % [mode, page]))
		for node in nodes:
			node.free()
	print("baked")
	quit()
