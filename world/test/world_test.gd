extends SceneTree
## tools/run.sh --headless --script res://world/test/world_test.gd

const N := 400
var world: Node3D
var failed := 0


## Stands in for Atmosphere and counts what the old trails press into the snow.
class Snow extends Node:
	var stamps := []

	func stamp(pos: Vector3, radius: float, depth: float, dir := Vector3.ZERO) -> void:
		stamps.append([pos, radius, depth, dir])


func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	print("  ok   " if ok else "  FAIL ", what)


func _initialize() -> void:
	_run.call_deferred()


func timed(what: String, limit_us: float, count: int, job: Callable) -> void:
	var worst := 0
	var began := Time.get_ticks_usec()
	for i in count:
		var t := Time.get_ticks_usec()
		job.call(i)
		worst = maxi(worst, Time.get_ticks_usec() - t)
	var each := (Time.get_ticks_usec() - began) / float(count)
	check(each < limit_us, "%s: %.1f us on average, worst %d us (limit %d)" % [what, each, worst, limit_us])


func _run() -> void:
	var defs: GDScript = load("res://core/defs.gd")
	world = load("res://world/world.tscn").instantiate()
	root.add_child(world)
	await world.build()
	await physics_frame
	await physics_frame
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var home: Transform3D = world.site(&"dugout")

	print("land")
	var ray := PhysicsRayQueryParameters3D.new()
	ray.collision_mask = 1
	var off := 0.0
	var spots := PackedVector3Array()
	for i in N:
		var x := rng.randf_range(-235, 235)
		var z := rng.randf_range(-235, 235)
		spots.append(Vector3(x, world.ground_height(x, z), z))
	var hits := 0
	for p in spots:
		ray.from = p + Vector3.UP * 60
		ray.to = p - Vector3.UP * 5
		var hit := world.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit and hit.collider.name == "Ground":
			off = maxf(off, absf(hit.position.y - p.y))
			hits += 1
	check(hits > N * .9 and off < .045, "collision equals ground_height within %.4f m at %d points" % [off, hits])
	var bad := 0
	for p in spots:
		var d: float = world.snow_depth(p.x, p.z)
		if d < 0 or d > 1.401 or absf(world.soil_height(p.x, p.z) + d - p.y) > .001:
			bad += 1
	check(bad == 0, "snow depth 0 to 1.4 m, soil + snow = ground")
	var maps: Dictionary = world.ground_maps()
	var image: Image = maps.height.get_image()
	bad = 0
	for i in N:
		var x := rng.randi_range(-256, 255)
		var z := rng.randi_range(-256, 255)
		if absf(image.get_pixel(x - int(maps.origin.x), z - int(maps.origin.y)).r - world.ground_height(x, z)) > .001:
			bad += 1
	check(bad == 0 and maps.cell == 1.0, "ground_maps() holds the vertices")
	var pit: float = world.ground_height(home.origin.x, home.origin.z)
	check(absf(home.origin.y - 1.75 - .35 - pit) < .01, "pit floor %.2f m below the land" % (home.origin.y - pit))
	bad = 0
	for z in range(-3, -17, -1):
		for x in range(-3, 4):
			if absf(world.ground_height(home.origin.x + x, home.origin.z + z) - home.origin.y) > .25:
				bad += 1
	check(bad == 0, "14 m of level ground in front of the slit")
	check(world.trees_near(home.origin, 6.5).is_empty(), "no trees over the dugout")

	print("walking")
	var least := INF
	for name: StringName in defs.SITES:
		var to: Vector3 = world.site(name).origin
		var way: PackedVector3Array = world.path(home.origin + Vector3(0, 0, -6), to)
		var end := way[way.size() - 1] if way.size() else Vector3.INF
		var gap := Vector2(end.x - to.x, end.z - to.z).length()
		check(way.size() > 0 and gap < 9, "%s reached to %.1f m, %d corners" % [name, gap, way.size()])
		for i in way.size() - 1:
			var a := Vector2(way[i].x, way[i].z)
			var b := Vector2(way[i + 1].x, way[i + 1].z)
			for tree: Vector3 in world.trees_near((way[i] + way[i + 1]) * .5, a.distance_to(b) * .5 + 1):
				var t := Vector2(tree.x, tree.z)
				least = minf(least, t.distance_to(Geometry2D.get_closest_point_to_segment(t, a, b)))
	check(least > .4, "paths pass every trunk with %.2f m to its middle" % least)
	var free := 0
	for i in 100:
		var p: Vector3 = world.random_point(spots[i], 20, rng)
		if world.walkable(p) and absf(p.y - world.ground_height(p.x, p.z)) < .01:
			free += 1
	check(free == 100, "random_point is walkable")

	print("cover and sight")
	var dark := 0.0
	var light := 0.0
	var clear := 0
	for i in 200:
		var lake: Vector3 = world.site(&"lake").origin + Vector3(rng.randf_range(-15, 15), 1.6, rng.randf_range(-15, 15))
		light = maxf(light, world.canopy(lake))
		if world.sight(lake, lake + Vector3(rng.randf_range(-15, 15), 0, rng.randf_range(-15, 15))) > .95:
			clear += 1
	for p in spots:
		dark = maxf(dark, world.canopy(p))
	check(light < .02 and dark > .8, "canopy %.2f over the lake, up to %.2f in the forest" % [light, dark])
	check(clear == 200, "clear view across the ice")
	var blocked := 0
	var asked := 0
	for p in spots:
		for tree: Vector3 in world.trees_near(p, 12):
			var d := Vector3(tree.x - p.x, 0, tree.z - p.z)
			if d.length() < 2 or world.forest.near(tree, .05).is_empty():
				continue
			asked += 1
			if world.sight(p + Vector3.UP * 1.2, Vector3(tree.x, p.y + 1.2, tree.z) + d.normalized() * 3) < .9:
				blocked += 1
			break
	check(blocked > asked * .75, "%d of %d looks straight at a tree are dimmed or blocked" % [blocked, asked])
	var by_range: Array[String] = []
	var open := []
	for far: float in [15.0, 30.0, 60.0, 100.0]:
		var n := 0
		var sum := 0.0
		for p in spots:
			if world.on_lake(p):
				continue
			var turn := rng.randf() * TAU
			var q := p + Vector3(cos(turn), 0, sin(turn)) * far
			if absf(q.x) > 238 or absf(q.z) > 238:
				continue
			q.y = world.ground_height(q.x, q.z)
			sum += world.sight(p + Vector3.UP * 1.6, q + Vector3.UP * 1.6)
			n += 1
		open.append(sum / n)
		by_range.append("%d m %.2f" % [far, sum / n])
	check(open[0] > open[1] and open[1] > open[2] and open[2] > open[3] and open[0] > .4 and open[3] < .25, "average sight by distance: " + ", ".join(by_range))

	print("forage")
	world.reset_forage(1)
	var first: Array = world.forage.spots.duplicate(true)
	world.reset_forage(2)
	var second: Array = world.forage.spots.duplicate(true)
	world.reset_forage(1)
	check(str(first) == str(world.forage.spots) and str(first) != str(second), "the same every time, different every night")
	for night in range(1, 12):
		world.reset_forage(night)
		var kinds := {}
		bad = 0
		for spot: Dictionary in world.forage.spots:
			kinds[spot.kind] = kinds.get(spot.kind, 0) + 1
			if absf(spot.pos.y - world.soil_height(spot.pos.x, spot.pos.z)) > .12 or world.on_lake(spot.pos) or not world.trees_near(spot.pos, .3).is_empty():
				bad += 1
		var by_start: int = world.forage_near(world.site(&"start").origin, 25).size()
		var total: int = world.forage.spots.size()
		if bad or by_start < 4 or total < 60 or total > 90 or night in [1, 5, 11]:
			check(bad == 0 and by_start >= 4 and total >= 60 and total <= 90, "night %d: %d spots %s, %d within 25 m of the start" % [night, total, kinds, by_start])
	world.reset_forage(1)
	var some: Dictionary = world.forage_near(world.site(&"start").origin, 25)[0]
	check(world.take_forage(some.id) and not world.take_forage(some.id), "a spot is eaten once")
	world.reset_forage(1)
	var wake: Vector3 = world.site(&"start").origin
	var plant: AABB = world.scatter._plant
	bad = 0
	for id: int in world.scatter._patches:
		var row: PackedFloat32Array = world.scatter._patches[id]
		var gap := Vector2(row[3] - wake.x, row[11] - wake.z).length() - maxf(plant.size.x, plant.size.z) * .5 * Vector3(row[0], row[4], row[8]).length()
		if gap < (.2 if id == 9999 else 1.0) or (id == 9999 and row[7] + plant.end.y * row[5] > world.ground_height(row[3], row[11]) + .12):
			bad += 1
			print("       patch %d is %.2f m from his face" % [id, gap])
	check(bad == 0, "no leaves in the face of a man lying at the start, and the first patch is below his eyes")
	check(world.scatter._patches.has(9999) and world.take_forage(9999) and not world.scatter._patches.has(9999), "leaves and berries mark the first patch until it is dug up")

	print("landmarks")
	var sizes: Dictionary = world.sites.sizes
	var all := 0
	bad = 0
	for name: String in sizes:
		all += sizes[name]
		if sizes[name] < 100 or sizes[name] > 14000:
			bad += 1
			print("       ", name, " ", sizes[name])
	check(bad == 0 and sizes.size() >= 15 and all < 110000, "%d places built, %d triangles together" % [sizes.size(), all])
	for name: StringName in [&"SilverPine", &"FallenSpruce"]:
		check(sizes.has(String(name)), "%s stands near home" % name)
	bad = 0
	for p: Vector3 in world.blazes():
		if world.trees_near(p, .1).size() != 1:
			bad += 1
	check(bad == 0 and world.blazes().size() > 25 and world.blazes().size() < 90, "%d blazed trunks" % world.blazes().size())
	var snow := Snow.new()
	root.add_child(snow)
	var game: Node = root.get_node("Game")
	game.atmosphere = snow
	world.lay_trails()
	var once := str(snow.stamps)
	var laid := snow.stamps.size()
	snow.stamps.clear()
	var took := Time.get_ticks_usec()
	world.lay_trails()
	took = Time.get_ticks_usec() - took
	check(str(snow.stamps) == once and laid > 400 and laid < 4000, "%d marks of old trails, the same every time, %.1f ms" % [laid, took / 1000.0])
	bad = 0
	var hatch := INF
	for mark: Array in snow.stamps:
		if world.pit_rect().has_point(Vector2(mark[0].x, mark[0].z)):
			bad += 1
		hatch = minf(hatch, (home * Vector3(0, 0, 6.0)).distance_to(mark[0]))
	check(bad == 0 and hatch < 1.6, "his own tracks end %.1f m from the hatch, none on the roof" % hatch)
	var shed: Vector3 = world.sites.shed(home.origin + Vector3.UP * 1.6, Vector3.FORWARD)
	check(shed != Vector3.INF and shed.distance_to(home.origin) < 30, "a branch lets go of its snow")
	game.atmosphere = null
	snow.free()

	print("places")
	world.places.uplink_fell.connect(func() -> void: set_meta("fell", true))
	world.depot_cut.connect(func() -> void: set_meta("cut", true))
	for i in 3:
		var anchor: Node3D = world.uplink_anchor(i)
		check(anchor.get_meta("zone") == &"anchor" and world.uplink_anchors_left() == 3 - i, "anchor %d holds" % i)
		var blows := 0
		while world.uplink_anchors_left() == 3 - i and blows < 40:
			anchor.on_hit({by = "bolt", energy = 63.0, pierce = .35, pos = anchor.global_position, dir = Vector3.FORWARD, normal = Vector3.BACK, speed = 46.0, zone = &"anchor", head = &"mug", stun = 0.0})
			blows += 1
		check(blows >= 2 and blows <= 8, "it takes %d bolts of the first bow" % blows)
	var blows := 0
	while not has_meta("cut") and blows < 40:
		world.depot_cabinet().on_hit({by = "skillet", energy = 40.0, pos = Vector3.ZERO, dir = Vector3.FORWARD, normal = Vector3.BACK})
		blows += 1
	check(world.places._tower_body.collision_layer == 0, "the falling mast catches nobody")
	check(has_meta("fell") and has_meta("cut"), "the mast falls, the yard goes dark after %d blows" % blows)
	var cradle_lamps := world.places.get_node_or_null("DepotCradleLamps") as MultiMeshInstance3D
	var cradle_frames := world.places.get_node_or_null("DepotCradles") as MultiMeshInstance3D
	check(cradle_frames != null and cradle_frames.multimesh.instance_count == 4, "four depot drone cradle frames built")
	check(cradle_lamps != null and not cradle_lamps.visible, "depot cradle lamps go out when cabinet breaks")
	world.repair_sites()
	check(world.uplink_anchors_left() == 3 and world.mast_cabinet_points().size() > 0, "a new night repairs both")
	check(cradle_lamps != null and cradle_lamps.visible, "repair_sites restores depot cradle lamps")
	check(world.places._tower_body.collision_layer == 1, "the standing mast is solid again")
	var cabin_xf: Transform3D = world.site(&"cabin")
	check(world.sight(cabin_xf * Vector3(0, 1.4, 6), cabin_xf * Vector3(0, 1.4, 1)) == 0.0 and world.sight(cabin_xf * Vector3(0, 1.4, -5), cabin_xf * Vector3(0, 1.4, 1)) > .3, "you see in through the door, not through the wall")
	var stand_xf: Transform3D = world.site(&"stand")
	check(world.surface_at(cabin_xf * Vector3(0, 0.1, 0)) == &"wood", "cabin floor surface is wood")
	check(world.surface_at(cabin_xf * Vector3(0, 2.75, 0)) != &"wood", "cabin snowy roof is not wood")
	check(world.surface_at(stand_xf * Vector3(0, 4.1, 0)) == &"wood", "hunting stand platform surface is wood")
	check(world.surface_at(stand_xf * Vector3(0, 0.1, 0)) != &"wood", "ground under hunting stand is not wood")
	check(world.map_image().get_size() == Vector2i(512, 512), "map")

	print("time")
	timed("ground_height", 5, 4000, func(i: int) -> void: world.ground_height(spots[i % N].x, spots[i % N].z))
	timed("canopy", 15, 2000, func(i: int) -> void: world.canopy(spots[i % N]))
	timed("sight 25 m", 90, 1000, func(i: int) -> void: world.sight(spots[i % N] + Vector3.UP, spots[i % N] + Vector3(15, 1.5, 20)))
	timed("sight 60 m", 160, 1000, func(i: int) -> void: world.sight(spots[i % N] + Vector3.UP * 14, spots[i % N] + Vector3(36, 1.5, 48)))
	timed("path 40 m", 1000, 200, func(i: int) -> void: world.path(spots[i], spots[i] + Vector3(24, 0, 32)))
	timed("path 150 m", 4000, 60, func(i: int) -> void: world.path(spots[i], (spots[i] * .3)))
	timed("forage_near", 60, 1000, func(i: int) -> void: world.forage_near(spots[i % N], 3))
	timed("surface_at", 25, 1000, func(i: int) -> void: world.surface_at(spots[i % N]))
	print("world test: ", "FAILED %d" % failed if failed else "passed")
	quit(1 if failed else 0)
