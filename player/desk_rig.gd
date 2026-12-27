extends Node
## Keyboard and mouse (or a bot). Fills the same hands as the headset does: palms move in camera space towards where
## the current act wants them, and everything they do goes through Hands and Digger.
##
## bot_input keys: move Vector2 (x right, y forward), look Vector2 (absolute yaw, pitch in radians), run, stance, use, fire,
## aim, work, dig, bury, eat, twig, warm (bools), weapon "bow|skillet|hands". Missing keys keep their last value; {} hands back to the devices.

const Bind := preload("res://player/binding.gd")
const S := Defs.Stance
const L := 0
const R := 1
const TAKE := 1.6
const KEYS := {"run": "ctl/key_run", "fire": "ctl/key_fire", "aim": "ctl/key_aim", "work": "ctl/key_work", "use": "ctl/key_use", "dig": "ctl/key_dig",
	"bury": "ctl/key_bury", "eat": "ctl/key_eat", "twig": "ctl/key_twig", "warm": "ctl/key_warm", "crouch": "ctl/key_crouch", "prone": "ctl/key_prone",
	"bow": "ctl/key_bow", "skillet": "ctl/key_skillet", "hands": "ctl/key_hands", "head": "ctl/key_head"}

var player: CharacterBody3D
var cam: Camera3D
var head := Transform3D(Basis.IDENTITY, Vector3(0, 1.62, 0))
var yaw := 0.0
var pitch := 0.0

var _in := {}                    # this frame, by name
var _was := {}
var _bot := {}
var _want_stance: int = S.STAND
var _mouse := Vector2.ZERO
var _eye := 1.62
var _y := 0.0
var _bob := 0.0
var _pose := [Transform3D.IDENTITY, Transform3D.IDENTITY]     # camera space, smoothed
var _goal := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var _rate := [12.0, 12.0]
var _finger := [&"open", &"open"]
var _act: StringName = &""       # what the left hand (or both) is busy with: take use eat twig swap
var _t := 0.0
var _what: Node3D
var _side := L
var _next: StringName = &""      # weapon to bring out
var _work_t := -1.0
var _work_len := 0.0
var _dig_t := 0.0
var _dig_hand := R
var _dig_at := Vector3.ZERO
var _dug := false
var _held := false
var _glance := 0.0
var _busy := false
var _fov := 75.0
var _sway := Vector2.ZERO


func _ready() -> void:
	cam = Camera3D.new(); cam.name = "Camera"; cam.near = 0.04; cam.far = 900.0; add_child(cam)
	if not Game.has_arg("cam"): cam.make_current()
	Settings.watch("ctl/fov", self, func(v: float) -> void: _fov = v)
	for i in 2: _goal[i] = _rest(i); _pose[i] = _goal[i]


func _input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: _mouse += e.relative


func bot_input(d: Dictionary) -> void:
	if d.is_empty(): _bot = {}
	else: _bot.merge(d, true)


func on(k: String) -> bool: return _in.get(k, false)
func hit(k: String) -> bool: return _in.get(k, false) and not _was.get(k, false)


func _read() -> void:
	_was = _in; _in = {}
	if not player.active() or Game.paused: return
	if not _bot.is_empty():
		for k: String in KEYS: _in[k] = bool(_bot.get(k, false))
		match str(_bot.get("weapon", "")):
			"bow": _in["bow"] = player.hands.find(&"crossbow") < 0
			"skillet": _in["skillet"] = player.hands.find(&"skillet") < 0
			"hands": _in["hands"] = player.hands.item(R) != null
		return
	if Game.ui and Game.ask(Game.ui, &"is_open", [], false): return
	for k: String in KEYS: _in[k] = Bind.pressed(Settings.value(KEYS[k]))
	_in["fire"] = _in["fire"] or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_RIGHT) > 0.5
	_in["aim"] = _in["aim"] or Input.get_joy_axis(0, JOY_AXIS_TRIGGER_LEFT) > 0.5


# ---------------------------------------------------------------- before the move
func sense(delta: float) -> void:
	_read()
	var move := Vector2.ZERO
	if not _bot.is_empty():
		move = _bot.get("move", Vector2.ZERO)
		if _bot.has("look"): yaw = _bot.look.x; pitch = clampf(_bot.look.y, -1.5, 1.5)
		if _bot.has("stance"): _want_stance = int(_bot.stance)
	elif player.active():
		var k: float = 0.0021 * float(Settings.value("ctl/mouse_sens")) * (0.6 if player.aiming else 1.0)
		var look := _mouse * k + Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y)) * (2.6 * delta if Input.get_connected_joypads() else 0.0)
		if Settings.value("ctl/mouse_invert"): look.y = -look.y
		_sway = _sway.lerp(look.limit_length(0.06), 0.25)
		yaw = wrapf(yaw - look.x, -PI, PI)
		pitch = clampf(pitch - look.y, -1.5, 1.5)
		if in_menu(): pass
		else:
			move = Vector2(float(Bind.pressed(Settings.value("ctl/key_right"))) - float(Bind.pressed(Settings.value("ctl/key_left"))),
				float(Bind.pressed(Settings.value("ctl/key_forward"))) - float(Bind.pressed(Settings.value("ctl/key_back"))))
			var pad := Vector2(Input.get_joy_axis(0, JOY_AXIS_LEFT_X), -Input.get_joy_axis(0, JOY_AXIS_LEFT_Y)) if Input.get_connected_joypads() else Vector2.ZERO
			if pad.length() > 0.2: move = pad
	_mouse = Vector2.ZERO
	if not player.active(): move = Vector2.ZERO
	if hit("crouch"): _want_stance = S.STAND if _want_stance == S.CROUCH else S.CROUCH
	if hit("prone"): _want_stance = S.CROUCH if _want_stance == S.PRONE else S.PRONE
	if on("run") and move.y > 0.3 and _want_stance == S.CROUCH and _bot.is_empty(): _want_stance = S.STAND
	var s := _want_stance
	if _held: s = maxi(s, S.CROUCH)
	if on("dig") and s == S.STAND and not player.land.indoors(player.global_position): s = S.CROUCH                  # his arms are not that long
	if s < player.stance and not player.headroom(s): s = player.stance
	player.set_stance(s)
	var b := Basis(Vector3.UP, yaw)
	player.wish = (b * Vector3(move.x, 0, -move.y)).limit_length(1.0)
	player.run = on("run") and move.y > 0.1 and s == S.STAND
	player.aiming = on("aim") and player.hands.item(R) != null
	player.yaw = yaw


func in_menu() -> bool: return Game.ui != null and Game.ask(Game.ui, &"is_open", [], false)


func on_place(y: float, s: int) -> void:
	yaw = y; pitch = 0.0; _want_stance = s; _eye = player.EYES[s]; _y = player.global_position.y; _act = &""; _next = &""; _work_t = -1.0
	place_view(0.0)


func knees() -> void:
	_want_stance = S.CROUCH if _want_stance == S.STAND else _want_stance


func held_down(on_: bool) -> void: _held = on_


# ---------------------------------------------------------------- camera
func place_view(delta: float) -> void:
	var p := player
	var goal: float = p.EYES[p.stance]
	var top: float = 9.0 if not p.in_dugout else p.ceiling()
	goal = minf(goal, top - 0.16)
	_eye = lerpf(_eye, goal, 1.0 - exp(-delta * (6.5 if goal > _eye else 8.0)))
	_y = p.global_position.y if absf(p.global_position.y - _y) > 0.6 else lerpf(_y, p.global_position.y, 1.0 - exp(-delta * 18.0))
	var still: bool = Settings.value("access/reduce_motion")
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var at := Vector3(p.global_position.x, _y + _eye, p.global_position.z)
	if p.speed > 0.15 and p.grounded: _bob += p.speed * delta * (TAU / (2.24 if p.speed > 2.2 else 1.40)) * 0.5
	var amp: float = 0.0 if still else clampf(p.speed / 3.0, 0.0, 1.0) * (0.045 if p.stance == S.STAND else 0.02)
	at += Vector3(0, -absf(sin(_bob)) * amp, 0) + Basis(Vector3.UP, yaw) * Vector3(sin(_bob) * amp * 0.5, 0, 0)
	if p.stance == S.PRONE: at += Basis(Vector3.UP, yaw) * Vector3(0, 0, -0.18)
	at.y = maxf(at.y, p.land.surface_y(at.x, at.z) + 0.10)
	if not still:
		b = b * Basis.from_euler(p.feel.sway())
		b = b * Basis(Vector3.BACK, sin(_bob) * amp * 0.12)
	if p.is_pinned():
		var to: Vector3 = p.pinner().global_position + Vector3(0, 1.6, 0) - at
		if to.length() > 0.2 and _bot.is_empty():
			yaw = lerp_angle(yaw, atan2(-to.x, -to.z), 1.0 - exp(-delta * 1.2)); pitch = lerpf(pitch, asin(clampf(to.normalized().y, -1.0, 1.0)), 1.0 - exp(-delta * 1.2))
	head = Transform3D(b, at)
	p.eye = at.y - p.global_position.y
	cam.global_transform = head
	cam.fov = lerpf(cam.fov, _fov * (0.72 if p.aiming else 1.0), 1.0 - exp(-delta * 9.0))
	_hands_view(delta)


## Resting palm in camera space. Fingers forward, palm inward, low at the edge of sight.
func _rest(i: int) -> Transform3D:
	var side := 1.0 if i == R else -1.0
	return Transform3D(Basis.from_euler(Vector3(-0.35, 0.22 * side, 0.0)) * Basis(Vector3.BACK, -1.15 * side), Vector3(0.25 * side, -0.37, -0.36))


func _hands_view(delta: float) -> void:
	for i in 2:
		_pose[i] = _pose[i].interpolate_with(_goal[i], 1.0 - exp(-delta * _rate[i]))
		var h = player.hands.h[i]
		var sw := Vector3(-_sway.x, _sway.y, 0) * 0.35 + Vector3(sin(_bob) * 0.006, -absf(cos(_bob)) * 0.008, 0) * clampf(player.speed, 0.0, 2.0)
		if player.aiming or Settings.value("access/reduce_motion"): sw *= 0.15
		var x: Transform3D = head * Transform3D(_pose[i].basis.orthonormalized(), _pose[i].origin + sw)
		if delta > 0.0: h.vel = h.vel.lerp((x.origin - h.palm.origin) / delta, 0.4)
		h.palm = x
		if h.obj == null: h.pose = _finger[i]


## World pose into a camera-space goal.
func _to_world(i: int, x: Transform3D, rate := 13.0) -> void:
	_goal[i] = head.affine_inverse() * x; _rate[i] = rate


# ---------------------------------------------------------------- after the hands
func act(delta: float) -> void:
	var hs = player.hands
	for i in 2: _goal[i] = _rest(i); _rate[i] = 11.0; _finger[i] = &"open"
	hs.h[R].trig = 0.0; hs.h[L].trig = 0.0
	_busy = false
	if not player.active():
		player.shaking = 0.0; _end_work(false)
		return
	var it: Item = hs.item(R)
	if hit("bow"): _swap(&"crossbow")
	elif hit("skillet"): _swap(&"skillet")
	elif hit("hands"):
		if it == null: player.view.toggle_mittens()
		else: _swap(&"hands")
	if it: _hold_item(it, delta)
	else: _end_work(false)
	var inside: bool = player.land.indoors(player.global_position)
	if on("dig") and not inside and not player.is_pinned(): _dig(delta)
	elif on("bury") and not inside: _bury(delta)
	else: _dig_t = 0.0
	_warm(delta)
	_acts(delta)
	_look_at_watch(delta)
	if hit("head"):
		for m: StringName in [&"cycle_head", &"next_head"]:
			if Game.arms and Game.arms.has_method(m): Game.arms.call(m); break


func _hold_item(it: Item, delta: float) -> void:
	var hs = player.hands
	var action := &"idle"
	if on("work") and _act == &"" and it.desk_work_time() > 0.0 or _work_t >= 0.0:
		if _work_t < 0.0: _work_t = 0.0; _work_len = it.desk_work_time() * (1.0 + 0.8 * player.body.clumsy(R))
		if on("work"):
			_work_t += delta / maxf(_work_len, 0.05)
			it.desk_work(minf(_work_t, 1.0)); action = &"work"
			player.effort_pulse(0.45, 0.4)
			if _work_t >= 1.0: it.desk_work_done(); _work_t = -1.0
		else: _end_work(true)
	elif player.aiming: action = &"aim"
	var d: Dictionary = it.desk_pose(action, clampf(_work_t, 0.0, 1.0))
	if d.is_empty():
		_goal[R] = Transform3D(Basis.from_euler(Vector3(0.1, 0.05, 0)) * Basis(Vector3.BACK, -1.4), Vector3(0.20, -0.24, -0.42))
	else:
		_goal[R] = d.main; _rate[R] = 22.0
		if d.get("off") != null: _goal[L] = d.off; _rate[L] = 22.0; _finger[L] = d.get("off_pose", &"cradle")
	if action != &"work" and _act != &"swap": hs.h[R].trig = 1.0 if on("fire") else 0.0
	hs.h[R].grip = 1.0


func _end_work(cancel: bool) -> void:
	if _work_t >= 0.0 and cancel and player.hands.item(R): player.hands.item(R).desk_work_cancel()
	_work_t = -1.0


# ---------------------------------------------------------------- weapons
func _swap(kind: StringName) -> void:
	var it: Item = player.hands.item(R)
	if it and it.kind == kind: return
	if _act != &"" and _act != &"swap": return
	_end_work(true); _act = &"swap"; _t = 0.0; _next = kind


func _down_pose(i: int) -> Transform3D:
	var side := 1.0 if i == R else -1.0
	return Transform3D(Basis.from_euler(Vector3(0.5, 0.0, -0.9 * side)), Vector3(0.34 * side, -0.62, -0.10))


# ---------------------------------------------------------------- take, use, eat, twig
## What he is looking at, close enough to touch. Distance counts from the nearest part of his body.
func aimed() -> Node3D:
	var best: Node3D = null; var score := 0.0; var o := head.origin; var dir := -head.basis.z
	for n in Grab.all:
		if not is_instance_valid(n) or not n.is_visible_in_tree(): continue
		if n is Item and ((n as Item).stowed or (n as Item).hand >= 0): continue
		var p: Vector3 = (n as Item).grab_point() if n is Item else n.global_position
		var q := player.global_position; q.y = clampf(p.y, q.y, o.y)
		if p.distance_to(q) > TAKE or n.grab_distance(p, L) == INF: continue
		var to := p - o; var along := to.dot(dir)
		if along < 0.05: continue
		var off := (to - dir * along).length()
		var width := 0.16 + 0.10 * along
		if off > width: continue
		var s := 1.0 - off / width + 0.3 / (0.5 + along)
		if s > score: score = s; best = n
	return best


func _acts(delta: float) -> void:
	var hs = player.hands
	player.view.mark(aimed() if Settings.value("aid/outline") and _act == &"" else null)
	if _act == &"":
		if hit("use") or (on("use") and not _bot.is_empty() and _t > 0.6): _begin_use()
		elif hit("eat"): _begin_eat()
		elif hit("twig") and (player.twig() or player.carry.find(&"twig")): _act = &"twig"; _t = 0.0; _side = L; _dug = false
	_t += delta
	if _act == &"": return
	_busy = true
	var h = hs.h[_side]
	match _act:
		&"swap":
			_goal[R] = _down_pose(R); _rate[R] = 12.0
			if _t > 0.28:
				if hs.held(R): 
					if not hs.stow(R): hs.let_go(R)
				if _next != &"hands":
					var c: Item = player.carry.back if _next == &"crossbow" else player.carry.hip
					if c and c.kind == _next: hs.draw(R, c)
				_act = &""
		&"take":
			if not is_instance_valid(_what) or (h.obj == null and _what.hand >= 0): _act = &""; return
			var it := _what as Item
			if h.obj == null:
				var at := it.grab_point()
				_to_world(_side, _reach_pose(_side, at), 16.0); _finger[_side] = &"open"
				if _t > 0.30 or h.palm.origin.distance_to(at) < 0.09:
					if not hs.grab(_side, it): _act = &""
					elif _side == R and it.slot in [&"back", &"hip"]: _act = &""
					_t = 0.0
			else:
				_goal[_side] = _pocket_pose(_side); _rate[_side] = 9.0
				if _t > 0.38:
					_act = &""
					if not hs.stow(_side):
						hs.let_go(_side)
						Events.prompt.emit("The coat takes no more.", 2.5)
		&"use":
			if not is_instance_valid(_what): _act = &""; return
			var target: Transform3D = _what.palm_pose(_side) if _what.has_method("palm_pose") else _reach_pose(_side, _what.global_position)
			_to_world(_side, target, 18.0); _finger[_side] = &"fist"
			if h.obj == null:
				if _dug: _act = &""
				elif _t > 0.18 and (h.palm.origin.distance_to(target.origin) < 0.12 or _t > 0.4):
					_dug = true
					if hs.grab(_side, _what): h.trig = 1.0; _t = 0.0
					else: _act = &""
			else:
				h.trig = 1.0 if _t < 0.2 else 0.0
				if _t > 0.35 and not on("use"): hs.let_go(_side); _act = &""
		&"eat":
			_goal[_side] = _mouth_pose(_side); _rate[_side] = 9.0
			if hs.item(_side) == null: _act = &""
			elif hit("eat") and _t > 0.5: hs.stow(_side); _act = &""
			elif _t > 0.35: hs.chew(_side, delta)
		&"twig":
			_goal[L] = _mouth_pose(L); _rate[L] = 11.0; _finger[L] = &"pinch"
			if player.twig():
				if _t > 0.35: hs.twig_out(); _act = &""
			elif _t > 0.12 and hs.held(L) == null and not _dug: _dug = true; hs.draw(L, player.carry.find(&"twig"))
			elif _t > 0.55:
				if hs.item(L): hs.twig_in(L)
				_act = &""


func _begin_use() -> void:
	var n := aimed()
	if n == null: return
	_what = n; _t = 0.0; _dug = false
	if n is Item:
		_side = R if player.hands.held(R) == null and ((n as Item).slot in [&"back", &"hip"] or player.hands.held(L) != null) else L
		_act = &"take" if player.hands.held(_side) == null else &""
	else:
		_side = L if player.hands.held(L) == null else R
		_act = &"use" if player.hands.held(_side) == null else &""


func _begin_eat() -> void:
	if player.hands.held(L): return
	var f: Item = player.carry.front("food")
	if f == null:       # straight from the ground, then
		var n := aimed()
		if n is Item and player.carry.use_of(n) == "food": f = n; _side = L; if player.hands.grab(L, f): _act = &"eat"; _t = 0.0
		return
	_side = L
	if player.hands.draw(L, f): _act = &"eat"; _t = 0.0


func _reach_pose(i: int, at: Vector3) -> Transform3D:
	var from: Vector3 = player.chest_position()
	var dir := (at - from).normalized()
	var z := -dir; var x := Vector3.UP.cross(z)
	x = x.normalized() if x.length() > 0.05 else head.basis.x
	return Transform3D(Basis(x, z.cross(x), z), at - dir * 0.02 + Vector3(0, 0.02, 0))


func _pocket_pose(i: int) -> Transform3D:
	var side := 1.0 if i == R else -1.0
	return Transform3D(Basis.from_euler(Vector3(-0.6, -1.0 * side * -1.0, 0)) * Basis(Vector3.BACK, -1.4 * side), Vector3(0.05 * side, -0.42, -0.20))


func _mouth_pose(i: int) -> Transform3D:
	var side := 1.0 if i == R else -1.0
	return Transform3D(Basis.from_euler(Vector3(0.75, 1.05 * side, 0.0)) * Basis(Vector3.BACK, -2.2 * side), Vector3(0.055 * side, -0.165, -0.17))


# ---------------------------------------------------------------- snow
func _dig(delta: float) -> void:
	_busy = true
	if player.stance == S.STAND or _eye > 1.25: return
	if _dig_t <= 0.0:
		var one: bool = player.hands.held(R) != null
		_dig_hand = L if one else 1 - _dig_hand
		var at := _dig_point()
		if at.distance_to(_dig_at) > 0.38: _dig_at = at        # keep at one hole while he looks at it
		_dug = false
	if player.land.indoors(_dig_at): _dig_t = 0.0; return
	_dig_t += delta / (0.62 * (1.0 + 0.5 * player.body.clumsy(_dig_hand)))
	var t := _dig_t; var i := _dig_hand; var o := 1 - i
	var f := Basis(Vector3.UP, yaw); var side := 1.0 if i == R else -1.0
	var y: float = player.land.surface_y(_dig_at.x, _dig_at.z)
	var a := Vector3(_dig_at.x, y, _dig_at.z)
	# over the hole, in, pull towards the knees, out to the side
	var at := a + f * Vector3(0.03 * side, 0.17, -0.14)
	if t > 0.22: at = a + f * Vector3(0.02 * side, -0.07, -0.08)
	if t > 0.42: at = a + f * Vector3(0.03 * side, -0.05, 0.14)
	if t > 0.70: at = a + f * Vector3(0.20 * side, 0.14, 0.30)
	var tip := -1.15 if t < 0.42 else (-0.5 if t < 0.7 else -0.1)
	_to_world(i, Transform3D(f * Basis.from_euler(Vector3(tip, 0.15 * side, 0)) * Basis(Vector3.BACK, -0.25 * side), at), 15.0)
	_finger[i] = &"claw"; _finger[o] = &"claw"
	if player.hands.held(o) == null:
		_to_world(o, Transform3D(f * Basis.from_euler(Vector3(-0.7, -0.15 * side, 0)), a + f * Vector3(-0.17 * side, 0.12, 0.12)), 10.0)
	if t > 0.45 and not _dug:
		_dug = true
		player.digger.stroke(i, a, f * Vector3(0.35 * side, 0, 1.0))
	if t >= 1.0: _dig_t = 0.0


func _dig_point() -> Vector3:
	var o := head.origin; var d := -head.basis.z; var p := o + d * 0.9
	for k in 24:
		p = o + d * (0.2 + k * 0.08)
		if p.y < player.land.surface_y(p.x, p.z): break
	var c := player.global_position; var v := Vector3(p.x - c.x, 0, p.z - c.z)
	var near := 0.42 if player.stance == S.CROUCH else 0.62
	if v.length() < 0.05: v = player.flat_dir() * near
	v = v.normalized() * clampf(v.length(), near, near + 0.5)
	p = c + v
	if player.land.indoors(p): return p
	p.y = player.land.surface_y(p.x, p.z)
	return p


func _bury(delta: float) -> void:
	_busy = true
	if _want_stance != S.PRONE: _want_stance = S.PRONE
	if player.stance != S.PRONE: return
	if _dig_t <= 0.0: _dug = false
	_dig_t += delta / 0.75
	var t := _dig_t; var f := Basis(Vector3.UP, yaw); var c := head.origin
	for i in 2:
		if player.hands.held(i): continue
		var side := 1.0 if i == R else -1.0
		var x := lerpf(0.52, 0.20, smoothstep(0.2, 0.7, t)) * side
		var p := c + f * Vector3(x, 0, -0.34 + 0.12 * t)
		if player.land.indoors(p): continue
		p.y = player.land.surface_y(p.x, p.z) + lerpf(0.12, 0.02, smoothstep(0.0, 0.25, t)) + 0.10 * smoothstep(0.75, 1.0, t)
		_to_world(i, Transform3D(f * Basis.from_euler(Vector3(-0.3, 0.9 * side, 0)) * Basis(Vector3.BACK, -0.9 * side), p), 14.0)
		_finger[i] = &"claw"
	if t > 0.55 and not _dug: _dug = true; player.digger.bury()
	if t >= 1.0: _dig_t = 0.0


func _warm(delta: float) -> void:
	var go := on("warm") and _act == &"" and not on("dig")
	player.shaking = move_toward(player.shaking, 1.0 if go else 0.0, delta * 2.0)
	if player.shaking < 0.05 or not go: return
	_busy = true
	var t := Time.get_ticks_msec() * 0.001 * TAU * 5.0
	for i in 2:
		if player.hands.held(i): continue
		var side := 1.0 if i == R else -1.0
		var k := 0.0 if Settings.value("access/reduce_motion") else sin(t + (0.0 if i == L else 2.2)) * 0.022
		_goal[i] = Transform3D(Basis.from_euler(Vector3(0.35, 0.95 * side, 0)) * Basis(Vector3.BACK, -1.5 * side), Vector3(0.11 * side, -0.27 + k, -0.33 + k * 0.4))
		_rate[i] = 40.0; _finger[i] = &"fist"


## Looking down with nothing in the left hand, he turns his wrist up to read the watch.
func _look_at_watch(delta: float) -> void:
	var it: Item = player.hands.item(R)
	var go: bool = not _busy and pitch < -0.80 and player.stance != S.PRONE and (it == null or it.kind != &"crossbow") and player.speed < 0.3 and player.hands.held(L) == null
	_glance = move_toward(_glance, 1.0 if go else 0.0, delta * (2.0 if go else 5.0))
	if go and _glance > 0.6:
		var y := Vector3(0.06, 0.30, 0.95).normalized(); var z := Vector3(-1.0, -0.12, 0.05); z = (z - y * z.dot(y)).normalized()     # the back of the wrist to his eyes, 12 up
		_goal[L] = Transform3D(Basis(y.cross(z), y, z), Vector3(0.135, -0.055, -0.27)); _rate[L] = 7.0


func haptic(_i: int, _strength: float, _seconds: float) -> void: pass
