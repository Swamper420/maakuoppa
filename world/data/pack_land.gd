extends SceneTree
## tools/run.sh --headless --script res://world/data/pack_land.gd -- --in=/abs/dir
## Packs the output of world/tools/bake_land.py into one compressed resource.


func _initialize() -> void:
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--in="):
			dir = a.substr(5)
	var out := Resource.new()
	for name: String in ["height", "depth", "far", "trees", "outer", "props", "forage"]:
		out.set_meta(name, FileAccess.get_file_as_bytes(dir.path_join(name + ".f32")).to_float32_array())
	for name: String in ["color", "canopy", "lake"]:
		out.set_meta(name, FileAccess.get_file_as_bytes(dir.path_join(name + ".u8")))
	out.set_meta("info", JSON.parse_string(FileAccess.get_file_as_string(dir.path_join("info.json"))))
	print("packed ", error_string(ResourceSaver.save(out, "res://world/data/land.res", ResourceSaver.FLAG_COMPRESS)))
	quit()
