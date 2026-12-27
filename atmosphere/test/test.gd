extends Node3D
## tools/run.sh --scene res://atmosphere/test/test.tscn -- --tour=/abs/prefix_ --views="name,x,y,z,yaw,pitch[,fov]|weather;..."
## y is above the undisturbed ground. weather: calm light heavy clear cold wind blizzard dawn. Also --stereo=/abs.bin (with --vr), --cost
const WEATHER := {
	calm = {temperature = -14, snowfall = 0.0, wind = 0.1, fog = 0.1, cloud = 1.0, moon = 0.8},
	light = {temperature = -18, snowfall = 0.3, wind = 0.2, fog = 0.15, cloud = 0.9, moon = 0.7},
	heavy = {temperature = -11, snowfall = 1.0, wind = 0.35, fog = 0.3, cloud = 1.0, moon = 0.7},
	clear = {temperature = -20, snowfall = 0.0, wind = 0.05, fog = 0.0, cloud = 0.0, moon = 1.0},
	cold = {temperature = -34, snowfall = 0.0, wind = 0.0, fog = 0.05, cloud = 0.0, moon = 0.45},
	wind = {temperature = -16, snowfall = 0.1, wind = 0.85, fog = 0.15, cloud = 0.7, moon = 0.8},
	blizzard = {temperature = -22, snowfall = 0.9, wind = 1.0, fog = 0.5, cloud = 1.0, moon = 0.8},
	dawn = {temperature = -20, snowfall = 0.0, wind = 0.1, fog = 0.15, cloud = 0.5, moon = 0.6},
}
var a: Node
var lamp: SpotLight3D
var lidar: Node3D
var base := Vector3.ZERO


func _ready() -> void:
	Game.main = self
	var real := Game.has_arg("site")            # the real World, everything relative to one of its sites
	var w: Node3D = load("res://world/world.tscn").instantiate() if real else load("res://atmosphere/test/fake_world.gd").new()
	w.name = "World"
	add_child(w)
	Game.world = w
	if real:
		base = w.site(StringName(Game.arg("site"))).origin
		var off := Game.arg("off", "0,0").split_floats(",")
		base = Vector3(roundf(base.x + off[0]), 0, roundf(base.z + off[1]))
	if Game.has_arg("vr"):
		_vr()
	a = load("res://atmosphere/atmosphere.tscn").instantiate()
	Game.atmosphere = a
	add_child(a)
	if real:
		await w.build()
	else:
		w.build(a.snow_material())
	var dev: Node = load("res://core/dev_harness.gd").new()
	add_child(dev)
	Game.set_state(Game.State.PLAYING)
	a.set_weather(WEATHER[Game.arg("weather", "calm")])
	if Game.has_arg("seam"):                    # the fine patch without any relief: must look exactly like World's land
		a.stamp(g(0, 9), 0.05, 0.01)
	elif not Game.has_arg("clean"):
		marks()
	if Game.has_arg("lamp"):
		lamp = SpotLight3D.new()
		lamp.spot_angle = 11.0
		lamp.spot_range = 45.0
		lamp.light_energy = 26.0
		lamp.light_color = Color(0.86, 0.93, 1.0)
		lamp.shadow_enabled = true
		add_child(lamp)
		lamp.look_at_from_position(g(9, -16) + Vector3(0, 19, 0), g(0.6, -4.5))
		a.add_searchlight(lamp, deg_to_rad(11), 45)
	if Game.has_arg("lidar"):
		lidar = Node3D.new()
		add_child(lidar)
		lidar.look_at_from_position(g(0.5, -9) + Vector3(0, 1.9, 0), g(0.5, 0) + Vector3(0, 0.8, 0))
		a.lidar_fan(lidar, true, 0.7, 15)
	if Game.has_arg("puffs"):
		_puffs()
	if Game.has_arg("tour"):
		_tour()
	if Game.has_arg("stereo"):
		_stereo()
	if Game.has_arg("cost"):
		_cost()


func g(x: float, z: float) -> Vector3: return Vector3(base.x + x, Game.world.ground_height(base.x + x, base.z + z), base.z + z)


func marks() -> void:
	for i in 24:                                                      # a trail
		var z := 5.0 - i * 0.62
		var x := -1.6 + sin(z * 0.35) * 0.5 + (0.11 if i % 2 else -0.11)
		a.stamp(g(x, z), 0.155, 0.20 + 0.03 * sin(i * 2.1), Vector3(0.15 * cos(z * 0.35), 0, -1))
		a.add_track(g(x, z), Vector3(0, 0, -1), 1.0, &"pekka")
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	for i in 46:                                                      # a hole dug by hand to the ground
		var p := Vector2(rng.randfn(), rng.randfn()) * 0.13
		a.dig(g(0.7 + p.x, -1.0 + p.y), 0.13, 0.10)
	for i in 7:
		a.dig(g(0.0 + i * 0.05, -2.3 + rng.randf() * 0.2), 0.11, 0.05)
	for i in 6:                                                       # where a man lay
		a.stamp(g(2.6, -1.9 + i * 0.30), [0.17, 0.27, 0.29, 0.27, 0.22, 0.2][i], [0.14, 0.22, 0.24, 0.24, 0.17, 0.13][i], Vector3(0, 0, 1) if i > 0 else Vector3.ZERO)
	for i in 60:                                                      # and where he crawled
		var x := 3.9 + sin(i * 0.12) * 0.7
		a.stamp(g(x, 3.0 - i * 0.14), 0.24, 0.17, Vector3(0.1, 0, -1))
		if i % 3 == 0:
			a.stamp(g(x + (0.30 if i % 2 else -0.30), 3.0 - i * 0.14), 0.09, 0.25)
	for i in 90:                                                      # a trail over the lake
		a.stamp(g(24.0 + i * 0.4, -4.0 - i * 0.28 + (0.1 if i % 2 else -0.1)), 0.15, 0.09, Vector3(1, 0, -0.7))
	for i in 9:
		a.pile(g(-0.4 + rng.randf() * 0.7, -4.0 + rng.randf() * 0.7), 0.2, 0.07)


func _puffs() -> void:
	a.steam(g(-1.2, -2.0) + Vector3(0, 0.6, 0), Vector3(0.4, 1.6, 0), 30.0)
	a.steam(g(1.6, -3.0) + Vector3(0, 0.5, 0), Vector3(0, 1.2, 0), 30.0, true)
	a.sift(g(0.4, 0.2) + Vector3(0, 2.2, 0), 30.0)
	while true:
		a.powder(g(0.5, -1.0) + Vector3(0, 0.1, 0), Vector3(-0.6, 1.8, 0.5), 0.6)
		await get_tree().create_timer(0.45).timeout


func _vr() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if xr and (xr.is_initialized() or xr.initialize()):
		Game.xr_active = true
		get_viewport().use_xr = true
		var o := XROrigin3D.new()
		var at := Game.arg("at", "0.4,-1.0,1.2,0").split_floats(",")
		o.position = Vector3(at[0], at[1], at[2])
		o.rotation_degrees.y = at[3]
		o.add_child(XRCamera3D.new())
		add_child(o)


func _tour() -> void:
	var cam := Camera3D.new()
	cam.near = 0.03
	cam.far = 500.0
	add_child(cam)
	cam.make_current()
	await get_tree().create_timer(0.8).timeout
	for v in Game.arg("views").split(";", false):
		var parts := v.split("|")
		if parts.size() > 1:
			a.set_weather(WEATHER[parts[1]])
			a.set_hour(29.7 if parts[1] == "dawn" else 23.0)
		var p := parts[0].split(",")
		var x := float(p[1])
		var z := float(p[3])
		cam.position = g(x, z) + Vector3(0, float(p[2]), 0)
		cam.rotation_degrees = Vector3(float(p[5]), float(p[4]), 0)
		cam.fov = float(p[6]) if p.size() > 6 else 72.0
		await get_tree().create_timer(0.7 if parts.size() < 2 else 1.4).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(Game.arg("tour") + p[0] + ".png")
		print("TOUR %s patch %s gpu %.2f draws %d" % [p[0], a.patch.visible, a.render.gpu_ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	get_tree().quit()


func _stereo() -> void:
	var cap: CompositorEffect = load("res://atmosphere/test/stereo_capture.gd").new()
	cap.path = Game.arg("stereo")
	var comp := Compositor.new()
	comp.compositor_effects = [cap]
	get_viewport().get_camera_3d().compositor = comp
	await get_tree().create_timer(4.0).timeout
	cap.want = true
	await get_tree().create_timer(1.0).timeout
	get_tree().quit()


## --cost[=filter] with --cam: GPU cost of each option against an interleaved baseline. Lower quartile, so other GPU users matter less.
func _cost() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	Settings.put("perf/dynamic_res", false)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = g(0.3, 2.6) + Vector3(0, 1.65, 0)
	cam.rotation_degrees.x = -16.0
	cam.make_current()
	await get_tree().create_timer(2.0).timeout
	var rid := get_viewport().get_viewport_rid()
	var sample := func() -> float:
		for i in 12:
			await get_tree().process_frame
		var v := PackedFloat32Array()
		for i in 70:
			await get_tree().process_frame
			v.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
		v.sort()
		return v[v.size() / 4]
	var draws := func() -> int: return int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var plain := StandardMaterial3D.new()
	plain.albedo_color = Color(0.8, 0.8, 0.8)
	var tests := {
		"no atmosphere geometry": [_mine.bind(false), _mine.bind(true)],
		"patch plain white": [func() -> void: a.patch.material_override = plain, func() -> void: a.patch.material_override = a._patch_mat],
		"land+patch plain white": [_plain.bind(plain), _plain.bind(null)],
		"no patch": [func() -> void: a.deform._any = false, func() -> void: a.deform._any = true],
	}
	for s: Array in [["gfx/snow_deform", 0], ["gfx/snow_deform", 1], ["gfx/snow_deform", 3], ["gfx/shadows", 0], ["gfx/snowfall_density", 0.0], ["gfx/beams", false], ["gfx/glow", false], ["gfx/msaa", 0], ["gfx/msaa", 2]]:
		var was: Variant = Settings.value(s[0])
		tests["%s=%s" % s] = [Settings.put.bind(s[0], s[1]), Settings.put.bind(s[0], was)]
	for k: String in tests:
		var b0: float = await sample.call()
		var d0: int = draws.call()
		tests[k][0].call()
		var x: float = await sample.call()
		var d1: int = draws.call()
		tests[k][1].call()
		var b1: float = await sample.call()
		print("COST %-26s %6.2f ms vs %5.2f / %5.2f  -> %+.2f   draws %d -> %d" % [k, x, b0, b1, x - (b0 + b1) * 0.5, d0, d1])
	# digging without pause: the compute work shows in the time of the render thread
	var jobs: int = a.deform.jobs
	var idle: int = 0
	for i in 60:
		await get_tree().process_frame
	idle = a.deform.jobs - jobs
	var b: float = await sample.call()
	var cpu := 0
	var ms := PackedFloat32Array()
	for i in 90:
		var t0 := Time.get_ticks_usec()
		if i % 9 == 0:
			a.dig(g(0.4 + (i % 5) * 0.1, -1.6), 0.13, 0.05)
			a.stamp(g(-0.6, -1.2 - i * 0.02), 0.15, 0.15, Vector3.FORWARD)
		cpu += Time.get_ticks_usec() - t0
		await get_tree().process_frame
		ms.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	print("COST idle dispatches %d, digging dispatches %d, dig+stamp cpu %.0f us each pair, base gpu %.2f" % [idle, a.deform.jobs - jobs - idle, cpu / 10.0, b])
	_time_compute()


func _mine(on: bool) -> void:
	for n: Node3D in [a.snow, a.puffs, a.beams]:
		n.visible = on
	a.patch.scale = Vector3.ONE if on else Vector3.ONE * 1e-4


func _plain(m: Material) -> void:
	a.patch.material_override = m if m else a._patch_mat
	var stack: Array[Node] = [Game.world]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is MeshInstance3D and n.mesh and n.mesh.get_surface_count():
			if m and (n.material_override == a.snow_material() or n.mesh.surface_get_material(0) == a.snow_material()):
				n.set_meta("was", n.material_override)
				n.material_override = m
			elif m == null and n.has_meta("was"):
				n.material_override = n.get_meta("was")


## Real GPU time of a burst of digging, from timestamps around the dispatches.
func _time_compute() -> void:
	var d: Node = a.deform
	d.set_process(false)
	var rd := RenderingServer.get_rendering_device()
	for n: int in [1, 10]:
		for i in n:
			a.dig(g(0.2 + i * 0.12, -1.4), 0.13, 0.03)
		RenderingServer.call_on_render_thread(func() -> void: rd.capture_timestamp("dig_a"))
		d._process(0.0)
		RenderingServer.call_on_render_thread(func() -> void: rd.capture_timestamp("dig_b"))
		for i in 4:
			await get_tree().process_frame
			var t := {}
			for k in rd.get_captured_timestamps_count():
				t[rd.get_captured_timestamp_name(k)] = rd.get_captured_timestamp_gpu_time(k)
			if t.has("dig_b") and t.has("dig_a"):
				print("COST compute for %d strokes in one frame: %.3f ms" % [n, (t.dig_b - t.dig_a) / 1e6])
	get_tree().quit()
