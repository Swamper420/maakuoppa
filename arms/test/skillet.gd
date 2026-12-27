extends "res://arms/test/base.gd"
## Energies by speed, one hit per blow, two hands harder, the bot swing.
const Target := preload("res://arms/test/target.gd")
var hits := 0
func run() -> void:
	Events.skillet_hit.connect(func(_d: Dictionary) -> void: hits += 1)
	var pan: Node3D = arms.skillet(); var T: StaticBody3D = Target.make(Vector3(0.3, 0.6, 0.02)); add_child(T)
	T.position = Vector3(0, 10, -1.0); T.answer = {stop = true, stick = false, broke = false, surface = &"armor"}
	Game.xr_active = true
	var last := 0.0
	for v: float in [3.0, 6.0, 9.0]:
		T.hits.clear(); pan.grabbed(1); await ticks(2)
		var y := 0.0
		for i in 120:
			y += v / 90.0
			# pan upright, bottom forward, pushed straight at the plate
			pan.held(1, Transform3D(Basis.IDENTITY, Vector3(0, 9.8, -y + 0.2)), 1.0 / 90)
			if not T.hits.is_empty(): break
		check(T.hits.size() == 1, "hits at %.0f m/s" % v)
		if T.hits.is_empty(): continue
		near(T.hits[0].speed, v, v * 0.12, "true speed")
		near(T.hits[0].energy, 0.5 * 2.6 * T.hits[0].speed ** 2, 0.1, "energy (%.0f J)" % T.hits[0].energy)
		check(T.hits[0].energy > last and T.hits[0].by == &"skillet" and T.hits[0].zone == &"umbilical", "grows with speed"); last = T.hits[0].energy
		pan.let_go(1, Vector3.ZERO, Vector3.ZERO); pan.stow(&"hip")
	check(pan.blow(6.0, true) > pan.blow(6.0, false) * 1.3, "two hands hit harder")
	check(pan.blow(pan.MIN_SPEED, false) >= 3.0, "MIN_SPEED one-handed blow clears hunter downed threshold")
	# the pan is late: a wrist that turns 90 degrees at once does not turn the iron at once
	pan.grabbed(1); pan.held(1, Transform3D(Basis.IDENTITY, Vector3(0, 30, 0)), 0.011)
	check(pan.second_grip(0, pan.second.global_position + Vector3(0, 0.13, 0)) == pan.second, "wider skillet second-grip radius")
	pan.trigger_pressed(1)
	check(pan._strike >= 0.0, "VR trigger starts strike thrust")
	pan.let_go(1, Vector3.ZERO, Vector3.ZERO)
	check(pan._strike < 0.0, "let_go resets _strike")
	pan.grabbed(1); pan.held(1, Transform3D(Basis.IDENTITY, Vector3(0, 30, 0)), 0.011)
	var to := Transform3D(Basis(Vector3.RIGHT, 1.4), Vector3(0, 30, 0)); var t := 0.0; var goal: Vector3 = (to * pan.grip_for(1)).basis.y
	while (pan.global_basis.y).angle_to(goal) > 0.35 and t < 1.0: pan.held(1, to, 1.0 / 90); t += 1.0 / 90
	check(t > 0.05 and t < 0.25, "turns late: %.0f ms" % (t * 1000))
	# A stationary controller can strike once without a large arm swing.
	pan.let_go(1, Vector3.ZERO, Vector3.ZERO)
	pan.grabbed(1)
	T.hits.clear()
	T.position = Vector3(0, 10.2, -0.55)
	await ticks(2)
	for frame in 70:
		if frame == 3 or frame == 6: pan.trigger_pressed(1)
		pan.held(1, Transform3D(Basis.IDENTITY, Vector3(0, 10, 0)), 1.0 / 90)
	check(T.hits.size() == 1 and T.hits[0].energy > 60, "one solid assisted strike, no duplicate on return")
	# bot swing, camera at the origin
	Game.xr_active = false
	for d: float in [0.7, 0.85, 1.0]:
		pan.let_go(1, Vector3.ZERO, Vector3.ZERO); pan.grabbed(1); T.hits.clear(); hits = 0
		T.position = Vector3(0, 20 - 0.1, -d); await ticks(2)
		var top := 0.0; var cam := Transform3D(Basis.IDENTITY, Vector3(0, 20, 0)); var smooth: Transform3D = pan.desk_pose(&"idle", 0).main
		var pressed := false
		for i in 110:
			await get_tree().physics_frame
			if i > 10 and not pressed: pan.trigger_pressed(1); pressed = true
			smooth = smooth.interpolate_with(pan.desk_pose(&"idle", 0.0).main, 1.0 - exp(-22.0 / 90))
			pan.held(1, cam * smooth, 1.0 / 90); top = maxf(top, pan.speed)
		check(T.hits.size() == 1, "bot swing meets a plate at %.2f m once (%d)" % [d, T.hits.size()])
		if T.hits.size(): print("     top speed %.1f m/s, at the plate %.1f m/s, %.0f J" % [top, T.hits[0].speed, T.hits[0].energy])
