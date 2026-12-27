extends Node3D
## Every hand pose in one picture.  --bare --moon --back (palms) --wet= --ice= --snow= --frost= --zoom=pose
const Hand := preload("res://player/hand_model.gd")
func _ready() -> void:
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR; var night := Game.has_arg("moon")
	e.background_color = Color(0.05, 0.065, 0.09) if night else Color(0.30, 0.34, 0.40); e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.6, 0.7, 0.9); e.ambient_light_energy = 0.10 if night else 0.3; e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e; add_child(env)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-50, 35, 0); s.light_energy = 0.35 if night else 0.8; add_child(s)
	var names: Array = Hand.POSES.keys(); var zoom := StringName(Game.arg("zoom", "")); if zoom != &"": names = [zoom]
	var back := Game.has_arg("back")
	for i in names.size():
		for sd in 2:
			var h := Hand.new(); add_child(h); h.build(sd); h.pose(names[i]); h.dress(not Game.has_arg("bare")); h.animate(9.0)
			h.bare.set_instance_shader_parameter("frost", float(Game.arg("frost", "0")))
			var col := i % 4; var row := i / 4
			h.position = Vector3((col - 1.5) * 0.46 + (sd - 0.5) * 0.21, (0.5 - row) * 0.36, 0) if names.size() > 1 else Vector3((sd - 0.5) * 0.2, -0.02, 0)
			h.rotation = Vector3(1.25, 0, 0)
			if back: h.basis = Basis(Vector3.UP, PI) * Basis(Vector3.RIGHT, 1.25)
	for k: String in ["wet", "ice", "snow"]: Hand.material("mitten").set_shader_parameter(k, float(Game.arg(k, "0")))
	Hand.material("skin").set_shader_parameter("snow", float(Game.arg("snow", "0")))
	var c := Camera3D.new(); c.position = Vector3(0, 0, 1.15 if names.size() > 1 else 0.36); c.fov = 45; c.near = 0.02; add_child(c); c.make_current()
	add_child((load("res://core/dev_harness.gd") as GDScript).new())
