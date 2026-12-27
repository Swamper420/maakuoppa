extends Node3D
## The thermal drone. Six rotors, a camera that sees heat and a searchlight it only uses when it is curious.
## States: patrol, scan, suspicious, track, falling, dead.

signal order_done(what: StringName)

const Salvage := preload("res://machines/salvage.gd")
const BONES := 9                     # 0 hull, 1 gimbal yaw, 2 camera, 3..8 rotors
const CONE := 0.56                   # half angle of the thermal camera
const CRUISE := 5.5
const LAMP := 14.0
const GIMBAL := Vector3(0, -0.075, -0.06)
const PIVOT := Vector3(0, -0.150, -0.06)
const ARM := 0.37
const SALVAGE := [
	{kind = &"wire", at = Vector3(0.18, 0.02, 0.32), label = "Take the windings", hide = [4]},
	{kind = &"battery", at = Vector3(0, 0.09, 0.05), label = "Take the cell pack", hide = []},
	{kind = &"optic", at = Vector3(0, -0.15, -0.12), label = "Take the camera", hide = [1, 2]},
	{kind = &"carbon", at = Vector3(-0.30, 0.0, 0.0), label = "Take the plate", hide = []},
]

var kind: StringName = &"drone"
var state: StringName = &"patrol"
var alive := true
var downed := false
var suspicion := 0.0

var m: Node3D
var unit := 1
var active := false
var pos := Vector3.ZERO
var velocity := Vector3.ZERO
var yaw := 0.0
var alt := 25.0
var skel: RID
var last_known := Vector3.INF
var last_sure := -100.0
var order := {}
var duty := {what = &"wander", args = {}}
var script_mode := false
var asleep := false
var mute := false
var found := false
var died_at := -1.0
var light_on := false
var always_lit := false
var light: SpotLight3D
var t_state := 0.0
var now := 0.0

var meshes: Array[MeshInstance3D] = []
var blur: MeshInstance3D
var glow: MeshInstance3D
var bodies: Array[AnimatableBody3D] = []
var handles: Array = []
var _basis := Basis.IDENTITY
var _aim := Vector3.ZERO             # world point the camera looks at
var _look := Vector3.DOWN            # where it really looks
var _rotor := 0.0
var _spin := 1.0
var _goal := Vector3.INF
var _goal_speed := CRUISE
var _route_i := 0
var _stage := 0
var _stage_t := 0.0
var _hover := 0.0
var _seed := 0.0
var _think := 0.0
var _acc := Vector3.ZERO
var _gone := {}
var _lod := -1
var _distance := 0.0
var _lamp := 0.0
var _spinrate := Vector3.ZERO
var _said := {}
var _report := 0.0
var _smoke := 0.0
var _floor := 0.0
var _hit_t := 0.0


func build(manager: Node3D, res: Dictionary) -> void:
	m = manager
	skel = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(skel, BONES)
	for i in 2:
		var mi := MeshInstance3D.new()
		mi.mesh = res.drone[i]
		mi.material_override = res.drone_material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if i == 0 else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		meshes.append(mi)
	blur = MeshInstance3D.new()
	blur.mesh = res.rotor_blur
	blur.material_override = res.blur
	blur.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow = MeshInstance3D.new()
	glow.mesh = res.lamp_glow
	glow.material_override = res.lamp
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for mi: MeshInstance3D in [meshes[0], meshes[1], blur, glow]:
		mi.custom_aabb = AABB(Vector3.ONE * -0.75, Vector3.ONE * 1.5)
		mi.top_level = true
		add_child(mi)
	light = SpotLight3D.new()
	light.light_color = Color(0.80, 0.90, 1.0)
	light.light_energy = LAMP
	light.spot_range = 48.0
	light.spot_angle = 11.5
	light.spot_angle_attenuation = 0.7
	light.spot_attenuation = 0.55
	light.light_specular = 0.6
	light.shadow_enabled = false
	light.shadow_bias = 0.06
	light.light_volumetric_fog_energy = 0.0
	light.visible = false
	light.top_level = true
	add_child(light)
	for z: Array in [[&"rotor", &"metal"], [&"gimbal", &"glass"], [&"body", &"metal"]]:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.top_level = true
		b.collision_layer = 0
		b.collision_mask = 0
		b.set_meta("zone", z[0])
		b.set_meta("surface", z[1])
		b.set_meta("hit_owner", self)
		if z[0] == &"rotor":
			for i in 6:
				var c := CollisionShape3D.new()
				var s := CylinderShape3D.new()
				s.radius = 0.18
				s.height = 0.05
				c.shape = s
				c.position = rotor(i)
				b.add_child(c)
		else:
			var c := CollisionShape3D.new()
			var s := BoxShape3D.new()
			s.size = Vector3(0.19, 0.17, 0.22) if z[0] == &"gimbal" else Vector3(0.28, 0.13, 0.40)
			c.position = PIVOT if z[0] == &"gimbal" else Vector3.ZERO
			c.shape = s
			b.add_child(c)
		add_child(b)
		bodies.append(b)
	for d: Dictionary in SALVAGE:
		var h := Salvage.new()
		h.setup(self, d)
		handles.append(h)
	_park()


static func rotor(i: int) -> Vector3:
	var a := TAU * (i + 0.5) / 6.0
	return Vector3(sin(a) * ARM, 0.05, cos(a) * ARM)


func bind() -> void:
	for mi: MeshInstance3D in [meshes[0], meshes[1], blur]:
		RenderingServer.instance_attach_skeleton(mi.get_instance(), skel)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if skel.is_valid():
			RenderingServer.free_rid(skel)
		for h in handles:
			if is_instance_valid(h) and not h.is_inside_tree():
				h.free()


func _park() -> void:
	active = false
	visible = false
	light.visible = false
	light_on = false
	for b in bodies:
		b.collision_layer = 0
	for h in handles:
		if h.get_parent():
			h.get_parent().remove_child(h)


func retire() -> void:
	_light(false)
	alive = false
	_park()


func start(at: Vector3, opts: Dictionary) -> void:
	active = true
	alive = true
	visible = true
	downed = false
	state = &"patrol"
	suspicion = 0.0
	alt = float(opts.get("alt", randf_range(22.0, 28.0)))
	asleep = bool(opts.get("asleep", false))
	script_mode = bool(opts.get("script", false))
	pos = at
	var g: float = m.height(at)
	if not asleep and pos.y < g + 4.0:
		pos.y = g + alt
	yaw = float(opts.get("yaw", randf() * TAU))
	velocity = Vector3.ZERO
	last_known = Vector3.INF
	last_sure = -100.0
	order = {}
	mute = false
	always_lit = bool(opts.get("light", false))
	found = false
	died_at = -1.0
	t_state = 0.0
	_goal = Vector3.INF
	_route_i = 0
	_stage = 0
	_stage_t = 0.0
	_hover = 0.0
	_seed = randf() * 100.0
	_basis = Basis(Vector3.UP, yaw)
	_look = (_basis * Vector3(0, -1, -0.6)).normalized()
	_aim = pos + _look * 25.0
	_spin = 0.0 if asleep else 1.0
	_gone.clear()
	_lod = -1
	_lamp = 0.0
	_said.clear()
	_smoke = 0.0
	light_on = false
	light.visible = false
	for b in bodies:
		b.collision_layer = Defs.L_MACHINE
	for h in handles:
		h.reset()
		if h.get_parent():
			h.get_parent().remove_child(h)
	for mi in meshes:
		mi.set_instance_shader_parameter(&"seed", _seed)
		mi.set_instance_shader_parameter(&"soot", 0.0)
	if opts.has("route") and opts.route.size() > 0:
		duty = {what = &"patrol", args = {route = opts.route}}
	else:
		duty = {what = &"wander", args = {}}
	_pose(0.0)


func order_to(what: StringName, args: Dictionary) -> void:
	if not alive:
		return
	asleep = false
	_stage = 0
	_stage_t = 0.0
	_goal = Vector3.INF
	_hover = 0.0
	match what:
		&"patrol":
			duty = {what = what, args = args}
			order = {}
			_route_i = 0
		_:
			order = {what = what, args = args}
	if state in [&"patrol", &"scan"]:
		_go_state(&"patrol")


func can_talk() -> bool:
	return alive and not mute


func heard(at: Vector3, radius: float, source: StringName) -> void:
	# its own rotors are louder than anything but a shot
	if source in [&"twang", &"clang"] and alive and not asleep and not script_mode and state == &"patrol" and pos.distance_to(at) < radius * 1.2:
		last_known = Vector3(at.x, m.height(at), at.z)
		suspicion = maxf(suspicion, 0.35)


func wake() -> void:
	asleep = false


# ================================================================================================== every frame

func step(dt: float, t: float, eye: Vector3) -> void:
	now = t
	t_state += dt
	_distance = eye.distance_to(pos)
	if state == &"dead":
		if _smoke > 0.0:
			_smoke -= dt
		return
	if state == &"falling":
		_falling(dt)
		_pose(dt)
		return
	if asleep:
		if m.level >= 2:
			asleep = false
		if t_state < 0.2: _pose(dt)
		return
	_spin = move_toward(_spin, 1.0, dt * 0.4)
	_hit_t = maxf(_hit_t - dt, 0.0)
	_think += dt
	if _think >= 0.1:
		var d := _think
		_think = 0.0
		_sense(d)
		_decide(d)
	_fly(dt)
	_pose(dt)


func _fly(dt: float) -> void:
	var want := Vector3.ZERO
	if _spin < 0.95:
		want = Vector3.ZERO
	elif _goal != Vector3.INF:
		var d := _goal - pos
		var l := d.length()
		want = d / maxf(l, 0.01) * minf(_goal_speed, l * 0.75)
	# the air is never still up here
	var w: Vector3 = m.senses.wind * 0.10
	var s := now + _seed
	var gust: Vector3 = Vector3(sin(s * 0.9) + 0.6 * sin(s * 2.3 + 1.0), 0.5 * sin(s * 1.7 + 2.0), sin(s * 1.1 + 4.0) + 0.6 * sin(s * 2.9)) * (0.12 + 0.05 * m.senses.wind.length())
	want += w + gust
	var a := (want - velocity) * 1.6
	if a.length() > 3.4:
		a = a.normalized() * 3.4
	velocity += a * dt
	_acc = _acc.lerp(a, 1.0 - exp(-dt * 5.0))
	pos += velocity * dt
	# nose along the way it flies, or toward what it watches
	var to := yaw
	var flat := Vector2(velocity.x, velocity.z)
	if state in [&"suspicious", &"track", &"scan"]:
		var d := _aim - pos
		if Vector2(d.x, d.z).length() > 2.0:
			to = atan2(-d.x, -d.z)
	elif flat.length() > 1.0:
		to = atan2(-velocity.x, -velocity.z)
	yaw = wrapf(yaw + clampf(wrapf(to - yaw, -PI, PI) * 1.8, -1.1, 1.1) * dt, -PI, PI)
	# thrust direction: gravity, acceleration and drag
	var up := (Vector3.UP * 9.81 + _acc * 1.15 + velocity * 0.32).normalized()
	var z := Basis(Vector3.UP, yaw) * Vector3.BACK
	var x := up.cross(z).normalized()
	var target := Basis(x, up, x.cross(up))
	_basis = _basis.orthonormalized().slerp(target, 1.0 - exp(-dt * 7.0))
	# the camera's motors
	var d := (_aim - (pos + _basis * PIVOT)).normalized()
	_look = _look.slerp(d, 1.0 - exp(-dt * 3.2)).normalized() if _look.dot(d) > -0.95 else d


func _pose(dt: float) -> void:
	position = pos
	rotation = _basis.get_euler()
	_rotor = fposmod(_rotor + dt * 90.0 * _spin, TAU)
	if _spin > 0.6:
		_rotor = fposmod(_rotor + randf(), TAU)
	RenderingServer.skeleton_bone_set_transform(skel, 0, Transform3D(_basis, Vector3.ZERO))
	var l := _basis.inverse() * _look
	var gy := atan2(-l.x, -l.z)
	var gp := atan2(l.y, Vector2(l.x, l.z).length())
	var yb := _basis * Basis(Vector3.UP, gy)
	_bone(1, Transform3D(yb, _basis * GIMBAL), GIMBAL)
	_bone(2, Transform3D(yb * Basis(Vector3.RIGHT, gp), _basis * PIVOT), PIVOT)
	for i in 6:
		var r := rotor(i)
		_bone(3 + i, Transform3D(_basis * Basis(Vector3.UP, _rotor * (1.0 if i % 2 == 0 else -1.0) + i), _basis * r), r)
	var lod := 0 if _distance < 34.0 else 1
	if lod != _lod:
		_lod = lod
		meshes[0].visible = lod == 0
		meshes[1].visible = lod == 1
	for mi: MeshInstance3D in [meshes[lod], blur, glow]:
		mi.position = pos
	blur.visible = _spin > 0.3
	blur.set_instance_shader_parameter(&"turn", smoothstep(0.3, 0.9, _spin))
	_lamp = move_toward(_lamp, 1.0 if light_on else 0.0, dt * 7.0)
	meshes[lod].set_instance_shader_parameter(&"lamp", _lamp * 6.0 + 0.02)
	glow.visible = _lamp > 0.02
	var cam := Transform3D(Basis.looking_at(_look, Vector3.UP if absf(_look.y) < 0.98 else _basis * Vector3.FORWARD), pos + _basis * PIVOT)
	if glow.visible:
		glow.transform = cam
		glow.set_instance_shader_parameter(&"glow", _lamp * (0.75 if m.soft_flash else 1.0))
	if light.visible or light_on:
		light.visible = _lamp > 0.01
		light.light_energy = LAMP * _lamp
		light.global_transform = cam.translated_local(Vector3(0, 0, -0.11))
	if _distance < 80.0:
		var xf := Transform3D(_basis, pos)
		for b in bodies:
			b.transform = xf


func _bone(i: int, t: Transform3D, rest: Vector3) -> void:
	if _gone.has(i):
		t = Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), t.origin)
		RenderingServer.skeleton_bone_set_transform(skel, i, t)
	else:
		RenderingServer.skeleton_bone_set_transform(skel, i, Transform3D(t.basis, t.origin - t.basis * rest))


func _light(on: bool) -> void:
	if on != light_on:
		light_on = on
		if on:
			light.visible = true
		Events.spotlight.emit(self, on)
		if on:
			Game.ask(Game.atmosphere, &"add_searchlight", [light, deg_to_rad(light.spot_angle), light.spot_range])
		else:
			Game.ask(Game.atmosphere, &"remove_searchlight", [light])


# ================================================================================================== heat

func _in_view(p: Vector3) -> bool:
	return (p - pos).normalized().dot(_look) > cos(CONE if state != &"track" else CONE * 1.2)


func _sense(dt: float) -> void:
	var k: RefCounted = m.senses
	var eye := pos + _basis * PIVOT
	var gain := 0.0
	if k.here and pos.distance_squared_to(k.chest) < 6400.0 and _in_view(k.chest):
		var vis: float = k.warmth(eye)
		if light_on and vis > 0.0:
			vis *= 1.12
		gain = k.heat_rate(vis, eye.distance_to(k.chest))
		if gain > 0.0:
			last_known = k.feet
			last_sure = now
	if gain > 0.0:
		suspicion = minf(suspicion + gain * dt, 0.9 if script_mode else 1.0)
	elif now - last_sure > 0.8:
		suspicion = maxf(suspicion - (0.05 if state == &"patrol" else 0.10) * dt, 0.0)


func _decide(dt: float) -> void:
	match state:
		&"patrol", &"scan":
			if suspicion >= 0.3 and not script_mode and last_known != Vector3.INF:
				_go_state(&"suspicious")
				return
			if state == &"patrol":
				_patrol(dt)
				if always_lit and not light_on: _light(true)
			else: _scan(dt)
		&"suspicious": _suspicious(dt)
		&"track": _track(dt)


func _go_state(s: StringName) -> void:
	if s == state:
		return
	var before := state
	state = s
	t_state = 0.0
	_stage_t = 0.0
	match s:
		&"patrol": _light(false)
		&"scan": _light(true)
		&"suspicious":
			_light(true)
			_say(&"HEAT_FAINT", 12.0)
		&"track":
			_light(true)
			_say(&"HEAT_CONFIRMED", 12.0)
			_report = 0.0
	Events.machine_state.emit(self, s, before)


func _say(line: StringName, gap := 15.0) -> void:
	if now - float(_said.get(line, -100.0)) > gap:
		if m.say(self, line) > 0.0:
			_said[line] = now


func _over(p: Vector3, up := -1.0) -> Vector3:
	return Vector3(p.x, m.height(p) + (alt if up < 0.0 else up), p.z)


func _patrol(dt: float) -> void:
	# the camera swings from side to side ahead of it
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	_aim = pos + (fwd * 0.45 + fwd.cross(Vector3.UP) * 0.55 * sin(now * 0.8 + _seed) + Vector3.DOWN).normalized() * 30.0
	var o: Dictionary = order if not order.is_empty() else duty
	if _hover > 0.0:
		_hover -= dt
		return
	_goal_speed = float(o.args.get("speed", CRUISE)) if o.args is Dictionary else CRUISE
	var there := _goal != Vector3.INF and Vector2(_goal.x - pos.x, _goal.z - pos.z).length() < 3.0
	match o.what:
		&"patrol":
			var r: PackedVector3Array = o.args.route
			if _goal == Vector3.INF:
				_goal = _over(r[_route_i % r.size()])
			elif there:
				_route_i += 1
				_goal = _over(r[_route_i % r.size()])
				if randf() < 0.3 + 0.15 * m.level and not script_mode:
					_go_state(&"scan")
		&"wander":
			if _goal == Vector3.INF:
				_goal = _over(m.random_point(m.somewhere(), 90.0))
			elif there:
				_goal = Vector3.INF
				if randf() < 0.3 + 0.15 * m.level:
					_go_state(&"scan")
		&"goto", &"search", &"scan":
			if _stage == 0:
				_stage = 1
				_goal = _over(o.args.get("pos", pos))
				_goal_speed = CRUISE * 1.4
			elif there:
				order = {}
				if o.what != &"goto":
					_go_state(&"scan")
				else:
					if script_mode: duty = {what = &"hold", args = {}}
					order_done.emit(o.what)
				_goal = _goal if o.what != &"goto" else pos
		&"leave":
			if _stage == 0:
				_stage = 1
				_say(&"RETURNING")
				_goal = _over(o.args.get("pos", m.edge(pos) * 1.4), alt + 10.0)
				_goal_speed = CRUISE * 1.5
			elif there or _distance > 170.0:
				order_done.emit(&"leave")
				m.dismiss(self)
		&"hold":
			if _goal == Vector3.INF: _goal = pos
		_:
			order_done.emit(o.what)
			order = {}


## Hovers with the light on and searches the ground below in a widening turn.
func _scan(dt: float) -> void:
	var before := _stage_t
	_stage_t += dt
	if before == 0.0:
		_goal = pos
		if not script_mode and randf() < 0.4: _say(&"SCAN_BEGIN", 60.0)      # in a script Camp has the words
	var r := 1.5 + _stage_t * 1.25
	var a := _stage_t * 1.15 + _seed
	var g := pos + Vector3(cos(a), 0, sin(a)) * r
	_aim = Vector3(g.x, m.height(g), g.z)
	if _stage_t > 10.0:
		if not script_mode: _say(&"SCAN_COMPLETE", 20.0)
		_goal = Vector3.INF
		_go_state(&"patrol")
		order_done.emit(&"scan")


func _suspicious(dt: float) -> void:
	_stage_t += dt
	if suspicion >= 1.0 and not script_mode:
		_go_state(&"track")
		return
	_goal_speed = CRUISE * 1.2
	var off := (pos - last_known)
	off.y = 0.0
	off = off.limit_length(7.0)
	_goal = _over(last_known + off, maxf(alt * 0.8, 15.0))
	var a := _stage_t * 0.9
	var wide := 0.0 if now - last_sure < 1.0 else minf(0.6 * (now - last_sure), 5.0)
	_aim = last_known + Vector3(cos(a), 0, sin(a)) * wide
	if _stage_t > 9.0 and suspicion < 0.3 or _stage_t > 26.0:
		_say(&"SCAN_COMPLETE", 8.0)
		suspicion = minf(suspicion, 0.12)
		_goal = Vector3.INF
		_go_state(&"patrol")


func _track(dt: float) -> void:
	_stage_t += dt
	_report -= dt
	var lost := now - last_sure
	if lost < 3.0:
		suspicion = maxf(suspicion, 0.8)
		_goal_speed = CRUISE * 1.5
		var off := pos - last_known
		off.y = 0.0
		_goal = _over(last_known + off.limit_length(5.0), maxf(alt * 0.75, 14.0))
		_aim = last_known + Vector3(0, 0.4, 0)
		if _report <= 0.0 and not mute:
			_report = 4.0
			m.contact(self, last_known)
	else:
		# circles over the last place, wider each time round, then gives it up
		_say(&"CONTACT_LOST", 25.0)
		var r := 2.0 + (lost - 3.0) * 0.75
		var a := lost * 1.0
		var g := last_known + Vector3(cos(a), 0, sin(a)) * r
		_aim = Vector3(g.x, m.height(g), g.z)
		_goal = _over(last_known + Vector3(cos(a * 0.5), 0, sin(a * 0.5)) * r * 0.6, alt * 0.85)
		_goal_speed = CRUISE * 0.8
		if lost > 24.0:
			_say(&"SCAN_COMPLETE", 8.0)
			suspicion = 0.1
			_goal = Vector3.INF
			_go_state(&"patrol")


# ================================================================================================== damage

func on_hit(info: Dictionary) -> Dictionary:
	var zone: StringName = info.get("zone", &"body")
	var energy: float = info.get("energy", 50.0)
	var at: Vector3 = info.get("pos", pos)
	var dir: Vector3 = info.get("dir", Vector3.UP)
	var out := {stop = true, stick = false, surface = &"metal"}
	var crippling := false
	if alive and state != &"falling" and energy > 8.0:
		if zone == &"rotor" or zone == &"gimbal" or float(info.get("stun", 0.0)) > 0.0 or float(info.get("pierce", 0.0)) >= 0.6:
			crippling = true
			if zone == &"rotor":
				var best := 0
				for i in 6:
					if (pos + _basis * rotor(i)).distance_squared_to(at) < (pos + _basis * rotor(best)).distance_squared_to(at):
						best = i
				_gone[3 + best] = true
				# the dead corner drops
				_spinrate = (_basis * rotor(best)).cross(Vector3.DOWN).normalized() * 3.4 + Vector3.UP * (4.5 if best % 2 == 0 else -4.5)
			else:
				out.surface = &"glass" if zone == &"gimbal" else &"metal"
				out.stick = zone == &"body"
				_spinrate = Vector3(randf_range(-2, 2), 5.0, randf_range(-2, 2))
			m.effects.sparks(at, -dir, 1.3)
			_drop()
		else:
			velocity += dir * 1.4
			_basis = _basis * Basis(Vector3.BACK, randf_range(-0.3, 0.3))
			if not script_mode:
				var origin := at - dir * 22.0
				last_known = Vector3(origin.x, m.height(origin), origin.z)
				suspicion = maxf(suspicion, 0.6)
				if state in [&"patrol", &"scan"]: _go_state(&"suspicious")
	Events.machine_hit.emit(self, {zone = zone, damage = energy, pos = at, dir = dir, crippling = crippling, by = info.get("by", &"bolt")})
	return out


func _drop() -> void:
	var before := state
	state = &"falling"
	t_state = 0.0
	downed = true
	suspicion = 0.0
	_say(&"ROTOR", 0.0)
	_light(false)
	_floor = -INF
	Events.machine_state.emit(self, &"falling", before)
	Events.machine_down.emit(self, 0.0)
	Game.ask(Game.audio, &"play", [&"rotor_break", pos])


func _falling(dt: float) -> void:
	var lift := maxf(0.62 - t_state * 0.35, 0.0) * 9.81
	velocity += (_basis.y * lift + Vector3.DOWN * 9.81 - velocity * 0.12) * dt
	_spin = maxf(_spin - dt * 0.55, 0.0)
	light_on = fmod(t_state * 9.0, 1.0) < 0.35 and t_state < 1.2
	var w := _spinrate * minf(t_state * 1.4 + 0.3, 2.0)
	if w.length() > 0.01:
		_basis = (Basis(w.normalized(), w.length() * dt) * _basis).orthonormalized()
	_look = (_basis * Vector3(0, -1, -0.3)).normalized()
	var next := pos + velocity * dt
	var hit: Dictionary = m.ray(pos, next + velocity.normalized() * 0.35, Defs.L_SOLID)
	if m.canopy(next) > 0.35 and fmod(t_state, 0.35) < dt and next.y - m.height(next) < 16.0:
		# down through the branches
		velocity *= 0.86
		_spinrate = _spinrate.rotated(Vector3.UP, 0.7) * 0.92
		Events.noise.emit(next, 16.0, &"branch")
		Game.ask(Game.audio, &"play", [&"branch_break", next])
	var g: float = m.height(next)
	if not hit.is_empty() and hit.normal.y < 0.6 and next.y > g + 0.5:
		velocity = velocity.bounce(hit.normal) * 0.3
		_spinrate *= 0.5
		Events.noise.emit(pos, 25.0, &"branch")
		return
	pos = next
	var under: float = maxf(g, hit.position.y if not hit.is_empty() else -INF)
	if pos.y < under + 0.10 or t_state > 14.0:
		pos.y = under - 0.03
		_ground()


func _ground() -> void:
	alive = false
	died_at = now
	state = &"dead"
	t_state = 0.0
	_spin = 0.0
	light_on = false
	_lamp = 0.0
	light.visible = false
	# it settles with one arm in the snow
	var up := (Vector3.UP + _basis.y * 0.55 * signf(_basis.y.y + 0.01)).normalized()
	var x := up.cross(_basis.z).normalized()
	_basis = Basis(x, up, x.cross(up))
	_pose(0.0)
	for mi in meshes:
		mi.set_instance_shader_parameter(&"soot", 1.0)
		mi.set_instance_shader_parameter(&"lamp", 0.0)
	_smoke = 45.0
	m.crash(self, pos)
	for h in handles:
		add_child(h)
		h.sync_transform()
		h.enabled = true
	Events.machine_state.emit(self, &"dead", &"falling")
	Events.machine_destroyed.emit(self)
	m.lost(self)


func part_transform(d: Dictionary) -> Transform3D:
	return Transform3D(_basis, pos + _basis * d.at)


func take_part(d: Dictionary) -> void:
	for b: int in d.hide:
		_gone[b] = true
	_pose(0.0)
	Events.machine_salvaged.emit(self, d.kind)
