extends "res://player/test/base.gd"
## The desktop controller on a stand-in land: pace, trunks, floors, stances, digging, taking, eating, saving.

var steps := 0
var dug := 0
var eaten := 0.0
var noise := 0.0


func run() -> void:
	Engine.time_scale = 4.0; Engine.max_fps = 240
	await scene()
	events.footstep.connect(func(_a, _b, _c, _d, _e) -> void: steps += 1)
	events.snow_dug.connect(func(_a, _b, _c, _d) -> void: dug += 1)
	events.ate.connect(func(_k, kcal) -> void: eaten += kcal)
	events.noise.connect(func(_p, r, _s) -> void: noise = maxf(noise, r))
	var p := player
	near(p.global_position.y, 0.2, 0.35, "standing sinks to about the knee in 0.6 m of snow")
	var from: Vector3 = p.global_position
	p.bot_input({move = Vector2(0, 1), look = Vector2.ZERO})
	await secs(4.0)
	var d: float = from.distance_to(p.global_position) / 4.0
	near(d, 1.0, 1.55, "walking pace in snow, m/s"); ok(p.global_position.z < from.z, "forward is -Z")
	near(steps, 5, 10, "footsteps in four seconds"); near(noise, 6.0, 11.0, "noise of walking, m")
	near(p.heat_signature(), 0.40, 0.66, "signature while the walk warms him")
	p.bot_input({run = true}); from = p.global_position
	await secs(3.0)
	near(from.distance_to(p.global_position) / 3.0, 2.3, 3.6, "running pace in snow"); near(noise, 15.0, 24.0, "noise of running, m")
	# a trunk
	p.place(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(1.6, 0.6, 0)))
	p.bot_input({run = false, look = Vector2(-PI / 2, 0)})
	await secs(3.0)
	near(Vector2(p.global_position.x - 3.0, p.global_position.z).length(), 0.35, 9.0, "distance kept from the trunk's middle")
	ok(p.global_position.x < 2.7 or absf(p.global_position.z) > 0.3, "does not walk through a trunk")
	# placed half inside one, he is pushed out and does not fly off
	p.place(Transform3D(Basis(Vector3.UP, -PI / 2), Vector3(2.85, 0.6, 0.1))); from = p.global_position; await secs(1.0)
	near(from.distance_to(p.global_position), 0.0, 1.9, "metres moved in a second after starting inside a trunk")
	# up onto a floor 0.3 above the snow
	p.place(Transform3D(Basis(Vector3.UP, PI / 2), Vector3(-2.6, 0.6, 0)))
	p.bot_input({look = Vector2(PI / 2, 0)})
	await secs(1.8)
	near(p.global_position.y, 0.85, 0.95, "stands on the wooden floor"); ok(p.surface == &"wood", "surface under him is wood")
	# the dugout: Camp's floor and roof carry him, not the lowered land
	p.in_dugout = true; p.place(Transform3D(Basis.IDENTITY, Vector3(10, -1.15, 10))); p.bot_input({move = Vector2.ZERO, dig = true, bury = false}); dug = 0
	await secs(2.5)
	near(p.global_position.y, -1.16, -1.14, "stands on the dugout floor"); near(p.eye, 1.3, 1.62, "eyes under the roof"); ok(dug == 0 and p.stance == 0, "no digging indoors")
	p.set_stance(2); ok(not p.digger.bury(), "no burying indoors"); p.set_stance(0); p.in_dugout = false; p.bot_input({dig = false})
	p.place(Transform3D(Basis.IDENTITY, Vector3(10, 0.6, 9))); await secs(1.0)
	near(p.global_position.y, 0.57, 0.61, "stands on the roof, not in it"); near(p.land.hole(p.global_position), 0, 0, "no holes over the opening")
	p.stance = 0; p.bot_input({stance = 0})
	# stances
	p.place(land.site(&"start")); p.bot_input({move = Vector2.ZERO, look = Vector2.ZERO, stance = 2})
	await secs(1.2)
	near(p.eye, 0.15, 0.6, "eyes when prone"); ok(p.stance == 2, "prone")
	near(p.stillness(), 0.3, 1.0, "stillness rises")
	p.bot_input({bury = true})
	await secs(9.0)
	p.bot_input({bury = false}); await secs(2.5)
	near(p.buried(), 0.95, 1.0, "buried after eight strokes"); near(p.heat_signature(), 0.0, 0.2, "signature buried, no twig")
	p.bot_input({move = Vector2(0, 1)}); await secs(1.5); ok(p.buried() < 0.5, "crawling away loses the cover")
	# digging down to the berries
	p.place(land.site(&"start")); p.bot_input({move = Vector2.ZERO, stance = 1, look = Vector2(0, -0.9), dig = true})
	await secs(7.0)
	p.bot_input({dig = false})
	near(dug, 6, 14, "strokes in seven seconds"); near(p.land.hole(Vector3(0, 0, -0.6)), 0.5, 0.6, "hole over the berries")
	ok(land.forage.is_empty(), "berries uncovered")
	var berries: Array = arms.get_children().filter(func(n: Node) -> bool: return n.has_method("grip_for") and n.kind == &"puolukka")
	ok(berries.size() == 2, "two handfuls became items")
	near(p.body.wet_hands, 0.1, 0.6, "mittens wet after digging")
	# take, stow, eat
	if berries.size():
		for k in 2:
			var b: Node3D = berries[k]; var to: Vector3 = b.global_position - p.head_position()
			p.bot_input({look = Vector2(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length())), use = false}); await secs(0.3)
			p.bot_input({use = true}); await secs(0.2); p.bot_input({use = false}); await secs(1.4)
	near(p.carry.pocket.size(), 2, 2, "both in the pocket")
	p.bot_input({eat = true}); await secs(0.2); p.bot_input({eat = false}); await secs(4.5)
	near(eaten, 55, 55, "kcal eaten"); near(p.carry.pocket.size(), 1, 1, "left in the pocket")
	# weapons
	p.give(arms.bow); p.give(arms.pan); ok(p.carry.back == arms.bow and p.carry.hip == arms.pan, "bow on the back, skillet on the belt")
	p.bot_input({weapon = "bow"}); await secs(0.8); ok(p.held(1) == arms.bow, "bow in the hand")
	p.bot_input({work = true}); await secs(1.2); ok(arms.bow.worked >= 1, "spanned"); p.bot_input({work = false, fire = true}); await secs(0.2); ok(arms.bow.pulls == 1, "trigger pressed once")
	p.bot_input({weapon = "skillet", fire = false}); await secs(0.9); ok(p.held(1) == arms.pan and p.carry.back == arms.bow, "swapped for the skillet")
	# twig
	p.give(arms.spawn_item(&"twig", Transform3D.IDENTITY)); p.bot_input({twig = true}); await secs(0.2); p.bot_input({twig = false}); await secs(1.0)
	ok(p.twig(), "twig in the mouth")
	# weight
	var n := 0
	while p.give(arms.spawn_item(&"hydraulic", Transform3D.IDENTITY)) and p.held(0) == null: n += 1
	near(p.carry.load_kg(), 7.0, 9.0, "kilos in the coat"); near(p.carry.pace(), 0.6, 0.85, "pace under load"); p.hands.let_go(0)
	# save and load
	p.body.frost[&"fingers_l"] = 2; p.body.core = 35.5
	var j: Dictionary = JSON.parse_string(JSON.stringify(p.save_state())); var kinds: Array = p.carried().map(func(i) -> String: return String(i.kind)); kinds.sort()
	p.body.frost[&"fingers_l"] = 0; p.body.core = 37.0; p.load_state(j)
	var back: Array = p.carried().map(func(i) -> String: return String(i.kind)); back.sort()
	ok(back == kinds, "carries the same after loading: " + str(back)); ok(p.body.frost[&"fingers_l"] == 2 and p.twig(), "frostbite and twig kept"); near(p.body.core, 35.4, 35.6, "core kept")
	p.pinned(arms); p.bot_input({move = Vector2(0, 1), stance = 0}); from = p.global_position; await secs(1.0); ok(from.distance_to(p.global_position) < 0.1, "pinned cannot walk"); p.unpinned()
	p.body.core = 30.02; p.hurt(0.1, &"blow", Vector3.ZERO); await secs(6.0)
	ok(p.strip().size() == back.size() or not p.alive, "strip gives everything back"); 
