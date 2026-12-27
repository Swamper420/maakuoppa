extends Node3D
## Boots every module at /root/Main/<Name>.

const MODULES := [
	["World", "world"], ["Atmosphere", "atmosphere"], ["Audio", "audio"], ["Arms", "arms"], ["Machines", "machines"],
	["Camp", "camp"], ["Player", "player"], ["UI", "ui"],
]

var _had_focus := false
var _xr_error := ""


func _enter_tree() -> void:
	Game.main = self


func _ready() -> void:
	var debug := OS.is_debug_build()
	# Only automated tests may run the simulation without a headset.
	var bot := debug and DisplayServer.get_name() == "headless" and Game.has_arg("bot")
	if not bot and not _start_xr():
		var message := _xr_error if _xr_error != "" else "Maakuoppa requires VR. Make sure your OpenXR runtime (such as SteamVR or Steam Frame) is active with a headset connected, then launch the game again."
		printerr(message)
		if DisplayServer.get_name() != "headless":
			OS.alert(message, "Maakuoppa • OpenXR unavailable")
		get_tree().quit(1)
		return
	var skip := Game.arg("skip").split(",", false) if debug else PackedStringArray()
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
	if debug:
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
	if debug and Game.has_arg("night"):
		if Game.camp.has_method("start_night"):
			Game.camp.start_night(int(Game.arg("night")))
		else:
			Game.set_state(Game.State.PLAYING)   # until camp exists


func _start_xr() -> bool:
	_xr_error = ""
	if DisplayServer.get_name() == "headless":
		_xr_error = "Maakuoppa requires VR. Launch with an active OpenXR runtime (such as SteamVR or Steam Frame) and a connected headset."
		return false
	var xr := XRServer.find_interface("OpenXR") as OpenXRInterface
	if xr == null:
		_xr_error = "OpenXR interface unavailable. Make sure an OpenXR runtime (such as SteamVR or Steam Frame) is installed and set as active with a headset connected, then launch Maakuoppa again."
		return false
	if not (xr.is_initialized() or xr.initialize()):
		_xr_error = "OpenXR failed to initialize. Make sure your OpenXR runtime (such as SteamVR or Steam Frame) is active with your headset connected and awake, then launch Maakuoppa again."
		return false
	Game.xr_active = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_viewport().use_xr = true
	# VISIBLE occurs on the way into a session as well as when the dashboard takes focus.
	xr.session_focussed.connect(func() -> void: _had_focus = true)
	xr.session_visible.connect(_lost_focus)
	xr.session_stopping.connect(_lost_focus)
	xr.instance_exiting.connect(_exit_xr)
	xr.session_loss_pending.connect(_exit_xr)
	return true


func _lost_focus() -> void:
	if _had_focus and Game.playing() and Game.ui and Game.ui.has_method("is_open") and not Game.ui.is_open():
		Game.ui.open_menu("pause")
	_had_focus = false


func _exit_xr() -> void:
	Settings.save()
	get_tree().quit()
