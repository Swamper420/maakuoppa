extends SceneTree
## Every script of the module parses.
func _process(_d: float) -> bool:
	var bad := 0
	var todo: Array[String] = ["res://ui"]
	while todo.size():
		var d: String = todo.pop_back()
		for s in DirAccess.get_directories_at(d):
			todo.append(d + "/" + s)
		for f in DirAccess.get_files_at(d):
			if f.ends_with(".gd"):
				var g := load(d + "/" + f) as GDScript
				if g == null or not g.can_instantiate():
					print("FAIL ", d, "/", f)
					bad += 1
	quit(1 if bad else 0)
	return true
