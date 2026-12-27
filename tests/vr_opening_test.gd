extends SceneTree
## Exercise the opening with tracked inputs against the real snow, items and bow.
var hand := XRControllerTracker.new()
var failures := 0


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, label: String) -> void:
	print(("ok   " if condition else "FAIL ") + label)
	if not condition: failures += 1


func pose(at: Vector3, direction: Vector3) -> void:
	var xf := Transform3D(Basis.looking_at(direction), at)
	hand.set_pose("aim", xf, Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func press(action: StringName, seconds: float) -> void:
	var analog := action in [&"trigger", &"grip"]
	hand.set_input(action, 1.0 if analog else true)
	await create_timer(seconds).timeout
	hand.set_input(action, 0.0 if analog else false)
	await create_timer(.2).timeout


func run() -> void:
	var game := root.get_node("Game")
	game.args.merge({"bot": "1", "no-warm": "1"}, true)
	game.xr_active = true
	hand.name = "right_hand"
	var rest := Vector3(.16, -.33, -.38)
	pose(rest, Vector3(0, -1, -.6))
	XRServer.add_tracker(hand)
	root.add_child(load("res://core/main.tscn").instantiate())
	while game.state == game.State.BOOT: await process_frame
	Engine.time_scale = 6.0
	Engine.max_fps = 180
	var player: Node = game.player
	var camp: Node = game.camp
	await camp.start_night(1)
	var timeout := create_timer(45)
	while camp.director.act == camp.director.Act.DRIFT and timeout.time_left > 0:
		await process_frame
	await press("trigger", 7.0)
	check(player.digger.strokes > 0, "trigger digs without bending over")
	for i in 2:
		var food: Node3D
		for it in game.arms._live:
			if it.kind == &"puolukka" and not it.stowed:
				food = it
				break
		if not food: break
		var aim: Vector3 = player.rig.origin.to_local(food.global_position)
		pose(rest, aim - rest)
		await create_timer(.2).timeout
		hand.set_input("grip", 1.0)
		await create_timer(.2).timeout
		check(player.hands.find(&"puolukka") == 1, "grip picks berries from the hole")
		pose(Vector3(0, -.13, -.16), Vector3.FORWARD)
		await create_timer(1.6).timeout
		hand.set_input("grip", 0.0)
		await create_timer(.25).timeout
	check(camp.objective().id == &"home", "two handfuls advance the objective")
	pose(rest, Vector3.FORWARD)
	await press("ax_button", .10)
	check(player.hands.find(&"crossbow") == 1, "tap equips the bow")
	await press("ax_button", 5.0)
	check(game.arms.bow.ready_to_fire(), "hold spans and loads the bow")
	await press("trigger", .15)
	check(game.arms.shots == 1, "trigger fires exactly once")
	await press("ax_button", .10)
	check(player.hands.find(&"skillet") == 1, "tap switches to skillet")
	game.main._had_focus = true
	game.main._lost_focus()
	check(game.paused and game.ui.is_open(), "dashboard pauses the night")
	game.ui.close()
	await create_timer(.3).timeout
	check(not game.paused, "resume from dashboard")
	XRServer.remove_tracker(hand)
	camp.Save.erase()
	quit(1 if failures else 0)
