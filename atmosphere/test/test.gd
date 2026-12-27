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
		print("TOUR %s gpu %.2f draws %d" % [p[0], a.render.gpu_ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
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


func _cost() -> void:
	pass
