extends "res://arms/test/base.gd"
## Ballistics against closed forms, and no tunnelling.
const Flight := preload("res://arms/flight.gd")
const Target := preload("res://arms/test/target.gd")

func run() -> void:
	# straight line with quadratic drag: v = v0 / (1 + k v0 t), x = ln(1 + k v0 t) / k. Gravity acts across it, so use a fast short shot.
	var v0 := 62.0; var k := Flight.DRAG
	var v := Vector3(0, 0, -v0); var p := Vector3.ZERO; var t := 0.0
	for i in 90:
		var w := Flight.advance(v, Vector3.ZERO, Flight.SUBSTEP); p += (v + w) * 0.5 * Flight.SUBSTEP; v = w; t += Flight.SUBSTEP
	near(-p.z, log(1.0 + k * v0 * t) / k, 0.05, "distance with drag after 0.5 s")
	near(-v.z, v0 / (1.0 + k * v0 * t), 0.15, "speed with drag after 0.5 s")
	near(p.y, -4.905 * t * t, 0.05, "fall after 0.5 s")
	# terminal velocity
	v = Vector3.ZERO
	for i in 180 * 40: v = Flight.advance(v, Vector3.ZERO, Flight.SUBSTEP)
	near(-v.y, sqrt(9.81 / k), 0.05, "terminal velocity")
	# wind carries it
	near(Flight.advance(Vector3(5, 0, 0), Vector3(5, 0, 0), 0.01).x, 5.0, 1e-4, "no drag when moving with the wind")
	print("     drop at 25 m: %.2f m at 46 m/s, %.2f m at 62 m/s" % [tan(Flight.drop_angle(46, 25)) * 25, tan(Flight.drop_angle(62, 25)) * 25])
	# real shots: a 6 mm sheet, at many distances so that every phase of a tick is met
	var sheet: StaticBody3D = Target.make(Vector3(4, 4, 0.006)); add_child(sheet)
	var missed := 0; var through := 0
	for i in 40:
		sheet.position = Vector3(0, 100, -5.0 - i * 0.037)
		await ticks(1)
		sheet.hits.clear()
		var b: Node3D = arms.spawn_item(&"bolt", Transform3D(Basis.IDENTITY, Vector3(0, 100, 0)), {frozen = true})
		b.launch(1000 + i, Transform3D(Basis.IDENTITY, Vector3(0, 100, 0)), Vector3(0, 0, -62))
		await ticks(14)
		if sheet.hits.size() != 1: missed += 1
		elif b.global_position.z < sheet.position.z: through += 1
		if i == 0:
			near(sheet.hits[0].speed, 62.0 / (1.0 + k * 62.0 * 0.08), 0.4, "speed at 5 m")
			near(sheet.hits[0].energy, 0.5 * 0.06 * pow(sheet.hits[0].speed, 2), 0.01, "energy at the target")
			check(b.stuck and b.host == sheet, "sticks in what it hit")
			sheet.position.x = 1.0
			await ticks(2)
			near(b.global_position.x, 1.0, 0.01, "stuck bolt moves with it")
			sheet.position.x = 0.0
		arms.remove_item(b)
	check(missed == 0, "40 of 40 shots at 62 m/s meet a 6 mm sheet (missed %d)" % missed)
	check(through == 0, "no bolt ends behind it")
	# armour: glances
	sheet.answer = {stop = true, stick = false, broke = false, surface = &"armor"}
	sheet.position = Vector3(0, 100, -6); sheet.rotation.y = 0.9
	await ticks(1)
	var g: Node3D = arms.spawn_item(&"bolt", Transform3D(Basis.IDENTITY, Vector3(0, 100, 0)), {frozen = true})
	g.launch(2000, Transform3D(Basis.IDENTITY, Vector3(0, 100, 0)), Vector3(0, 0, -46))
	await ticks(16)
	check(not g.flying and not g.stuck and g.linear_velocity.length() > 4.0, "glances from armour and falls")
	# straight along the groove
	var bow: Node3D = arms.crossbow()
	bow.global_transform = Transform3D(Basis.from_euler(Vector3(0.1, 0.7, 0.2)), Vector3(0, 50, 0))
	var m: Transform3D = bow.muzzle()
	check((-m.basis.z).angle_to(-bow.global_basis.z) < 1e-4, "the bolt leaves along the groove")
	arms.remove_item(g)
