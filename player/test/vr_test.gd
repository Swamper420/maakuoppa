extends "res://player/test/base.gd"
## Exercise the same OpenXR poses and actions as the headset, using Godot trackers.
var ctl: Array[XRControllerTracker] = []


func run() -> void:
	game.xr_active = true
	for i in 2:
		var c := XRControllerTracker.new()
		c.name = "left_hand" if i == 0 else "right_hand"
		c.set_pose("aim", Transform3D(Basis.IDENTITY, Vector3(-0.2 if i == 0 else 0.2, 1.2, -0.33)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
		XRServer.add_tracker(c)
		ctl.append(c)
	await scene()
	Engine.max_fps = 144
	await secs(0.25)
	ok(player.camera() is XRCamera3D, "Uses a tracked camera")
	var rig = player.rig
	rig.cam.position = Vector3(0.7, 1.65, 0.3)
	player.place(land.site(&"start"))
	await secs(0.08)
	near(player.eye, 1.64, 1.66, "uses tracked floor height")
	var here: Vector3 = player.head_position()
	ctl[1].set_input("primary", Vector2.RIGHT)
	await secs(0.12)
	near(player.yaw, -0.53, -0.52, "one snap per deflection")
	near(here.distance_to(player.head_position()), 0.0, 0.01, "turn pivots at eyes")
	ctl[1].set_input("primary", Vector2.ZERO)
	rig.cam.position.x += 0.25
	await secs(0.08)
	near(here.distance_to(player.head_position()), 0.24, 0.26, "room-scale displacement counted once")
	rig.cam.position = Vector3(0, 1.65, 0)
	player.place(land.site(&"start"))
	await secs(0.05)
	ctl[0].set_input("primary", Vector2(0, 1))
	await secs(0.3)
	ok(player.global_position.z < -0.16, "left stick walks forward")
	ctl[0].set_input("primary", Vector2.ZERO)
	player.place(land.site(&"start"))
	player.give(arms.bow)
	player.give(arms.pan)
	await secs(0.05)
	await tap(1, "ax_button")
	ok(player.held(1) == arms.bow, "quick draw bow")
	await tap(1, "ax_button", 1.0)
	ok(arms.bow.worked == 1 and player.held(1) == arms.bow, "hold to load once")
	game.paused = true
	ctl[1].set_input("trigger", 1.0)
	game.paused = false
	await secs(0.05)
	ok(arms.bow.pulls == 0, "menu press cannot fire")
	ctl[1].set_input("trigger", 0.0)
	await secs(0.05)
	await tap(1, "trigger")
	ok(arms.bow.pulls == 1, "release and press trigger fires once")
	await tap(1, "ax_button")
	ok(player.held(1) == arms.pan, "quick draw skillet")
	await tap(1, "ax_button")
	ok(player.held(1) == null, "quick stow")
	var handle := Handle.new()
	player.add_child(handle)
	handle.position = Vector3(0.2, 1.2, -1.6)
	var count := [0]
	handle.pressed.connect(func(_i: int) -> void: count[0] += 1)
	await tap(1, "trigger")
	ok(count[0] == 1, "one remote use per trigger")
	handle.queue_free()
	var item = load("res://arms/loose.gd").new()
	arms.add_child(item)
	item.build(&"puolukka")
	item.fresh({})
	item.rest(Transform3D(Basis.IDENTITY, Vector3(0.2, 1.47, -1.5)))
	# Release out in front drops cleanly in the world instead of auto-stowing
	ctl[1].set_input("grip", 1.0)
	await secs(0.06)
	ok(player.held(1) == item, "point and grip picks up berry")
	ctl[1].set_input("grip", 0.0)
	await secs(0.06)
	ok(player.held(1) == null and player.carry.front("food") == null, "gentle release in front drops in world")
	# Move to coat pocket zone and settle velocity before releasing to auto-stow
	item.rest(Transform3D(Basis.IDENTITY, Vector3(0.2, 1.47, -1.5)))
	ctl[1].set_input("grip", 1.0)
	await secs(0.06)
	pose(1, Vector3(0.08, 1.30, -0.16))
	await secs(0.18)
	ctl[1].set_input("grip", 0.0)
	await secs(0.06)
	ok(player.carry.front("food") == item, "release in coat pocket zone stows")
	pose(1, Vector3(0.2, 1.2, -0.33))
	await secs(0.05)
	await tap(0, "ax_button")
	ok(player.held(0) == item, "off-hand food shortcut")
	await tap(0, "ax_button")
	# Button stance: short-press toggles Stand <-> Crouch; hold drops Prone; short-press rises from Prone
	await tap(1, "by_button")
	ok(player.stance == 1, "short-press stance crouch")
	await tap(1, "by_button")
	ok(player.stance == 0, "short-press stance stand from crouch")
	await tap(1, "by_button")
	ok(player.stance == 1, "short-press back to crouch")
	await tap(1, "by_button", 0.45)
	ok(player.stance == 2, "hold stance drops prone")
	ctl[0].set_input("trigger", 1.0)
	await tap(1, "trigger", 1.2)
	ok(player.buried() > 0.10, "cover by holding both triggers")
	ctl[0].set_input("trigger", 0.0)
	await tap(1, "by_button")
	ok(player.stance == 0, "short-press rises from prone to stand")
	# Headroom blocks stand from prone -> rises to crouch and syncs _stance (no dead button press)
	var low_roof := StaticBody3D.new()
	low_roof.collision_layer = 1 # Defs.L_WORLD
	var low_col := CollisionShape3D.new()
	var low_box := BoxShape3D.new()
	low_box.size = Vector3(2.0, 0.2, 2.0)
	low_col.shape = low_box
	low_roof.add_child(low_col)
	land.add_child(low_roof)
	low_roof.global_position = player.global_position + Vector3(0.0, 1.35, 0.0)
	await physics_frame
	await tap(1, "by_button", 0.45)
	ok(player.stance == 2, "prone under low roof")
	await tap(1, "by_button")
	ok(player.stance == 1 and rig._stance == 1, "prone short-press under low roof rises to crouch and syncs _stance")
	low_roof.queue_free()
	await physics_frame
	await tap(1, "by_button")
	ok(player.stance == 0, "no dead button press after leaving low roof")
	# Physical stance hysteresis around 1.17 m (+-0.06 m)
	rig.cam.position.y = 1.14
	await secs(0.06)
	ok(player.stance == 0, "physical hysteresis holds stand at 1.14 m")
	rig.cam.position.y = 1.08
	await secs(0.06)
	ok(player.stance == 1, "physical crouch below 1.11 m")
	rig.cam.position.y = 1.20
	await secs(0.06)
	ok(player.stance == 1, "physical hysteresis holds crouch at 1.20 m")
	rig.cam.position.y = 1.26
	await secs(0.06)
	ok(player.stance == 0, "physical stand above 1.23 m")
	rig.cam.position.y = 1.65
	await secs(0.05)
	# Sprint latch cleared when crouching and blocked while crouched
	ctl[0].set_input("primary", Vector2(0, 1))
	ctl[0].set_input("primary_click", true)
	await secs(0.06)
	ctl[0].set_input("primary_click", false)
	ok(player.run, "sprint latches while standing")
	await tap(1, "by_button")
	ok(player.stance == 1 and not player.run, "crouching clears sprint latch")
	ctl[0].set_input("primary_click", true)
	await secs(0.06)
	ctl[0].set_input("primary_click", false)
	ok(not player.run, "cannot latch sprint while crouched")
	ctl[0].set_input("primary", Vector2.ZERO)
	await tap(1, "by_button")
	# Aiming only when crossbow is two-handed, not when holding a berry in the other hand
	await tap(0, "ax_button")
	await tap(1, "ax_button")
	await secs(0.05)
	ok(player.held(1) == arms.bow and player.held(0) == item and not player.aiming, "holding berry with bow is not aiming")
	player.hands.stow(0)
	arms.bow.two_handed = true
	await secs(0.05)
	ok(player.aiming, "two-handed bow sets aiming")
	arms.bow.two_handed = false
	# Releasing bolt with crossbow held calls try_seat_bolt instead of stowing
	var bolt = arms.spawn_item(&"bolt", Transform3D.IDENTITY)
	arms.bow.accept_bolt = true
	player.give(bolt, 0)
	ctl[0].set_input("grip", 1.0)
	await secs(0.05)
	ctl[0].set_input("grip", 0.0)
	await secs(0.06)
	ok(arms.bow.seated_bolt == bolt and player.held(0) == null, "releasing bolt seats into crossbow")
	arms.bow.accept_bolt = false
	# One-tap pin breakout equips skillet immediately even while holding crossbow
	player.pinned(arms)
	await secs(0.05)
	await tap(1, "ax_button")
	ok(player.held(1) == arms.pan, "pinned one-tap equips skillet")
	player.unpinned()
	await tap(1, "ax_button")
	await tap(1, "by_button")
	# Mouth eating zone: inspecting distance does not chew; close to mouth does
	player.give(arms.spawn_item(&"twig", Transform3D.IDENTITY))
	player.place(land.site(&"start"), 2)
	pose(0, Vector3(-0.2, 1.65, -0.5))
	pose(1, Vector3(0, 1.65, -0.5))
	await secs(0.08)
	pose(0, Vector3(-0.04, 1.53, -0.28))
	await tap(0, "ax_button")
	await secs(0.45)
	ok(item.bites_left == 2, "inspecting berry at 28 cm does not chew")
	await tap(0, "ax_button")
	pose(0, Vector3(-0.04, 1.53, -0.18))
	await tap(0, "grip")
	ok(player.twig(), "grip near mouth inserts twig while prone")
	await tap(0, "ax_button")
	await secs(0.45)
	ok(item.bites_left == 1, "one bite saved on berry")
	await tap(0, "ax_button")
	ok(player.carry.front("food") == item and item.bites_left == 1, "stowing preserves remaining food")
	await tap(0, "ax_button")
	await secs(0.50)
	ok(player.held(0) == null and player.carry.front("food") == null and player.twig(), "eats while prone with twig in mouth")
	await tap(0, "grip")
	ok(not player.twig(), "grip near mouth removes twig")
	# The food reaches the mouth before the hand does, and letting go at the lips eats it instead of dropping it
	var more = load("res://arms/loose.gd").new()
	arms.add_child(more); more.build(&"puolukka"); more.fresh({})
	pose(0, Vector3(-0.04, 1.53, -0.45)); await secs(0.05)
	ctl[0].set_input("grip", 1.0); player.give(more, 0); await secs(0.06)
	var lips: Vector3 = player.head() * Vector3(0, -0.12, -0.10); var gap: float = more.global_position.distance_to(lips)
	ok(more.bites_left == 2 and gap > 0.2, "food at arm's length is not eaten")
	ctl[0].set_pose("aim", Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 1.55, -0.26)), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)
	await secs(0.10)
	ok(player.hands.h[0].palm.origin.distance_to(lips) > 0.135 and player.hands.at_mouth(0, lips), "the berries at the lips are enough")
	await secs(0.25)
	ok(more.bites_left == 1, "the first bite comes at once")
	var kcal: float = player.body.energy
	ctl[0].set_input("grip", 0.0); await secs(0.08)
	ok(player.held(0) == null and not is_instance_valid(more) and player.body.energy > kcal, "letting go at the lips eats the rest")
	# Shivering in VR while prone with empty hands outside holster zones does not grab holstered items or dig
	pose(0, Vector3(-0.22, 1.35, -0.38))
	pose(1, Vector3(0.22, 1.35, -0.38))
	var strokes_before: int = player.digger.strokes
	ctl[0].set_input("grip", 1.0)
	ctl[1].set_input("grip", 1.0)
	await secs(0.35)
	ok(player.shaking > 0.5 and player.held(0) == null and player.held(1) == null and player.digger.strokes == strokes_before, "shivering warms without grabbing holsters or digging")
	ctl[0].set_input("grip", 0.0)
	ctl[1].set_input("grip", 0.0)
	await secs(0.06)
	# Trigger-digging while button-prone with palm below snow uses gaze-assisted forward target
	pose(0, Vector3(-0.2, 1.65, -0.5))
	pose(1, Vector3(0.24, 1.2, -0.33), -0.9)
	await tap(1, "trigger", 3.2)
	ok(land.forage.is_empty(), "holding trigger while prone digs up berries")
	ctl[1].set_input("grip", 1.0)
	await secs(0.06)
	pose(1, Vector3(0.08, 1.30, -0.16))
	await secs(0.18)
	ctl[1].set_input("grip", 0.0)
	await secs(0.06)
	ok(player.carry.front("food") != null, "prone grip reaches food in hole and stows in coat")
	# VR mitten toggle: empty hand near opposite wrist + grip
	player.place(land.site(&"start"))
	pose(0, Vector3(-0.20, 1.30, -0.35))
	pose(1, Vector3(0.20, 1.30, -0.35))
	await secs(0.06)
	ok(player.body.mittens, "mittens start on")
	var w0: Vector3 = player.view.wrist_position(0) - rig.origin.global_position
	pose(1, w0 + Vector3(0.02, 0.0, 0.0))
	await secs(0.05)
	await tap(1, "grip")
	ok(not player.body.mittens, "wrist grip toggles mittens off")
	await tap(1, "grip")
	ok(player.body.mittens, "wrist grip toggles mittens back on")
	pose(1, Vector3(0.20, 1.30, -0.35))
	await secs(0.05)
	# Recenter while paused keeps eye height (does not drop to floor) & hands keep tracking while paused
	rig.cam.position = Vector3(0.0, 1.65, 0.0)
	rig.cam.basis = Basis(Vector3.RIGHT, 1.50)
	var eye_before: float = rig.cam.global_position.y
	game.paused = true
	await secs(0.04)
	rig._recenter()
	near(rig.cam.global_position.y, eye_before - 0.03, eye_before + 0.03, "recenter while paused keeps eye height")
	rig.cam.basis = Basis.IDENTITY
	var hand_before: Vector3 = player.view.hands[1].global_position
	var spent_before: float = player.body.spent
	pose(1, Vector3(0.35, 1.45, -0.45))
	await secs(0.08)
	ok(player.view.hands[1].global_position.distance_to(hand_before) > 0.10, "VR hands keep tracking while paused")
	near(player.body.spent, spent_before, spent_before + 0.0001, "body simulation stays paused")
	game.paused = false
	await secs(0.06)
	# Seated mode on a low chair (y = 0.75) does not freeze vertical head tracking
	var settings := root.get_node("Settings")
	settings.put("vr/posture", 1)
	settings.put("vr/dominant_hand", 0)
	rig.cam.position.y = 0.75
	player.place(land.site(&"start"))
	await secs(0.15)
	near(player.eye, 1.61, 1.63, "seated low-chair calibration")
	rig.cam.position.y = 0.55
	await secs(0.12)
	near(player.eye, 1.40, 1.44, "seated low-chair tracks vertical head movement")
	rig.cam.position.y = 1.05
	rig._recenter()
	await secs(0.15)
	near(player.eye, 1.61, 1.63, "seated recalibration at new chair height")
	ok(player.view.watch._wrist == 1, "left-handed watch flips to right wrist")
	await tap(0, "ax_button")
	ok(player.held(0) == arms.bow, "left-handed shortcut")
	# Action map loads cleanly with Pico 4 default_pose and grip_click bindings
	var amap := load("res://openxr_action_map.tres")
	ok(amap != null, "openxr_action_map.tres loads cleanly")
	for c in ctl: XRServer.remove_tracker(c)


func pose(i: int, p: Vector3, pitch := 0.0) -> void:
	ctl[i].set_pose("aim", Transform3D(Basis(Vector3.RIGHT, pitch), p), Vector3.ZERO, Vector3.ZERO, XRPose.XR_TRACKING_CONFIDENCE_HIGH)


func tap(i: int, key: String, seconds := 0.06) -> void:
	var analog := key in ["trigger", "grip"]
	ctl[i].set_input(key, 1.0 if analog else true)
	await secs(seconds)
	ctl[i].set_input(key, 0.0 if analog else false)
	await secs(0.06)
