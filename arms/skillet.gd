extends "res://arms/thing.gd"
## Cast iron, 26 cm, 2.4 kg. It follows the hand late, because it is heavy; what counts is how fast the iron
## itself moves when it meets something. Origin in the middle of the handle, pan at -Z, its bottom faces -Y.

const Bolt := preload("res://arms/bolt.gd")

const CENTER := Vector3(0, -0.012, -0.205)
const ARM_ONE := 2.6            # kg that take part in the blow: pan and forearm
const ARM_TWO := 3.6
const MIN_SPEED := 1.6
const POINTS := [Vector3(0, -0.012, -0.205), Vector3(0.115, -0.005, -0.205), Vector3(-0.115, -0.005, -0.205), Vector3(0, -0.005, -0.325), Vector3(0, -0.005, -0.10)]
const CYCLE := 1.0

var arms: Node
var second: Second
var speed := 0.0                 # of the pan's middle, m/s, relative to the ground
var _spin := Vector3.ZERO
var _xf := Transform3D.IDENTITY
var _set := false
var _last: PackedVector3Array = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _cool := 0.0
var _bounce := Vector3.ZERO
var _swing := -1.0               # bot swing, seconds into it
var _strike := -1.0
var _extension := 0.0
var _ready_blend := 0.0
var _ms := 0
var _query := PhysicsRayQueryParameters3D.new()


class Second extends Handle:
	var pan: Node3D
	var palm_at := Vector3.ZERO
	func _init() -> void:
		reach = 0.04
		break_distance = 0.3
	func grab_distance(palm: Vector3, i: int) -> float:
		if hand >= 0 or pan.hand < 0 or pan.hand == i: return INF
		return maxf(palm.distance_to(global_position) - reach, 0.0)
	func palm_pose(i: int) -> Transform3D: return pan.global_transform * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.055)) * pan.grip_for(i).affine_inverse()
	func held(i: int, palm: Transform3D, delta: float) -> void:
		palm_at = palm.origin
		super(i, palm, delta)


func build(owner_module: Node) -> void:
	arms = owner_module
	make(&"skillet", Vector3(0.24, 0.045, 0.25), CENTER)
	var handle := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.03, 0.02, 0.16)
	handle.shape = b
	add_child(handle)
	slot = &"hip"
	pose = &"fist"
	reach = 0.06
	half = 0.034
	sink = 0.016
	# handle through the fist, pan on the thumb's side, bottom forward
	grip = Transform3D(Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)), Vector3(0, -0.024, -0.018))
	set_meta("surface", &"iron")
	second = Second.new()
	second.name = "SecondGrip"
	second.pan = self
	second.position = Vector3(0, 0, 0.06)
	add_child(second)
	_query.collision_mask = Defs.L_MACHINE | Defs.L_SOLID


func grab_point() -> Vector3:
	return global_position


func grab_distance(palm: Vector3, i: int) -> float:
	var d := super(palm, i)
	if d == INF:
		return d
	# the rim is as good as the handle
	return minf(d, maxf(palm.distance_to(global_transform * CENTER) - 0.13, 0.0) + 0.02)


func second_grip(i: int, palm: Vector3) -> Node3D:
	return second if second.grab_distance(palm, i) < 0.11 or second.hand == i else null


func grabbed(i: int) -> void:
	super(i)
	_set = false
	_strike = -1.0
	_extension = 0.0
	_swing = -1.0
	_cool = 0.0
	# in front of him it is a small iron shield
	collision_layer = Defs.L_ITEM


func let_go(i: int, velocity: Vector3, spin: Vector3) -> void:
	_swing = -1.0
	_strike = -1.0
	_extension = 0.0
	super(i, velocity, spin)


func two_handed() -> bool:
	return second.hand >= 0 or (hand >= 0 and not Game.xr_active)


static func blow(v: float, two: bool) -> float:
	return 0.5 * (ARM_TWO if two else ARM_ONE) * v * v


func held(i: int, palm: Transform3D, delta: float) -> void:
	var want := palm * grip_for(i)
	# A compact thrust for seated play. Keep the same swept collision and
	# damage calculation as a hand swing, and stop extending at contact.
	if _strike >= 0.0:
		_strike += delta
		if _strike <= 0.115:
			_extension = 0.86 * _strike / 0.115
		want.origin -= palm.basis.z * _extension * (1.0 - smoothstep(0.13, 0.46, _strike))
		if _strike >= 0.64:
			_strike = -1.0
	if second.hand >= 0:
		# the second palm steers the handle
		var line: Vector3 = want.origin - second.palm_at
		if line.length() > 0.03 and line.normalized().dot(-want.basis.z) > 0.3:
			var a := -want.basis.z
			var axis := a.cross(line.normalized())
			if axis.length_squared() > 1e-8:
				want.basis = Basis(axis.normalized(), a.angle_to(line) * 0.6) * want.basis
	if not _set or _xf.origin.distance_to(want.origin) > 0.8:
		_xf = want
		_spin = Vector3.ZERO
		_set = true
		global_transform = want
		_remember()
	delta = minf(delta, 0.05)
	var n := ceili(delta / 0.006)
	var dt := delta / n
	var stiff := 900.0 if two_handed() else 420.0      # 1/s²: what the wrist can do against the inertia of the pan
	var damp := 1.55 * sqrt(stiff)
	var target := want.basis.get_rotation_quaternion()
	var q := _xf.basis.get_rotation_quaternion()
	for k in n:
		var e := target * q.inverse()
		if e.w < 0.0:
			e = -e
		var err := Vector3(e.x, e.y, e.z) * 2.0
		_spin += (err * stiff - _spin * damp) * dt
		var a := _spin * dt
		var l := a.length()
		if l > 1e-7:
			q = (Quaternion(a / l, l) * q).normalized()
	_xf.basis = Basis(q)
	_bounce *= exp(-delta / 0.07)
	_xf.origin = _xf.origin.lerp(want.origin + _bounce, 1.0 - exp(-delta / (0.012 if two_handed() else 0.020)))
	global_transform = _xf
	_sweep(delta)


## Rays from where the iron was to where it is.
func _sweep(delta: float) -> void:
	_cool -= delta
	var c: Vector3 = global_transform * CENTER
	speed = c.distance_to(_last[0]) / maxf(delta, 0.0005)
	if _cool <= 0.0 and speed > MIN_SPEED and speed < 40.0:
		var space := get_world_3d().direct_space_state
		for k in POINTS.size():
			var now: Vector3 = global_transform * POINTS[k]
			var move := now - _last[k]
			var len := move.length()
			if len < 0.002:
				continue
			_query.from = _last[k] - move / len * 0.02
			_query.to = now + move / len * 0.03
			var hit := space.intersect_ray(_query)
			if not hit.is_empty() and hit.position.y >= _hole_floor(hit) - 0.05:
				_hit(hit, move / len, maxf(len / delta, speed))
				break
	_remember()


static func _hole_floor(hit: Dictionary) -> float:
	# a dug hole: the ground collider is still there, the snow is not
	if hit.collider is CollisionObject3D and (hit.collider.collision_layer & Defs.L_WORLD) and not hit.collider.has_meta("surface"):
		var h := snow_height(hit.position)
		if h > -INF and Game.ask(Game.world, &"surface_at", [hit.position], &"rock") in [&"snow", &"crust"]:
			return INF if h < hit.position.y - 0.08 else h
	return -INF


func _remember() -> void:
	for k in POINTS.size():
		_last[k] = global_transform * POINTS[k]


func _hit(hit: Dictionary, dir: Vector3, v: float) -> void:
	_cool = 0.22
	var col: Object = hit.collider
	var victim := Bolt.receiver(col)
	var zone: StringName = col.get_meta("zone", &"")
	var surface: StringName
	var stop := true
	if victim:
		var r: Variant = victim.on_hit({by = &"skillet", zone = zone, pos = hit.position, normal = hit.normal, dir = dir, speed = v,
			energy = blow(v, two_handed()), head = &"skillet", pierce = 0.1, stun = 0.0})
		var res: Dictionary = r if r is Dictionary else {}
		surface = res.get("surface", col.get_meta("surface", &"metal"))
		stop = res.get("stop", true)
	else:
		surface = Bolt._world_surface(col, hit.position)
	var soft := surface in [&"snow", &"crust", &"moss"]
	var machine: Variant = victim if victim is Node and (victim as Node).get("suspicion") != null else (hit.collider.get_meta("hit_owner") if victim and hit.collider.has_meta("hit_owner") else null)
	Events.skillet_hit.emit({pos = hit.position, normal = hit.normal, speed = v, surface = surface, machine = machine if machine is Node else null, zone = zone})
	var s := clampf(v / 9.0, 0.15, 1.0)
	if surface in [&"snow", &"crust"]:
		mark_snow(hit.position, 0.12, 0.05 + 0.10 * s, dir, Vector3.UP * v * 0.25 + dir * v * 0.1, 0.5 * s)
	if not soft:
		var loud := 60.0 if surface in [&"armor", &"metal", &"glass", &"iron"] else (45.0 if surface in [&"rock", &"ice"] else 24.0)
		Events.noise.emit(hit.position, loud * lerpf(0.4, 1.0, s), &"clang" if loud > 40.0 else &"branch")
		if surface in [&"armor", &"metal"] and v > 4.0:
			arms.spark(hit.position, hit.normal, s * 0.7)
	for i: int in [hand, second.hand]:
		if i >= 0:
			Game.ask(Game.player, &"haptic", [i, (0.35 if soft else 1.0) * lerpf(0.5, 1.0, s), 0.05 if soft else 0.14])
	if stop:
		# iron does not go through: the pan rings and comes back at him
		_spin = -_spin * (0.05 if soft else 0.32)
		_bounce = (Vector3(hit.normal) * 0.10 * s - dir * 0.05) * (0.2 if soft else 1.0)
		_xf.origin -= dir * 0.02
		if _strike >= 0.0 and _strike < 0.13:
			_strike = 0.13
			_extension = maxf(0.0, _extension - 0.15)
		if _swing >= 0.0 and _swing < BLOW:
			_swing = BLOW


# ---- bot: wind up over the shoulder, down through the middle of the view, one second in all
const WIND := 0.30
const BLOW := 0.44


func trigger_pressed(_i: int) -> void:
	if Game.xr_active:
		if _strike < 0.0 and _cool <= 0.0:
			_strike = 0.0
			_extension = 0.0
			if hand >= 0:
				Game.ask(Game.player, &"haptic", [hand, 0.22, 0.04])
	elif _swing < 0.0:
		_swing = 0.0


func desk_pose(action: StringName, _work_t: float) -> Dictionary:
	var ms := Time.get_ticks_msec()
	var dt := clampf((ms - _ms) * 0.001, 0.0, 0.1)
	_ms = ms
	if _swing >= 0.0:
		_swing += dt
		if _swing >= CYCLE:
			_swing = -1.0
	_ready_blend = move_toward(_ready_blend, 1.0 if action == &"aim" else 0.0, dt / 0.22)
	var i := hand if hand >= 0 else Defs.Hand.RIGHT
	var s := 1.0 if i == Defs.Hand.RIGHT else -1.0
	# pan poses in camera space: idle low at the side, guard in front of the chest and face
	var idle := _pan(Vector3(0.20 * s, -0.27, -0.40), Vector3(0.55, 0.25 * s, -0.25 * s))
	var guard := _pan(Vector3(0.07 * s, -0.29, -0.42), Vector3(1.50, 0.0, 0.22 * s))
	var pan := idle.interpolate_with(guard, smoothstep(0.0, 1.0, _ready_blend))
	if _swing >= 0.0:
		var back := _pan(Vector3(0.21 * s, 0.02, -0.22), Vector3(2.25, 0.10 * s, 0.25 * s))
		var low := _pan(Vector3(0.03 * s, -0.22, -0.71), Vector3(-0.42, 0.0, 0.05 * s))
		if _swing < WIND:
			pan = pan.interpolate_with(back, smoothstep(0.0, WIND, _swing))
		elif _swing < BLOW:
			var t := (_swing - WIND) / (BLOW - WIND)
			pan = back.interpolate_with(low, t * t * (1.6 - 0.6 * t))
		else:
			pan = low.interpolate_with(pan, smoothstep(BLOW + 0.06, CYCLE, _swing))
	var main := pan * grip_for(i).affine_inverse()
	var out := {main = main, off = null}
	if _swing >= 0.0 or _ready_blend > 0.4:
		out.off = pan * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.055)) * grip_for(1 - i).affine_inverse()
		out.off_pose = &"fist"
	return out


static func _pan(at: Vector3, euler: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(euler), at)
