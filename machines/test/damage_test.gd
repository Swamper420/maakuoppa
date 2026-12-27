extends "res://machines/test/base.gd"
## The umbilical, the fall, the reboot, the skillet, the salvage, and what each part is good for.


func hit(u: Node3D, zone: StringName, by: StringName, energy: float, pierce := 0.35, stun := 0.0) -> Dictionary:
	return u.on_hit({by = by, zone = zone, pos = u.pos + Vector3(0, 0.6, 0.1), normal = Vector3.UP, dir = Vector3.FORWARD, speed = 46.0, energy = energy, head = &"mug", pierce = pierce, stun = stun})


## No unit can be built: spawn() says so with null instead of reaching into an empty pool. (Two errors are printed, on purpose.)
func nothing_to_build() -> void:
	var bare: Node3D = load("res://machines/machines.gd").new()        # never in the tree: no _ready, empty pools
	check(bare.hunters.is_empty() and bare.spawn(&"hunter", Vector3.ZERO) == null, "spawn() from an empty pool gives null")
	bare.free()
	var broken := GDScript.new()                                       # like a unit whose script does not compile
	var had: int = m.hunters.size()
	check(m._more(m.hunters, broken, 1) == null and m.hunters.size() == had and m.units.size() == m.hunters.size() + m.drones.size(), "a unit that cannot be made leaves the pool as it was")
	check(m.spawn(&"hunter", Vector3(0, 0, 30)) != null, "and the next spawn works")


func run() -> void:
	nothing_to_build()
	fresh()
	me.at = Vector3(0, 0, 40)
	me.heat = 0.0
	me.cover = 1.0
	var down := [0]
	var up := [0]
	var dead := [0]
	events.machine_down.connect(func(_u: Node3D, _s: float) -> void: down[0] += 1)
	events.machine_rebooted.connect(func(_u: Node3D) -> void: up[0] += 1)
	events.machine_destroyed.connect(func(_u: Node3D) -> void: dead[0] += 1)
	var h: Node3D = m.spawn(&"hunter", Vector3(0, 0, 0), {yaw = 0.0})
	tick(3.0)
	var before: float = h.suspicion
	var r := hit(h, &"armour", &"bolt", 63.0)
	check(r.stop and not r.stick and h.alive and not h.downed, "armour stops a bolt")
	check(h.suspicion > before and h.state == &"suspicious", "and it looks where the bolt came from (%s)" % h.state)
	r = hit(h, &"optics", &"bolt", 63.0)
	check(h.alive and not h.downed, "optics stop a bolt")
	r = hit(h, &"battery", &"bolt", 63.0, 0.35)
	check(h.alive, "the battery door stops a mug shard")
	r = hit(h, &"umbilical", &"bolt", 63.0)
	check(r.stick and h.state == &"down" and h.downed and down[0] == 1, "the umbilical brings it down")
	tick(0.5)
	check(h.rig.pel.origin.y < 0.95, "it falls (hips at %.2f)" % h.rig.pel.origin.y)
	tick(3.0)
	print("    hips %.2f, head %.2f, nose down %.2f" % [h.rig.pel.origin.y, h.rig.hea.origin.y, (h.rig.che.basis * Vector3.FORWARD).y])
	check(h.rig.hea.origin.y < 0.45 and (h.rig.che.basis * Vector3.FORWARD).y < -0.7, "flat on its face")
	hit(h, &"optics", &"skillet", 58.0)
	hit(h, &"optics", &"skillet", 62.0)
	check(h.alive and h.rig.dent > 0.5, "two blows dent it")
	var t := tick(40.0, func() -> bool: return up[0] == 1)
	print("    up again after %.1f s, hips %.2f" % [t + 3.5, h.rig.pel.origin.y])
	check(t > 20.0 and t < 30.0 and not h.downed and h.rig.pel.origin.y > 0.85, "it reboots and stands")
	check(h.rig.limp > 0.0, "limping")
	hit(h, &"umbilical", &"bolt", 30.0)
	check(h.downed, "and can be cut again")
	tick(4.0)
	hit(h, &"optics", &"skillet", 62.0)
	check(not h.alive and h.state == &"dead" and dead[0] == 1, "the third blow finishes it")
	tick(3.0)
	var open: Array = h.handles.filter(func(x: Node3D) -> bool: return x.enabled and x.is_inside_tree())
	check(open.size() == 6, "six parts to take (%d)" % open.size())
	check(open.all(func(x: Node3D) -> bool: return x.reach >= 0.15), "salvage handles have generous reach >= 0.15")
	me.haptics = 0
	for x: Node3D in open:
		x.pressed.emit(1)
		for i in 200:
			x._process(DT)
	check(me.haptics > 0, "auto-pull salvage emits periodic haptics (%d)" % me.haptics)
	check(arms.made.size() == 6 and &"wire" in arms.made and &"antenna" in arms.made, "they come off: %s" % [arms.made])
	# downed skillet deadband alignment + immediate salvage transform at non-origin position
	m.clear()
	h = m.spawn(&"hunter", Vector3(12, 0, -8), {yaw = 0.0})
	tick(1.0)
	hit(h, &"umbilical", &"bolt", 63.0)
	tick(3.0)
	hit(h, &"optics", &"skillet", 3.33)
	check(h.alive and h.blows >= 0.9 and h.rig.dent > 0.25, "minimum-speed skillet swing (3.33 J) registers on downed hunter")
	hit(h, &"optics", &"skillet", 3.33)
	hit(h, &"optics", &"skillet", 3.33)
	check(not h.alive and h.state == &"dead", "three minimum-speed skillet swings finish downed hunter")
	var at_origin: Array = h.handles.filter(func(x: Node3D) -> bool: return x.enabled and x.global_position.distance_to(h.pos) > 3.0)
	check(at_origin.is_empty(), "salvage handles initialize global_transform immediately on _die()")
	# pin breakout by striking head with skillet
	m.clear()
	h = m.spawn(&"hunter", Vector3(2, 0, 2), {yaw = 0.0})
	tick(0.5)
	h.state = &"pin"
	me.pinned(h)
	hit(h, &"head", &"skillet", 15.0)
	check(h.state == &"search" and h.stun > 0.0 and me.held_by == null, "skillet strike to head breaks pin")
	# parts
	m.clear()
	arms.made.clear()
	h = m.spawn(&"hunter", Vector3.ZERO, {yaw = 0.0})
	hit(h, &"antenna", &"bolt", 63.0)
	hit(h, &"dome", &"bolt", 63.0)
	check(h.mute and h.blind and h.alive and &"antenna" in arms.made, "antenna severed, dome blind")
	hit(h, &"battery", &"bolt", 80.0, 0.65)
	check(not h.alive, "a carbon blade goes through the battery door")
	h = m.spawn(&"hunter", Vector3(5, 0, 0), {})
	hit(h, &"armour", &"bolt", 40.0, 0.35, 9.0)
	check(h.stun > 4.0 and h.alive, "a cell head locks it")
	# the drone
	var d: Node3D = m.spawn(&"drone", Vector3(0, 24, 0), {alt = 24.0})
	tick(1.0)
	d.on_hit({by = &"bolt", zone = &"rotor", pos = d.pos + Vector3(0.3, 0, 0), normal = Vector3.DOWN, dir = Vector3.UP, speed = 40.0, energy = 48.0, pierce = 0.35, stun = 0.0})
	check(d.state == &"falling", "a rotor hit brings the drone down")
	t = tick(12.0, func() -> bool: return d.state == &"dead")
	check(t > 1.0 and d.pos.y < 0.3, "it hits the ground after %.1f s" % t)
	# the alarm
	m.level = 0
	m.director.reset()
	m.director.lost(d)
	tick(50.0)
	check(m.alert() == 1, "a unit that does not report raises the alert")
