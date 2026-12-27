extends Node3D
## Turntable and walk cycles, off-screen. Writes one contact sheet and quits.
##   tools/run.sh --scene res://machines/test/view.tscn --size 640x480 -- --sheet=/abs.png --show=walk --cols=6 --rows=3 --every=0.08
## show: turn, close, back, knee, walk, deep, follow, run, stop, limp, log, fall, rise, slit, pin, attack, drone, drone_low, crash, line, dent, wreck, lod
## --day: bright neutral light to judge shapes.  --speed=, --from=x,y,z (camera offset), --fov=, --skip=seconds

const Fakes := preload("res://machines/test/fakes.gd")

var m: Node3D
var u: Node3D
var cam := Camera3D.new()
var world: Node3D
var me: Node3D
var show_: String
var t := 0.0
var follow := true
var off := Vector3(3.2, 1.3, -0.6)
var look := Vector3(0, 0.95, 0)


func _ready() -> void:
	show_ = Game.arg("show", "walk")
	world = Fakes.World.new()
	var air := Fakes.Atmosphere.new()
	me = Fakes.Player.new()
	me.at = Vector3(0, 0, -400)
	me.heat = 0.0
	Game.world = world; Game.atmosphere = air; Game.player = me; Game.camp = null
	Game.arms = Fakes.Arms.new()
	add_child(world); add_child(air); add_child(me); add_child(Game.arms)
	_stage()
	m = load("res://machines/machines.tscn").instantiate()
	m.manual = true
	Game.machines = m
	add_child(m)
	m.director.on = false
	add_child(cam)
	cam.fov = float(Game.arg("fov", "42"))
	cam.near = 0.02
	cam.make_current()
	await get_tree().physics_frame
	await get_tree().physics_frame
	_setup()
	if Game.has_arg("from"):
		var p := Game.arg("from").split_floats(",")
		off = Vector3(p[0], p[1], p[2])
	if Game.has_arg("at"):
		var p := Game.arg("at").split_floats(",")
		look = Vector3(p[0], p[1], p[2])
	await _film()
	get_tree().quit()


func _stage() -> void:
	var day := Game.has_arg("day")
	var e := WorldEnvironment.new()
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.42, 0.45, 0.5) if day else Color(0.018, 0.024, 0.036)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.75, 0.82, 0.95)
	env.ambient_light_energy = 0.9 if day else 0.10
	env.tonemap_mode = Environment.TONE_MAPPER_AGX if false else Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0 if day else 1.9
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.3, 0.35, 0.45) if day else Color(0.02, 0.028, 0.045)
	sm.sky_horizon_color = Color(0.75, 0.78, 0.82) if day else Color(0.06, 0.075, 0.10)
	sm.ground_horizon_color = Color(0.7, 0.72, 0.75) if day else Color(0.10, 0.12, 0.15)
	sm.ground_bottom_color = Color(0.6, 0.62, 0.65) if day else Color(0.09, 0.11, 0.14)
	sky.sky_material = sm
	env.sky = sky
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.environment = env
	add_child(e)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1, 0.97, 0.92) if day else Color(0.72, 0.82, 1.0)
	sun.light_energy = 1.6 if day else 0.30
	sun.rotation = Vector3(-0.75, 0.9, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	var ground := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = WorldBoundaryShape3D.new()
	ground.add_child(c)
	add_child(ground)
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	mi.mesh = pm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.72, 0.74, 0.77)
	mat.roughness = 1.0
	mi.material_override = mat
	add_child(mi)
	# a metre rule on the ground, to see feet slide
	for i in 80:
		var b := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.2, 0.004, 0.02)
		b.mesh = bm
		b.position = Vector3(0, 0, -20 + i * 0.5)
		add_child(b)


func _log(z: float) -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(4, 0.34, 0.34)
	c.shape = s
	b.add_child(c)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s.size
	mi.mesh = bm
	b.add_child(mi)
	b.position = Vector3(0, 0.17, z)
	add_child(b)


func _run(seconds: float) -> void:
	var n := int(seconds * 90.0)
	for i in n:
		m.step(1.0 / 90.0)
		t += 1.0 / 90.0
		if i % 30 == 0:
			await get_tree().physics_frame


func _walker(z := 14.0, v := 1.3) -> void:
	u = m.spawn(&"hunter", Vector3(0, 0, z), {yaw = 0.0, script = true})
	m.order(u, &"goto", {pos = Vector3(0, 0, -60), speed = v})


func _setup() -> void:
	match show_:
		"turn", "close", "back", "knee", "dent", "lod":
			u = m.spawn(&"hunter", Vector3.ZERO, {yaw = 0.0, script = true})
			u.duty = {what = &"none", args = {}}
			look = Vector3(0, 1.0, 0)
			off = Vector3(0, 1.1, -3.6)
			if show_ == "close": off = Vector3(-0.35, 1.75, -1.0); look = Vector3(0, 1.72, 0)
			if show_ == "back": off = Vector3(0.6, 1.5, 1.7); look = Vector3(0, 1.3, 0)
			if show_ == "knee": off = Vector3(0.75, 0.75, 1.0); look = Vector3(0.1, 0.6, 0.05)
			await _run(1.0)
		"walk": _walker(); await _run(4.0)
		"deep": world.soft = 0.6; _walker(); await _run(4.0)
		"follow": _walker(14.0, 1.7); await _run(4.0)
		"run": _walker(24.0, 3.4); await _run(4.0)
		"limp":
			_walker(); u.crippled = 1; u.rig.limp = 1.0; await _run(4.0)
		"stop":
			_walker(); await _run(4.0); u.order_to(&"goto", {pos = u.pos + Vector3(0, 0, -0.8), hold = 20.0})
		"log": _log(6.0); _walker(9.0); await _run(1.4)
		"fall", "rise", "wreck":
			_walker(4.0); await _run(2.0)
			off = Vector3(3.6, 1.5, -1.9); look = Vector3(0, 0.6, -0.7)
			if show_ == "wreck": off = Vector3(1.6, 1.7, -2.4); look = Vector3(0, 0.1, -0.9)
			follow = show_ != "fall"
			_cut()
			if show_ == "rise": await _run(24.8)
			if show_ == "wreck": u.blows = 5.0; await _run(4.0); u._die({}); u.rig.dent = 1.0; await _run(1.0)
		"slit":
			# from inside the dugout: 3 m, eyes a hand above the snow
			u = m.spawn(&"hunter", Vector3(0, 0, 0), {yaw = 0.0, script = true})
			u.duty = {what = &"none", args = {}}
			off = Vector3(0.16, 0.22, 3.1); look = Vector3(0.1, 0.75, 0)
			await _run(2.0)
		"pin":
			me.at = Vector3(0, 0, 0); me.stance = 2; me.heat = 0.5
			u = m.spawn(&"hunter", Vector3(0, 0, 3), {yaw = 0.0})
			u.suspicion = 1.0; u.last_known = me.at; u.last_sure = m.time
			await _run(0.1)
			off = Vector3(2.6, 1.2, -1.0); look = Vector3(0, 0.8, 0); follow = false
		"attack":
			me.at = Vector3(0, 0, -6)
			u = m.spawn(&"hunter", Vector3(0, 0, 6), {yaw = 0.0})
			u.suspicion = 1.0; u.last_known = me.at
			await _run(0.6)
		"drone", "drone_low", "crash":
			u = m.spawn(&"drone", Vector3(0, 3.0, 8), {alt = 3.0 if show_ != "crash" else 14.0, yaw = 0.0, route = PackedVector3Array([Vector3(0, 0, -60), Vector3(0, 0, -90)])})
			off = Vector3(1.6, 0.5, -1.4); look = Vector3.ZERO
			if show_ == "drone_low": off = Vector3(0.5, -1.6, -1.6)
			await _run(3.0)
			if show_ == "crash":
				off = Vector3(5, 1, -4)
				u.on_hit({by = &"bolt", zone = &"rotor", pos = u.pos + Vector3(0.3, 0, 0.1), dir = Vector3.UP, energy = 50.0})
		"line":
			m.sweep_line(Vector3(0, 0, 10), Vector3(0, 0, -30), 5, 3.0)
			u = m.hunters[2]
			off = Vector3(6, 2.2, -8)
			await _run(3.0)


func _cut() -> void:
	u.on_hit({by = &"bolt", zone = &"umbilical", pos = u.rig.umbilical(), normal = Vector3.BACK, dir = Vector3(0, 0, -1), speed = 46.0, energy = 63.0, head = &"mug", pierce = 0.35, stun = 0.0})


func _film() -> void:
	var cols := int(Game.arg("cols", "6"))
	var rows := int(Game.arg("rows", "3"))
	var every := float(Game.arg("every", "0.08"))
	await _run(float(Game.arg("skip", "0")) if Game.arg("skip", "0").is_valid_float() else 0.0)
	var size := get_viewport().get_visible_rect().size
	var sheet := Image.create(int(size.x) * cols, int(size.y) * rows, false, Image.FORMAT_RGB8)
	var base: Vector3 = u.pos
	for i in cols * rows:
		if show_ in ["turn", "dent"]:
			var a := TAU * i / float(cols * rows)
			off = Vector3(sin(a) * 3.3, 1.2 if show_ == "turn" else 1.7, -cos(a) * 3.3)
			if show_ == "dent": off = Vector3(sin(a * 0.3 - 1) * 1.0, 1.85, -cos(a * 0.3 - 1) * 1.0); look = Vector3(0, 1.72, 0)
		if show_ == "lod":
			u._distance = [5.0, 30.0, 60.0][i % 3]
			me.at = Vector3(0, 0, -[5.0, 30.0, 60.0][i % 3] )
			off = Vector3(2.0, 1.4, -2.6) if i < 3 else Vector3(1.6, 1.2, 2.8)
		var c: Vector3 = u.pos if follow else base
		cam.look_at_from_position(c + off, c + look, Vector3.UP)
		if show_ != "lod": me.at = cam.global_position + Vector3(0, -1.6, 0) if show_ not in ["pin", "attack"] else me.at
		m.step(0.0001)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.convert(Image.FORMAT_RGB8)
		sheet.blit_rect(img, Rect2i(0, 0, img.get_width(), img.get_height()), Vector2i((i % cols) * img.get_width(), (i / cols) * img.get_height()))
		await _run(every)
	sheet.save_png(Game.arg("sheet", "/tmp/sheet.png"))
	print("draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
