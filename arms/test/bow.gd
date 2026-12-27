extends "res://arms/test/base.gd"
## The state machine, by hand and with assisted loading, wear, the split ski, saving, upgrades, bites, quiver.
var seen := {}
func _count(n: String) -> void: seen[n] = seen.get(n, 0) + 1

func pull(bow: Node3D, to: float, seconds: float, hold := 0.0) -> void:
	# a left palm that moves back along the stock
	var s: Node3D = bow.string
	s.grabbed(0)
	var a: Transform3D = s.palm_pose(0); var n := int(seconds * 90)
	for i in n + int(hold * 90):
		var x := a; x.origin += bow.global_basis.z * to * smoothstep(0.0, 1.0, minf(float(i) / n, 1.0))
		bow.held(1, Transform3D(bow.grip_for(1).affine_inverse()), 1.0 / 90)
		s.held(0, x, 1.0 / 90)

func run() -> void:
	Events.bow_latched.connect(func(_p: Vector3) -> void: _count("latch")); Events.bow_dry_fire.connect(func(_p: Vector3) -> void: _count("dry"))
	Events.bow_snapped.connect(func(_p: Vector3) -> void: _count("snap")); Events.bolt_seated.connect(func(_p: Vector3) -> void: _count("seat"))
	Events.bolt_fired.connect(func(_d: Dictionary) -> void: _count("fire")); Events.bow_strain.connect(func(_a: float, _p: Vector3) -> void: _count("strain"))
	Game.xr_active = true
	Settings.put("access/easy_span", false)
	var bow: Node3D = arms.crossbow(); var P: Dictionary = bow.Phase
	check(bow.second_grip(0, bow.to_global(bow.nock_point())) == null, "nothing to take while nobody holds the stock")
	bow.grabbed(1); bow.held(1, Transform3D(bow.grip_for(1).affine_inverse()), 0.01)
	check(bow.string.break_distance >= 0.60, "string break_distance prevents slip-off dry-fires")
	check(not bow.is_two_handed(), "not two-handed with main grip alone")
	check(bow.second_grip(0, bow.to_global(bow.nock_point())) == bow.string, "string is offered at the string")
	check(bow.second_grip(0, bow.to_global(Vector3(0, -0.03, -0.25))) == bow.fore, "fore-end is offered under the stock")
	check(bow.second_grip(0, bow.to_global(Vector3(0, -0.14, -0.25))) == bow.fore, "wider fore-end second-grip radius accepts nearby grab")
	bow.fore.grabbed(0)
	check(bow.is_two_handed(), "is_two_handed true while holding fore-end")
	bow.fore.let_go(0, Vector3.ZERO, Vector3.ZERO)
	check(not bow.is_two_handed(), "is_two_handed false after releasing fore-end")
	# half a pull, then let go
	pull(bow, 0.25, 0.8)
	check(bow.phase == P.DRAWING and absf(bow.travel - 0.25) < 0.02, "string follows the hand (%.3f)" % bow.travel)
	check(seen.get("strain", 0) > 5 and seen.get("strain", 0) < 16, "strain about 15 times a second (%d in 0.8 s)" % seen.get("strain", 0))
	bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO)
	check(bow.phase == P.REST and seen.get("dry", 0) == 1 and bow.wear > 0.0, "let go early: dry fire, wear %.3f" % bow.wear)
	# full draw
	pull(bow, 0.41, 1.0)
	check(bow.phase == P.LATCHED and seen.get("latch", 0) == 1, "latches at full draw")
	await get_tree().process_frame
	check(bow.string.hand < 0 and bow.phase == P.LATCHED, "clean full draw auto-detaches string grip")
	bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO)
	check(bow.phase == P.LATCHED and is_equal_approx(bow.travel, 0.40), "stays spanned")
	check(bow.second_grip(0, bow.to_global(bow.nock_point())) != bow.string, "a spanned string is left alone")
	# try_seat_bolt along the full rail corridor
	var b_rail: Item = arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true})
	b_rail.global_transform = bow.global_transform * Transform3D(Basis(Vector3.UP, 0.35), Vector3(0.05, 0.088 + 0.04, -0.50))
	check(bow.try_seat_bolt(b_rail) and bow.loaded == b_rail and b_rail.seated and seen.get("seat", 0) == 1, "try_seat_bolt seats near muzzle end of rail with slight angle")
	arms.remove_item(bow.unload())
	seen.erase("seat")
	var b_far: Item = arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true})
	b_far.global_transform = bow.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.18, 0.088, -0.30))
	check(not bow.try_seat_bolt(b_far) and bow.loaded == null, "try_seat_bolt rejects bolt outside corridor")
	arms.remove_item(b_far)
	# a bolt in the left hand near the groove
	var b: Node3D = arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true}); b.grabbed(0)
	var seat: Transform3D = bow.global_transform * bow.seat_pose()
	var palm: Transform3D = seat * b.grip_for(0).affine_inverse()
	palm.origin += Vector3(0, 0.30, 0); b.held(0, palm, 0.01)
	check(bow.loaded == null and b.global_position.distance_to(seat.origin) > 0.29, "far from the groove it stays in the hand")
	palm.origin -= Vector3(0, 0.27, 0); b.held(0, palm, 0.01)
	await get_tree().process_frame
	check(bow.loaded == b and b.hand < 0 and seen.get("seat", 0) == 1, "near the groove it seats and leaves the hand")
	# the break point
	bow.trigger(1, 0.0); bow.trigger(1, 0.55)
	check(bow.ready_to_fire(), "not at 0.55 of the trigger")
	bow.trigger(1, 0.65)
	check(b.flying and seen.get("fire", 0) == 1 and bow.phase == P.REST, "at 0.65 it goes")
	near(b.vel.length(), bow.muzzle_speed(), 0.3, "muzzle speed")
	bow.trigger(1, 0.0); bow.trigger(1, 1.0)
	check(seen.get("fire", 0) == 1, "no second bolt from an empty bow")
	# latched and empty
	pull(bow, 0.41, 0.8, 0.2); bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO)
	var w: float = bow.wear; bow.trigger(1, 0.0); bow.trigger(1, 1.0)
	check(seen.get("dry", 0) == 2 and bow.wear > w, "empty release is a dry fire")
	# overdraw
	bow.trigger(1, 0.0); Settings.put("game/overdraw", false)
	pull(bow, 0.46, 0.8, 8.0)
	check(bow.phase == P.LATCHED, "game/overdraw off: eight seconds past full draw do nothing")
	bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO); bow.repair(); bow.phase = P.REST; bow.travel = 0.0
	Settings.put("game/overdraw", true)
	pull(bow, 0.46, 0.8, 8.0)
	check(bow.phase == P.BROKEN and seen.get("snap", 0) == 1, "on: the ski splits")
	bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO)
	check(bow.second_grip(0, bow.to_global(bow.nock_point())) != bow.string, "a broken bow cannot be spanned")
	check(arms.needs_repair() and arms.repair_cost() == {&"wood": 1, &"wire": 1}, "repair asks for wood and wire")
	var snaps := 0
	check(arms.repair() and bow.phase == P.REST and bow.wear == 0.0, "repaired")
	# preventive workbench repair when worn (not broken)
	bow.wear = 0.10
	check(not arms.needs_repair(), "needs_repair false below 0.15 wear")
	bow.wear = 0.20
	check(arms.needs_repair(), "needs_repair true when worn >= 0.15")
	check(arms.repair() and bow.wear == 0.0 and not arms.needs_repair(), "preventive repair clears wear")
	# brief overshoot is forgiven
	for n in 30:
		pull(bow, 0.44, 0.7, 0.25)
		if bow.phase == P.BROKEN: snaps += 1; bow.repair()
		bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO); bow.phase = P.REST; bow.travel = 0.0
	check(snaps <= 1, "a quarter second past full draw is safe (%d of 30)" % snaps)
	# light bowstring
	Settings.put("access/easy_span", true)
	pull(bow, 0.205, 0.6)
	check(bow.phase == P.LATCHED, "light bowstring: half the way spans it")
	bow.string.let_go(0, Vector3.ZERO, Vector3.ZERO)
	Settings.put("access/easy_span", false)
	bow.load_state({})

	# Releasing the assist mid-draw should neither shoot nor cost a bolt.
	bow.desk_work(0.45)
	bow.desk_work_cancel()
	check(bow.phase == P.REST and bow.travel == 0.0 and arms.bolt_count() == 6, "safe assisted cancellation")

	# ---- bot
	Game.xr_active = false; seen.clear()
	check(arms.bolts()[&"mug"] == 6, "six bolts at the start")
	var total: float = bow.desk_work_time()
	check(total > 3.5 and total < 4.6, "span and load take %.2f s" % total)
	for i in int(total * 60) + 1:
		var u := minf(i / (total * 60), 1.0)
		bow.desk_work(u); bow.desk_pose(&"work", u); bow.held(1, Transform3D(bow.grip_for(1).affine_inverse()), 1.0 / 60)
	bow.desk_work_done()
	check(bow.ready_to_fire() and arms.bolts()[&"mug"] == 5, "spanned and loaded, one bolt less")
	check(bow.desk_work_time() == 0.0, "nothing left to do")
	bow.trigger(1, 0.0); bow.trigger(1, 1.0); bow.trigger_pressed(1)
	check(seen.get("fire", 0) == 1 and seen.get("dry", 0) == 0, "one shot per press")
	bow.trigger_released(1); bow.trigger(1, 0.0)
	bow.desk_work(0.35); bow.desk_work(0.4); bow.desk_work_cancel()
	check(bow.phase == P.REST and seen.get("dry", 0) == 1, "interrupting the bot lets go of the string")
	for a: StringName in [&"idle", &"aim", &"work"]:
		var d: Dictionary = bow.desk_pose(a, 0.0)
		check(d.main is Transform3D and d.off is Transform3D and d.main.is_finite() and d.off.is_finite(), "pose for " + a)

	# ---- upgrades
	near(bow.muzzle_speed(), 46.0 * (1.0 - 0.07 * bow.wear), 0.01, "first bow")
	bow.load_state({})
	check(not arms.install(&"heavy_string"), "heavy string needs the second leaf")
	var t0: float = bow.span_time()
	var l0: float = bow.load_time()
	check(arms.install(&"sling") and bow.load_time() < l0 and bow.span_time() < t0, "sling speeds up loading and spanning")
	for u: Dictionary in arms.upgrades():
		if u.id == &"sling":
			check(not arms.install(u.id), "sling cannot install twice")
			continue
		check(arms.install(u.id) and arms.has_upgrade(u.id) and not arms.install(u.id), "install " + u.id)
	near(bow.muzzle_speed(), 62.0, 0.01, "everything fitted")
	check(bow.span_time() < t0 * 0.65, "spanner: %.2f s instead of %.2f" % [bow.span_time(), t0])
	check(bow.loudness() < 0.85 and arms.quiver_size() == 10 and bow.ready_time() < 0.5, "quieter, ten bolts, faster to hand")
	var cost := {}
	for u: Dictionary in arms.upgrades():
		for k: Variant in u.cost: cost[k] = cost.get(k, 0) + u.cost[k]
	print("     all upgrades cost ", cost)
	# ---- quiver
	check(arms.add_bolts(&"shock", 2) == 2 and arms.add_bolts(&"mug", 20) == 3, "quiver holds ten")
	check(arms.cycle_head() == &"shock", "next head")
	var q: Item = arms.quiver_take(0)
	check(q.head == &"shock" and arms.bolts()[&"shock"] == 1, "takes the chosen head")
	check(arms.quiver_put(q) and arms.bolts()[&"shock"] == 2, "and puts it back")
	check(arms.craft_bolts(&"mug").n == 3 and arms.craft_bolts(&"carbon").known, "recipes")
	# ---- save
	bow.wear = 0.3; bow.phase = P.LATCHED; bow.sight_charge = 0.5; bow.seat(arms.quiver_take(0))
	var s: Dictionary = JSON.parse_string(JSON.stringify(arms.save_state()))
	arms.reset()
	check(arms.bolts()[&"mug"] == 6 and not arms.has_upgrade(&"sight") and bow.wear == 0.0 and bow.loaded == null, "reset")
	bow.stow(&"back")
	arms.load_state(s)
	check(bow.loaded and not bow.loaded.visible, "saved bolt stays hidden in the sling")
	bow.grabbed(1)
	check(bow.loaded and bow.loaded.visible, "drawing restores the loaded bolt")
	check(arms.bolts()[&"shock"] == 1 and arms.bolts()[&"mug"] == 8 and arms.has_upgrade(&"sight") and arms.head() == &"shock", "bolts and upgrades come back")
	check(is_equal_approx(bow.wear, 0.3) and bow.ready_to_fire() and bow.loaded.head == &"shock" and is_equal_approx(bow.sight_charge, 0.5), "so does the bow")
	# ---- food
	var r: Item = arms.spawn_item(&"ration", Transform3D.IDENTITY); var n := 0
	while not arms.bite(r) and n < 20: n += 1
	check(n == 4 and not r.visible, "a ration is five mouthfuls")
