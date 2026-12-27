extends "res://camp/test/base.gd"
## Night one, played by a stand-in who does what he should; then once by one who never goes home.


func walker() -> Node3D:
	for u: Node3D in machines.made:
		if u.kind == &"hunter":
			return u
	return null


func run() -> void:
	Engine.time_scale = 12.0
	Engine.max_fps = 240
	Engine.max_physics_steps_per_frame = 40
	await scene()
	var over := [{}]
	events.night_over.connect(func(_n: int, r: Dictionary) -> void: over[0] = r)
	await camp.new_campaign()
	await until(func() -> bool: return game.playing(), 10)
	var L: GDScript = load("res://camp/director.gd")
	var d: Node = camp.director
	ok(game.playing(), "night one starts")
	ok(player.stance == 2 and player.global_position.distance_to(game.world.site(&"start").origin) < 1.0, "face down at the start")
	ok(machines.made.size() == 1 and machines.made[0].kind == &"drone", "one drone overhead, nothing else")
	ok(camp.objective().id == &"eat", "first thing: food")
	ok(await until(func() -> bool: return d.act == L.Act.FORAGE, 60) and &"SCAN_COMPLETE" in game.audio.said, "still and buried: it says so and leaves")
	events.forage_found.emit(&"puolukka", Vector3.ZERO)
	events.ate.emit(&"puolukka", 55.0)
	events.ate.emit(&"puolukka", 55.0)
	ok(camp.objective().id == &"home", "fed: the task is home")
	ok(await until(func() -> bool: return walker() != null, 30), "a walker comes after the first food")
	var far: float = walker().global_position.distance_to(player.global_position)
	ok(far > 40 and far < 60, "about fifty metres off (%.0f)" % far)
	var home: Transform3D = camp.dugout.global_transform
	camp.dugout.set_hatch(true)
	player.goal = home * Vector3(0, -1.75, 0.5)
	ok(await until(func() -> bool: return player.in_dugout, 40), "home")
	ok(camp.sealed() == 0.0, "open hatch hides nothing")
	await secs(3)
	ok(d.act == L.Act.RIDGE, "it does not come to the roof while the hatch stands open")
	camp.dugout.press_hatch()
	ok(await until(func() -> bool: return camp.sealed() > 0.99, 6), "hatch shut")
	ok(await until(func() -> bool: return camp.objective().id == &"roof", 10), "home and shut is noticed: now he keeps still")
	ok(await until(func() -> bool: return camp.dugout.on_roof(walker().global_position), 80), "it stands on the roof")
	ok(d.besieged(), "no sleeping under it")
	ok(await until(func() -> bool: return &"PROXIMITY" in game.audio.said and &"SURRENDER" in game.audio.said, 30), "it speaks")
	ok(game.audio.overlaps == 0, "it never begins a line before it has finished the last")
	ok(camp.objective().id == &"roof", "still nothing to do but keep still")
	ok(await until(func() -> bool: return d.act == L.Act.STAND, 60), "it steps down before the slit")
	ok(camp.objective().id == &"shot", "and only then the shot is asked for")
	await secs(4)
	var l: Vector3 = home.affine_inverse() * walker().global_position
	ok(l.z < -4.4 and l.z > -5.4 and absf(l.x) < 0.6, "three metres out, knee in the slit (%s)" % l)
	camp.dugout.press_shutter()
	await until(func() -> bool: return camp.dugout.shutter_open > 0.99, 6)
	events.bolt_fired.emit({id = 1})
	walker().down()
	ok(d.act == L.Act.DOWN and camp.objective().id == &"wreck", "the shot: now the skillet")
	walker().kill()
	ok(d.act == L.Act.HARVEST and camp.objective().id == &"wire", "destroyed: the harvest")
	player.stow(arms.spawn_item(&"wire", Transform3D.IDENTITY))
	player.stow(arms.spawn_item(&"battery", Transform3D.IDENTITY))
	camp.dugout.set_shutter(false)
	camp._on_bunk(0)
	ok(game.state == game.State.NIGHT_END, "sleep")
	var r: Dictionary = over[0]
	ok(r.survived and r.task_done and r.roof_kill and r.hunters == 1, "the result tells it")
	ok(camp.stash().get(&"wire", 0) == 1 and camp.stash().get(&"battery", 0) == 1, "copper and cells on the shelf")
	ok(camp.journal().size() == 1 and "pan" in camp.journal()[0].text, "written down: " + camp.journal()[0].text)
	ok(await until(func() -> bool: return game.playing() and camp.night() == 2, 20), "and the second night begins")

	# another man: stays out, is taken
	over[0] = {}
	await camp.start_night(1)
	await until(func() -> bool: return game.playing(), 10)
	await until(func() -> bool: return d.act == L.Act.FORAGE, 60)
	ok(await until(func() -> bool: return walker() != null, 120), "no food eaten: it comes all the same")
	var w := walker()
	await secs(120)
	ok(camp.objective().id == &"home", "and the way home comes before the berries")
	ok(w.global_position.distance_to(player.global_position) < 30.0, "and works toward him (%.0f m)" % w.global_position.distance_to(player.global_position))
	events.player_down.emit(&"captured")
	ok(game.state == game.State.DEAD and over[0].reason == &"captured", "captured ends the night")
	ok(await until(func() -> bool: return game.playing() and camp.night() == 1, 20), "and it is dusk again")
	# killed in the open
	await until(func() -> bool: return d.act == L.Act.FORAGE, 60)
	await until(func() -> bool: return walker() != null, 120)
	walker().down()
	walker().kill()
	ok(d.act == L.Act.HARVEST and not d.roof_kill, "killed outside is a harvest too")

	# loading card night number, dugout shaders, tin withdrawal, and grip/bunk/cord controls
	var loading_nights: Array[int] = []
	game.state_changed.connect(func(s: int, _p: int) -> void:
		if s == game.State.LOADING:
			loading_nights.append(camp.night()))
	await camp.start_night(4)
	await until(func() -> bool: return game.playing(), 10)
	ok(loading_nights.size() > 0 and loading_nights[-1] == 4, "loading card sees night 4 on start_night(4)")
	await camp.new_campaign()
	await until(func() -> bool: return game.playing(), 10)
	ok(loading_nights[-1] == 1, "loading card sees night 1 on new_campaign()")

	# dugout shaders: shelf counts, upgrades, thermometer and sky_color
	await camp.start_night(5)
	await until(func() -> bool: return game.playing(), 10)
	var mat: ShaderMaterial = camp.dugout.inside_mat
	var counts0: PackedFloat32Array = mat.get_shader_parameter("counts")
	ok(counts0.size() == 24 and int(counts0[1]) == int(camp.stash().get(&"wire", 0)), "dugout shader counts synced at dusk")
	var cold_temp: float = mat.get_shader_parameter("temperature")
	ok(cold_temp < 0.0 and cold_temp > -34.0, "dugout thermometer reflects sheltered night 5 temp (%.1f)" % cold_temp)
	var sky_c: Vector3 = mat.get_shader_parameter("sky_color")
	ok(sky_c.length() > 0.05, "dugout shader sky_color set")
	camp.campaign.stash[&"battery"] = 4
	camp.campaign.stash[&"wire"] = 6
	camp.campaign.stash[&"antenna"] = 2
	camp.campaign.stash[&"wool"] = 1
	camp.campaign.flags[&"map"] = true
	ok(camp.buy(&"bed_warmer") and camp.buy(&"listening_antenna"), "buy dugout upgrades")
	var counts1: PackedFloat32Array = mat.get_shader_parameter("counts")
	ok(counts1[13] == 1.0 and counts1[14] == 1.0 and counts1[15] == 1.0 and counts1[16] == 1.0, "dugout upgrade slots 13..16 lit")
	camp.dugout.warmer.grabbed(0)
	ok(camp.dugout.warmer_on and camp.dugout.warmer.hand == -1, "grip on warmer toggles and releases hand")
	var warm_temp: float = mat.get_shader_parameter("temperature")
	ok(warm_temp > cold_temp + 2.0, "bed-warmer raises dugout thermometer (%.1f -> %.1f)" % [cold_temp, warm_temp])

	# food tin withdrawal (berries -> ration -> moss -> empty prompt) and hands-full bench fallback
	var prompts: Array[String] = []
	events.prompt.connect(func(t: String, _s: float) -> void: prompts.append(t))
	camp.campaign.stash[&"puolukka"] = 1
	camp.campaign.stash[&"ration"] = 1
	camp.campaign.stash[&"sammal"] = 1
	camp.campaign.stash[&"mushroom"] = 0
	camp.sync_dugout()
	player.strip()
	camp.dugout.tin.grabbed(0)
	ok(camp.dugout.tin.hand == -1 and player.held_items[0] != null and player.held_items[0].kind == &"puolukka", "tin grip hands berries and releases")
	ok(int(camp.stash().get(&"puolukka", 0)) == 0 and int(mat.get_shader_parameter("counts")[9]) == 0, "berries decremented in stash and shader")
	camp.dugout.tin.trigger_pressed(1)
	ok(player.held_items[1] != null and player.held_items[1].kind == &"ration", "tin trigger hands ration to free hand")
	var before_loose: int = arms.loose.size()
	camp.dugout.tin.trigger_pressed(0)
	ok(arms.loose.size() == before_loose + 1 and arms.loose[-1].kind == &"sammal", "hands full places moss on bench")
	var bench_world: Vector3 = camp.dugout.global_transform * Vector3(camp.Plan.BENCH.get_center().x, camp.Plan.BENCH.end.y + 0.06, camp.Plan.BENCH.get_center().z)
	ok(arms.loose[-1].global_position.distance_to(bench_world) < 0.1, "bench fallback food sits on workbench")
	prompts.clear()
	camp.dugout.tin.trigger_pressed(0)
	ok("The tin is empty." in prompts, "empty tin emits prompt")

	# grip release on notebook & bench, bunk single-pull guard, hatch cord pull direction
	camp.dugout.notebook.grabbed(0)
	camp.bench.work.grabbed(0)
	ok(camp.dugout.notebook.hand == -1 and camp.bench.work.hand == -1, "notebook and bench release hand on grip")
	var bunk_hits := [0]
	camp.dugout.bunk_used.connect(func(_h: int) -> void: bunk_hits[0] += 1)
	camp.dugout.reset_handles()
	camp.dugout.bunk.grabbed(0)
	camp.dugout.bunk.held(0, Transform3D(Basis.IDENTITY, Vector3.ZERO), 0.05)
	camp.dugout.bunk.held(0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.35)), 0.05)
	camp.dugout.bunk.held(0, Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.75)), 0.05)
	ok(bunk_hits[0] == 1, "single long blanket pull triggers bunk only once")
	camp.dugout.set_hatch(true)
	var open_angle: float = camp.dugout.hatch_open
	camp.dugout.hatch_in.grabbed(0)
	var base_palm: Transform3D = camp.dugout.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.3, 2.5))
	camp.dugout.hatch_in.held(0, base_palm, 0.05)
	camp.dugout.hatch_in.held(0, camp.dugout.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0.25, 2.5)), 0.1)
	await process_frame
	ok(camp.dugout.hatch_open >= open_angle - 0.01, "pulling hatch cord upward does not close it")
	camp.dugout.hatch_in.held(0, camp.dugout.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, -0.75, 2.1)), 0.2)
	await process_frame
	ok(camp.dugout.hatch_open < open_angle - 0.05, "pulling hatch cord downward/inward closes it")
	camp.dugout.hatch_in.let_go(0, Vector3.ZERO, Vector3.ZERO)
