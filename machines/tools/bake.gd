extends SceneTree
## Builds every machine mesh into machines/gen/*.res.   tools/run.sh --headless --script res://machines/tools/bake.gd

const Models := preload("res://machines/tools/models.gd")


func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://machines/gen")
	var m := Models.new()
	for lod in 3:
		_save(m.hunter(lod), "hunter_%d" % lod)
	for lod in 2:
		_save(m.drone(lod), "drone_%d" % lod)
	_save(m.optic_glow(), "optic_glow")
	_save(m.lamp_glow(), "lamp_glow")
	_save(m.rotor_blur(), "rotor_blur")
	quit()


func _save(mesh: ArrayMesh, name: String) -> void:
	var t := mesh.surface_get_array_index_len(0) / 3
	print("%s: %d triangles, %d vertices, box %s" % [name, t, mesh.surface_get_array_len(0), mesh.get_aabb()])
	var err := ResourceSaver.save(mesh, "res://machines/gen/%s.res" % name, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_error("cannot save %s: %d" % [name, err])
