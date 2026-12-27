extends SceneTree
## raw .bin of the bake scripts -> res://player/mesh/*.res
##   godot --headless --path . --script res://player/tools/convert.gd -- <dir>    (remove tools/.gdignore first, or use bake.sh)

func _init() -> void:
	var dir: String = OS.get_cmdline_user_args()[-1]
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".bin"): _convert(dir.path_join(f), "res://player/mesh/%s.res" % f.get_basename())
	quit()


func _convert(src: String, dst: String) -> void:
	var fa := FileAccess.open(src, FileAccess.READ)
	var head: Dictionary = JSON.parse_string(fa.get_buffer(fa.get_32()).get_string_from_utf8())
	var a := {}
	for e: Array in head.arrays: a[e[0]] = fa.get_buffer(int(e[1][0]) * int(e[1][1] if e[1].size() > 1 else 1) * 4).to_float32_array()
	var n: int = a.pos.size() / 3
	var arr := []; arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _v3(a.pos); arr[Mesh.ARRAY_NORMAL] = _v3(a.nrm)
	var uv := PackedVector2Array(); uv.resize(n)
	for i in n: uv[i] = Vector2(a.uv[i * 2], a.uv[i * 2 + 1])
	arr[Mesh.ARRAY_TEX_UV] = uv
	var col := PackedColorArray(); col.resize(n)
	for i in n: col[i] = Color(a.col[i * 4], a.col[i * 4 + 1], a.col[i * 4 + 2], a.col[i * 4 + 3])
	arr[Mesh.ARRAY_COLOR] = col
	var idx := PackedInt32Array(); idx.resize(a.idx.size())
	for i in range(0, idx.size(), 3): idx[i] = int(a.idx[i]); idx[i + 1] = int(a.idx[i + 2]); idx[i + 2] = int(a.idx[i + 1])     # Godot fronts are clockwise
	arr[Mesh.ARRAY_INDEX] = idx
	var cb := PackedByteArray(); cb.resize(n * 4)
	for i in n * 4: cb[i] = clampi(roundi(a.cus[i] * 255.0), 0, 255)
	arr[Mesh.ARRAY_CUSTOM0] = cb
	if a.has("bi"):
		var bi := PackedInt32Array(); bi.resize(n * 4)
		for i in n * 4: bi[i] = int(a.bi[i])
		arr[Mesh.ARRAY_BONES] = bi; arr[Mesh.ARRAY_WEIGHTS] = a.bw
	_tangents(arr)
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, dst.get_file(), Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	var m: ArrayMesh = im.get_mesh()
	for k: String in head.meta: m.set_meta(k, head.meta[k])
	ResourceSaver.save(m, dst, ResourceSaver.FLAG_COMPRESS)
	print(dst, " tris ", idx.size() / 3, " ", m.get_aabb())


func _v3(f: PackedFloat32Array) -> PackedVector3Array:
	var o := PackedVector3Array(); o.resize(f.size() / 3)
	for i in o.size(): o[i] = Vector3(f[i * 3], f[i * 3 + 1], f[i * 3 + 2])
	return o


func _tangents(arr: Array) -> void:
	var p: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]; var nn: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]; var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var t := PackedVector3Array(); t.resize(p.size()); var b := PackedVector3Array(); b.resize(p.size())
	for i in range(0, idx.size(), 3):
		var i0 := idx[i]; var i1 := idx[i + 1]; var i2 := idx[i + 2]
		var e1 := p[i1] - p[i0]; var e2 := p[i2] - p[i0]; var d1 := uv[i1] - uv[i0]; var d2 := uv[i2] - uv[i0]
		var r := d1.x * d2.y - d2.x * d1.y
		if absf(r) < 1e-12: continue
		var tt := ((e1 * d2.y - e2 * d1.y) / r).normalized(); var bb := ((e2 * d1.x - e1 * d2.x) / r).normalized()
		for k: int in [i0, i1, i2]: t[k] += tt; b[k] += bb
	var out := PackedFloat32Array(); out.resize(p.size() * 4)
	for i in p.size():
		var n := nn[i]; var q := (t[i] - n * n.dot(t[i]))
		if q.length_squared() < 1e-8: q = n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT)
		q = q.normalized()
		out[i * 4] = q.x; out[i * 4 + 1] = q.y; out[i * 4 + 2] = q.z
		out[i * 4 + 3] = -1.0 if n.cross(q).dot(b[i]) > 0.0 else 1.0
	arr[Mesh.ARRAY_TANGENT] = out
