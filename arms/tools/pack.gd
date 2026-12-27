extends SceneTree
## Raw meshes from tools/*.py -> arms/assets/models/*.res, with occlusion baked by ray casting.
## godot --headless --script <this file> -- --raw=DIR [--only=name]
const PROD := Vector3(0, 0.0365, -0.525)
const RAYS := 40
var dirs: PackedVector3Array = []

func _initialize() -> void:
	var raw := ""; var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--raw="): raw = a.substr(6)
		if a.begins_with("--only="): only = a.substr(7)
	for i in RAYS:       # cosine weighted, about +Z
		var u := (i + 0.5) / RAYS; var r := sqrt(u); var f := i * 2.399963
		dirs.append(Vector3(cos(f) * r, sin(f) * r, sqrt(1.0 - u)))
	DirAccess.make_dir_recursive_absolute("res://arms/assets/models")
	for f in DirAccess.get_files_at(raw):
		if f.ends_with(".raw") and (only == "" or f.begins_with(only)): pack(raw + "/" + f, f.get_basename())
	quit()

func pack(path: String, name: String) -> void:
	var f := FileAccess.open(path, FileAccess.READ); var n := f.get_32(); var m := f.get_32(); var reach := f.get_float()
	var r := func(k: int) -> PackedFloat32Array: return f.get_buffer(n * k * 4).to_float32_array()
	var p: PackedFloat32Array = r.call(3); var nn: PackedFloat32Array = r.call(3); var t: PackedFloat32Array = r.call(4); var uv: PackedFloat32Array = r.call(2); var c: PackedFloat32Array = r.call(3); var me: PackedFloat32Array = r.call(2); var ex: PackedFloat32Array = r.call(4)
	var idx := f.get_buffer(m * 4).to_int32_array()
	var P := PackedVector3Array(); var N := PackedVector3Array(); var U := PackedVector2Array(); var U2 := PackedVector2Array(); var C := PackedColorArray(); var at := PackedVector3Array(); var an := PackedVector3Array()
	var lean := Basis(Vector3.RIGHT, 0.10)
	for i in n:
		P.append(Vector3(p[i * 3], p[i * 3 + 1], p[i * 3 + 2])); N.append(Vector3(nn[i * 3], nn[i * 3 + 1], nn[i * 3 + 2])); U.append(Vector2(uv[i * 2], uv[i * 2 + 1])); U2.append(Vector2(me[i * 2], me[i * 2 + 1]))
		var limb := int(me[i * 2 + 1]) & 15 == 1
		at.append(PROD + lean * P[i] if limb else P[i]); an.append(lean * N[i] if limb else N[i])
	var hard := PackedVector3Array()
	for i in range(0, m, 3):
		var code := int(me[idx[i] * 2 + 1])
		if code >> 4 == 0 and code & 15 not in [2, 5]: hard.append_array([at[idx[i]], at[idx[i + 1]], at[idx[i + 2]]])
	var tm := TriangleMesh.new()
	if hard.size(): tm.create_from_faces(hard)
	for i in n:
		var ao := 1.0
		if hard.size() and int(me[i * 2 + 1]) & 15 != 2:
			var z := an[i].normalized(); var x := z.cross(Vector3(0.31, 0.74, 0.60)).normalized(); var y := z.cross(x); var o := at[i] + z * 0.0004; var lost := 0.0
			for d in dirs:
				var q := x * d.x + y * d.y + z * d.z; var h := tm.intersect_ray(o, q)
				if not h.is_empty():
					var l: float = h.position.distance_to(o)
					if l < reach: lost += 1.0 - l / reach
			ao = clampf(1.0 - lost / RAYS * 1.25, 0.0, 1.0)
		C.append(Color(c[i * 3], c[i * 3 + 1], c[i * 3 + 2], ao))
	var a := []; a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = P; a[Mesh.ARRAY_NORMAL] = N; a[Mesh.ARRAY_TANGENT] = t; a[Mesh.ARRAY_TEX_UV] = U; a[Mesh.ARRAY_TEX_UV2] = U2; a[Mesh.ARRAY_COLOR] = C; a[Mesh.ARRAY_CUSTOM0] = ex; a[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	mesh.resource_name = name
	ResourceSaver.save(mesh, "res://arms/assets/models/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	print("packed ", name, " ", m / 3, " ", mesh.get_aabb())
