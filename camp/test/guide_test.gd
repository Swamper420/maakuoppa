extends "res://camp/test/base.gd"
## Is he ever left without knowing what, where and how? Every task of every night, asked from afar, at the place and at home;
## then the prompts themselves: said when new, said again to a man who is stuck, and then left at that.

var prompts: Array[String] = []


func clean(t: String) -> bool:
	return t != "" and "{" not in t and "!" not in t


func night(n: int) -> void:
	await camp.start_night(n)
	await until(func() -> bool: return game.playing(), 10)
	camp._hold = 0.0


## A game minute at a standstill; returns what was written.
func wait_minutes(m: float) -> Array[String]:
	prompts.clear()
	for i in int(m * 600.0):
		camp.guide.tick(0.1)
	return prompts.duplicate()


func run() -> void:
	Engine.time_scale = 12.0
	Engine.max_fps = 240
	Engine.max_physics_steps_per_frame = 40
	await scene()
	events.prompt.connect(func(t: String, _s: float) -> void:
		if t != "":
			prompts.append(t))
	var W: GDScript = load("res://camp/writing.gd")
	var N: GDScript = load("res://camp/nights.gd")

	# --- the words
	var types := {}
	for n in range(1, 21):
		var d: Dictionary = N.get_night(n, 7)
		var good: bool = clean(d.brief) and d.extras.size() > 0
		for t: Dictionary in d.tasks + d.extras:
			good = good and clean(t.text) and clean(t.label) and t.label.length() <= 16 and t.text.length() > 20
			types[t.type] = true
			if t.has("from"):
				good = good and d.loot.any(func(l: Dictionary) -> bool: return l.kind == t.kind and l.site == t["from"])
		for e: Dictionary in d.extras:
			if e.type == &"bring":
				good = good and d.loot.any(func(l: Dictionary) -> bool: return l.kind == e.kind)
		ok(good, "night %d: every task has a text and a label, and what it asks for is there" % n)
	ok(types.size() == 11, "all eleven kinds of task occur (%s)" % ", ".join(types.keys()))
	var vars: Dictionary = camp.guide.words({where = "The dugout, 40 m north", way = "40 m north", what = "sling", left = "three"})
	for id: StringName in W.PROMPTS:
		if not clean(W.prompt(id, vars)):
			ok(false, "prompt %s" % id)
	settings.put("vr/dominant_hand", 0)
	settings.put("ctl/move_hand", 1)
	var left: Dictionary = camp.guide.words()
	ok(left.weapon == "X" and left.stance == "Y" and left.wrist == "right" and left.move == "right", "left-handed: X, Y, the watch on the right wrist")
	settings.put("vr/dominant_hand", 1)
	settings.put("ctl/move_hand", 0)

	# --- every task, from everywhere: what, where, how
	for n in [2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]:
		await night(n)
		camp.director.stop()
		machines.clear()
		var dumb := ""
		while not camp.tasks.complete():
			var t: Dictionary = camp.tasks.current()
			for inside: bool in [false, true]:
				player.in_dugout = inside
				player.global_position = camp.wake_place().origin if inside else Vector3(-200, 0, -10)
				var o: Dictionary = camp.objective()
				var g: Dictionary = camp.guide.step()
				if not clean(o.text) or g.is_empty() and not (inside and t.type == &"home"):
					dumb += " %s(%s)" % [t.id, "in" if inside else "out"]
				if not inside and (o.where == "" or o.pos == Vector3.INF) and t.type != &"eat":
					dumb += " %s(no way)" % t.id
			if t.type in [&"take", &"break"]:       # standing at it
				player.in_dugout = false
				player.global_position = camp.guide.next_thing(t.what).global_position + Vector3(1, 0, 0)
				if camp.guide.step().get("id") != t.what:
					dumb += " %s(at it)" % t.id
			camp.tasks.finish(t.id)
		player.in_dugout = false
		if "bunk" not in camp.objective().text and "sleep" not in camp.objective().text:
			dumb += " sleep"
		ok(dumb == "", "night %d: what, where and how at every step%s" % [n, dumb])

	# --- when: a step that is new is said at once, again when he is stuck, three times at most
	await night(4)
	camp.director.stop()
	machines.clear()
	camp.campaign.taught.clear()
	camp.campaign.taught[&"wrist"] = 1
	camp.tasks.finish(&"yard")
	player.in_dugout = false
	player.global_position = camp.guide.next_thing(&"power").global_position + Vector3(1, 0, 0)
	var first := await wait_minutes(0.1)
	ok(first.size() == 1 and "cabinet" in first[0], "night 4, default setting: how to break the cabinet is written")
	var rest := await wait_minutes(12.0)
	ok(rest.size() == 3 and rest[0] == first[0], "stuck: said again, three times and no more (%d)" % rest.size())
	camp.guide.reset()
	camp.campaign.taught[&"power"] = 2
	camp._prompted.clear()
	camp._prompted[&"dusk"] = true
	ok((await wait_minutes(0.5)).is_empty(), "known already: nothing at first")
	ok((await wait_minutes(1.5)).size() >= 1, "known already, but stuck: said")
	settings.put("aid/prompts", 0)
	camp.guide.reset()
	ok((await wait_minutes(5.0)).is_empty() and camp.objective().how == "" and camp.objective().where != "", "prompts off: silence, but the wrist still gives the way")
	settings.put("aid/prompts", 1)
	# reading time
	ok(W.seconds(W.prompt(&"power", vars)) >= 14.0, "long texts stay long enough")

	# --- progress and what was worth doing on the way
	await night(2)
	var seen: Array[Dictionary] = []
	events.objective_changed.connect(func(o: Dictionary) -> void: seen.append(o))
	camp.tasks.finish(&"mast")
	camp.tasks.add(&"take", 1.0, {what = &"strip"})
	ok(seen[-1].state == "1 of 3", "progress in figures")
	camp.tasks.add(&"take", 2.0, {what = &"strip"})
	ok(seen.any(func(o: Dictionary) -> bool: return o.id == &"strip" and o.done) and seen[-1].id == &"wire", "done is announced, then what is next")
	for i in 3:
		player.stow(arms.spawn_item(&"wire", Transform3D.IDENTITY))
	player.in_dugout = false
	ok(camp.objective().state == "3 of 3, in the coat" and "dugout" in camp.objective().where, "carrying enough: the way is home")
	camp.bank(&"wood", 2)
	ok(seen[-1].get("extra", false) and seen[-1].id == &"stakes" and camp.extra_list()[0].done, "the stakes were noticed")
	ok(camp.task_list().size() == 3 and camp.task_list()[0].done and not camp.task_list()[2].done, "the list tells done from not done")
	# places are remarked on once
	var said: Array[String] = []
	events.caption.connect(func(t: String, _w: StringName, _s: float) -> void: said.append(t))
	camp.campaign.flags.erase(&"been_stand")
	player.in_dugout = false
	player.global_position = game.world.site(&"stand").origin
	for i in 40:
		camp._notice(0.5, player.global_position)
	ok(said.filter(func(t: String) -> bool: return "moose stand" in t).size() == 1 and &"stand" in camp._led.places, "a place is remarked on once")
	# the end of a night
	camp.end_night({survived = false, reason = &"captured"})
	await process_frame
	ok(clean(W.lesson(&"captured", camp.guide.words())) and clean(W.lesson(&"cold")) and clean(W.lesson(&"dawn")) and clean(W.lesson(&"blow", camp.guide.words())), "a lost night says what to do differently")
	camp.Save.erase()
