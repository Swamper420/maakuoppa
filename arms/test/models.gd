extends "res://arms/test/base.gd"
## Every loose thing, every bite and the skillet has a baked model that fits what loose.gd says about it.
const Models := preload("res://arms/models.gd")
const Loose := preload("res://arms/loose.gd")


func run() -> void:
	for k: StringName in Defs.ITEMS:
		if k not in [&"crossbow", &"skillet", &"bolt"]: check(Loose.KINDS.has(k), "%s is in the table" % k)
	for k: StringName in Loose.KINDS:
		_look(k)
		for n in range(1, int(Loose.KINDS[k].get("bites", 0))): _look(StringName("%s_%d" % [k, n]))
	for k: StringName in [&"skillet", &"crossbow", &"quiver", &"bolt_mug", &"bolt_carbon", &"bolt_shock"]: _look(k)
	# a bite is seen: less of it every time
	for k: StringName in Loose.KINDS:
		var it: Item = arms.spawn_item(k, Transform3D.IDENTITY, {frozen = true})
		check(it.model.mesh is ArrayMesh and it.model.scale == Vector3.ONE and it.model.visible, "%s is shown as it is" % k)
		var was: Mesh = it.model.mesh
		for n in range(1, it.bites_total):
			it.bite()
			check(it.model.mesh != was and it.model.visible and _bulk(it.model.mesh) < _bulk(was) * 0.92, "%s, bite %d takes something away" % [k, n])
			was = it.model.mesh
		# it lies on the snow: neither hangs above it nor disappears in it
		var low := _low(Models.mesh(k), it.flat); var high := _low(Models.mesh(k), -it.flat); var rest: float = it.half - it.sink
		check(rest - low < 0.003 and rest + high > 0.55 * (low + high) - 0.006, "%s lies on the snow (%.0f mm under, %.0f mm over)" % [k, (low - rest) * 1000.0, (rest + high) * 1000.0])


func _look(k: StringName) -> void:
	var m: Mesh = Models.mesh(k) if Models.has(k) else null
	check(m is ArrayMesh, "%s has a model" % k)
	if not (m is ArrayMesh): return
	var tris := 0
	for s in m.get_surface_count(): tris += m.surface_get_array_index_len(s) / 3
	check(tris > 150 and (tris < 4600 or k == &"crossbow"), "%s has %d triangles" % [k, tris])
	var kind := StringName(String(k).get_slice("_", 0))
	if Loose.KINDS.has(kind):
		var box: Vector3 = Loose.KINDS[kind].box; var size := m.get_aabb().size
		for a in 3: check(size[a] < box[a] * 1.35 + 0.012 and (k != kind or size[a] > box[a] * 0.6), "%s fits its box along %s: %.3f, %.3f" % [k, "xyz"[a], size[a], box[a]])


static func _low(m: Mesh, up: Vector3) -> float:
	var out := 0.0
	for s in m.get_surface_count():
		for v: Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]: out = maxf(out, -v.dot(up))
	return out


## Area of all faces, as a measure of how much there is of it.
static func _bulk(m: Mesh) -> float:
	var out := 0.0
	var a := m.surface_get_arrays(0); var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]; var i: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	for t in range(0, i.size(), 3): out += (v[i[t + 1]] - v[i[t]]).cross(v[i[t + 2]] - v[i[t]]).length() * 0.5
	return out
