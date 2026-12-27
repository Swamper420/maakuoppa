extends "res://arms/thing.gd"
## A pine stake with a head. Lies, is held, sits in the groove, flies, sticks. Origin in its middle, tip at -Z.

const Flight := preload("res://arms/flight.gd")
const Geo := preload("res://arms/geo.gd")
const TIP := Geo.BOLT_LENGTH * 0.5
const FLIGHT_MASK := Defs.L_SOLID | Defs.L_MACHINE
const SNOW_STOP := 0.6                        # metres of snow that stop a bolt at 46 m/s
const HARD := {&"rock": 2.2, &"ice": 1.0, &"wood": 0.6, &"metal": 1.4, &"armor": 1.4, &"glass": 1.0, &"cable": 0.5, &"iron": 1.4}

var arms: Node
var head: StringName = &"mug"
var broken := false
var flying := false
var seated := false                           # in the groove; the bow moves it
var stuck := false
var id := 0
var vel := Vector3.ZERO
var pos := Vector3.ZERO
var host: Node3D                              # a moving thing it sticks in
var born := 0.0                               # when it came to rest, for reuse
var _local := Transform3D.IDENTITY
var _back := Vector3.ZERO                     # where the last ray ended
var _age := 0.0
var _query := PhysicsRayQueryParameters3D.new()
var _rng := RandomNumberGenerator.new()
var _roll := 0.0
var _passed := 0                              # colliders already gone through


func build(owner_module: Node) -> void:
	arms = owner_module
	make(&"bolt", Vector3(0.014, 0.014, Geo.BOLT_LENGTH))
	half = 0.007
	sink = 0.004
	level = 0.85
	pose = &"pinch"
	slot = &"quiver"
	reach = 0.05
	grip = Transform3D(Basis.IDENTITY, Vector3(0, -0.036, -0.075))
	_query.collision_mask = FLIGHT_MASK
	_query.hit_back_faces = false
	set_process(false)


func fresh(opts: Dictionary) -> void:
	set_head(StringName(opts.get("head", &"mug")))
	broken = bool(opts.get("broken", false))
	flying = false
	seated = false
	stuck = false
	host = null
	set_process(false)
	_show()


func set_head(h: StringName) -> void:
	head = h if Defs.HEADS.has(h) else &"mug"
	_show()


func _show() -> void:
	var m := StringName("bolt_%s%s" % [head, "_broken" if broken else ""])
	model.mesh = Models.mesh(m if Models.has(m) else &"bolt_mug")


func grab_point() -> Vector3:
	return global_transform * Vector3(0, 0, TIP * 0.8) if stuck else global_position


func grab_distance(palm: Vector3, i: int) -> float:
	if broken or flying or seated or stowed or hand >= 0:
		return INF
	# anywhere along the shaft
	var t := global_transform
	var a := t.origin + t.basis.z * TIP
	var b := t.origin - t.basis.z * TIP * (0.0 if stuck else 0.8)
	return maxf(palm.distance_to(Geometry3D.get_closest_point_to_segment(palm, a, b)) - reach, 0.0)


func grabbed(i: int) -> void:
	host = null
	stuck = false
	set_process(false)
	super(i)


func held(i: int, palm: Transform3D, _delta: float) -> void:
	if seated:
		return
	var xf := palm * grip_for(i)
	var bow: Item = arms.bow
	if bow and bow.wants_bolt():
		# the groove takes it along the full rail segment: the closer and straighter, the more it is drawn in
		var fit: Dictionary = bow.rail_fit(xf)
		if fit.radial < 0.18 and fit.along_err < 0.12 and fit.straight > 0.50:
			var seat: Transform3D = bow.global_transform * bow.seat_pose()
			var w := (1.0 - smoothstep(0.055, 0.175, fit.dist)) * smoothstep(0.50, 0.78, fit.straight)
			xf = Transform3D(Basis(xf.basis.get_rotation_quaternion().slerp(seat.basis.get_rotation_quaternion(), w)), xf.origin.lerp(seat.origin, w))
			if w > 0.82 or (fit.radial < 0.055 and fit.along_err <= 0.05 and fit.straight > 0.68):
				global_transform = xf
				bow.seat(self)
				return
	global_transform = xf


func let_go(i: int, velocity: Vector3, spin: Vector3) -> void:
	if seated:
		hand = -1
		dropped.emit(i)
		Events.item_dropped.emit(self, i)
		return
	super(i, velocity, spin)


func stow(s: StringName) -> void:
	host = null
	flying = false
	seated = false
	stuck = false
	set_process(false)
	super(s)


func release(velocity := Vector3.ZERO) -> void:
	host = null
	stuck = false
	flying = false
	seated = false
	set_process(false)
	super(velocity)


# ---- flight
func launch(shot_id: int, xf: Transform3D, velocity: Vector3) -> void:
	id = shot_id
	_rng.seed = hash(shot_id * 7919 + 17)
	_roll = _rng.randf()
	seated = false
	flying = true
	hand = -1
	freeze = true
	collision_layer = 0
	visible = true
	_view(false)
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pos = xf.origin
	vel = velocity
	_back = pos + xf.basis.z * TIP * 0.5
	_age = 0.0
	_passed = 0
	_query.exclude = []
	global_transform = xf
	set_physics_process(true)
	set_process(true)


func _process(_delta: float) -> void:
	if flying:
		# smooth between physics ticks
		var f := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
		_aim_at(pos + vel * (f - 1.0 / Engine.physics_ticks_per_second), vel)
	elif host:
		if is_instance_valid(host) and host.is_visible_in_tree():
			global_transform = host.global_transform * _local
		else:
			release()
	else:
		set_process(false)


func _physics_process(delta: float) -> void:
	if not flying:
		super(delta)
		return
	_age += delta
	if _age > 9.0 or pos.y < -150.0:
		arms.remove_item(self)
		return
	var wind: Vector3 = Game.ask(Game.atmosphere, &"wind_at", [pos], Vector3.ZERO)
	var space := get_world_3d().direct_space_state
	var n := maxi(ceili(delta / Flight.SUBSTEP - 0.01), 1)
	var dt := delta / n
	for k in n:
		var v := Flight.advance(vel, wind, dt)
		var to := pos + (vel + v) * 0.5 * dt
		var tip := to + v.normalized() * TIP
		_query.from = _back
		_query.to = tip
		var hit := space.intersect_ray(_query)
		var h := snow_height(tip)
		if not hit.is_empty() and h > -INF and (hit.collider.collision_layer & Defs.L_WORLD) and hit.position.y > snow_height(hit.position) + 0.08 \
				and Game.ask(Game.world, &"surface_at", [hit.position], &"rock") in [&"snow", &"crust"] \
				and absf(hit.position.y - float(Game.world.ground_height(hit.position.x, hit.position.z))) < 0.12:
			# the ground collider does not know about dug holes: fly on into this one
			_query.exclude = _query.exclude + [hit.rid]
			hit = {}
		if hit.is_empty() and tip.y < h:
			var f := clampf((_back.y - h) / maxf(_back.y - tip.y, 1e-4), 0.0, 1.0)
			hit = {position = _back.lerp(tip, f), normal = Vector3.UP, collider = null}
		pos = to
		vel = v
		if not hit.is_empty() and _strike(hit):
			return
		_back = tip if hit.is_empty() else hit.position + v.normalized() * 0.02


func _aim_at(p: Vector3, v: Vector3) -> void:
	var z := -v.normalized()
	global_transform = Transform3D(Basis.looking_at(-z, Vector3.UP if absf(z.y) < 0.99 else Vector3.RIGHT), p)


## True when the flight is over.
func _strike(hit: Dictionary) -> bool:
	var speed := vel.length()
	var dir := vel / speed
	var at: Vector3 = hit.position
	var normal: Vector3 = hit.normal
	var col: Object = hit.collider
	var spec: Dictionary = Defs.HEADS[head]
	var surface: StringName = &"snow"
	var victim := receiver(col)
	var stop := true
	var stick := false
	var broke := false
	var depth := 0.0
	if victim:
		var info := {by = &"bolt", zone = col.get_meta("zone", &""), pos = at, normal = normal, dir = dir, speed = speed,
			energy = 0.5 * mass * speed * speed * float(spec.damage), head = head, pierce = spec.pierce, stun = spec.get("stun", 0.0)}
		var r: Variant = victim.on_hit(info)
		var res: Dictionary = r if r is Dictionary else {}
		surface = res.get("surface", col.get_meta("surface", &"metal"))
		stop = res.get("stop", true)
		stick = res.get("stick", false)
		broke = res.get("broke", _roll < float(spec.breaks) * float(HARD.get(surface, 1.0)))
		depth = 0.07
	else:
		surface = _world_surface(col, at)
		var graze := -dir.dot(normal)
		match surface:
			&"snow", &"crust", &"moss":
				stick = true
				depth = clampf(SNOW_STOP * (speed / 46.0) * (speed / 46.0), 0.12, Geo.BOLT_LENGTH - 0.035)
				var under: float = Game.ask(Game.world, &"snow_depth", [at.x, at.z], 1.0)
				depth = minf(depth, (under + 0.05) / maxf(-dir.y, 0.05))
			&"wood":
				stick = graze > 0.3 and speed > 14.0
				depth = clampf(0.055 * speed / 46.0, 0.015, 0.075)
				broke = _roll < float(spec.breaks) * HARD[&"wood"]
			&"ice":
				stick = graze > 0.45 and speed > 25.0
				depth = 0.03
				broke = _roll < float(spec.breaks)
			_:
				broke = _roll < float(spec.breaks) * float(HARD.get(surface, 1.5))
	var vel_in := vel
	if not stop:
		_passed += 1
		if _passed < 5:
			_query.exclude = _query.exclude + [hit.rid]
			vel *= 0.62
			_report(at, normal, vel_in, surface, false, false)
			return false
		stop = true
	flying = false
	broken = broke or (head == &"shock" and surface not in [&"snow", &"moss"])
	_show()
	born = arms.clock
	if stick:
		pos = at + dir * (depth - TIP)
		_aim_at(pos, vel)
		stuck = true
		settled = true
		freeze = true
		collision_layer = 0
		set_physics_process(false)
		_view(false)
		if col is Node3D and victim:
			host = col
			_local = host.global_transform.affine_inverse() * global_transform
		else:
			set_process(false)
			if surface in [&"snow", &"crust"]:
				# a narrow hole, longer the flatter it came in, and a jet of powder back out of it
				mark_snow(at, 0.035, 0.06, dir, (normal * 0.8 - dir * 0.35).normalized() * speed * 0.07, clampf(speed / 90.0, 0.1, 0.6))
	else:
		# glances off: keeps what the angle leaves it, and tumbles
		var out := dir.bounce(normal).lerp(normal, 0.15).normalized()
		_aim_at(at - dir * TIP + normal * 0.01, vel)
		release(out * speed * lerpf(0.42, 0.10, clampf(-dir.dot(normal), 0.0, 1.0)))
		angular_velocity = Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 22.0
		if surface in [&"armor", &"metal", &"rock", &"iron"]:
			arms.spark(at, normal, clampf(speed / 50.0, 0.2, 1.0))
	_report(at, normal, vel_in, surface, stick, broken)
	return true


func _report(at: Vector3, normal: Vector3, v: Vector3, surface: StringName, sticks: bool, breaks: bool) -> void:
	Events.bolt_impact.emit({id = id, pos = at, normal = normal, vel = v, surface = surface, stuck = sticks, broke = breaks})
	var loud: float = {&"armor": 20.0, &"metal": 22.0, &"glass": 14.0, &"rock": 14.0, &"ice": 14.0, &"wood": 10.0, &"cable": 8.0}.get(surface, 0.0)
	if loud > 0.0:
		Events.noise.emit(at, loud * clampf(v.length() / 46.0, 0.3, 1.3), &"clang" if surface in [&"armor", &"metal", &"glass"] else &"branch")


static func receiver(col: Object) -> Object:
	if col == null:
		return null
	if col.has_method("on_hit"):
		return col
	var o: Variant = col.get_meta("hit_owner") if col.has_meta("hit_owner") else null
	return o if o is Object and is_instance_valid(o) and o.has_method("on_hit") else null


static func _world_surface(col: Object, at: Vector3) -> StringName:
	if col and col.has_meta("surface"):
		return StringName(col.get_meta("surface"))
	if col is CollisionObject3D and (col.collision_layer & Defs.L_TRUNK):
		return &"wood"
	return Game.ask(Game.world, &"surface_at", [at], &"snow")


func save_state() -> Dictionary:
	return {kind = kind, head = head}


func load_state(d: Dictionary) -> void:
	set_head(StringName(d.get("head", &"mug")))
