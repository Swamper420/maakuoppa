extends Node3D
## A Hunter-Killer: what it knows, what it decides, and what is broken. rig.gd moves the body.
## States: patrol, follow, suspicious, search, attack, pin, down, dead.
## It acts on what its own sensors gave it. `last_known` is the only place it may go for.

signal order_done(what: StringName)

const B := preload("res://machines/bones.gd")
const Rig := preload("res://machines/rig.gd")
const Salvage := preload("res://machines/salvage.gd")

const WALK := 1.3
const FOLLOW := 1.7
const RUN := 3.4
const REBOOT := 25.0
const EL_TOP := 0.34                 # the lidar sweep, rad above and below the head's level
const EL_LOW := -0.80
const FAN := 0.62                    # half width of the fan
const BLOW := 60.0                   # joules of one solid blow with the skillet

## [zone, surface, bone, box size or (radius, height), offset from the bone]
const PIN := [&"PIN_1", &"PIN_2", &"PIN_3"]
const PIN_AGAIN := [&"PIN_3", &"PIN_2"]
const PARTS := [
	[&"umbilical", &"cable", B.UMB_C, Vector3(0.155, 0.32, 0.15), Vector3(0, 0, -0.005)],
	[&"antenna", &"metal", B.ANTENNA, Vector3(0.07, 0.50, 0.07), Vector3(0, 0.25, 0)],
	[&"dome", &"glass", B.HEAD, Vector3(0.150, 0.075, 0.150), Vector3(0, 0.222, 0.0)],
	[&"battery", &"metal", B.CHEST, Vector3(0.17, 0.22, 0.05), Vector3(0, 0.21, 0.155)],
	[&"optics", &"glass", B.HEAD, Vector3(0.215, 0.10, 0.06), Vector3(0, 0.12, -0.130)],
	[&"head", &"armor", B.HEAD, Vector3(0.215, 0.125, 0.22), Vector3(0, 0.120, 0.010)],
	[&"armour", &"armor", B.CHEST, Vector3(0.38, 0.40, 0.25), Vector3(0, 0.23, 0)],
	[&"armour", &"armor", B.PELVIS, Vector3(0.28, 0.20, 0.20), Vector3(0, 0.03, 0)],
	[&"armour", &"armor", B.THIGH_L, Vector3(0.13, 0.42, 0.14), Vector3(0, -0.24, 0)],
	[&"armour", &"armor", B.THIGH_R, Vector3(0.13, 0.34, 0.14), Vector3(0, -0.20, -0.01)],
	[&"armour", &"armor", B.SHIN_L, Vector3(0.11, 0.42, 0.12), Vector3(0, -0.23, 0)],
	[&"armour", &"armor", B.SHIN_R, Vector3(0.11, 0.38, 0.11), Vector3(0, -0.25, -0.01)],
	[&"armour", &"armor", B.FARM_L, Vector3(0.09, 0.30, 0.09), Vector3(0, -0.15, 0)],
	[&"armour", &"armor", B.FARM_R, Vector3(0.09, 0.30, 0.09), Vector3(0, -0.15, 0)],
]
const SALVAGE := [
	{kind = &"wire", bone = B.UMB_C, at = Vector3(0, 0, 0.03), label = "Take the copper", hide = [B.UMB_C]},
	{kind = &"battery", bone = B.CHEST, at = Vector3(0, 0.21, 0.17), label = "Take the cell pack", hide = [B.BATTERY]},
	{kind = &"hydraulic", bone = B.HIP_CYL_L, at = Vector3(0, -0.12, 0.02), label = "Take the actuator", hide = [B.HIP_CYL_L, B.HIP_ROD_L]},
	{kind = &"optic", bone = B.HEAD, at = Vector3(B.OPTIC_X, 0.122, -0.16), label = "Take the optic", hide = [B.OPTIC]},
	{kind = &"carbon", bone = B.CHEST, at = Vector3(0.10, 0.30, -0.14), label = "Take the plate", hide = [B.PLATE]},
	{kind = &"antenna", bone = B.ANTENNA, at = Vector3(0, 0.18, 0), label = "Take the antenna", hide = [B.ANTENNA]},
]

# ---- contract
var kind: StringName = &"hunter"
var state: StringName = &"patrol"
var alive := true
var downed := false
var suspicion := 0.0

var m: Node3D                        # machines.gd
var rig: Rig
var unit := 1                        # number, for the log and the voice's pitch
var active := false

# ---- moving
var pos := Vector3.ZERO
var yaw := 0.0
var speed := 0.0
var accel := 0.0
var velocity := Vector3.ZERO
var path := PackedVector3Array()
var path_i := 0
var goal := Vector3.INF
var goal_speed := WALK
var goal_near := 0.6
var face := Vector3.INF              # stand and turn to this
var _wish := 0.0
var _side := Vector3.ZERO            # push away from trunks and other units
var _stuck := 0.0
var _repath := 0.0

# ---- knowing
var last_known := Vector3.INF
var last_sure := -100.0              # when the lidar last had him
var last_heard := -100.0
var cause: StringName = &""          # "shape|sound|track|impact|radio"
var lidar_t := 0.0                   # progress of the sweep, over 1 is the pause
var lidar_dir := 1.0
var lidar_on := false
var lidar_el := 0.0

# ---- doing
var order := {}                      # current order {what, args}
var duty := {what = &"wander", args = {}}      # what it returns to
var script_mode := false
var first_encounter := false
var asleep := false
var t_state := 0.0
var _think := 0.0
var _since := 0.0
var _stage := 0
var _stage_t := 0.0
var _route_i := 0
var _pause := 0.0
var _search: Array[Vector3] = []
var _search_i := 0
var _search_r := 8.0
var _track_abs := -1.0
var _track_done := -1.0
var _track_t := 0.0
var _spoke := {}
var _pin_line := 0
var _pin_next := 0.5
var _pins := 0
var _strike := -1.0
var _home := Vector3.ZERO
var _notice_gap := 0.0
var line_off := false                # told to hold the line
var line_s := 0.0

# ---- broken
var blind := false
var mute := false
var crippled := 0                    # how many times
var down_left := 0.0
var down_total := REBOOT
var stun := 0.0
var blows := 0.0
var died_at := -1.0
var found := false                   # wreck already reported by others
var spilled := 0.0
var _next_twitch := 0.0
var _rising := false
var _lines_down := 0
var oiled := 0.0

# ---- parts in the scene
var bodies: Array[AnimatableBody3D] = []
var meshes: Array[MeshInstance3D] = []
var glow: MeshInstance3D
var fan: Node3D                      # sits in the dome, looks along the sweep
var handles: Array = []
var _lod := -1
var _rig_t := 0.0
var _distance := 0.0
var _optic := 1.0
var _optic_to := 1.0
var _seed := 0.0
var now := 0.0


func build(manager: Node3D, res: Dictionary) -> void:
	m = manager
	rig = Rig.new()
	rig.host = self
	rig.skel = RenderingServer.skeleton_create()
	RenderingServer.skeleton_allocate_data(rig.skel, B.COUNT)
	for i in 3:
		var mi := MeshInstance3D.new()
		mi.mesh = res.hunter[i]
		mi.material_override = res.material
		mi.custom_aabb = AABB(Vector3(-2.2, -1.2, -2.2), Vector3(4.4, 3.8, 4.4))
		mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
		mi.visible = false
		mi.top_level = true
		if i == 2:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		meshes.append(mi)
	glow = MeshInstance3D.new()
	glow.mesh = res.optic_glow
	glow.material_override = res.glow
	glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glow.custom_aabb = AABB(Vector3.ONE * -0.6, Vector3.ONE * 1.2)
	glow.top_level = true
	add_child(glow)
	fan = Node3D.new()
	fan.top_level = true
	add_child(fan)
	for p: Array in PARTS:
		var b := AnimatableBody3D.new()
		b.sync_to_physics = false
		b.top_level = true
		b.collision_layer = Defs.L_MACHINE
		b.collision_mask = 0
		b.set_meta("zone", p[0])
		b.set_meta("surface", p[1])
		b.set_meta("hit_owner", self)
		var c := CollisionShape3D.new()
		var s := BoxShape3D.new()
		s.size = p[3]
		c.shape = s
		c.position = p[4]
		b.add_child(c)
		add_child(b)
		bodies.append(b)
	for d: Dictionary in SALVAGE:
		var h := Salvage.new()
		h.setup(self, d)
		handles.append(h)
	_park()


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		if rig and rig.skel.is_valid():
			RenderingServer.free_rid(rig.skel)
		for h in handles:
			if is_instance_valid(h) and not h.is_inside_tree():
				h.free()


## Meshes take the skeleton once they are in the tree.
func bind() -> void:
	for mi in meshes:
		RenderingServer.instance_attach_skeleton(mi.get_instance(), rig.skel)


func _park() -> void:
	active = false
	visible = false
	for b in bodies:
		b.collision_layer = 0
	for h in handles:
		if h.get_parent():
			h.get_parent().remove_child(h)


func retire() -> void:
	if state == &"pin":
		_let_go(false)
	_lidar(false)
	alive = false
	_park()


func start(at: Vector3, opts: Dictionary) -> void:
	active = true
	alive = true
	visible = true
	downed = false
	state = &"patrol"
	suspicion = 0.0
	pos = at
	yaw = float(opts.get("yaw", randf() * TAU))
	if opts.has("face"):
		var d: Vector3 = opts.face - at
		yaw = atan2(-d.x, -d.z)
	speed = 0.0
	accel = 0.0
	velocity = Vector3.ZERO
	path = PackedVector3Array()
	goal = Vector3.INF
	face = Vector3.INF
	last_known = Vector3.INF
	last_sure = -100.0
	last_heard = -100.0
	cause = &""
	lidar_t = randf()
	lidar_on = false
	order = {}
	script_mode = bool(opts.get("script", false))
	first_encounter = bool(opts.get("first", false))
	asleep = bool(opts.get("asleep", false))
	t_state = 0.0
	_think = randf() * 0.1
	_stage = 0
	_stage_t = 0.0
	_route_i = 0
	_pause = 0.0
	_search.clear()
	_track_abs = -1.0
	_track_done = -1.0
	_spoke.clear()
	_pins = 0
	_strike = -1.0
	_notice_gap = 0.0
	_home = at
	line_off = false
	blind = false
	mute = false
	crippled = 0
	down_left = 0.0
	stun = 0.0
	blows = 0.0
	died_at = -1.0
	found = false
	_rising = false
	oiled = 0.0
	spilled = 0.0
	_optic = 0.0
	_seed = randf()
	_lod = -1
	for i in PARTS.size():
		bodies[i].collision_layer = Defs.L_MACHINE
	for h in handles:
		h.reset()
		if h.get_parent():
			h.get_parent().remove_child(h)
	for mi in meshes:
		mi.set_instance_shader_parameter(&"seed", _seed)
		mi.set_instance_shader_parameter(&"dent", 0.0)
		mi.set_instance_shader_parameter(&"soot", 0.0)
	rig.reset()
	pos.y = rig._base
	if opts.has("route") and opts.route.size() > 0:
		duty = {what = &"patrol", args = {route = opts.route}}
	elif kind == &"sentry" or opts.get("sentry", false):
		duty = {what = &"post", args = {pos = at, yaw = yaw}}
	else:
		duty = {what = &"wander", args = {pos = at, radius = float(opts.get("ring", 45.0))}}
	_pose(0.0)


# ================================================================================================== what others may ask

func order_to(what: StringName, args: Dictionary) -> void:
	if not alive:
		return
	asleep = false
	order = {what = what, args = args}
	_stage = 0
	_stage_t = 0.0
	_route_i = 0
	_pause = 0.0
	goal = Vector3.INF
	face = Vector3.INF
	match what:
		&"patrol":
			duty = order
			order = {}
			if not (state in [&"down", &"attack", &"pin"]): _go_state(&"patrol")
		&"post":
			duty = order
			order = {}
			if not (state in [&"down", &"attack", &"pin"]): _go_state(&"patrol")
		&"search":
			if not (state in [&"down", &"attack", &"pin"]):
				last_known = args.get("pos", pos)
				cause = &"radio"
				_plan_search(last_known, float(args.get("radius", 14.0)))
				_go_state(&"search")
		_:
			if not (state in [&"down", &"attack", &"pin"]): _go_state(&"patrol")


func can_talk() -> bool:
	return alive and not mute and state != &"down"


## Top of the snow or whatever is solid there, and how deep the foot goes in: [Vector3, float].
func ground(at: Vector3) -> Array:
	return m.ground(at, pos.y + 1.25, _distance < 75.0)


func stepped(i: int, at: Vector3, dir: Vector3, weight: float) -> void:
	m.footfall(self, i, at, dir, weight, _distance)
	# the only way to find a man who is wholly under the snow
	var s: RefCounted = m.senses
	if s.here and s.buried > 0.5 and not script_mode and not s.inside:
		var a := Vector2(s.head.x, s.head.z)
		var b := Vector2(s.feet.x, s.feet.z)
		var p := Vector2(at.x, at.z)
		if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < 0.42 and absf(at.y - s.chest.y) < 1.2:
			_see(1.0, s.chest)
			suspicion = 1.0


func crashed(at: Vector3) -> void:
	m.crash(self, at)


# ================================================================================================== every frame

func step(dt: float, t: float, eye: Vector3) -> void:
	now = t
	t_state += dt
	_distance = eye.distance_to(pos)
	if state == &"dead":
		if rig.mode != Rig.STILL:
			_rig(dt)
		_oil(dt)
		return
	if stun > 0.0:
		stun -= dt
		rig.stiff = stun
		if stun <= 0.0:
			_optic_to = 1.0
			if state != &"down":
				_say(&"RESTORED")
	if state == &"down":
		_down(dt)
	elif stun > 0.0:
		speed = move_toward(speed, 0.0, dt * 6.0)
		_optic_to = 0.25 if fmod(t * 7.0, 1.0) < 0.4 else 0.0
	else:
		_think += dt
		_since += dt
		if _think >= 0.1:
			_think = fmod(_think, 0.1)
			_decide(_since)
			_since = 0.0
		if not asleep and not blind:
			_sweep(dt)
		if state == &"pin":
			_hold(dt)
		if _strike >= 0.0:
			_striking(dt)
		_move(dt)
	_optic = move_toward(_optic, 0.06 if asleep else _optic_to, dt * 6.0)
	_oil(dt)
	_rig(dt)


func _rig(dt: float) -> void:
	_rig_t += dt
	var every := 0.0
	if _distance > 110.0: every = 0.11
	elif _distance > 60.0: every = 0.045
	elif _distance > 28.0: every = 0.02
	if _rig_t < every:
		return
	var step_t := minf(_rig_t, 0.15)
	_rig_t = 0.0
	_pose(step_t)


func _pose(dt: float) -> void:
	var lod := 0 if _distance < 14.0 else (1 if _distance < 42.0 else 2)
	if _distance > 13.0 and _lod == 0 and _distance < 15.0: lod = 0
	rig.detail = 2 if lod < 2 else 1
	rig.spin = fposmod(rig.spin + dt * (31.0 if lidar_on else 2.0) * (0.0 if blind or not alive else 1.0), TAU)
	if dt > 0.0 or rig.mode == Rig.WALK:
		rig.step(dt)
	if rig.mode == Rig.WALK:
		pos.y = rig._base
	position = pos
	rotation = Vector3(0, yaw, 0)
	rig.commit(pos, B.COUNT)
	if lod != _lod:
		_lod = lod
		for i in 3:
			meshes[i].visible = i == lod
	meshes[lod].position = pos
	meshes[lod].set_instance_shader_parameter(&"lamp", _optic)
	var lit := _optic > 0.03
	if glow.visible != lit:
		glow.visible = lit
	if lit:
		glow.transform = rig.hea
		glow.set_instance_shader_parameter(&"glow", _optic * (0.0 if rig.gone.has(B.OPTIC) else 1.0))
	if lidar_on:
		# the flat fan, tilted to where the sweep is; the meta is for whoever wants to draw it exactly
		fan.set_meta(&"lidar_el", lidar_el)
		fan.transform = Transform3D(rig.hea.basis * Basis(Vector3.RIGHT, lidar_el), rig.dome())
	if _distance < 90.0:
		for i in PARTS.size():
			bodies[i].transform = rig.bone[PARTS[i][2]]


# ================================================================================================== moving

func _go(to: Vector3, v: float, near := 0.6) -> void:
	face = Vector3.INF
	goal_speed = v
	goal_near = near
	if goal == Vector3.INF or goal.distance_squared_to(to) > 0.6 or path.is_empty():
		goal = to
		_find_path()


func _halt() -> void:
	goal = Vector3.INF
	path = PackedVector3Array()


func _find_path() -> void:
	path = m.path(pos, goal)
	path_i = 0
	_repath = 0.0
	_stuck = 0.0
	while path_i < path.size() - 1 and Vector2(path[path_i].x - pos.x, path[path_i].z - pos.z).length() < 0.7:
		path_i += 1


func arrived() -> bool:
	return goal == Vector3.INF


func _move(dt: float) -> void:
	var target_yaw := yaw
	var want := 0.0
	if goal != Vector3.INF and state != &"pin":
		if path_i >= path.size():
			_halt()
		else:
			var p := path[path_i]
			var d := Vector2(p.x - pos.x, p.z - pos.z)
			var last := path_i == path.size() - 1
			if d.length() < (goal_near if last else 0.55):
				path_i += 1
				if last:
					_halt()
			else:
				target_yaw = atan2(-d.x, -d.y)
				want = goal_speed * (0.72 if crippled > 0 else 1.0)
				if last and goal_speed < 2.0:
					want = minf(want, 0.35 + d.length() * 1.1)
	elif face != Vector3.INF:
		var d := face - pos
		if d.x * d.x + d.z * d.z > 0.04:
			target_yaw = atan2(-d.x, -d.z)
	if _side != Vector3.ZERO and want > 0.0:
		var dir := (Basis(Vector3.UP, target_yaw) * Vector3.FORWARD + _side).normalized()
		target_yaw = atan2(-dir.x, -dir.z)
	var err := wrapf(target_yaw - yaw, -PI, PI)
	var rate := (1.5 if goal_speed < 2.0 else 2.9) if want > 0.0 else 1.25
	if want == 0.0 and absf(err) < 0.05:
		err = 0.0
	yaw = wrapf(yaw + clampf(err * 3.5, -rate, rate) * dt, -PI, PI)
	want *= clampf(1.25 - absf(err) * 0.95, 0.0, 1.0)
	# deep snow is work
	var sunk: float = (rig.sink[0] + rig.sink[1]) * 0.5
	want *= 1.0 - 0.55 * clampf(sunk / 0.34, 0.0, 1.0)
	var before := speed
	speed = move_toward(speed, want, dt * (3.6 if want > 2.0 else (1.5 if want > speed else 2.4)))
	accel = lerpf(accel, (speed - before) / maxf(dt, 0.001), clampf(dt * 8.0, 0.0, 1.0))
	velocity = Basis(Vector3.UP, yaw) * Vector3.FORWARD * speed
	pos += velocity * dt
	if goal != Vector3.INF and speed < want * 0.25 + 0.05:
		_stuck += dt
	_repath += dt


## Trunks and other units, a few times a second.
func _around() -> void:
	_side = Vector3.ZERO
	if speed < 0.1 and goal == Vector3.INF:
		return
	var fwd := Basis(Vector3.UP, yaw) * Vector3.FORWARD
	for t: Vector3 in m.trees(pos + fwd * 0.8, 1.7):
		var d := t - pos
		d.y = 0.0
		var l := d.length()
		if l > 0.01 and d.dot(fwd) > -0.1:
			var lateral := d - fwd * d.dot(fwd)
			if lateral.length() < 0.75:
				var away := -lateral.normalized() if lateral.length() > 0.02 else fwd.cross(Vector3.UP)
				_side += away * (0.85 - lateral.length()) * clampf(2.0 - l, 0.0, 1.2)
				if l < 0.5:
					pos -= d / l * (0.5 - l) * 0.5
	for o: Node3D in m.hunters:
		if o == self or not o.active:
			continue
		var d: Vector3 = o.pos - pos
		d.y = 0.0
		var l := d.length()
		if l < 2.4 and l > 0.01:
			_side -= d / l * (2.4 - l) * 0.5


# ================================================================================================== senses

## The visible sweep: a flat fan of light sinking from above his head to the ground in front of the unit. What it passes over,
## it measures. Between two sweeps it knows nothing new.
func _sweep(dt: float) -> void:
	var length := 2.3
	var rest := 1.5
	match state:
		&"suspicious": length = 0.95; rest = 0.25
		&"search": length = 1.5; rest = 0.5
		&"follow": length = 1.8; rest = 0.9
		&"attack": length = 0.42; rest = 0.05
		&"pin": length = 1.2; rest = 0.6
	var before := lidar_t
	lidar_t += dt / length
	if lidar_t >= 1.0:
		if before < 1.0:
			_lidar(false)
		if lidar_t >= 1.0 + rest / length:
			lidar_t = 0.0
			lidar_dir = -lidar_dir if state != &"patrol" else 1.0
			_lidar(true)
		else:
			return
	elif not lidar_on:
		_lidar(true)
	var a := lerpf(EL_TOP, EL_LOW, clampf(before, 0.0, 1.0) if before < 1.0 else 0.0)
	var b := lerpf(EL_TOP, EL_LOW, clampf(lidar_t, 0.0, 1.0))
	if lidar_dir < 0.0:
		var s := EL_TOP + EL_LOW
		a = s - a
		b = s - b
	lidar_el = b
	var k: RefCounted = m.senses
	if not k.here:
		return
	var l: Vector3 = rig.hea.affine_inverse() * k.chest - B.DOME
	var flat := Vector2(l.x, l.z).length()
	if flat > 0.9 and absf(atan2(l.x, -l.z)) > FAN:
		return
	var el := clampf(atan2(l.y, flat), EL_LOW + 0.02, EL_TOP - 0.02)
	if (el - a) * (el - b) > 0.0 or a == b:
		return
	var sure: float = k.lidar(rig.dome())
	if sure > 0.02:
		_see(sure, k.chest)


func _lidar(on: bool) -> void:
	if on != lidar_on:
		lidar_on = on
		Events.lidar_sweep.emit(self, on)
		Game.ask(Game.atmosphere, &"lidar_fan", [fan, on and _distance < 70.0, FAN, 24.0])


func _see(sure: float, at: Vector3) -> void:
	if script_mode:
		suspicion = minf(suspicion + 0.25 * sure, 0.9)
		return
	var gain := {&"patrol": 0.55, &"follow": 0.6, &"suspicious": 0.5, &"search": 0.6, &"attack": 1.0}.get(state, 0.4) as float
	suspicion = minf(suspicion + gain * sure, 1.0)
	if sure > 0.12 or state == &"attack":
		last_known = at
		last_sure = now
		cause = &"shape"


func heard(at: Vector3, radius: float, source: StringName) -> void:
	if not alive or state in [&"down", &"dead", &"pin"] or stun > 0.0:
		return
	var keen := 1.25 if speed < 0.2 else (1.0 if speed < 2.0 else 0.6)
	if blind:
		keen *= 1.35
	var level: float = m.senses.hear(rig.hea.origin, at, radius, keen)
	if level <= 0.0:
		return
	if asleep:
		if level > 0.75 and source != &"branch":
			wake()
		return
	var weight: float = {&"step": 0.30, &"dig": 0.35, &"twang": 0.80, &"clang": 0.60, &"voice": 0.75, &"hatch": 0.40, &"branch": 0.14, &"teeth": 0.25}.get(source, 0.3)
	var gain := weight * (0.35 + 0.65 * level)
	if script_mode:
		suspicion = minf(suspicion + gain * 0.5, 0.9)
		return
	var top := 0.95 if not blind else 1.0
	if suspicion < top:
		suspicion = minf(suspicion + gain, top)
	last_heard = now
	if now - last_sure > 1.5:
		var off := rig.hea.origin.distance_to(at) * 0.16 * (1.0 - level)
		last_known = at + Vector3(randf_range(-off, off), 0, randf_range(-off, off))
		cause = &"sound"


func wake() -> void:
	if asleep:
		asleep = false
		suspicion = maxf(suspicion, 0.35)


# ================================================================================================== deciding, ten times a second

func _decide(dt: float) -> void:
	if asleep:
		if m.level >= 2:
			wake()
		return
	var k: RefCounted = m.senses
	_around()
	if k.here and k.noise > 0.0 and not script_mode:
		var r: float = k.noise * (1.0 - 0.85 * k.sealed if k.inside else 1.0)
		var level: float = k.hear(rig.hea.origin, k.head, r, 1.25 if speed < 0.2 else 0.8)
		if level > 0.0 and state != &"pin":
			suspicion = minf(suspicion + level * 0.55 * dt, 0.95)
			if now - last_sure > 1.5:
				last_known = k.head
				last_heard = now
				cause = &"sound"
	if now - maxf(last_sure, last_heard) > 1.0:
		var fade := 0.03 if state == &"patrol" else (0.055 if state != &"attack" else 0.12)
		suspicion = maxf(suspicion - fade * dt, 0.0)
	rig.alertness = lerpf(rig.alertness, {&"patrol": 0.1, &"follow": 0.35, &"suspicious": 0.6, &"search": 0.5, &"attack": 1.0, &"pin": 0.5}.get(state, 0.2), 0.2)
	_optic_to = {&"patrol": 0.55, &"follow": 0.75, &"suspicious": 1.1, &"search": 0.9, &"attack": 1.6, &"pin": 1.3}.get(state, 0.6)
	if state != &"pin" and state != &"attack":
		if suspicion >= 1.0 and not script_mode and last_known != Vector3.INF:
			_go_state(&"attack")
			return
		if suspicion >= 0.22 and state in [&"patrol", &"follow"] and not script_mode and last_known != Vector3.INF and _notice_gap <= 0.0:
			_go_state(&"suspicious")
			return
	_notice_gap -= dt
	if _stuck > 2.5 and goal != Vector3.INF:
		_find_path()
		pos += rig.pel.basis.x * randf_range(-0.2, 0.2)
	match state:
		&"patrol": _patrol(dt)
		&"follow": _follow(dt)
		&"suspicious": _suspicious(dt)
		&"search": _searching(dt)
		&"attack": _attack(dt)


func _go_state(s: StringName) -> void:
	if s == state:
		return
	var before := state
	state = s
	t_state = 0.0
	_stage = 0
	_stage_t = 0.0
	rig.look = Vector3.INF
	rig.look_yaw = 0.0
	rig.look_pitch = -0.06
	rig.look_rate = 2.6
	rig.crouch_to = 0.0
	rig.arm_raise = [0.0, 0.0]
	rig.lean_to = 0.0
	match s:
		&"patrol":
			_halt()
		&"suspicious":
			_halt()
			face = last_known
			lidar_t = 1.0
			_say({&"sound": &"SOUND", &"impact": &"IMPACT"}.get(cause, &"SHAPE" if randf() < 0.5 else &"ANOMALY"))
		&"attack":
			_say(&"CONTACT")
			_strike = -1.0
			if not mute:
				m.contact(self, last_known)
		&"search":
			_halt()
	Events.machine_state.emit(self, s, before)


func _say(line: StringName, gap := 9.0) -> float:
	if now - float(_spoke.get(line, -100.0)) < gap:
		return 0.0
	var seconds: float = m.say(self, line)
	if seconds > 0.0:
		_spoke[line] = now
	return seconds


## Look left, ahead, right, ahead: each held long enough for one sweep.
func _scan_head(width := 0.62, beat := 2.0) -> void:
	var i := int(now / beat + _seed * 4.0) % 4
	rig.look = Vector3.INF
	rig.look_yaw = [width, 0.0, -width, 0.0][i]


func _patrol(dt: float) -> void:
	var o: Dictionary = order if not order.is_empty() else duty
	var a: Dictionary = o.args
	if _pause > 0.0:
		_pause -= dt
		_scan_head(0.95, 1.7)
		return
	match o.what:
		&"patrol":
			_scan_head()
			var r: PackedVector3Array = a.route
			if r.is_empty():
				duty = {what = &"wander", args = {pos = pos, radius = 45.0}}
			elif arrived():
				if _stage == 1:
					_stage = 0
					_route_i += 1
					if _route_i >= r.size():
						_route_i = 0
					_pause = randf_range(2.0, 4.5) if r.size() < 12 or _route_i % 4 == 0 else 0.0
				else:
					_stage = 1
					_go(r[_route_i % r.size()], WALK, 1.0)
		&"wander":
			_scan_head()
			if arrived():
				if _stage == 1:
					_stage = 0
					_pause = randf_range(3.0, 6.0)
				else:
					_stage = 1
					_go(m.random_point(a.get("pos", _home), float(a.get("radius", 45.0))), WALK, 1.0)
		&"post":
			var home: Vector3 = a.get("pos", _home)
			if Vector2(home.x - pos.x, home.z - pos.z).length() > 1.2:
				_scan_head()
				if arrived():
					_go(home, WALK, 0.5)
				return
			# four quarters, six seconds each, always the same way round. It can be learned.
			var q := int(now / 6.0) % 4
			var h := float(a.get("yaw", 0.0)) - q * PI * 0.5
			face = pos + Basis(Vector3.UP, h) * Vector3.FORWARD * 5.0
			rig.look = Vector3.INF
			rig.look_yaw = 0.42 if fmod(now, 6.0) < 3.0 else -0.42
			rig.look_rate = 1.4
			if q == 0 and fmod(now, 96.0) < 0.2:
				_say(&"POST_HELD", 60.0)
		&"goto":
			_scan_head()
			if _stage == 0:
				_stage = 1
				_go(a.pos, float(a.get("speed", WALK)), float(a.get("near", 0.6)))
			elif arrived():
				if a.has("facing"): face = pos + a.facing * 5.0
				elif a.has("face"): face = a.face
				_stage_t += dt
				if _stage_t > float(a.get("hold", a.get("scan", 0.0))):
					_finish(&"goto")
		&"stand_on_roof":
			_roof(dt, a)
		&"leave":
			_scan_head()
			if _stage == 0:
				_stage = 1
				_say(&"RETURNING", 40.0)
				_go(a.get("pos", m.edge(pos)), WALK, 3.0)
			elif arrived():
				_finish(&"leave")
				m.dismiss(self)
			elif _distance > 90.0 and t_state > 20.0:
				m.dismiss(self)
		&"line":
			_line(dt, a)
		_:
			_finish(o.what)
	if order.is_empty() and not script_mode and _pause <= 0.0:
		_sniff(dt)


func _finish(what: StringName) -> void:
	order = {}
	_stage = 0
	_stage_t = 0.0
	if what == &"goto" or what == &"stand_on_roof":
		if script_mode or duty.what == &"wander":
			duty = {what = &"post" if script_mode else &"wander", args = {pos = pos, yaw = yaw, radius = 40.0}}
	order_done.emit(what)


## It stops over the hollow, listens, and says what it always says.
func _roof(dt: float, a: Dictionary) -> void:
	var at: Vector3 = a.get("pos", m.site(&"dugout").origin)
	if _stage == 0:
		_scan_head()
		_go(at, WALK, 0.35)
		_stage = 1
	elif _stage == 1:
		_scan_head(0.4)
		if arrived():
			_stage = 2
			_stage_t = 0.0
			if a.has("face"): face = a.face
	else:
		var was := _stage_t
		_stage_t += dt
		rig.look = Vector3.INF
		rig.look_yaw = 0.9 * sin(_stage_t * 0.55)
		rig.look_pitch = -0.55 if fmod(_stage_t, 9.0) > 5.0 else -0.1
		if not script_mode:          # in a script Camp has the words
			if was < 1.6 and _stage_t >= 1.6: _say(&"PROXIMITY", 0.0)
			if was < 7.0 and _stage_t >= 7.0: _say(&"SURRENDER", 0.0)
			if was < 17.0 and _stage_t >= 17.0: _say(&"LISTENING", 0.0)
		if _stage_t > float(a.get("seconds", 30.0)):
			_say(&"DISMISSED")
			_finish(&"stand_on_roof")


# ---------------------------------------------------------------- tracks

func _sniff(dt: float) -> void:
	_track_t -= dt
	if _track_t > 0.0 or not m.senses.tracks:
		return
	_track_t = 0.5
	var best := {}
	for t: Dictionary in m.tracks(pos, 3.6):
		var born: float = now - t.age
		if t.strength > 0.25 and t.age < 260.0 and born > _track_done + 1.0 and (best.is_empty() or t.age < best.age):
			best = t
	if not best.is_empty():
		_track_abs = now - best.age
		last_known = best.pos
		cause = &"track"
		_go_state(&"follow")
		_say(&"TRACK_FOUND", 30.0)
		face = best.pos


func _follow(dt: float) -> void:
	if t_state < 1.6:
		# stops, looks at the print
		_halt()
		face = last_known
		rig.look = last_known
		rig.crouch_to = 0.12
		return
	rig.crouch_to = 0.0
	_scan_head(0.35, 1.5)
	rig.look_pitch = -0.22
	_track_t -= dt
	if _track_t > 0.0 and not arrived():
		return
	_track_t = 0.35
	var next := {}
	var far := {}
	for t: Dictionary in m.tracks(pos, 5.0):
		var born: float = now - t.age
		if born <= _track_abs + 0.05 or t.strength < 0.12:
			continue
		var flat := Vector2(t.pos.x - pos.x, t.pos.z - pos.z).length()
		if flat < 2.6:
			if far.is_empty() or born > now - far.age:
				far = t
		elif next.is_empty() or born < now - next.age:
			next = t
	var pick: Dictionary = far if next.is_empty() else next
	if pick.is_empty():
		if arrived():
			_track_done = maxf(_track_abs, now - 40.0) if _track_abs > 0.0 else now
			_say(&"TRACK_LOST")
			_plan_search(last_known, 9.0)
			_go_state(&"search")
		return
	_track_abs = now - pick.age
	last_known = pick.pos
	face = Vector3.INF
	goal = last_known
	goal_speed = FOLLOW
	goal_near = 0.9
	path = PackedVector3Array([last_known])
	path_i = 0
	_stuck = 0.0


# ---------------------------------------------------------------- something was there

func _suspicious(dt: float) -> void:
	_stage_t += dt
	rig.look = last_known + Vector3(0, 0.5, 0)
	rig.arm_raise = [0.55, 0.0]
	rig.lean_to = 0.05
	if _stage == 0:
		face = last_known
		if _stage_t > 2.4 and (now - last_sure > 1.2):
			if suspicion < 0.2:
				_say(&"DISMISSED")
				_notice_gap = 2.0
				_go_state(&"patrol")
				return
			_stage = 1
			_go(last_known, WALK, 4.5 if cause == &"sound" else 3.0)
	elif arrived() or t_state > 45.0:
		_plan_search(last_known, 8.0)
		_go_state(&"search")
	elif now - last_sure < 0.5 or now - last_heard < 0.3:
		# it moved again: stand still and measure
		_stage = 0
		_stage_t = 0.8
		_halt()


## Where would a man lie? Behind the trunks as seen from here, in the holes he dug, and under any roof.
func _plan_search(around: Vector3, radius: float) -> void:
	_search.clear()
	_search_i = 0
	_search_r = radius
	_search.append(around)
	var spots: Array = []
	for t: Vector3 in m.trees(around, radius):
		var away := t - pos
		away.y = 0.0
		if away.length() < 1.0:
			continue
		var p := t + away.normalized() * 1.3
		spots.append([around.distance_to(p) + randf() * radius * 0.5, p])
	for k in 5:
		var p: Vector3 = around + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)) * radius * 0.8
		if m.hole(p) > 0.25:
			spots.append([0.0, p])
	spots.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	for s: Array in spots.slice(0, 4):
		_search.append(s[1])
	while _search.size() < 4:
		_search.append(m.random_point(around, radius))
	var roof: Vector3 = m.site(&"dugout").origin
	if m.has_site and Vector2(roof.x - around.x, roof.z - around.z).length() < radius + 3.0:
		_search.insert(1, roof)
	# shortest way round from the first
	for i in range(1, _search.size() - 1):
		var best := i
		for j in range(i, _search.size()):
			if _search[j].distance_squared_to(_search[i - 1]) < _search[best].distance_squared_to(_search[i - 1]):
				best = j
		var s := _search[i]
		_search[i] = _search[best]
		_search[best] = s


func _searching(dt: float) -> void:
	rig.arm_raise = [0.35, 0.0]
	if _pause > 0.0:
		_pause -= dt
		_scan_head(0.9, 1.15)
		rig.look_pitch = -0.2
		return
	if _stage == 0:
		if _search_i >= _search.size() or t_state > 110.0:
			_say(&"SECTOR_CLEAR" if order.get("what", &"") == &"search" else &"SEARCH_END")
			order_done.emit(&"search")
			if not order.is_empty() and order.what == &"search":
				order = {}
			suspicion = minf(suspicion, 0.2)
			_notice_gap = 1.0
			last_known = Vector3.INF
			_go_state(&"patrol")
			return
		_stage = 1
		_go(_search[_search_i], RUN * 0.75 if _search_i == 0 and cause != &"track" and _distance > 45.0 else WALK * 1.1, 0.8)
	elif arrived():
		if _search_i == 0:
			_say(&"SEARCH_BEGIN", 30.0)
		_search_i += 1
		_stage = 0
		_pause = randf_range(1.8, 3.2)
	else:
		rig.look = _search[_search_i] + Vector3(0, 0.4, 0)
	# something new while looking
	if now - last_heard < 0.2 and suspicion > 0.5 and last_known.distance_to(_search[mini(_search_i, _search.size() - 1)]) > 4.0 and t_state > 3.0:
		_go_state(&"suspicious")
	elif t_state > 4.0 and now - last_sure > 3.0:
		_sniff(dt)


# ---------------------------------------------------------------- the line

func _line(dt: float, a: Dictionary) -> void:
	var from: Vector3 = a.from
	var to: Vector3 = a.to
	var dir := to - from
	dir.y = 0.0
	var length := dir.length()
	dir /= maxf(length, 0.01)
	rig.look_pitch = -0.35
	rig.look = Vector3.INF
	rig.look_yaw = 0.3 * sin(now * 0.8 + unit)
	line_s = (pos - from).dot(dir)
	if _stage == 0:
		_go(from, WALK * 1.15, 0.8)
		_stage = 1
	elif _stage == 1:
		if arrived():
			_stage = 2
			face = to
	elif _stage == 2:
		# formed up, waiting for the others
		face = pos + dir * 5.0
		if m.line_ready(self):
			_stage = 3
			_stage_t = 0.0
	elif _stage == 3:
		if line_s >= length - 1.0:
			_finish(&"line")
			return
		if line_off or line_s > m.line_front(self) + 1.6:
			_halt()
			face = pos + dir * 5.0
		elif arrived():
			# to the next sounding
			_stage_t += dt
			rig.crouch_to = 0.35 if _stage_t < 1.1 else 0.0
			rig.arm_raise = [0.45, 0.0]
			rig.probe_to = 1.0 if _stage_t > 0.25 and _stage_t < 0.95 else 0.0
			if _stage_t >= 0.8 and _stage_t - dt < 0.8:
				var at := rig.hand[0].origin as Vector3
				m.probe(self, Vector3(at.x, pos.y, at.z))
			if _stage_t > 1.2 and not line_off:
				_stage_t = 0.0
				var p := from + dir * minf(line_s + 2.6, length)
				goal = p
				path = PackedVector3Array([p])
				path_i = 0
				goal_speed = WALK
				goal_near = 0.5
				_stuck = 0.0


# ================================================================================================== attack

func _attack(dt: float) -> void:
	var k: RefCounted = m.senses
	rig.look = last_known + Vector3(0, 0.35, 0)
	rig.arm_raise = [0.8, 0.45]
	rig.probe_to = 1.0 if pos.distance_to(last_known) < 7.0 else 0.4
	var flat := Vector2(last_known.x - pos.x, last_known.z - pos.z).length()
	var fresh := now - last_sure < 1.1
	# up close the optics are enough, if there is a clear line
	if k.here and pos.distance_to(k.feet) < 3.2 and not blind and k.buried < 0.9 and not (k.inside and k.sealed > 0.6) and k.sight(rig.dome(), k.chest) > 0.3:
		last_known = k.chest
		last_sure = now
		fresh = true
		suspicion = 1.0
	if _strike >= 0.0:
		return
	if not k.here:
		_go_state(&"search")
		_plan_search(pos, 8.0)
		return
	if flat < 12.0 and t_state > 1.5:
		_say(&"SURRENDER" if _pins == 0 else &"THANKS", 25.0)
	elif flat > 14.0 and t_state > 4.0:
		_say(&"DO_NOT_RUN", 20.0)
	if flat < 1.75 and (fresh or blind and now - last_heard < 1.0) and absf(k.chest.y - pos.y) < 2.0:
		if k.inside and k.sealed > 0.6:
			_plan_search(last_known, 5.0)
			_go_state(&"search")
			return
		_strike = 0.0
		_halt()
		face = last_known
		return
	if not fresh and flat < 1.6 or now - maxf(last_sure, last_heard) > 9.0:
		_say(&"CONTACT_LOST")
		_plan_search(last_known, 12.0)
		_go_state(&"search")
		return
	if arrived() or goal.distance_to(last_known) > 0.9 and _repath > 0.35:
		_go(last_known, RUN, 1.3)
	elif flat < 7.0:
		goal_speed = RUN


## The probe goes back, then forward. Half a second in which to not be there.
func _striking(dt: float) -> void:
	var k: RefCounted = m.senses
	_strike += dt
	rig.look = k.chest
	if _strike < 0.42:
		rig.arm_raise = [1.0, 0.6]
		rig.lean_to = -0.05
	else:
		rig.lean_to = 0.35
		rig.hand_goal[0] = k.chest
	if _strike > 0.62:
		_strike = -1.0
		rig.hand_goal[0] = Vector3.INF
		rig.lean_to = 0.0
		if state == &"attack" and k.here and Vector2(k.chest.x - pos.x, k.chest.z - pos.z).length() < 2.05:
			Game.ask(Game.player, &"hurt", [0.3, &"shock", rig.hand[0].origin])
			m.effects.sparks(k.chest, Vector3.UP, 0.6)
			_seize()


func _seize() -> void:
	_pins = m.pinned_one(self)
	_halt()
	_go_state(&"pin")
	_stage_t = 0.0
	_pin_line = 0
	_pin_next = 0.5 if _pins < 2 else 0.15
	Game.ask(Game.player, &"pinned", [self])


func _hold(dt: float) -> void:
	var k: RefCounted = m.senses
	_stage_t += dt
	if not k.here:
		_let_go(false)
		return
	last_known = k.chest
	last_sure = now
	suspicion = 1.0
	# it stands over him, one hand on his chest
	var d: Vector3 = k.chest - pos
	d.y = 0.0
	face = k.chest
	var gap := d.length()
	if gap > 0.05:
		pos += d / gap * clampf(gap - 0.72, -1.2 * dt, 1.8 * dt)
	rig.crouch_to = clampf(1.05 - (k.chest.y - rig._base) * 0.55, 0.25, 0.95)
	rig.hand_goal[0] = k.chest + Vector3(0, 0.06, 0)
	rig.arm_raise = [1.0, 0.25]
	rig.look = k.head
	rig.probe_to = 0.0
	# each when the last has been said, in whatever language. The second time the consent is already on record
	var words := PIN_AGAIN if _pins >= 2 else PIN
	if _pin_line < words.size() and _stage_t >= _pin_next:
		var seconds := _say(words[_pin_line], 0.0)
		if seconds > 0.0:
			_pin_line += 1
			_pin_next = _stage_t + seconds + 0.5
	if _pins >= 2 and _stage_t > 3.6 or _stage_t > 12.0:
		if not Game.player.has_method("is_pinned"):       # Pekka counts for himself when he can
			Events.player_down.emit(&"captured")
		if _stage_t > 13.0:
			_let_go(false)


func _let_go(struck: bool) -> void:
	rig.hand_goal[0] = Vector3.INF
	Game.ask(Game.player, &"unpinned")
	if state != &"pin":
		return
	_plan_search(pos, 9.0)
	_go_state(&"search")
	if struck:
		_say(&"RELEASED", 0.0)
		stun = 4.5
		pos -= Basis(Vector3.UP, yaw) * Vector3.FORWARD * 0.25
		rig._dip_v -= 0.9
		suspicion = 0.6
		last_sure = -100.0


# ================================================================================================== damage

func on_hit(info: Dictionary) -> Dictionary:
	var zone: StringName = info.get("zone", &"armour")
	var energy: float = info.get("energy", 50.0)
	var pierce: float = info.get("pierce", 0.35)
	var shocks: float = info.get("stun", 0.0)
	var by: StringName = info.get("by", &"bolt")
	var bolt := by == &"bolt"
	var at: Vector3 = info.get("pos", pos)
	var dir: Vector3 = info.get("dir", Vector3.FORWARD)
	var out := {stop = true, stick = false, surface = &"armor"}
	var crippling := false
	var damage := 0.0
	wake()
	if zone == &"knee":
		zone = &"umbilical"
	match zone:
		&"umbilical":
			out.surface = &"cable"
			out.stick = bolt
			if alive and energy > 12.0:
				if state == &"down":
					down_left = maxf(down_left, minf(down_left + 9.0, down_total)) if not _rising else down_total * 0.7
					if _rising:
						_fall_again(dir)
					m.effects.oil(self, 1.5)
				else:
					crippling = true
				damage = energy
		&"antenna":
			out.surface = &"metal"
			if not mute and rig.antenna and energy > 6.0:
				mute = true
				rig.antenna = false
				damage = energy
				m.effects.sparks(at, dir, 0.5)
				Game.ask(Game.arms, &"spawn_item", [&"antenna", Transform3D(rig.bone[B.ANTENNA].basis, at)])
				handles[5].enabled = false
		&"dome":
			out.surface = &"glass"
			if not blind and energy > 14.0:
				blind = true
				damage = energy
				_lidar(false)
				m.effects.sparks(at, -dir, 0.8)
				if alive and state != &"down":
					_say(&"BLIND", 0.0)
		&"battery":
			var open := rig.door > 0.35
			out.surface = &"metal"
			if alive and ((bolt and (pierce >= 0.6 or open)) or (not bolt and open and energy > 30.0)):
				out.stick = bolt
				damage = energy
				m.effects.sparks(at, -dir, 1.5)
				_die(info)
		&"optics", &"head":
			out.surface = &"glass" if zone == &"optics" else &"armor"
			if not bolt and downed and alive:
				var near: float = at.distance_to(rig.hea * Vector3(0, 0.12, -0.14))
				if zone == &"optics" or near < 0.25:
					var worth := clampf(energy / BLOW, 0.0, 1.4) * (1.0 if zone == &"optics" else 0.6)
					# A controlled VR strike counts. Never require a full-force swing near the floor.
					if energy >= 3.0:
						worth = maxf(worth, 0.92)
						blows += worth
						damage = energy
						rig.dent = minf(blows / 3.0, 1.0)
						for mi in meshes:
							mi.set_instance_shader_parameter(&"dent", rig.dent)
						m.effects.sparks(at, -dir, 0.4 + worth * 0.4)
						rig.twitch(1.4)
						if blows >= 2.7:
							_die(info)
					if rig.mode == Rig.STILL and alive:
						rig.mode = Rig.FALL
			elif state == &"pin" and (zone == &"optics" or (not bolt and zone == &"head")):
				damage = energy
	if shocks > 0.0 and alive and state != &"down" and not crippling:
		var good: bool = zone in [&"umbilical", &"antenna", &"dome", &"battery", &"optics"]
		if state == &"pin":
			_let_go(true)
		stun = maxf(stun, shocks * (1.0 if good else 0.5))
		_lidar(false)
		m.effects.sparks(at, -dir, 1.0)
	elif state == &"pin" and alive and (zone in [&"optics", &"umbilical"] or (not bolt and zone == &"head")):
		_let_go(true)
	if crippling and alive:
		_cripple(info)
	elif alive and state not in [&"down", &"pin"] and stun <= 0.0 and not script_mode:
		# it knows the line the shot came along, not who stands at its end
		var origin := at - dir * (13.0 if bolt else 1.2)
		last_known = Vector3(origin.x, m.height(origin), origin.z)
		last_heard = now
		cause = &"impact"
		suspicion = maxf(suspicion, 0.75 if bolt else 0.95)
		if state != &"attack":
			_go_state(&"suspicious")
			_stage_t = 0.6
	elif script_mode and alive and damage > 0.0:
		script_mode = false
	Events.machine_hit.emit(self, {zone = zone, damage = damage, pos = at, dir = dir, crippling = crippling, by = by})
	return out


func _cripple(info: Dictionary) -> void:
	if state == &"pin":
		_let_go(false)
	script_mode = false
	order = {} if order.get("what", &"") in [&"stand_on_roof", &"goto"] else order
	crippled += 1
	rig.cut = true
	rig.live = false
	rig.probe_to = 0.0
	down_total = (55.0 if first_encounter else REBOOT) * float(Defs.difficulty().reboot)
	down_left = down_total
	downed = true
	_rising = false
	_strike = -1.0
	stun = 0.0
	_lidar(false)
	_halt()
	_lines_down = 0
	var origin: Vector3 = info.get("pos", pos) - info.get("dir", Vector3.FORWARD) * 13.0
	last_known = Vector3(origin.x, m.height(origin), origin.z)
	cause = &"impact"
	_go_state(&"down")
	rig.fall(info.get("dir", Vector3.ZERO) * 0.35)
	speed = 0.0
	velocity = Vector3.ZERO
	m.effects.oil(self, 4.5)
	oiled = 1.0
	_next_twitch = 2.4
	Events.machine_down.emit(self, down_left)
	_say(&"CRITICAL", 0.0)


func _fall_again(dir: Vector3) -> void:
	_rising = false
	rig.fall(dir * 0.3)
	rig.door = 0.0


func _down(dt: float) -> void:
	var was := down_left
	if not _rising:
		down_left -= dt
		var done := 1.0 - down_left / down_total
		_next_twitch -= dt
		if _next_twitch <= 0.0:
			# it tries, more often and with more purpose toward the end
			_next_twitch = randf_range(0.5, 2.6) * lerpf(1.0, 0.45, done)
			rig.twitch(lerpf(0.5, 1.5, randf()) * (0.5 + done))
			if randf() < 0.35: m.effects.sparks(rig.umbilical(), Vector3.UP, 0.35)
			_optic_to = [0.0, 0.15, 0.5, 0.05].pick_random()
		if _lines_down == 0 and done > 0.32:
			_lines_down = 1
			_say(&"REROUTING", 0.0)
		# the cells are cycled before the restart: the door on its back springs open
		rig.door = move_toward(rig.door, 1.0 if down_left < 9.0 and down_left > 1.2 else 0.0, dt * 3.0)
		if down_left <= 0.0:
			_rising = true
			rig.live = true
			rig.door = 0.0
			_optic_to = 0.8
			rig.get_up(3.6)
			m.whine(self)
	elif rig.mode == Rig.WALK:
		_rising = false
		downed = false
		rig.limp = 1.0
		suspicion = maxf(suspicion, 0.5)
		_plan_search(last_known if last_known != Vector3.INF else pos, 12.0)
		_go_state(&"search")
		Events.machine_rebooted.emit(self)
		_say(&"RESTORED", 0.0)
		stun = 0.0
	elif rig._rise_t > 0.45:
		downed = false


func _oil(dt: float) -> void:
	if spilled > 0.0:
		spilled -= dt


func _die(_info: Dictionary) -> void:
	if not alive:
		return
	if state == &"pin":
		_let_go(false)
	var before := state
	alive = false
	died_at = now
	_lidar(false)
	if before != &"down":
		rig.fall(velocity)
		rig.live = true
	downed = true
	state = &"dead"
	t_state = 0.0
	stun = 0.0
	_optic = 0.0
	_optic_to = 0.0
	suspicion = 0.0
	speed = 0.0
	rig.door = 1.0
	rig.twitch(0.8)
	glow.visible = false
	for mi in meshes:
		mi.set_instance_shader_parameter(&"soot", 1.0)
		mi.set_instance_shader_parameter(&"lamp", 0.0)
	for i in handles.size():
		var h: Node3D = handles[i]
		if h.what == &"antenna" and mute:
			continue
		add_child(h)
		h.sync_transform()
		h.enabled = true
	Events.machine_state.emit(self, &"dead", before)
	Events.machine_destroyed.emit(self)
	m.lost(self)


## Where a salvage handle sits right now.
func part_transform(d: Dictionary) -> Transform3D:
	if d.bone >= rig.bone.size():
		return Transform3D(Basis.IDENTITY, pos)
	var b: Transform3D = rig.bone[d.bone]
	return Transform3D(b.basis.orthonormalized(), b * d.at)


func take_part(d: Dictionary) -> void:
	for b: int in d.hide:
		rig.gone[b] = true
	if d.kind == &"wire":
		rig.gone[B.UMB_A] = true
	rig.commit(pos, B.COUNT)
	Events.machine_salvaged.emit(self, d.kind)
