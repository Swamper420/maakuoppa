extends SceneTree
## Integrated campaign smoke test. Uses the bot rig, teleports between sites and
## advances long waits. The world, snow, inventory, creatures and saves are live.

var game: Node
var player: Node
var camp: Node
var arms: Node
var home: Transform3D
var rays: RefCounted
var report := {}
var fails := 0


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, label: String) -> bool:
	print(("ok   " if value else "FAIL ") + label)
	if not value:
		fails += 1
	return value


func wait_for(predicate: Callable, seconds := 5.0) -> bool:
	while seconds > 0.0:
		if predicate.call():
			return true
		await process_frame
		seconds -= root.get_process_delta_time()
	return predicate.call()


func secs(s: float) -> void:
	await create_timer(s).timeout


func run() -> void:
	seed(500)
	game = root.get_node("Game")
	game.args.merge({"bot": "1", "skip": "audio,ui", "no-warm": "1"}, true)
	root.add_child(load("res://core/main.tscn").instantiate())
	while game.state == game.State.BOOT:
		await process_frame
	Engine.time_scale = 12.0
	Engine.max_fps = 180
	Engine.max_physics_steps_per_frame = 24
	camp = game.camp
	arms = game.arms
	player = game.player
	home = game.world.site(&"dugout")
	rays = load("res://player/vr_actions.gd").new()
	rays.setup(player, [])
	root.get_node("Events").night_over.connect(func(_n: int, r: Dictionary) -> void: report = r)
	await camp.start_night(1)
	await first()
	if not fails:
		await later()
	camp.Save.erase()
	quit(1 if fails else 0)


## Run the same occlusion and aiming checks as an empty controller.
func point(at: Node3D, palm: Vector3) -> Node3D:
	var hand = player.hands.h[0]
	var before: Transform3D = hand.palm
	hand.palm = Transform3D(Basis.looking_at(palm.direction_to(at.global_position)), palm)
	var hit: Node3D = rays._target(0)
	hand.palm = before
	if at.has_method("grip_for"):
		check(hit != null and hit.get("kind") == at.kind, "controller ray reaches " + at.kind)
	else:
		check(hit == at, "controller ray reaches " + at.label)
	return hit


func first() -> void:
	var director: Node = camp.director
	check(player.buried() > 0.9 and player.twig(), "hidden under the drone")
	check(await wait_for(func(): return director.act == director.Act.FORAGE, 40), "drone leaves")
	player.bot_input({dig = true, look = Vector2(player.yaw, -1.48)})
	await secs(10)
	player.bot_input({dig = false})
	var count := 0
	for berry in arms._live:
		if berry.kind == &"puolukka" and count < 2 and not berry.stowed:
			var found := point(berry, berry.global_position + Vector3(0, 1.6, 0.1))
			if not found: return
			player.stow(found)
			count += 1
	if not check(count == 2, "berries unearthed at spawn"):
		return
	for i in 2:
		player.bot_input({eat = true})
		await secs(0.25)
		player.bot_input({eat = false})
		await secs(4.0)
	check(camp.objective().id == &"home", "two handfuls eaten")
	check(await wait_for(func(): return director.walker != null, 20), "hunter arrives")
	var hut: Node = camp.dugout
	player.place(Transform3D(home.basis, home * Vector3(0, 0, 4.65)))
	player.bot_input({stance = 0, look = Vector2(player.yaw, 0)})
	point(hut.hatch_out, home * Vector3(0.2, 1, 4.4))
	hut.hatch_out.trigger_pressed(0)
	await secs(2)
	player.bot_input({move = Vector2(0, 1)})
	check(await wait_for(func(): return hut.to_local(player.feet_position()).z < 1.0, 6), "walk down the ramp")
	player.bot_input({move = Vector2.ZERO})
	point(hut.hatch_in, home * Vector3(-0.2, -0.55, 1.0))
	hut.hatch_in.trigger_pressed(0)
	await secs(3)
	check(camp.sealed() > 0.95 and player.in_dugout, "inside and sealed")
	if not check(await wait_for(func(): return director.act == director.Act.STAND, 150), "hunter steps down from roof"):
		return
	await secs(4)
	point(camp.bench.work, home * Vector3(0.2, -0.6, 0.3))
	point(hut.bunk, home * Vector3(-0.2, -0.6, 0.4))
	point(hut.shutter_handle, home * Vector3(0.15, -0.4, -0.8))
	hut.shutter_handle.trigger_pressed(0)
	await secs(2.4)
	var hunter: Node = director.walker
	var muzzle: Vector3 = home * Vector3(0, 0.065, -1.30)
	var dir: Vector3 = muzzle.direction_to(hunter.bodies[0].global_position)
	var bolt: Node = arms.quiver_take(1)
	bolt.launch(1, Transform3D(Basis.looking_at(dir), muzzle), dir * 46.0)
	await secs(2)
	if not check(hunter.downed and camp.objective().id == &"wreck", "live bolt through the slit severs the knee cable"):
		return
	point(hut.hatch_in, home * Vector3(-0.2, -0.55, 1.0))
	hut.hatch_in.trigger_pressed(0)
	await secs(2.0)
	player.bot_input({move = Vector2(0, -1)})
	check(await wait_for(func(): return hut.to_local(player.feet_position()).z > 4.5, 6), "walk up the ramp")
	player.bot_input({move = Vector2.ZERO})
	player.place(Transform3D(home.basis, home * Vector3(0, 0, -6)))
	await secs(0.5)
	for i in 3:
		hunter.on_hit({by = &"skillet", zone = &"head", energy = 7.0, pos = hunter.rig.hea.origin})
		await secs(0.4)
	check(not hunter.alive and camp.objective().id == &"wire", "three short skillet strikes finish it")
	for part in [hunter.handles[0], hunter.handles[1]]:
		point(part, part.global_position + Vector3(0.5, 1.1, 0.3))
	hunter.handles[0].trigger_pressed(0)
	await secs(2.5)
	await go_home()
	check(camp.stash().get(&"wire", 0) == 1, "one spool banked")
	await sleep_at_bunk(1)


func go_home() -> void:
	player.place(camp.wake_place())
	camp.dugout.set_hatch(false)
	camp.dugout.set_shutter(false)
	await secs(0.6)


func sleep_at_bunk(n: int) -> void:
	report = {}
	camp.dugout.bunk.trigger_pressed(0)
	check(report.get("task_done", false) and report.get("survived", false), "night %d tasks complete" % n)
	check(await wait_for(func(): return game.playing() and camp.night() == n + 1, 8), "next dusk")


func later() -> void:
	for n in range(2, 8):
		var site: StringName = camp.objective().site
		if site != &"" and site != &"dugout":
			player.place(game.world.site(site))
			await secs(0.5)
		match n:
			2, 3:
				for thing in camp.things._all:
					point(thing.handle, thing.handle.global_position + thing.global_basis.z * 1.1 + Vector3.UP * 0.4)
					thing.handle.trigger_pressed(0)
				if n == 3:
					for item in arms._live:
						if item.kind == &"wool":
							player.stow(item)
							break
			4, 7:
				for handle in camp.things._site_handles.values():
					point(handle, handle.global_position + Vector3(0, 0.4, 1.2))
					for i in 3:
						handle.trigger_pressed(0)
			5:
				camp._clock = 28.1
				await secs(0.5)
			6:
				camp._clock = 22.3
				await secs(0.6)
				check(game.machines.count(&"hunter") >= 5, "sweep line deployed")
				camp._clock = 26.9
				await secs(0.6)
		await go_home()
		if n == 2:
			check(camp.stash().get(&"wire", 0) == 4, "all three spools and no duplicated salvage")
			check(camp.buy(&"sling") and not camp.buy(&"sling"), "upgrade can only be purchased once")
			check(camp.craft_bolts(&"mug") and not camp.craft_bolts(&"mug"), "refill quiver once")
		await sleep_at_bunk(n)
		if fails:
			return
	check(camp.has_save() and camp.tally().nights == 7, "saved at the start of endless winter")
	camp.continue_campaign()
	check(await wait_for(func(): return game.playing() and camp.night() == 8), "load saved campaign")
	check(arms.has_upgrade(&"sling") and camp.stash().get(&"wire", 0) == 2, "purchases survive restart")
