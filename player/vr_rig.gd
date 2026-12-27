extends Node
## XROrigin is a sibling in world space, not carried by the character transform.
## Room-scale movement moves only the capsule. Stick motion carries both.
const Controller := preload("res://player/vr_controller.gd")
const Bind := preload("res://player/binding.gd")
const S := Defs.Stance
const Actions := preload("res://player/vr_actions.gd")
const STANCE_HOLD := 0.35
const CROUCH_AT := 1.17
const PRONE_AT := 0.55
const STANCE_HYST := 0.06

var player: CharacterBody3D
var origin := XROrigin3D.new()
var cam := XRCamera3D.new()
var head := Transform3D.IDENTITY
var hands := [Controller.new(0), Controller.new(1)]
var actions := Actions.new()
var _floor := 0.0
var _before := Vector3.ZERO
var _lift := 0.0
var _lower := 0.0
var _posture := -1
var _physical := S.STAND
var _stance := S.STAND
var _stance_down := true
var _stance_armed := false
var _stance_hold := 0.0
var _stance_held := false
var _turn_ready := false
var _turn_speed := 0.0
var _wall_time := 0.0
var _active := false
var _time := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	origin.name = "XROrigin"
	add_child(origin)
	origin.current = true
	cam.name = "XRCamera"
	cam.near = 0.04
	cam.far = 900.0
	origin.add_child(cam)
	cam.make_current()
	actions.setup(player, hands)
	Game.paused_changed.connect(func(_paused: bool) -> void: _reset())
	var xr := XRServer.primary_interface as OpenXRInterface
	if xr:
		xr.pose_recentered.connect(_recenter)
		xr.session_focussed.connect(_reset)


func _reset() -> void:
	_stance_down = true
	_stance_armed = false
	_stance_hold = 0.0
	_stance_held = false
	_turn_ready = false
	player.run = false
	for c in hands: c.reset()
	actions.reset()


func _recenter() -> void:
	_posture = -1
	_measure()
	_align(player.yaw)
	var eye := cam.global_position
	var floor_y: float = player.land.surface_y(eye.x, eye.z)
	origin.global_position.y = maxf(_floor + _height() - _lower, floor_y + 0.115) - cam.position.y
	head = cam.global_transform.orthonormalized()
	_reset()


func _cam_yaw() -> float:
	var b := cam.basis
	if absf(b.z.y) < 0.96:
		return atan2(b.z.x, b.z.z)
	var u := b.y * (-1.0 if b.z.y > 0.0 else 1.0)
	return atan2(u.x, u.z)


func _align(yaw: float) -> void:
	origin.global_basis = Basis(Vector3.UP, yaw - _cam_yaw())
	var off := origin.global_basis * cam.position
	origin.global_position.x = player.global_position.x - off.x
	origin.global_position.z = player.global_position.z - off.z
	_before = player.global_position


func on_place(yaw: float, s: int) -> void:
	_reset()
	_align(yaw)
	_floor = player.global_position.y
	_physical = S.STAND
	_stance = s
	_measure()
	_lower = maxf(0.0, _height() - player.EYES[s]) if s != S.STAND else 0.0
	place_view(0.0)
	player.feel.veil.blink()


func _process(delta: float) -> void:
	if not get_tree().paused or not is_instance_valid(player): return
	if Game.state == Game.State.BOOT or delta <= 0.0: return
	delta = minf(delta, 0.1)
	_time += delta
	head = cam.global_transform.orthonormalized()
	for i in 2:
		var h = player.hands.h[i]
		var c: Controller = hands[i]
		c.read(h, _time, false)
		if c.tracked:
			h.palm = origin.global_transform * c.pose
			h.vel = Vector3.ZERO
		else:
			h.palm = Transform3D(Basis(Vector3.UP, player.yaw), head.origin).translated_local(Vector3(-0.25 if i == 0 else 0.25, -0.56, 0.0))
			h.vel = Vector3.ZERO
		h.shown = h.palm
	player.view.update_paused(delta)
	player.feel.veil.sync_head()


func knees() -> void:
	if _stance == S.STAND: _stance = S.CROUCH


func held_down(on: bool) -> void:
	if on: knees()


func _measure() -> void:
	var mode := int(Settings.value("vr/posture"))
	var y := cam.position.y
	# STAGE/LOCAL_FLOOR supply real height. LOCAL starts at eye level.
	# A runtime can switch from a zero pose to a floor pose after startup.
	if mode != _posture or (mode == 0 and _lift > 0.8 and y > 0.7):
		_lift = player.EYES[S.STAND] - y if mode == 1 or absf(y) < 0.3 else 0.0
		_posture = mode


func _height() -> float:
	return cam.position.y + _lift + float(Settings.value("vr/height_offset"))


func _bound_hand(key: String) -> int:
	var b := Bind.vr(Settings.value(key))
	for i in Bind.hands(b[1]):
		if hands[i].button(b[0]): return i
		if b[0] == "by_button" and hands[i].stance: return i
	return -1


func _bound(key: String) -> bool:
	return _bound_hand(key) >= 0


func _turn(x: float, dt: float) -> void:
	var angle := 0.0
	_turn_speed = 0.0
	match int(Settings.value("vr/turn_mode")):
		0:
			if absf(x) < 0.32: _turn_ready = true
			elif absf(x) > 0.65 and _turn_ready:
				_turn_ready = false
				angle = -signf(x) * deg_to_rad([22.5, 30.0, 45.0, 60.0, 90.0][int(Settings.value("vr/snap_angle"))])
		1:
			_turn_speed = -x * absf(x) * deg_to_rad(float(Settings.value("vr/smooth_turn_speed")))
			angle = _turn_speed * dt
	if angle != 0.0:
		# The pivot must be the tracked eyes, even across a large play area.
		var at := cam.global_position
		origin.global_basis = Basis(Vector3.UP, angle) * origin.global_basis
		origin.global_position += at - cam.global_position
		player.yaw += angle


func sense(dt: float) -> void:
	_time += dt
	_measure()
	_active = player.active() and not Game.paused and not Game.ask(Game.ui, &"is_open", [], false)
	for i in 2: hands[i].read(player.hands.h[i], _time, _active)
	var mv := int(Settings.value("ctl/move_hand"))
	_turn(hands[1 - mv].stick.x, dt)
	var b := cam.global_basis
	if absf(b.z.y) < 0.96: player.yaw = atan2(b.z.x, b.z.z)
	var stance_hand := _bound_hand("ctl/vr_stance")
	var down := stance_hand >= 0
	var stance_btn: bool = Settings.value("vr/stance_button") or int(Settings.value("vr/posture")) == 1
	if _active and stance_btn:
		if down and not _stance_down:
			_stance_armed = true
			_stance_hold = 0.0
			_stance_held = false
		elif down and _stance_armed and not _stance_held:
			_stance_hold += dt
			if _stance_hold >= STANCE_HOLD:
				_stance_held = true
				_stance = S.STAND if player.stance == S.PRONE else S.PRONE
				haptic(stance_hand, 0.18, 0.04)
		elif not down and _stance_armed:
			if not _stance_held:
				_stance = S.CROUCH if player.stance == S.STAND else S.STAND
			_stance_armed = false
			_stance_hold = 0.0
			_stance_held = false
	else:
		_stance_armed = false
		_stance_hold = 0.0
		_stance_held = false
	_stance_down = down or not _active
	if _active:
		if int(Settings.value("vr/posture")) == 0:
			var h := _height()
			match _physical:
				S.STAND:
					if h < PRONE_AT - STANCE_HYST: _physical = S.PRONE
					elif h < CROUCH_AT - STANCE_HYST: _physical = S.CROUCH
				S.CROUCH:
					if h < PRONE_AT - STANCE_HYST: _physical = S.PRONE
					elif h > CROUCH_AT + STANCE_HYST: _physical = S.STAND
				S.PRONE:
					if h > CROUCH_AT + STANCE_HYST: _physical = S.STAND
					elif h > PRONE_AT + STANCE_HYST: _physical = S.CROUCH
		else:
			_physical = S.STAND
		var goal := maxi(_physical, _stance)
		if player.is_pinned(): goal = maxi(goal, S.CROUCH)
		if goal >= player.stance:
			player.set_stance(goal)
		elif player.headroom(goal):
			player.set_stance(goal)
		elif goal == S.STAND and player.stance == S.PRONE and player.headroom(S.CROUCH):
			player.set_stance(S.CROUCH)
			if stance_btn: _stance = player.stance
		elif stance_btn:
			_stance = player.stance
	# Follow real steps without adding their displacement to the play space.
	var gap := (cam.global_position - player.global_position) * Vector3(1, 0, 1)
	# Looking around while buried should not count as crawling out of cover.
	if player.stance == S.PRONE: gap -= gap.limit_length(0.16)
	if _active and player.able() and gap.length() > 0.005:
		player.slide(gap.limit_length(0.45))
	_before = player.global_position
	if Settings.value("vr/move_direction") == 1 and hands[mv].tracked:
		b = origin.global_basis * hands[mv].pose.basis
	var f := Vector3(-b.z.x, 0, -b.z.z)
	f = f.normalized() if f.length() > 0.2 else player.flat_dir()
	var v: Vector2 = hands[mv].stick
	player.wish = f * v.y + f.cross(Vector3.UP) * v.x
	player.run = player.stance == S.STAND and v.y > 0.25 and (player.run or _bound("ctl/vr_run"))
	var bow_i: int = player.hands.find(&"crossbow")
	if bow_i >= 0:
		var bow: Item = player.hands.item(bow_i)
		if bow.has_method(&"is_two_handed"):
			player.aiming = bool(bow.call(&"is_two_handed"))
		else:
			var other: Node3D = player.hands.held(1 - bow_i)
			player.aiming = other != null and not (other is Item) and bow.is_ancestor_of(other)
	else:
		player.aiming = false


func place_view(dt: float) -> void:
	var p := player.global_position
	origin.global_position += (p - _before) * Vector3(1, 0, 1)
	_floor = lerpf(_floor, p.y, 1.0 - exp(-dt * 16.0)) if player.grounded and absf(_floor - p.y) < 0.6 else p.y
	var target := _height()
	if player.stance != S.STAND: target = minf(target, player.EYES[player.stance])
	if player.in_dugout: target = minf(target, player.ceiling() - 0.15)
	# Lower automatically under the entrance lintel before the capsule reaches it.
	# In the firing step even a tall player can see through the narrow slit.
	if player.land.indoors(p) and Game.world and Game.world.has_method("site"):
		var room: Transform3D = Game.world.site(&"dugout")
		var here := room.affine_inverse() * p
		if absf(here.x) < 0.94 and here.z > 1.20 and here.z < 4.25:
			target = minf(target, 1.56)
		elif player.in_dugout and here.z < -1.05 and player.stance == S.STAND:
			target = minf(target, 1.60)
	_lower = move_toward(_lower, _height() - target, dt * 2.6)
	var eye := cam.global_position
	var floor_y: float = player.land.surface_y(eye.x, eye.z)
	origin.global_position.y = maxf(_floor + _height() - _lower, floor_y + 0.115) - cam.position.y
	head = cam.global_transform.orthonormalized()
	player.eye = head.origin.y - p.y
	for i in 2:
		var h = player.hands.h[i]
		var c: Controller = hands[i]
		if c.tracked:
			h.palm = origin.global_transform * c.pose
			h.vel = origin.global_basis * c.est.current()
		else:
			h.palm = Transform3D(Basis(Vector3.UP, player.yaw), head.origin).translated_local(Vector3(-0.25 if i == 0 else 0.25, -0.56, 0.0))
			h.vel = Vector3.ZERO
	_comfort(dt)


func _comfort(dt: float) -> void:
	var veil = player.feel.veil
	var amount: float = [0.0, 0.42, 0.68, 0.92][int(Settings.value("vr/vignette"))]
	veil.tunnel = amount * minf(1.0, maxf(player.wish.length() * player.speed / 1.5, absf(_turn_speed) / 1.6))
	_wall_time -= dt
	if _wall_time > 0.0: return
	_wall_time = 0.05
	veil.wall = 0.0
	if not _active or not Settings.value("vr/boundary_fade"): return
	var from := player.global_position + Vector3.UP * clampf(player.eye, 0.2, 1.55)
	var to := head.origin
	if from.distance_to(to) > 0.08:
		var ray := PhysicsRayQueryParameters3D.create(from, to, Defs.L_SOLID)
		if player.get_world_3d().direct_space_state.intersect_ray(ray): veil.wall = 1.0


func act(delta: float) -> void:
	if _active: actions.update(delta, _time, origin.global_basis)
	else: actions.reset()


func haptic(i: int, strength: float, seconds: float) -> void:
	var xr := XRServer.primary_interface
	if xr and Settings.value("ctl/haptics") and hands[i].tracked:
		var gain := float(Settings.value("ctl/haptics_strength"))
		xr.trigger_haptic_pulse("haptic", hands[i].name, 0.0, clampf(gain * strength, 0.0, 1.0), seconds, 0.0)
