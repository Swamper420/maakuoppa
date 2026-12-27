extends SceneTree
## tools/run.sh --headless --script res://world/bake/bake_things.gd -- --in=/abs/cache
## Thins out the Poly Haven scans of boulders, stumps and a fallen trunk to game size. UVs survive; the textures go into one array, see
## tools/bake_things.py. Every mesh: origin on the ground, COLOR.r the layer of the texture array.

const WANT := [   # folder, mesh index, name, triangles of the near and far version, texture layer
	["boulder_01", 0, "boulder_0", 1500, 260, 0], ["rock_moss_set_01", 0, "boulder_1", 1100, 200, 1], ["rock_moss_set_01", 3, "boulder_2", 1100, 200, 1],
	["rock_moss_set_01", 4, "boulder_3", 1100, 200, 1], ["tree_stump_01", 0, "stump_0", 1300, 240, 2], ["tree_stump_02", 0, "stump_1", 1300, 240, 3],
	["dead_tree_trunk_02", 0, "log_0", 1500, 280, 4],
]


func _initialize() -> void:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--in="):
			dir = a.substr(5)
	for want: Array in WANT:
		var doc := GLTFDocument.new()
		var state := GLTFState.new()
		state.handle_binary_image = GLTFState.HANDLE_BINARY_DISCARD_TEXTURES
		doc.append_from_file(dir.path_join(want[0]).path_join("model.gltf"), state)
		var mesh: ImporterMesh = state.get_meshes()[want[1]].mesh
		var arrays := mesh.get_surface_arrays(0)
		var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var box := AABB(points[0], Vector3.ZERO)
		for p in points:
			box = box.expand(p)
		print(want[2], " ", points.size(), " points ", box)
		var size := maxf(box.size.x, box.size.z)
		var middle := Vector3(box.get_center().x, box.position.y, box.get_center().z)
		for i in points.size():
			points[i] = (points[i] - middle) / size
		arrays[Mesh.ARRAY_VERTEX] = points
		var clean := []
		clean.resize(Mesh.ARRAY_MAX)
		for k: int in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_TEX_UV, Mesh.ARRAY_INDEX]:
			clean[k] = arrays[k]
		var thin := ImporterMesh.new()
		thin.add_surface(Mesh.PRIMITIVE_TRIANGLES, clean)
		thin.generate_lods(60, 25, [])
		for far in 2:
			var goal: int = want[3 + far]
			var best := PackedInt32Array()
			for l in thin.get_surface_lod_count(0):
				var faces := thin.get_surface_lod_indices(0, l)
				if best.is_empty() or absi(faces.size() / 3 - goal) < absi(best.size() / 3 - goal):
					best = faces
			var tool := SurfaceTool.new()
			tool.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in best:
				tool.set_color(Color(want[5] / 8.0, 0, 0))
				tool.set_uv(clean[Mesh.ARRAY_TEX_UV][i])
				tool.set_normal(clean[Mesh.ARRAY_NORMAL][i])
				tool.add_vertex(points[i])
			tool.index()
			tool.generate_tangents()
			var done := tool.commit()
			ResourceSaver.save(done, "res://world/assets/things/%s_%d.res" % [want[2], far], ResourceSaver.FLAG_COMPRESS)
			print("   ", best.size() / 3, " triangles")
	quit()
