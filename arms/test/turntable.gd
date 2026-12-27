extends Node3D
## Looks at one object from all sides. godot --scene res://arms/test/turntable.tscn -- --look=crossbow --light=moon|neutral
## --views="yaw,pitch,distance,x,y,z;..." (x y z: point looked at) --out=/abs/prefix  [--draw=0..1] [--fit=id,id|all] [--broken] [--bolt=mug]
## --sheet="kind[_bites]:distance[:x,y,z];..." --out=/abs.png  many things from three sides each in one picture [--held: in a hand]
const DEFAULT := "35,20,1.1,0,0.05,-0.2;-35,15,1.1,0,0.05,-0.2;180,25,1.0,0,0.05,-0.2;90,5,0.9,0,0.04,-0.15"

func _ready() -> void:
	var neutral := Game.arg("light", "neutral") == "neutral"
	var env := WorldEnvironment.new(); env.environment = Environment.new(); var e := env.environment
	e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.16, 0.165, 0.17) if neutral else Color(0.010, 0.013, 0.018)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.95, 0.97, 1.0) if neutral else Color(0.55, 0.68, 0.9); e.ambient_light_energy = 0.55 if neutral else 0.10
	e.tonemap_mode = Environment.TONE_MAPPER_AGX; e.tonemap_exposure = 1.1 if neutral else 0.85
	var sky := Sky.new(); var pm := ProceduralSkyMaterial.new(); pm.sky_top_color = Color(0.5, 0.52, 0.55) if neutral else Color(0.02, 0.028, 0.045); pm.sky_horizon_color = Color(0.8, 0.8, 0.78) if neutral else Color(0.05, 0.065, 0.09); pm.ground_bottom_color = Color(0.2, 0.2, 0.2) if neutral else Color(0.10, 0.13, 0.17); pm.ground_horizon_color = pm.sky_horizon_color; sky.sky_material = pm
	e.sky = sky; e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY; add_child(env)
	var key := DirectionalLight3D.new(); key.rotation_degrees = Vector3(-48, 40, 0); key.light_energy = 1.5 if neutral else 0.34; key.light_color = Color(1, 0.98, 0.94) if neutral else Color(0.72, 0.82, 1.0); key.shadow_enabled = true; key.directional_shadow_max_distance = 3.0; add_child(key)
	if neutral:
		var fill := DirectionalLight3D.new(); fill.rotation_degrees = Vector3(-10, -120, 0); fill.light_energy = 0.4; add_child(fill)
	var arms: Node3D = load("res://arms/arms.tscn").instantiate(); Game.arms = arms; add_child(arms)
	await get_tree().process_frame
	for id in Game.arg("fit").split(",", false):
		for u: Dictionary in arms.upgrades():
			if id == "all" or id == u.id: arms.install(u.id)
	if Game.has_arg("sheet"): await _sheet(arms); get_tree().quit(); return
	var kind := StringName(Game.arg("look", "crossbow")); var things: Array[Node3D] = []
	for name in String(kind).split(","):
		var it: Node3D
		if name == "crossbow" or name == "skillet":
			it = arms.spawn_item(name, Transform3D.IDENTITY, {frozen = true})
		elif name.begins_with("bolt_"):
			it = arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true, head = StringName(name.get_slice("_", 1)), broken = "broken" in name})
		elif Defs.ITEMS.has(StringName(name)): it = arms.spawn_item(name, Transform3D.IDENTITY, {frozen = true, bites = int(Game.arg("bites", "9"))})
		else:
			it = MeshInstance3D.new(); it.mesh = arms.Models.mesh(name); it.material_override = arms.Models.material(); add_child(it)
		it.position.x = things.size() * float(Game.arg("step", "0.2")); it.rotation_degrees.y = float(Game.arg("turn", "0")); things.append(it)
	if kind == &"crossbow":
		var bow: Node3D = arms.crossbow(); bow.travel = float(Game.arg("draw", "0")) * 0.40
		if bow.travel >= 0.399: bow.phase = bow.Phase.LATCHED
		if Game.has_arg("bolt"): bow.seat(arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true, head = StringName(Game.arg("bolt"))}))
		if Game.has_arg("mended"): bow.repairs = 1
		if Game.has_arg("broken"): bow.phase = bow.Phase.BROKEN
		bow.refresh(); bow.trigger(1, float(Game.arg("trigger", "0")) * 0.6)
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var cam := Camera3D.new(); cam.fov = 40; cam.near = 0.01; add_child(cam); cam.make_current()
	for i in 6: await get_tree().process_frame
	var n := 0
	for v in Game.arg("views", DEFAULT).split(";", false):
		var p := v.split_floats(","); var at := Vector3(p[3], p[4], p[5]); var b := Basis.from_euler(Vector3(-deg_to_rad(p[1]), deg_to_rad(p[0]), 0))
		cam.global_transform = Transform3D(b, at + b.z * p[2])
		for i in 3: await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(Game.arg("out", "/tmp/turn") + "_%d.png" % n); n += 1
	print("draws ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims ", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	get_tree().quit()


func _sheet(arms: Node3D) -> void:
	const W := 480; const H := 360
	get_viewport().msaa_3d = Viewport.MSAA_4X
	var list := Game.arg("sheet").split(";", false); var out := Image.create_empty(W * 3 * (2 if list.size() > 5 else 1), H * ceili(list.size() / (2.0 if list.size() > 5 else 1.0)), false, Image.FORMAT_RGB8)
	var cam := Camera3D.new(); cam.fov = 40; cam.near = 0.01; add_child(cam); cam.make_current(); var hand: Node3D
	if Game.has_arg("held"):
		hand = (load("res://player/hand_model.gd") as GDScript).new(); add_child(hand); hand.build(1 if Game.arg("held") != "l" else 0); hand.dress(not Game.has_arg("bare"))
	for i in 6: await get_tree().process_frame
	for k in list.size():
		var f := list[k].split(":"); var stage := int(f[0].get_slice("_", 1)) if "_" in f[0] else 0; var kind := StringName(f[0].get_slice("_", 0))
		var it: Item = arms.spawn_item(kind, Transform3D.IDENTITY, {frozen = true}); var at := Vector3.ZERO
		for b in stage: it.bite()
		if f.size() > 2: var c := f[2].split_floats(","); at = Vector3(c[0], c[1], c[2])
		if hand:
			var side := 1 if Game.arg("held") != "l" else 0
			hand.pose(it.pose); hand.animate(9.0); it.global_transform = it.grip_for(side); at += it.global_position * 0.6
		var n := 0
		for v: Vector2 in ([Vector2(35, 35), Vector2(-150, 20), Vector2(0, 80)] if not hand else [Vector2(35, 35), Vector2(-120, -25), Vector2(180, 20)]):
			var b := Basis.from_euler(Vector3(-deg_to_rad(v.y), deg_to_rad(v.x), 0)); cam.global_transform = Transform3D(b, at + b.z * float(f[1]))
			for i in (30 if n == 0 else 3): await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image(); img.convert(Image.FORMAT_RGB8); img.resize(W, H, Image.INTERPOLATE_LANCZOS)
			var col := k % 2 if list.size() > 5 else 0; out.blit_rect(img, Rect2i(0, 0, W, H), Vector2i((col * 3 + n) * W, H * (k / 2 if list.size() > 5 else k))); n += 1
		if it.kind == &"skillet": it.stow(&"hip")
		else: arms.remove_item(it)
	out.save_png(Game.arg("out"))
