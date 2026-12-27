extends Node3D
## Boots every module at /root/Main/<Name>.

const MODULES := [
	["World", "world"], ["Atmosphere", "atmosphere"], ["Audio", "audio"], ["Arms", "arms"], ["Machines", "machines"],
	["Camp", "camp"], ["Player", "player"], ["UI", "ui"],
]


func _enter_tree() -> void:
	Game.main = self


func _ready() -> void:
	_start_xr()
	var skip := Game.arg("skip").split(",", false)
	for m in MODULES:
		var node: Node = null
		var path := "res://%s/%s.tscn" % [m[1], m[1]]
		if not (m[1] in skip) and ResourceLoader.exists(path):
			var ps := load(path) as PackedScene
			if ps:
				node = ps.instantiate()
		if node == null:
			push_warning("module stubbed: %s" % m[0])
			node = Node3D.new()
		node.name = m[0]
		Game.set(m[1], node)
		add_child(node)
	for a in ["shot", "bench", "quit-after", "cam"]:
		if Game.has_arg(a):
			var dev: Node = load("res://core/dev_harness.gd").new()
			dev.name = "Dev"
			add_child(dev)
			break
	await get_tree().process_frame
	if Game.world.has_method("build"):
		await Game.world.build()
	Game.set_state(Game.State.MENU)
	if Game.has_arg("night"):
		if Game.camp.has_method("start_night"):
			Game.camp.start_night(int(Game.arg("night")))
		else:
			Game.set_state(Game.State.PLAYING)   # until camp exists


func _start_xr() -> void:
	if Game.has_arg("flat") or DisplayServer.get_name() == "headless":
		return
	var xr := XRServer.find_interface("OpenXR")
	if xr and (xr.is_initialized() or xr.initialize()):
		Game.xr_active = true
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		get_viewport().use_xr = true
