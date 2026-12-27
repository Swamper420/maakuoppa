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
const EYE_LEVEL := 0.935         # eyes above the floor for one metre of a standing man: the headset reports the eyes, not the crown
const OFF_BY := 0.30            # m: further from where he should stand than this, he is sitting or bent, or it is not him
const FACE := 0.12              # nothing solid comes nearer to the eyes
const SHOULDERS := 0.28         # how far below them he can pass under what he would hit with his head

var player: CharacterBody3D
var origin := XROrigin3D.new()
var cam := XRCamera3D.new()
var head := Transform3D.IDENTITY
var hands := [Controller.new(0), Controller.new(1)]
var actions := Actions.new()
var _floor := 0.0
var _before := Vector3.ZERO
var _lift := 0.0                 # from the tracked height to the height above his floor
var _stature := 0.0              # entered standing height in metres, 0 when he has not said
var _local := false              # the runtime knows no floor: its zero is where the eyes were
var _known := false              # a tracked pose has been measured
var _due := true                 # the entered height still has to be compared with him standing still
var _steady := 0.0
var _steady_y := 0.0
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
var _rise := false               # the button has just asked him to get up
var _deep := 9.0                 # how low he has really been since he was laid down
var _hint := 0.0
var _knees := 0.0               # brought to his knees, seconds left
var _pressed := false           # he stands for real under something too low for it
var _push := 0.0                # how fast a wall holds his head back, m/s, smoothed
var _stuck := false
var _ball := SphereShape3D.new()
var _sweep := PhysicsShapeQueryParameters3D.new()
var _ground: CollisionObject3D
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
	_ball.radius = FACE
	_sweep.shape = _ball
	_sweep.collision_mask = Defs.L_SOLID | Defs.L_HEAD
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
	if _local or _posture == 1: _posture = -1        # their zero has moved
	_measure(0.0)
	calibrate_height()
	_align(player.yaw)
	var eye := cam.global_position
	var floor_y: float = player.land.surface_y(eye.x, eye.z)
	origin.global_position.y = maxf(_floor + _height() - _lower, floor_y + 0.115) - cam.position.y
	_keep_out()
	head = cam.global_transform.orthonormalized()
	_due = _due or _stature > 0.0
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
	_measure(0.0)
	_deep = 9.0; _hint = 0.0
	_rise = false; _knees = 0.0; _pressed = false; _push = 0.0
	_lower = maxf(0.0, _height() - player.EYES[s] * _build()) if s != S.STAND else 0.0
	place_view(0.0)
	player.feel.veil.blink()


func _process(delta: float) -> void:
	if not get_tree().paused or not is_instance_valid(player): return
	if Game.state == Game.State.BOOT or delta <= 0.0: return
	delta = minf(delta, 0.1)
	_time += delta
	_measure(delta)          # the settings page is open now, if ever
	var eye := cam.global_position
	origin.global_position.y = maxf(_floor + _height() - _lower, player.land.surface_y(eye.x, eye.z) + 0.115) - cam.position.y
	_keep_out()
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
	_knees = 1.5


func held_down(on: bool) -> void:
	_knees = 0.3 if on else 0.0       # the pin itself keeps him down, see sense()


# ---------------------------------------------------------------- how tall he is
## Where his eyes are when he stands straight.
func _standing() -> float: return _stature * EYE_LEVEL if _stature > 0.0 else player.EYES[S.STAND]
## The same against the man the game was measured for.
func _build() -> float: return _standing() / player.EYES[S.STAND]


func _tracked() -> bool:
	var t := XRServer.get_tracker(&"head") as XRPositionalTracker
	if t:
		var pose := t.get_pose(&"default")
		return pose != null and pose.has_tracking_data and pose.tracking_confidence != XRPose.XR_TRACKING_CONFIDENCE_NONE
	var xr := XRServer.primary_interface
	return (xr == null or not xr.is_initialized()) and cam.position != Vector3.ZERO     # tests move the camera themselves


## Every frame, and cheap. What changes the correction is only: the first pose, another posture, another height, a runtime that
## finds its floor late. A man who bends his knees changes nothing.
func _measure(dt: float) -> void:
	var y := cam.position.y
	var cm := float(Settings.value("vr/player_height")); var said := cm / 100.0 if cm >= 140.0 else 0.0
	var before := _standing()
	var other := not is_equal_approx(said, _stature)
	_stature = said
	var mode := int(Settings.value("vr/posture"))
	var tracked := _tracked()
	# STAGE and LOCAL_FLOOR supply the real floor. LOCAL starts at eye level. A runtime can go from one to the other after startup.
	if mode != _posture or tracked and not _known or mode == 0 and _local and y > 0.7:
		_local = absf(y) < 0.3
		_lift = _standing() - y if mode == 1 or _local else 0.0
		_posture = mode; _known = tracked; _due = true
		calibrate_height()
	elif other:
		_due = true
		if mode == 1 or _local: _lift += _standing() - before
		elif _stature == 0.0: _lift = 0.0; _due = false
		else: calibrate_height()
	# Refused, or not standing yet: wait in the menus, never in the snow, until he stands still for a moment at a height that can be his.
	if not _due or _active or mode == 1 or _local or _stature == 0.0: _steady = 0.0
	else:
		_steady = _steady + dt if absf(y - _steady_y) < 0.015 else 0.0
		if _steady == 0.0: _steady_y = y
		elif _steady > 0.8: calibrate_height(); _steady = 0.0


## He stands straight now: put his eyes where a man of his height has them. False, and nothing changed, if he plainly does not.
func calibrate_height() -> bool:
	if not _tracked() or cam.basis.y.normalized().y < 0.82: return false
	var want := _standing(); var y := cam.position.y
	if int(Settings.value("vr/posture")) == 0 and not _local:
		if _stature == 0.0 or absf(want - y) > OFF_BY: return false
	_lift = want - y
	_due = false
	return true


func _height() -> float:
	return cam.position.y + _lift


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
	_measure(dt)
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
				_rise = _stance == S.STAND
				haptic(stance_hand, 0.18, 0.04)
		elif not down and _stance_armed:
			if not _stance_held:
				_stance = S.CROUCH if player.stance == S.STAND else S.STAND
				_rise = _stance == S.STAND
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
			var h := _height() / _build()          # a short man is not crouching, a tall one need not fold double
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
		if not stance_btn and _stance != S.STAND: _get_up(dt)
		else: _deep = 9.0; _hint = 0.0
		var goal := maxi(_physical, _stance)
		_knees = maxf(_knees - dt, 0.0)
		if player.is_pinned() or _knees > 0.0: goal = maxi(goal, S.CROUCH)
		if goal >= player.stance:
			player.set_stance(goal)
		elif player.headroom(goal):
			player.set_stance(goal)
		elif goal == S.STAND and player.stance == S.PRONE and player.headroom(S.CROUCH):
			player.set_stance(S.CROUCH)
		# A refused button stays refused, so that the next press works. His own legs are asked again every frame: he is up
		# as soon as there is room.
		if _rise and goal < player.stance: _stance = player.stance
		_rise = false
		_pressed = goal < player.stance and goal == _physical and _stance == goal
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


## Laid down by the story, and no button to get up with: his own legs do it. He stands in his room while Pekka lies in the snow,
## so standing alone says nothing; going down and coming up does.
func _get_up(dt: float) -> void:
	var h := _height()
	_deep = minf(_deep, h)
	if h > _deep + 0.25 * _build():
		_stance = S.STAND
		return
	if _physical == S.STAND and hands[int(Settings.value("ctl/move_hand"))].stick.length() > 0.5:
		var was := _hint
		_hint += dt
		if was < 2.0 and _hint >= 2.0 and int(Settings.value("aid/prompts")) > 0:
			Events.prompt.emit("Kneel down for real, then rise, to get up.", 6.0)


func place_view(dt: float) -> void:
	var p := player.global_position
	origin.global_position += (p - _before) * Vector3(1, 0, 1)
	_floor = lerpf(_floor, p.y, 1.0 - exp(-dt * 16.0)) if player.grounded and absf(_floor - p.y) < 0.6 else p.y
	var target := _height()
	# what his own legs do is seen as it is; the button does the rest
	if (player.stance > _physical or player.stance == S.PRONE) and not _pressed: target = minf(target, player.EYES[player.stance] * _build())
	target = minf(target, _ahead(target))
	_lower = move_toward(_lower, _height() - target, dt * 2.6)
	var eye := cam.global_position
	var floor_y: float = player.land.surface_y(eye.x, eye.z)
	origin.global_position.y = maxf(_floor + _height() - _lower, floor_y + 0.115) - cam.position.y
	var held := _keep_out()
	_push = lerpf(_push, held / dt if dt > 0.0 else 0.0, 1.0 - exp(-dt * 6.0))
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
	_comfort()


# ---------------------------------------------------------------- his head and what is solid
## How far a ball the size of a face gets from here to there, 0..1. The land itself does not count: snow is dug, and
## land.surface_y() keeps the eyes above it. -1: it was inside something to begin with.
func _reach(from: Vector3, to: Vector3) -> float:
	if _ground == null and Game.world:
		_ground = Game.world.find_child("Ground", true, false) as CollisionObject3D
		if _ground: _sweep.exclude = [_ground.get_rid()]
	var space := player.get_world_3d().direct_space_state
	_sweep.motion = to - from
	_sweep.transform.origin = from
	if _sweep.motion.length_squared() < 1e-8: return 1.0
	var got := space.cast_motion(_sweep)
	if got.is_empty(): return 1.0
	if got[1] <= 0.0: return -1.0
	return got[0]


## The way from the body to where the eyes want to be: up along the spine, out, and up again. Out stops at walls and slides
## along them; if the head would hit something his shoulders pass under, he ducks.
func _route(want: Vector3) -> Vector3:
	var p := player.global_position
	var from := Vector3(p.x, minf(want.y, p.y + 0.6), p.z)
	var up := Vector3(p.x, want.y, p.z)
	var k := _reach(from, up)
	if k < 0.0: return Vector3.INF
	up = from.lerp(up, k)
	var at := _out(up, want)
	var short := Vector2(want.x - at.x, want.z - at.z).length()
	if short > 0.004:
		var low := up; low.y = maxf(up.y - SHOULDERS, from.y)
		if low.y < up.y - 0.02:
			var under := _out(low, want)
			if Vector2(want.x - under.x, want.z - under.z).length() < short - 0.01: at = under
	var top := Vector3(at.x, want.y, at.z)
	k = _reach(at, top)
	return at.lerp(top, maxf(k, 0.0))


func _out(from: Vector3, want: Vector3) -> Vector3:
	var left := (want - from) * Vector3(1, 0, 1)
	for i in 3:
		if left.length_squared() < 1e-6: break
		var k := _reach(from, from + left)
		if k >= 1.0: return from + left
		if k < 0.0: break
		# a hair short of the wall, so that the next sweep does not begin in it
		var on := left * k
		from += on - left.normalized() * minf(0.003, on.length())
		left -= on
		_sweep.motion = Vector3.ZERO
		_sweep.transform.origin = from + left.normalized() * 0.012
		var rest := player.get_world_3d().direct_space_state.get_rest_info(_sweep)
		if rest.is_empty(): break
		var n: Vector3 = rest.normal; n.y = 0.0
		if n.length_squared() < 0.01: break
		left = left.slide(n.normalized())
	return from


## The eyes are never inside anything: no black, no looking through. Walls hold the play space back as a hand on the
## chest would, a roof bends his neck, in the same frame. Returns how far a wall has moved him now, in metres.
func _keep_out() -> float:
	if not is_inside_tree() or not player.is_inside_tree(): return 0.0
	var want := cam.global_position
	var at := _route(want)
	_stuck = at == Vector3.INF
	if _stuck: return 0.0
	var d := at - want
	if d.length_squared() < 1e-8: return 0.0
	origin.global_position += d
	_lower = maxf(_lower - d.y, 0.0)
	return Vector2(d.x, d.z).length()


## A tall man bends before he gets to the lintel, not at it.
func _ahead(height: float) -> float:
	var way: Vector3 = player.velocity.limit_length(2.0)
	if Vector2(way.x, way.z).length() < 0.2: return height
	var p := player.global_position
	var from := Vector3(p.x, _floor + height - SHOULDERS, p.z)
	var least := height
	for t: float in [0.08, 0.16, 0.25]:
		var step := way * t
		var k := _reach(from, from + step)
		if k <= 0.0: break
		if k < 1.0: step *= k * maxf(1.0 - 0.14 / (step.length() * k), 0.0)        # his chest stops before his face does
		var up := _reach(from + step, from + step + Vector3(0, SHOULDERS, 0))
		if up >= 0.0: least = minf(least, height - SHOULDERS * (1.0 - up))
		if k < 1.0: break
	return least


func _comfort() -> void:
	var veil = player.feel.veil
	var amount: float = [0.0, 0.42, 0.68, 0.92][int(Settings.value("vr/vignette"))]
	veil.tunnel = amount * minf(1.0, maxf(player.wish.length() * player.speed / 1.5, absf(_turn_speed) / 1.6))
	var fade: bool = _active and Settings.value("vr/boundary_fade")
	veil.wall = smoothstep(0.05, 0.6, _push) if fade else 0.0
	veil.blind = 0.85 if fade and _stuck else 0.0


func act(delta: float) -> void:
	if _active: actions.update(delta, _time, origin.global_basis)
	else: actions.reset()


func haptic(i: int, strength: float, seconds: float) -> void:
	var xr := XRServer.primary_interface
	if xr and Settings.value("ctl/haptics") and hands[i].tracked:
		var gain := float(Settings.value("ctl/haptics_strength"))
		xr.trigger_haptic_pulse("haptic", hands[i].name, 0.0, clampf(gain * strength, 0.0, 1.0), seconds, 0.0)
