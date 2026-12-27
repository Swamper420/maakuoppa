extends Node3D
## The way of the berries in the real game, in pictures: dug out, in the hole from standing height and from close by, in the
## hand, bitten, and everything else that can lie on the snow.
## tools/run.sh --scene res://player/test/larder.tscn -- --out=/abs/prefix [--kind=puolukka] [--cloud=0.45] [--moon=0.8] [--only=hole]
var cam := Camera3D.new()
var _n := 0
var _held: Object = null


func _ready() -> void:
	# the game without a headset: main.gd insists on one
	Game.main = self
	for m: String in ["world", "atmosphere", "arms", "machines", "camp", "player"]:
		var n: Node = (load("res://%s/%s.tscn" % [m, m]) as PackedScene).instantiate(); n.name = m.capitalize(); Game.set(m, n); add_child(n)
	await get_tree().process_frame
	await Game.world.build()
	Game.camp.queue_free(); Game.camp = null          # no night is running
	Game.set_state(Game.State.MENU); await get_tree().process_frame
	Events.fade.emit(0.0, 0.1); Game.set_state(Game.State.PLAYING)
	Game.atmosphere.set_weather({temperature = -14.0, snowfall = 0.0, wind = 0.1, fog = 0.12, cloud = float(Game.arg("cloud", "0.35")), moon = float(Game.arg("moon", "0.75"))})
	var p: Node = Game.player; var start: Vector3 = Game.world.site(&"start").origin; var kind := StringName(Game.arg("kind", "puolukka"))
	var best := {}; var far := INF
	for f: Dictionary in Game.world.forage_near(start, 80.0):
		if f.kind == kind and f.pos.distance_to(start) < far and (not Game.has_arg("open") or f.pos.distance_to(start) > 3.0 and Game.world.canopy(f.pos + Vector3.UP) < 0.05): best = f; far = f.pos.distance_to(start)
	var at: Vector3 = best.pos; var top: float = Game.world.ground_height(at.x, at.z)
	print("%s at %s, %.1f m from the start, %.2f m of snow, amount %d" % [kind, at, far, Game.world.snow_depth(at.x, at.z), best.amount])
	var back := Vector3(0, 0, 0.62)
	p.place(Transform3D(Basis.IDENTITY, Vector3(at.x, top, at.z) + back), Defs.Stance.CROUCH); p.bot_input({look = Vector2(0, -0.8)})
	await _wait(1.0)
	# claws near it, not exactly on it, as a man would
	var aim := Vector3(at.x + 0.07, top, at.z + 0.09); var strokes := 0
	while Game.world.forage_near(at, 0.05).size() > 0 and strokes < 40:
		for k in 5: p.digger.land.dig(aim + Vector3(randf() - 0.5, 0, randf() - 0.5) * 0.16, 0.12, 0.03)
		p.digger.stroke(strokes % 2, aim, Vector3.BACK, 0.35); strokes += 1
		await get_tree().process_frame
	print("strokes ", strokes, " hole ", Game.atmosphere.hole_depth(at))
	await _wait(1.5)
	var found: Array[Item] = []
	for it: Item in Game.arms._live:
		if it.kind == kind: found.append(it); print("  lies at %s, %.3f over the snow there, settled %s" % [it.global_position, it.global_position.y - it.snow_height(it.global_position), it.settled])
	add_child(cam); cam.fov = 60.0; cam.near = 0.03; cam.make_current(); p.view.visible = false
	var mid := found[0].global_position if found else at
	for q: Vector3 in [Vector3(0, 1.45, 0.45), Vector3(0.05, 0.62, 0.22), Vector3(0.03, 0.24, 0.13)]:
		cam.look_at_from_position(mid + q, mid, Vector3.UP); await _shot("hole")
	if Game.arg("only") == "hole": get_tree().quit(); return
	# everything else, on untouched snow
	var i := 0; var row := Vector3(at.x - 1.0, 0, at.z + 1.6)
	for k: StringName in Defs.ITEMS:
		if k in [&"crossbow", &"bolt"]: continue
		var s := row + Vector3((i % 6) * 0.36, 0, (i / 6) * 0.42); s.y = Game.world.ground_height(s.x, s.z) + 0.25; i += 1
		Game.arms.spawn_item(k, Transform3D(Basis(Vector3.UP, 0.5), s))
	await _wait(1.5)
	var c := row + Vector3(0.9, 0, 0.42); c.y = Game.world.ground_height(c.x, c.z)
	cam.look_at_from_position(c + Vector3(0, 1.35, 1.0), c, Vector3.UP); await _shot("snow")
	for x: float in [-0.55, 0.55]: cam.look_at_from_position(c + Vector3(x, 0.62, 0.62), c + Vector3(x, 0, 0), Vector3.UP); await _shot("snow")
	# in the hand, as he sees it, and at the mouth
	p.view.visible = true; p.rig.cam.make_current(); p.place(Transform3D(Basis.IDENTITY, Vector3(at.x, top, at.z) + back * 3.0)); p.bot_input({look = Vector2(0, -0.5)})
	for it in found: Game.arms.remove_item(it)
	p.give(Game.arms.spawn_item(kind, p.chest()), 0); await _wait(0.8)
	# the left hand held out in front of the chest, the way a controller is held, then brought to the mouth
	p.set_process(false); cam.make_current(); cam.fov = 70.0; var head: Transform3D = p.head(); var h = p.hands.h[0]; var turn := Basis(Vector3.BACK, PI / 2.0)
	for t: Array in [[Vector3(-0.10, -0.24, -0.34), 0.5], [Vector3(-0.06, -0.20, -0.30), 0.9], [Vector3(-0.03, -0.15, -0.22), 1.2]]:
		h.palm = head * Transform3D(Basis(Vector3.RIGHT, t[1]) * turn, t[0]); _held = h; p.hands._hold(h, 0.02)
		for k in 20: p.view._update_pose(0.05)
		cam.global_transform = head * Transform3D(Basis(Vector3.RIGHT, -0.55), Vector3.ZERO); await _shot("hand")
		var on: Vector3 = h.obj.global_position; cam.look_at_from_position(on + head.basis * Vector3(0.38, 0.1, -0.12), on, Vector3.UP); await _shot("side")
	var lips: Vector3 = h.obj.global_position
	for k in 3:
		if k == 1: await _wait(0.7)
		h.bite_t = 0.0; p.hands.chew(0, 0.0)
		cam.fov = 40.0; cam.look_at_from_position(lips + head.basis * Vector3(0.22, 0.12, -0.18), lips, Vector3.UP)
		await _shot("eat")
	# his own breath, as he sees it
	_held = null; p.view.visible = true; p.set_process(true); p.rig.cam.make_current(); p.bot_input({look = Vector2(0, 0.45)})
	for k in 3: await _wait(1.3); await _shot("breath")
	get_tree().quit()


func _wait(s: float) -> void: await get_tree().create_timer(s).timeout


func _shot(what: String) -> void:
	for k in 3 if what == "eat" else 4:
		if _held: Game.player.hands._hold(_held, 0.016)          # the player himself is stopped: hold it for him
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(Game.arg("out", "/tmp/larder") + "_%d_%s.png" % [_n, what]); _n += 1
