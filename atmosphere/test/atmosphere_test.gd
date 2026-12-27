extends SceneTree
## Headless: snow bookkeeping, tracks, weather, light, timing.   tools/run.sh --headless --script res://atmosphere/test/atmosphere_test.gd
var fails := 0


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func near(a: float, b: float, eps: float, what: String) -> void:
	check(absf(a - b) <= eps, "%s: %.4f, wanted %.4f" % [what, a, b])


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var game: Node = root.get_node("Game")
	var world: Node3D = load("res://atmosphere/test/fake_world.gd").new()
	root.add_child(world)
	world.build(null)
	game.world = world
	var a: Node = load("res://atmosphere/atmosphere.tscn").instantiate()
	root.add_child(a)
	check(a.snow_material() is ShaderMaterial, "snow_material")
	game.atmosphere = a
	await process_frame
	await process_frame
	a.set_weather({temperature = -14.0, snowfall = 0.0, wind = 0.0, fog = 0.0, cloud = 1.0, moon = 0.5})

	# --- digging: many places, positions off the grid, small and large hands
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var p := Vector3(0.513, 0, 1.277)
	var snow: float = world.snow_depth(p.x, p.z)
	near(a.hole_depth(p), 0.0, 1e-6, "untouched")
	near(a.dig(p, 0.12, 0.10), 0.10, 0.006, "first stroke")
	near(a.dig(p, 0.12, 0.10), 0.20, 0.012, "second stroke")
	near(a.hole_depth(p), a.hole_depth(p + Vector3(0, 5, 0)), 1e-6, "height does not matter")
	check(a.hole_depth(p + Vector3(0.3, 0, 0)) == 0.0, "digging stays local")
	for i in 30:
		a.dig(p, 0.12, 0.10)
	near(a.hole_depth(p), snow, 0.01, "nothing deeper than the snow")
	for i in 40:
		var q := Vector3(rng.randf_range(5, 15), 0, rng.randf_range(-40, 40))
		var d: float = a.dig(q, 0.09, 0.05)
		check(d > 0.044 or world.snow_depth(q.x, q.z) < 0.06, "stroke %d gave %.3f" % [i, d])
	# --- pressing is not adding
	p = Vector3(-3.3, 0, 2.2)
	a.stamp(p, 0.15, 0.12, Vector3(0, 0, -1))
	near(a.hole_depth(p), 0.12, 0.012, "boot")
	a.stamp(p, 0.15, 0.12, Vector3(0, 0, -1))
	near(a.hole_depth(p), 0.12, 0.012, "same boot again")
	check(a.hole_depth(p + Vector3(0.11, 0, 0)) < 0.05, "a boot is narrow")
	check(a.hole_depth(p + Vector3(0, 0, 0.08)) > 0.05, "and long")
	a.pile(p, 0.2, 0.05)
	check(a.hole_depth(p) < 0.085, "snow put back")
	check(a.hole_depth(Vector3(-20, 0, 10)) == 0.0, "dugout untouched")
	a.stamp(Vector3(-20, world.site(&"dugout").origin.y, 10), 0.2, 0.3)
	check(a.hole_depth(Vector3(-20, 0, 10)) < 0.125, "nobody sinks into the roof")

	# --- tracks
	for i in 200:
		a.add_track(Vector3(-40 + i * 0.35, 0, -20), Vector3.RIGHT, 1.0, &"pekka")
	a.add_track(Vector3(-39, 0, -20), Vector3.RIGHT, 2.0, &"machine")
	var t: Array = a.tracks_near(Vector3(-40, 0, -20), 2.0)
	check(t.size() == 6, "tracks near: %d" % t.size())
	check(t.size() > 0 and t[0].strength > 0.9 and t[0].dir.is_equal_approx(Vector3.RIGHT), "fresh track")
	check(a.tracks_near(Vector3(-39, 0, -20), 1.0, &"machine").size() == 1, "machine tracks apart")
	check(a.tracks_near(Vector3(0, 0, 40), 6.0).is_empty(), "no tracks elsewhere")

	# --- snow fills holes and tracks at one rate
	p = Vector3(8.0, 0, 8.0)
	var deep: float = a.dig(p, 0.2, 0.25)
	a.set_weather({snowfall = 1.0})
	near(a.snowfall(), 1.0, 1e-6, "snowfall")
	for i in 300:
		a._process(1.0)
	var filled: float = deep - a.hole_depth(p)
	near(filled, 0.108, 0.02, "five minutes of heavy snow")
	t = a.tracks_near(Vector3(-40, 0, -20), 2.0)
	check(t.size() == 6 and t[0].strength < 0.6 and t[0].strength > 0.05 and t[0].age > 299.0, "tracks fade")
	for i in 600:
		a._process(1.0)
	check(a.hole_depth(p) == 0.0 and a.tracks_near(Vector3(-40, 0, -20), 2.0).is_empty(), "all gone after a quarter of an hour")
	near(a.dig(p, 0.2, 0.1), 0.1, 0.005, "and can be dug again")

	# --- weather
	a.set_weather({temperature = -10.0, cloud = 1.0, wind = 0.2, snowfall = 0.0})
	a.set_weather({temperature = -30.0, cloud = 0.0, wind = 1.0}, 10.0)
	near(a.temperature(), -10.0, 1e-6, "a change starts where it was")
	var last := -10.0
	var smooth := true
	var energy: float = a.moon.light_energy
	for i in 110:
		a._process(0.1)
		smooth = smooth and a.temperature() <= last + 1e-4 and last - a.temperature() < 0.8
		last = a.temperature()
	check(smooth, "smooth change")
	near(a.temperature(), -30.0, 1e-4, "arrives")
	check(a.moon.light_energy > energy * 2.0, "clear nights are moonlit")
	var gust_min := 99.0
	var gust_max := 0.0
	for i in 200:
		a._process(0.1)
		var w: Vector3 = a.wind_at(Vector3(3, 1, 4))
		gust_min = minf(gust_min, w.length())
		gust_max = maxf(gust_max, w.length())
	check(gust_max < 20.0 and gust_max > gust_min + 3.0, "gusts %.1f..%.1f" % [gust_min, gust_max])
	check(a.wind_at(Vector3.ZERO) == a.wind_at(Vector3.ZERO), "wind is a function")
	var night: Color = a.env.fog_light_color
	a.set_hour(29.9)
	check(a.env.fog_light_color.get_luminance() > night.get_luminance() * 1.2, "dawn")
	a.set_hour(22.0)

	# --- searchlight
	var lamp := Node3D.new()
	root.add_child(lamp)
	lamp.look_at_from_position(Vector3(2, 15, 0), Vector3(2, 0, 0.01), Vector3.FORWARD)
	a.add_searchlight(lamp, 0.2, 30.0)
	check(a.light_at(Vector3(2, 0, 0)) > 0.8, "lit")
	check(a.light_at(Vector3(7, 0, 0)) == 0.0, "dark beside it")
	lamp.visible = false
	check(a.light_at(Vector3(2, 0, 0)) == 0.0, "switched off")
	lamp.visible = true
	a.lidar_fan(lamp, true, 0.7, 14.0)
	a._process(0.1)
	lamp.free()
	a._process(0.1)
	check(a.light_at(Vector3(2, 0, 0)) == 0.0, "lamp destroyed without a word")
	a.steam(Vector3(0, 1, 0), Vector3.UP, 1.0, true)
	a.sift(Vector3.ZERO, 1.0)
	a.powder(Vector3.ZERO, Vector3.UP, 1.0)
	for i in 100:
		a._process(0.1)
	check(not a.puffs.visible, "puffs end")

	# --- governor against a synthetic GPU: 14 ms at full size on a 90 Hz budget
	var r: Node = a.render
	r.set_process(false)
	r.budget_ms = 1000.0 / 90.0
	var changes := 0
	for i in 60 * 40:
		var was: float = r.dyn
		r.govern(14.0 * r.dyn * r.dyn * (1.0 + 0.04 * sin(i * 0.7)), 1.0 / 60.0)
		changes += int(was != r.dyn)
	check(14.0 * r.dyn * r.dyn < r.budget_ms * 0.90 and changes < 8, "governor settles (%.2f after %d)" % [r.dyn, changes])
	for i in 60 * 40:
		r.govern(4.0 * r.dyn * r.dyn, 1.0 / 60.0)
	check(is_equal_approx(r.dyn, 1.0), "governor recovers")

	# --- timing
	var us := func(n: int, f: Callable) -> float:
		var t0 := Time.get_ticks_usec()
		for i in n:
			f.call(i)
		return float(Time.get_ticks_usec() - t0) / n
	print("us: hole_depth %.2f  dig %.1f  boot %.1f  body %.1f  tracks_near 12 m %.1f  frame %.0f" % [
		us.call(20000, func(i: int) -> void: a.hole_depth(Vector3(i * 0.001, 0, 0))),
		us.call(2000, func(i: int) -> void: a.dig(Vector3(8 + i % 7, 0, i % 31), 0.13, 0.01)),
		us.call(2000, func(i: int) -> void: a.stamp(Vector3(8 + i % 7, 0, i % 31), 0.15, 0.1, Vector3.RIGHT)),
		us.call(500, func(i: int) -> void: a.stamp(Vector3(8 + i % 7, 0, i % 31), 0.45, 0.1, Vector3.RIGHT)),
		us.call(300, func(i: int) -> void: a.tracks_near(Vector3(-40 + i * 0.1, 0, -20), 12.0)),
		us.call(300, func(_i: int) -> void: a._process(0.011))])
	a.clear_tracks()
	check(a.hole_depth(Vector3(8, 0, 1)) == 0.0 and a.tracks_near(Vector3(-20, 0, -20), 20.0).is_empty(), "clear_tracks")
	print("atmosphere_test: %s" % ("ok" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
