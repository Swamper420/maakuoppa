extends Node3D
## The world alone under a plain moonlit sky, for screenshots:
##   tools/run.sh --scene res://world/test/look.tscn -- --cam=site:x,y,z,yaw,pitch --shot=/abs.png [--light=.3] [--ground] (y above the snow)


func _ready() -> void:
	Game.main = self
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(.050, .062, .085)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(.56, .68, .92)
	e.ambient_light_energy = .11 * float(Game.arg("sky", "1"))
	e.tonemap_mode = Environment.TONE_MAPPER_AGX
	e.tonemap_exposure = float(Game.arg("exposure", "2.2"))
	e.fog_enabled = true
	e.fog_light_color = Color(.050, .062, .085)
	e.fog_density = .006
	e.fog_sky_affect = 0
	env.environment = e
	add_child(env)
	var moon := DirectionalLight3D.new()
	moon.rotation_degrees = Vector3(-34, float(Game.arg("moon", "35")), 0)
	moon.light_color = Color(.80, .88, 1)
	moon.light_energy = float(Game.arg("light", ".34"))
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	moon.shadow_blur = 1.5
	add_child(moon)
	if Game.has_arg("atmo"):
		moon.free()
		env.free()
		var a: Node = load("res://atmosphere/atmosphere.tscn").instantiate()
		a.name = "Atmosphere"
		Game.atmosphere = a
		add_child(a)
	var world: Node3D = load("res://world/world.tscn").instantiate()
	Game.world = world
	add_child(world)
	if Game.has_arg("cam"):
		var spec := Game.arg("cam")
		var numbers := spec.get_slice(":", 1) if ":" in spec else spec
		var p := numbers.split_floats(",")
		var at := Vector3(p[0], p[1], p[2])
		if ":" in spec:
			var xf: Transform3D = world.site(StringName(spec.get_slice(":", 0)))
			var g: Vector3 = xf * Vector3(at.x, 0, at.z)
			if not Game.has_arg("raw"):
				at.y += world.ground_height(g.x, g.z) - xf.origin.y
			Game.args["cam"] = "%s:%f,%f,%f,%f,%f,%f" % [spec.get_slice(":", 0), at.x, at.y, at.z, p[3], p[4], p[5] if p.size() > 5 else 75.0]
		else:
			at.y += world.ground_height(at.x, at.z)
			Game.args["cam"] = "%f,%f,%f,%f,%f,%f" % [at.x, at.y, at.z, p[3], p[4], p[5] if p.size() > 5 else 75.0]
	add_child(load("res://core/dev_harness.gd").new())
	await world.build()
	Game.set_state(Game.State.MENU)
