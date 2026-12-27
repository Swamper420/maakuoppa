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
	ok(await until(func() -> bool: return camp.objective().id == &"shot", 10), "home and shut is noticed")
	ok(await until(func() -> bool: return camp.dugout.on_roof(walker().global_position), 80), "it stands on the roof")
	ok(d.besieged(), "no sleeping under it")
	ok(await until(func() -> bool: return &"PROXIMITY" in game.audio.said and &"SURRENDER" in game.audio.said, 30), "it speaks")
	ok(await until(func() -> bool: return d.act == L.Act.STAND, 60), "it steps down before the slit")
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
