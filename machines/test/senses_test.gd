extends "res://machines/test/base.gd"
## How long it takes to be found, in the situations the contract names. Prints a table; the numbers are the tuning.


func lidar(what: String, dist: float, lo: float, hi: float, until: StringName, span := 40.0) -> void:
	var times := PackedFloat32Array()
	for k in 6:
		m.clear()
		m.level = 0
		var h: Node3D = m.spawn(&"hunter", Vector3(0, 0, dist), {yaw = 0.0})
		h.duty = {what = &"post", args = {pos = h.pos, yaw = 0.0}}
		h.lidar_t = k / 6.0 * 1.6
		m.time = 24.0 * 4 + k * 0.7
		var t := tick(span, func() -> bool: return h.state == until or h.state == &"attack")
		times.append(t if t >= 0.0 else 999.0)
	times.sort()
	var mid := times[3]
	check(mid >= lo and mid <= hi, "%-46s %-10s median %s s (%s .. %s)" % [what, until, _t(mid), _t(times[0]), _t(times[5])])


func _t(v: float) -> String:
	return "never" if v > 900.0 else "%.1f" % v


func heat(what: String, h: float, canopy: float, lo: float, hi: float, dist := 25.0, cold := -14.0) -> void:
	m.clear()
	me.heat = h
	world.over = canopy
	air.cold = cold
	var d: Node3D = m.spawn(&"drone", Vector3(0, dist + 1.0, 0), {alt = dist + 1.0})
	d.duty = {what = &"hold", args = {}}
	d.wake()
	m.senses._far = Vector3.INF
	var t := 0.0
	while t < 30.0 and d.suspicion < 1.0:
		d._aim = me.at
		d._look = Vector3.DOWN
		d.pos = Vector3(0, dist + 1.0, 0)
		d.position = d.pos
		m.step(DT)
		t += DT
	if d.suspicion < 1.0: t = 999.0
	check(t >= lo and t <= hi, "%-46s certain after %s s" % [what, _t(t)])


func run() -> void:
	fresh()
	print("  hunter, open ground")
	me.still = 0.0
	lidar("walking man, 15 m", 15.0, 0.0, 9.0, &"attack")
	lidar("walking man, 24 m", 24.0, 0.0, 12.0, &"suspicious")
	lidar("walking man, 45 m", 45.0, 0.5, 40.0, &"suspicious")
	lidar("walking man, 62 m", 62.0, 900.0, 1000.0, &"suspicious")
	me.still = 1.0
	lidar("standing still, 24 m", 24.0, 0.0, 14.0, &"suspicious")
	me.stance = 1
	lidar("crouched, still, 20 m", 20.0, 1.0, 40.0, &"suspicious")
	me.stance = 2
	lidar("prone, still, bare snow, 15 m", 15.0, 900.0, 1000.0, &"suspicious")
	me.cover = 0.5
	lidar("prone, still, half in snow, 9 m", 9.0, 900.0, 1000.0, &"suspicious")
	lidar("prone, still, half in snow, 4 m", 4.0, 0.0, 40.0, &"suspicious")
	me.cover = 1.0
	lidar("buried, 2 m", 2.0, 900.0, 1000.0, &"suspicious")
	print("  hunter, forest (sight 0.74 at 15 m, 0.57 at 24 m)")
	me.cover = 0.0
	me.stance = 0
	me.still = 0.0
	world.dim = 0.74
	lidar("walking man, 15 m", 15.0, 0.0, 9.0, &"attack")
	world.dim = 0.57
	lidar("walking man, 24 m", 24.0, 0.0, 16.0, &"suspicious")
	world.dim = 0.24
	lidar("walking man, 60 m", 60.0, 900.0, 1000.0, &"suspicious")
	world.dim = 1.0
	world.walls.append(AABB(Vector3(-0.4, 0, 1.0), Vector3(0.8, 3, 0.4)))
	lidar("behind a trunk, 12 m", 12.0, 900.0, 1000.0, &"suspicious")
	world.walls.clear()
	print("  drone, overhead")
	heat("signature 0.6, 25 m", 0.6, 0.0, 2.2, 2.9)
	heat("signature 0.6, 25 m, dense canopy", 0.6, 1.0, 10.0, 60.0)
	heat("signature 0.3, 25 m", 0.3, 0.0, 5.0, 9.0)
	heat("signature 0.12, 25 m", 0.119, 0.0, 900.0, 1000.0)
	heat("signature 0.3, 25 m, -34", 0.3, 0.0, 2.5, 5.0, 25.0, -34.0)
	heat("buried with the twig (0.04)", 0.04, 0.0, 900.0, 1000.0, 15.0)
	print("  a unit walks past a buried man, 3 m off")
	fresh()
	me.stance = 2
	me.cover = 1.0
	me.still = 1.0
	me.heat = 0.03
	me.at = Vector3(3, 0, 0)
	var h: Node3D = m.spawn(&"hunter", Vector3(0, 0, 20), {route = PackedVector3Array([Vector3(0, 0, -20), Vector3(0, 0, 20)])})
	var d: Node3D = m.spawn(&"drone", Vector3(0, 24, 10), {route = PackedVector3Array([Vector3(0, 0, -12), Vector3(0, 0, 12)])})
	var top := 0.0
	for i in 60 * 60:
		m.step(DT)
		top = maxf(top, maxf(h.suspicion, d.suspicion))
	check(top == 0.0, "nobody notices in a minute (highest suspicion %.2f)" % top)
	print("  hearing")
	for x: Array in [[&"step", 9.0, 7.0, true], [&"step", 9.0, 14.0, false], [&"step", 3.0, 5.0, false], [&"dig", 7.0, 5.0, true], [&"twang", 35.0, 30.0, true], [&"clang", 60.0, 50.0, true]]:
		m.clear()
		me.at = Vector3(0, 0, -200)
		me.stance = 0
		me.cover = 0.0
		h = m.spawn(&"hunter", Vector3.ZERO, {yaw = 0.0})
		h.duty = {what = &"post", args = {pos = Vector3.ZERO, yaw = 0.0}}
		tick(0.3)
		for i in 4:
			events.noise.emit(Vector3(x[2], 0.2, 0), x[1], x[0])
			tick(0.5)
		check((h.suspicion > 0.0) == x[3], "%s of radius %d at %d m: suspicion %.2f, %s" % [x[0], x[1], x[2], h.suspicion, h.state])
