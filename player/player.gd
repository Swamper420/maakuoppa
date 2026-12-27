extends CharacterBody3D
## Pekka. Root of the module and its public face (docs/ARCHITECTURE.md). Moves the body over the snow, keeps the
## numbers of body.gd, and hands the rest to its parts: a rig (headset or test bot), hands, digger, feel.

const Body := preload("res://player/body.gd")
const Land := preload("res://player/land.gd")
const Carry := preload("res://player/carry.gd")
const Hands := preload("res://player/hands.gd")
const Digger := preload("res://player/digger.gd")
const HandModel := preload("res://player/hand_model.gd")
const S := Defs.Stance

const WALK := 1.5
const RUN := 3.6
const CROUCH := 0.9
const CRAWL := 0.5
const EYES := [1.62, 1.00, 0.27]         # above his feet, knees, belly
const STEP := 0.45
const STEP_IN := 0.40                    # under a roof: over the firing step, not onto the bunk
const RADIUS := 0.24
const PIN_TIME := [11.0, 3.0]            # seconds to break free, the first time and after it

var stance: int = S.STAND
var alive := true
var in_dugout := false
var body: RefCounted = Body.new()

var land: RefCounted = Land.new()
var carry: RefCounted = Carry.new()
var digger: RefCounted = Digger.new()
var hands: Node
var rig: Node
var feel: Node
var view: Node                            # hands, sleeves, coat, watch

# set by the rig before each move
var wish := Vector3.ZERO                  # world, horizontal, length 0..1
var run := false
var eye := 1.62                           # height of the eyes above global_position
var yaw := 0.0                            # where the chest points
var aiming := false
var shaking := 0.0                        # deliberate shivering, 0..1

var surface: StringName = &"snow"
var snow := 0.0                           # depth under him, undisturbed
var sunk := 0.0
var on_land := true
var speed := 0.0
var distance := 0.0                       # walked tonight
var grounded := true

var _shape: CollisionShape3D
var _ray := PhysicsRayQueryParameters3D.new()
var _control := true
var _fall := 0.0
var _drive := Vector3.ZERO                # what his legs are doing, m/s
var _stride := 0.0
var _foot := 0
var _crawl := 0.0
var _still := 0.0
var _hand_was := [Vector3.ZERO, Vector3.ZERO]
var _head_was := Vector3.ZERO
var _pulse := 0.0
var _pulse_t := 0.0
var _teeth := 0.0
var _winded := false
var _stumble := 0.0
var _stumble_next := 5.0
var _pinner: Node3D
var _pins := 0
var _pin_t := 0.0
var _pin_pulse := 0.0
var _env := {}
var _env_t := 0.0


func _ready() -> void:
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	collision_layer = Defs.L_PLAYER; collision_mask = Defs.L_SOLID
	_shape = CollisionShape3D.new(); var c := CapsuleShape3D.new(); c.radius = RADIUS; c.height = 1.1; _shape.shape = c; add_child(_shape)
	_ray.collision_mask = Defs.L_WORLD; _ray.exclude = [get_rid()]
	digger.player = self; digger.land = land
	hands = Hands.new(); hands.name = "Hands"; hands.player = self; hands.carry = carry; add_child(hands)
	view = (load("res://player/view.gd") as GDScript).new(); view.name = "View"; view.player = self; add_child(view)
	rig = (load("res://player/vr_rig.gd" if Game.xr_active else "res://player/bot_rig.gd") as GDScript).new()
	rig.name = "Rig"; rig.player = self; add_child(rig)
	feel = (load("res://player/feel.gd") as GDScript).new(); feel.name = "Feel"; feel.player = self; add_child(feel)
	Events.night_started.connect(func(_n: int) -> void: body.rest(); distance = 0.0; digger.strokes = 0; _pins = 0)
	Events.upgrade_installed.connect(func(_id: StringName) -> void: _upgrades())
	Game.state_changed.connect(_state_changed)


func _exit_tree() -> void:
	HandModel.clear_cache()


func _state_changed(s: int, _prev: int) -> void:
	if s == Game.State.MENU and Game.world and Game.world.has_method("site"):
		place(Game.world.site(&"menu"))
	if s == Game.State.PLAYING: _upgrades()


func _upgrades() -> void:
	body.lining = 0.0
	for u: Dictionary in Game.ask(Game.arms, &"upgrades", [], []):
		if u.get("installed", false) and ("mitten" in String(u.id) or "lining" in String(u.id)): body.lining = 1.0


# ---------------------------------------------------------------- frame
func active() -> bool: return Game.state == Game.State.PLAYING and _control and alive
func able() -> bool: return active() and _pinner == null


func _process(delta: float) -> void:
	if Game.state == Game.State.BOOT or delta <= 0.0: return
	delta = minf(delta, 0.1)
	var before := global_position
	rig.sense(delta)
	var n := ceili(delta / 0.034)
	for k in n: _move(delta / n)
	var d := global_position - before
	velocity = (d / delta).limit_length(12.0) if d.length() < 2.0 else Vector3.ZERO
	speed = Vector2(velocity.x, velocity.z).length()
	if speed > 0.05 and Game.playing(): distance += speed * delta
	digger.update(delta, speed)
	rig.place_view(delta)
	hands.update(delta)
	rig.act(delta)
	_steps(d)
	_stillness(delta)
	if Game.playing() and alive: _live(delta)
	view.update(delta)
	feel.update(delta)


func _move(dt: float) -> void:
	var w := wish.limit_length(1.0) if able() and _stumble <= 0.0 else Vector3.ZERO
	var top := pace()
	var goal := w * top
	_drive = _drive.move_toward(goal, dt * (9.0 if stance == S.STAND else 5.0))
	if _drive.length_squared() > 0.0001:
		var from := global_position; var len := _drive.length(); var dir := _drive / len
		slide(_drive * dt, true)
		# what a trunk took away is gone; what a collider pushed him is not speed
		_drive = dir * minf(len, maxf((global_position - from).dot(dir) / dt, 0.0) + dt * 2.0)
	settle(dt)


## Metres per second he can make now.
func pace() -> float:
	var v := WALK
	if stance == S.CROUCH: v = CROUCH
	elif stance == S.PRONE: v = CRAWL
	elif run and not _winded and not aiming: v = lerpf(2.0, RUN, smoothstep(0.1, 0.6, body.wind_left()))
	if aiming: v *= 0.6
	return v * drag() * body.pace() * carry.pace()


## Deep snow holds the legs; a trodden track much less.
func drag() -> float:
	return 1.0 - 0.45 * smoothstep(0.12, 1.1, snow - land.hole(global_position) * 0.6) if surface == &"snow" else 1.0


## Horizontal step against trunks, rocks and walls; steep snow refuses.
func slide(motion: Vector3, own := false) -> void:
	motion.y = 0.0
	var len := motion.length()
	if len < 0.00001: return
	var p := global_position
	var ahead := motion / len * 0.35
	var rise: float = land.top(p.x + ahead.x, p.z + ahead.z) - land.top(p.x, p.z)
	if not on_land: pass
	elif rise > 0.42: return
	elif own and rise > 0.0: motion *= 1.0 - clampf(rise / 0.42, 0.0, 1.0) * 0.55
	_fit(p)
	for k in 4:
		var hit := move_and_collide(motion, false, 0.01)
		if hit == null: break
		var n := hit.get_normal(); n.y = 0.0
		if n.length_squared() < 0.01: break
		motion = hit.get_remainder().slide(n.normalized()); motion.y = 0.0
		if motion.length() < 0.0005: break
	global_position.y = p.y
	var lim := Defs.MAP_HALF + 4.0
	global_position.x = clampf(global_position.x, -lim, lim); global_position.z = clampf(global_position.z, -lim, lim)


## The capsule floats a step above the ground, so that only what he could not step over stops him.
func _fit(p: Vector3) -> void:
	var c := _shape.shape as CapsuleShape3D
	var under := maxf(p.y, minf(land.top(p.x, p.z), p.y + 1.2))
	var low := under + (0.22 if stance == S.PRONE else STEP_IN if land.indoors(p) else STEP) - p.y
	var high := maxf(eye - 0.16, low + 0.36)      # shoulders. What his head meets is the business of the rig
	var r := RADIUS if stance != S.PRONE else 0.18
	if absf(c.height - (high - low)) > 0.01 or absf(_shape.position.y - (low + high) * 0.5) > 0.01 or c.radius != r:
		c.radius = r; c.height = maxf(high - low, r * 2.0); _shape.position.y = (low + high) * 0.5


## Where his feet, knees or belly rest at this point.
func rest_height(p: Vector3) -> float:
	land.in_dugout = in_dugout
	var top: float = land.top(p.x, p.z); snow = land.depth(p.x, p.z); var inside: bool = land.indoors(p)
	_ray.from = p + Vector3(0, 0.95 if stance != S.PRONE else 0.55, 0); _ray.to = p - Vector3(0, 3.5, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	on_land = not inside and (hit.is_empty() or hit.position.y <= top + 0.12)
	if inside and hit.is_empty():        # nothing built there (yet)
		surface = &"wood"; snow = 0.0; sunk = 0.0
		return top
	if not on_land:
		var who: Object = hit.collider
		surface = who.get_meta(&"surface") if who.has_meta(&"surface") else land.surface(hit.position)
		if inside and not who.has_meta(&"surface"): surface = &"snow" if not in_dugout and hit.position.y > top + 1.6 else &"wood"
		snow = 0.0; sunk = 0.02 if surface == &"snow" else 0.0
		return hit.position.y - sunk
	surface = land.surface(Vector3(p.x, top, p.z))
	var goal := 0.0
	match surface:
		&"snow": goal = snow * [0.55, 0.50, 0.20][stance] + digger.buried * minf(snow * 0.35, 0.22)
		&"crust": goal = minf(snow, 0.04)
		&"moss": goal = minf(snow, 0.05)
	goal = maxf(goal, minf(land.hole(p), snow) * (1.0 if stance != S.PRONE else 0.85))
	sunk = goal
	return top - goal


func settle(dt: float) -> void:
	var y := rest_height(global_position); var gap := global_position.y - y
	if gap > 0.5 or (_fall != 0.0 and gap > 0.02):       # over an edge
		_fall -= 9.81 * dt; grounded = false
		global_position.y = maxf(global_position.y + _fall * dt, y)
		if global_position.y <= y + 0.001:
			if _fall < -7.0: hurt(clampf((-_fall - 7.0) * 0.12, 0.05, 1.0), &"blow", global_position)
			_fall = 0.0; grounded = true
	else:
		_fall = 0.0; grounded = true
		global_position.y = lerpf(global_position.y, y, 1.0 - exp(-dt * 13.0))


## Room above to stand in?
func headroom(s: int) -> bool:
	_ray.from = global_position + Vector3(0, minf(eye, 0.6), 0); _ray.to = global_position + Vector3(0, EYES[s] + 0.02, 0)
	return get_world_3d().direct_space_state.intersect_ray(_ray).is_empty()


## Height of something solid over his head, above his feet, or a large number.
func ceiling() -> float:
	var h := head_position(); var p := global_position
	if Vector2(h.x - p.x, h.z - p.z).length() > 0.8: h = p
	_ray.from = Vector3(h.x, p.y + 0.6, h.z); _ray.to = Vector3(h.x, p.y + 3.2, h.z)
	var hit := get_world_3d().direct_space_state.intersect_ray(_ray)
	return hit.position.y - p.y if hit else 9.0


func set_stance(s: int) -> bool:
	if s == stance: return true
	stance = s
	Events.stance_changed.emit(s)
	if s == S.PRONE and Game.playing() and not land.indoors(global_position):
		var f := flat_dir()
		for k in 3: land.stamp(global_position + f * (0.35 - 0.45 * k), 0.34, snow * 0.2, f)
		Events.noise.emit(global_position, 5.0, &"step")
		throw_snow(global_position + f * 0.4 + Vector3(0, sunk, 0), f, 0.04)
	return true


# ---------------------------------------------------------------- steps, noise, stillness
func _steps(d: Vector3) -> void:
	d.y = 0.0; var len := d.length()
	if len < 0.0002 or len > 1.0 or not grounded or not Game.playing(): return
	var dir := d / len
	if stance == S.PRONE:
		_crawl += len
		if _crawl >= 0.3:
			_crawl = 0.0
			Events.crawled.emit(global_position, dir)
			_sound(3.0, &"step", global_position)
			land.stamp(global_position - dir * 0.2, 0.32, maxf(sunk, 0.03), dir)
			land.track(global_position, dir, 1.0)
			throw_snow(global_position + dir * 0.4 + Vector3(0, sunk, 0), dir, 0.025)
		return
	_stride += len
	if _stride < (1.12 if speed > 2.2 else (0.70 if stance == S.STAND else 0.52)): return
	_stride = 0.0; _foot = 1 - _foot
	var side := dir.cross(Vector3.UP) * (0.10 if _foot == 1 else -0.10)
	var at := global_position + side + dir * 0.12
	var base := 5.0 if stance == S.CROUCH else (22.0 if speed > 2.2 else 9.0 * clampf(speed / 1.1, 0.55, 1.1))
	Events.footstep.emit(at, surface, clampf(base / 22.0 + 0.15, 0.2, 1.0), stance, _foot)
	_sound(base * [0.0, 1.0][1] * _loud(), &"step", at)
	if surface in [&"snow", &"crust", &"moss"]:
		land.stamp(at, 0.14, maxf(sunk, 0.02), dir)
		if speed > 2.2 and surface != &"moss": throw_snow(at + Vector3(0, sunk, 0), -dir, 0.05)
		land.track(at, dir, clampf(0.6 + snow, 0.0, 1.0) if surface == &"snow" else 0.35)


## Dry snow at thirty below cries out under a boot; deep powder and moss swallow the step.
func _loud() -> float:
	var k: float = {&"snow": 1.0, &"crust": 1.25, &"ice": 0.7, &"wood": 1.0, &"rock": 0.6, &"moss": 0.5}.get(surface, 1.0)
	return k * lerpf(1.0, 0.85, smoothstep(0.4, 1.2, snow)) * lerpf(1.0, 1.35, smoothstep(-19.0, -34.0, land.air()))


func _sound(radius: float, source: StringName, at: Vector3) -> void:
	if in_dugout: radius *= 1.0 - 0.8 * _sealed()
	Events.noise.emit(at, radius, source)


func _sealed() -> float: return float(Game.ask(Game.camp, &"sealed", [], 1.0)) if in_dugout else 0.0


func _stillness(delta: float) -> void:
	var head := head_position(); var hv := (head - _head_was).length() / delta; _head_was = head
	var busy := maxf(speed / 0.12, hv / 0.45)
	for i in 2:
		var p: Vector3 = hands.h[i].palm.origin - head
		busy = maxf(busy, (p - _hand_was[i]).length() / delta / 0.9); _hand_was[i] = p
	busy = maxf(busy, shaking * 2.0)
	_still = clampf(_still + delta / 2.0, 0.0, 1.0) if busy < 1.0 else maxf(_still - delta * 3.0 * minf(busy, 3.0), 0.0)


## Work other than walking: digging, spanning, striking.
func effort_pulse(level: float, seconds: float) -> void:
	if level >= _pulse or _pulse_t <= 0.0: _pulse = level
	_pulse_t = maxf(_pulse_t, seconds)


func effort() -> float:
	var v := speed / maxf(drag() * body.pace(), 0.3)
	var walk := 0.40 * v / WALK if v <= WALK else 0.40 + 0.60 * minf((v - WALK) / (RUN - WALK), 1.0)
	if stance != S.STAND: walk = 0.42 * minf(v / (CROUCH if stance == S.CROUCH else CRAWL), 1.0)
	return maxf(walk * (1.0 + 0.25 * minf(snow, 1.0) * float(surface == &"snow") + carry.load_kg() * 0.012), _pulse if _pulse_t > 0.0 else 0.0)


# ---------------------------------------------------------------- being alive
func _live(delta: float) -> void:
	_pulse_t -= delta
	_env_t -= delta
	if _env_t <= 0.0:
		_env_t = 0.2
		var k := Defs.difficulty(); var p := global_position
		_env.air = land.air(); _env.wind = land.wind(p + Vector3(0, eye, 0)) * (0.5 if stance == S.PRONE else 1.0); _env.cold = k.cold; _env.hunger = k.hunger
	_env.effort = effort(); _env.stance = stance; _env.depth = snow; _env.buried = digger.buried
	_env.shelter = lerpf(0.45, 1.0, _sealed()) if in_dugout else 0.0; _env.shiver = shaking
	for part: StringName in body.step(delta, _env):
		Events.frostbite.emit(part, body.frost[part]); Events.player_hurt.emit(0.25, &"cold", head_position())
		haptic(0 if part == &"fingers_l" else 1, 0.5, 0.2)
	_winded = body.wind_left() < (0.35 if _winded else 0.12)
	# teeth
	_teeth -= delta
	if body.shiver > 0.12 and _teeth <= 0.0:
		_teeth = 0.55
		if shaking > 0.3: Events.shivered.emit(shaking)
		_sound(5.0 * clampf(body.shiver, 0.3, 1.0), &"teeth", head_position())
	# the legs
	_stumble -= delta
	var lame: float = body.stumbling()
	if lame > 0.0 and speed > 0.4:
		_stumble_next -= delta * lame * (1.0 + speed)
		if _stumble_next <= 0.0:
			_stumble_next = randf_range(4.0, 9.0); _stumble = 1.3; feel.jolt(0.5)
			if stance == S.STAND: rig.knees()
			Events.noise.emit(global_position, 8.0, &"step")
	if _pinner:
		if not is_instance_valid(_pinner): unpinned()
		else:
			_pin_t += delta
			var limit: float = PIN_TIME[mini(_pins - 1, 1)]
			var frac := clampf(_pin_t / limit, 0.0, 1.0)
			_pin_pulse -= delta
			if _pin_pulse <= 0.0:
				_pin_pulse = lerpf(0.65, 0.16, frac)
				var strn := lerpf(0.22, 0.85, frac)
				for i in 2: haptic(i, strn, 0.05)
			if _pin_t > limit: _down(&"captured")
	if alive and not body.conscious(): _down(&"cold" if body.core <= Body.OUT else &"blow")


func _down(reason: StringName) -> void:
	alive = false; wish = Vector3.ZERO; _pinner = null
	hands.drop_all()
	Events.player_down.emit(reason)


func hurt(amount: float, kind: StringName, from: Vector3) -> void:
	if not alive: return
	body.trauma = minf(body.trauma + amount, 1.0)
	Events.player_hurt.emit(amount, kind, from)
	feel.hurt(amount, kind, from)
	for i in 2: haptic(i, clampf(0.4 + amount, 0.0, 1.0), 0.25 if kind == &"shock" else 0.12)
	digger.reset(digger.buried * 0.4)


func pinned(by: Node3D) -> void:
	if _pinner == by or not alive: return
	_pinner = by; _pins += 1; _pin_t = 0.0; _pin_pulse = 0.0
	digger.reset(); wish = Vector3.ZERO
	rig.held_down(true); feel.jolt(1.0)
	if int(Settings.value("aid/prompts")) > 0:
		var btn: String = Game.ask(Game.ui, &"control", [&"weapon"], "A" if int(Settings.value("vr/dominant_hand")) == 1 else "X")
		Events.prompt.emit("Pinned. Tap %s for the skillet and strike the optics." % btn, 5.0)


func unpinned() -> void:
	_pinner = null; _pin_pulse = 0.0
	rig.held_down(false)


func is_pinned() -> bool: return _pinner != null
func pinner() -> Node3D: return _pinner


# ---------------------------------------------------------------- contract
func place(xf: Transform3D, s: int = S.STAND) -> void:
	if not alive: alive = true; body.trauma = 0.0; if body.core < 33.0: body.rest()
	_pinner = null; _pin_pulse = 0.0; rig.held_down(false)
	velocity = Vector3.ZERO; _drive = Vector3.ZERO; _fall = 0.0; speed = 0.0; _stride = 0.0; _still = 0.0; wish = Vector3.ZERO
	_stumble = 0.0; _winded = false; _pulse = 0.0; _pulse_t = 0.0; _teeth = 0.0
	yaw = atan2(xf.basis.z.x, xf.basis.z.z)
	stance = s; eye = EYES[s]; digger.reset()
	global_position = xf.origin + Vector3(0, 0.3, 0)
	if is_inside_tree(): global_position.y = rest_height(global_position)
	Events.stance_changed.emit(s)
	rig.on_place(yaw, s); feel.clear()


func camera() -> Camera3D: return rig.cam
func head() -> Transform3D: return rig.head
func head_position() -> Vector3: return rig.head.origin
## The button "I am standing straight" of the settings page.
func calibrate_height() -> bool: return rig.has_method("calibrate_height") and rig.calibrate_height()
func look_dir() -> Vector3: return -rig.head.basis.z
func feet_position() -> Vector3: return global_position
func flat_dir() -> Vector3: return Vector3(-sin(yaw), 0, -cos(yaw))
func chest() -> Transform3D: return view.torso()
func chest_position() -> Vector3: return view.torso().origin
func hand_transform(i: int) -> Transform3D: return hands.h[i].shown
func held(i: int) -> Node3D: return hands.held(i)
func buried() -> float: return digger.buried
func twig() -> bool: return carry.mouth != null
func stillness() -> float: return _still
func set_control(on: bool) -> void: _control = on
func haptic(i: int, strength: float, seconds: float) -> void: rig.haptic(i, strength * (1.0 - 0.5 * body.clumsy(i)), seconds)
func warm(watts: float, seconds: float) -> void: body.warm(watts, seconds)
func throw_snow(at: Vector3, dir: Vector3, amount: float) -> void: feel.clumps(at, dir, amount)


func give(item: Item, hand := -1) -> bool:
	if item == null: return false
	if hand >= 0:
		if hands.held(hand): return false
		return hands.grab(hand, item)
	if carry.put(item): return true
	for i in [1, 0]:
		if hands.held(i) == null: return hands.grab(i, item)
	return false


func drop(i: int) -> void: hands.let_go(i, hands.h[i].vel)


## Camp takes ownership when moving supplies into storage.
func detach(item: Item) -> void:
	for i in 2:
		if hands.held(i) == item:
			drop(i)
			return
	carry.take(item)


func stow(item: Item) -> bool:
	for i in 2:
		if hands.held(i) == item: return hands.stow(i)
	return carry.put(item)


func carried() -> Array[Item]:
	var out: Array[Item] = carry.all()
	for i in 2:
		if hands.item(i): out.append(hands.item(i))
	return out


func strip() -> Array[Item]:
	for i in 2:
		var it: Item = hands.item(i)
		if hands.held(i) and it == null: hands.let_go(i)
		elif it: hands.let_go(i); it.freeze = true
	var out: Array[Item] = []
	for it: Item in carry.all(): carry.take(it); out.append(it)
	return out


func heat_signature() -> float:
	return body.signature(stance, digger.buried, twig()) * (1.0 - _sealed())


func noise_level() -> float:
	var quiet := 1.0 - 0.8 * _sealed()
	if carry.mouth: quiet *= 0.4
	return maxf((0.6 + 3.4 * body.exertion) * quiet, 5.0 * body.shiver * (1.0 - 0.6 * digger.buried) * (1.0 - 0.8 * _sealed()))


## For Camp and tests: under the snow at once, and the twig between his teeth.
func set_buried(v: float) -> void: digger.reset(v); if is_inside_tree(): global_position.y = rest_height(global_position)
func set_twig(on: bool) -> bool:
	if on: return twig() or hands.twig_in()
	hands.twig_out(); return true


func bitten(_kind: StringName, n: int, hand: int) -> void:
	haptic(hand, 0.35, 0.03); feel.bite(n)


## Movement, look and work for automated play; see bot_rig.gd.
func bot_input(d: Dictionary) -> void:
	if rig.has_method("bot_input"): rig.bot_input(d)


func save_state() -> Dictionary:
	var things := []
	for it in carried():
		var d: Dictionary = it.save_state(); d.kind = String(it.kind)
		d.on = "mouth" if it == carry.mouth else ""
		things.append(d)
	return {body = body.save_state(), items = things}


func load_state(d: Dictionary) -> void:
	body.load_state(d.get("body", {}))
	for it in strip():
		if it.kind not in [&"crossbow", &"skillet"]: Game.ask(Game.arms, &"remove_item", [it])
	for s: Dictionary in d.get("items", []):
		var kind := StringName(s.get("kind", "")); var it: Item = null
		match kind:
			&"crossbow": it = Game.ask(Game.arms, &"crossbow")
			&"skillet": it = Game.ask(Game.arms, &"skillet")
			_: it = Game.ask(Game.arms, &"spawn_item", [kind, chest()])
		if it == null: continue
		it.load_state(s)
		carry.put(it)
		if s.get("on", "") == "mouth": hands.twig_in()
