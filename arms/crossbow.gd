extends "res://arms/thing.gd"
## The Mättääjä-3000. Physical draw and assisted loading share a latch and quiver.

const Geo := preload("res://arms/geo.gd")
const Flight := preload("res://arms/flight.gd")
const BowGrip := preload("res://arms/bow_grip.gd")

enum Phase { REST, DRAWING, LATCHED, BROKEN }

const SPEED := 46.0
const BREAK := 0.62              # trigger travel at which the peg lifts the string: a point one learns
const WALL := 0.46               # where resistance starts
const DRY := 0.35                # let go beyond this part of the draw and it counts as a dry fire
const RISK := 1.14               # past full draw the ski may split
const OVERDRAW_GRACE := 0.85     # seconds of escalating warning past RISK before snap risk begins
const RAIL_BACK := Vector3(0, Geo.AXIS_Y, Geo.LATCH_Z - 0.004)
const RAIL_FRONT := Vector3(0, Geo.AXIS_Y, Geo.LATCH_Z - 0.004 - Geo.BOLT_LENGTH)
const SPAN := 2.6                # seconds, assisted draw
const LOAD := 1.35
const REPAIR := 7.0

var arms: Node
var phase := Phase.REST
var travel := 0.0                # of the string, metres
var loaded: Node3D               # the bolt in the groove
var wear := 0.0                  # of the ski, 0..1
var repairs := 0
var sight_charge := 1.0
var fore: BowGrip
var string: BowGrip

var _mat: ShaderMaterial
var _trigger := 0.0
var _trigger_free := true        # has been let out since the last shot
var _strain_t := 0.0
var _over_t := 0.0
var _over := 0.0
var _pull_offset := 0.0
var _haptic_t := 0.0
var _buzz := 0.0                 # after the release: limbs and string swing out
var _buzz_t := 0.0
var _kick := 0.0
var _smooth := Transform3D.IDENTITY
var _smooth_set := false
var _sway_t := 0.0
var _rng := RandomNumberGenerator.new()
var _lens: MeshInstance3D
var _shown := {}
var _mend_t := 0.0
var _mend_prompt_cd := 0.0

# assisted loading and bot poses
var _aim := 0.0
var _work := 0.0                 # blend into the working pose
var _work_p := 0.0
var _working := false
var _work_kind: StringName = &""
var _work_span := 0.0            # seconds of the work that are spanning
var _work_total := 0.0
var _desk_bolt: Node3D
var _pose_ms := 0


func build(owner_module: Node) -> void:
	arms = owner_module
	make(&"crossbow", Vector3(0.05, 0.06, 0.76), Vector3(0, 0.056, -0.17))
	var prod := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.86, 0.045, 0.05)
	prod.shape = b
	prod.position = Vector3(0, 0.061, -0.49)
	add_child(prod)
	_mat = Models.bow_material()
	model.material_override = _mat
	model.custom_aabb = AABB(Vector3(-0.5, -0.2, -0.62), Vector3(1.0, 0.4, 0.95))
	# right palm on the grip: palm faces -X of the bow, fingers forward, thumb up
	var palm := Transform3D(Basis(Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)), Vector3(0.021, 0.0, 0.004))
	grip = palm.affine_inverse()
	pose = &"pistol"
	slot = &"back"
	reach = 0.05
	half = 0.03
	sink = 0.035
	level = 0.8
	flat = Vector3.UP
	fore = BowGrip.new()
	fore.name = "ForeEnd"
	fore.position = Vector3(0, 0.03, -0.28)
	fore.break_distance = 0.42
	string = BowGrip.new()
	string.name = "String"
	string.is_string = true
	string.pose = &"bow"
	string.break_distance = 0.60
	for g: BowGrip in [fore, string]:
		g.bow = self
		add_child(g)
	_rng.seed = 3000
	_lens = MeshInstance3D.new()
	_lens.mesh = Models.mesh(&"sight_lens")
	_lens.material_override = ShaderMaterial.new()
	_lens.material_override.shader = load("res://arms/shaders/reticle.gdshader")
	_lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_lens.visible = false
	add_child(_lens)
	refresh()
	_push()


## Upgrades changed: visible parts and numbers.
func refresh() -> void:
	var mask := 1 << 0
	for u: Dictionary in arms.Upgrades.LIST:
		if u.bit and arms.has_upgrade(u.id):
			mask |= 1 << int(u.bit)
	if not arms.has_upgrade(&"heavy_string"):
		mask |= 1 << 10                       # the three-strand string
	if repairs > 0:
		mask |= 1 << 8                        # splint
	if phase == Phase.BROKEN:
		mask |= 1 << 9                        # splinters
	_mat.set_shader_parameter("parts", mask)
	_lens.visible = arms.has_upgrade(&"sight")
	if _lens.visible:
		var v := muzzle_speed()
		_lens.material_override.set_shader_parameter("drops", Vector4(Flight.drop_angle(v, 10.0), Flight.drop_angle(v, 20.0),
			Flight.drop_angle(v, 30.0), Flight.drop_angle(v, 40.0)))
	_shown.clear()
	_push()


# ---- numbers
func muzzle_speed() -> float:
	return (SPEED + arms.stat(&"speed")) * (1.0 - 0.07 * wear)


## Strength the pull asks of him, 1 = the plain bow.
func pull_weight() -> float:
	return (1.0 + arms.stat(&"pull")) * (0.5 if Settings.value("access/easy_span") else 1.0)


func loudness() -> float:
	return clampf(1.0 + arms.stat(&"loud"), 0.4, 1.5)


func span_time() -> float:
	return SPAN * maxf(1.0 + arms.stat(&"span"), 0.25) * (1.0 + 0.9 * arms.weakness()) * (0.75 if Settings.value("access/easy_span") else 1.0)


func load_time() -> float:
	return LOAD * maxf(1.0 + arms.stat(&"load"), 0.4)


## Seconds to have it in the hands from the back.
func ready_time() -> float:
	return 0.9 * (1.0 - arms.stat(&"ready"))


func broken() -> bool:
	return phase == Phase.BROKEN


func spanned() -> bool:
	return phase == Phase.LATCHED


func ready_to_fire() -> bool:
	return phase == Phase.LATCHED and loaded != null


# ---- geometry
func nock_point() -> Vector3:
	return Geo.nock(travel)


func seat_pose() -> Transform3D:
	return Transform3D(Basis.IDENTITY, Geo.SEAT)


## World pose the bolt leaves from: exactly along the groove.
func muzzle() -> Transform3D:
	return (global_transform * seat_pose()).orthonormalized()


static func _side(i: int, right: Transform3D) -> Transform3D:
	if i == Defs.Hand.RIGHT:
		return right
	var m := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	return m * right * m


## Palm (right hand; the left is its mirror image) under the fore-end, fingers up the far side.
func fore_palm(i: int) -> Transform3D:
	var f := Vector3(-0.90, 0.10, -0.42).normalized()
	var y := Vector3(0.0, -1, 0)
	y = (y - f * y.dot(f)).normalized()
	var z := -f
	return _side(i, Transform3D(Basis(y.cross(z), y, z), Vector3(0.012, 0.030, -0.28)))


## Palm over the stock, fingers hooked in front of the string on both sides of the groove.
func string_palm(i: int) -> Transform3D:
	var n := nock_point()
	return _side(i, Transform3D(Basis(Vector3.RIGHT, -0.25), Vector3(0.0, n.y + 0.030, n.z + 0.062)))


# ---- hands
func offers(g: Handle, i: int) -> bool:
	if stowed or not visible:
		return false
	if g == string:
		if _working or phase == Phase.LATCHED or phase == Phase.BROKEN:
			return false
		# both hands, one on the stock. With the light bowstring the bow may also lie somewhere.
		return (hand >= 0 and hand != i) or (hand < 0 and Settings.value("access/easy_span"))
	return hand >= 0 and hand != i


func is_two_handed() -> bool:
	return hand >= 0 and (fore.hand >= 0 or string.hand >= 0)


func second_grip(i: int, palm: Vector3) -> Node3D:
	var a := string.grab_distance(palm, i)
	var b := fore.grab_distance(palm, i)
	if a <= 0.09 and a <= b:
		return string
	if b <= 0.14:
		return fore
	return null


func grip_taken(g: Handle, _i: int) -> void:
	if g == string:
		if phase == Phase.REST:
			phase = Phase.DRAWING
		_over_t = 0.0
		if hand < 0:
			freeze = true
			set_physics_process(false)
			settled = true
		_pull_offset = INF
	else:
		g.offset = INF * Vector3.ONE


func grabbed(i: int) -> void:
	super(i)
	if loaded: loaded.visible = true
	_smooth_set = false
	_trigger_free = false


func let_go(i: int, velocity: Vector3, spin: Vector3) -> void:
	desk_work_cancel()
	super(i, velocity, spin)


func stow(s: StringName) -> void:
	desk_work_cancel()
	if loaded: loaded.visible = false
	super(s)


func held(i: int, palm: Transform3D, delta: float) -> void:
	var want := palm * grip_for(i)
	var two := fore.hand >= 0
	if two:
		# both hands define the line: turn about the main grip until the fore-end is where the other palm is
		if not fore.offset.is_finite():
			fore.offset = global_transform.affine_inverse() * fore.palm_at.origin
		var from := (want.basis * fore.offset).normalized()
		var to := (fore.palm_at.origin - want.origin).normalized()
		var axis := from.cross(to)
		if axis.length_squared() > 1e-10 and from.dot(to) > 0.2:
			var turn := Basis(axis.normalized(), from.angle_to(to))
			want.basis = turn * want.basis
	var desk := not Game.xr_active
	var steady: bool = two or (desk and not _working)
	_sway_t += delta
	var calm: bool = Settings.value("access/reduce_motion")
	var steady_bonus := clampf(1.0 - arms.stat(&"steady"), 0.25, 1.0)
	var sway: float = (0.0024 if steady else 0.0085) * (1.0 + 1.6 * arms.weakness()) * steady_bonus * (0.0 if calm else 1.0)
	var droop: float = 0.0 if steady else -0.022 * steady_bonus
	var a := Vector3(droop + sway * (sin(_sway_t * 1.31) + 0.6 * sin(_sway_t * 2.9 + 1.0) + 0.25 * sin(_sway_t * 7.3)),
		sway * (sin(_sway_t * 1.03 + 2.0) + 0.6 * sin(_sway_t * 2.3)), sway * 0.6 * sin(_sway_t * 0.9))
	want.basis = want.basis * Basis.from_euler(a)
	if not _smooth_set or _smooth.origin.distance_to(want.origin) > 0.45 or _smooth.basis.z.dot(want.basis.z) < 0.6:
		_smooth = want
		_smooth_set = true
	# three kilos follow late, and later when one hand turns them; a sling braces the weight
	var brisk := clampf(1.0 - 0.5 * arms.stat(&"ready"), 0.5, 1.0)
	var tp := (0.016 if desk else (0.014 if two else 0.028)) * brisk
	var tr := (0.045 if desk else (0.030 if two else 0.075)) * brisk
	_smooth.origin = _smooth.origin.lerp(want.origin, 1.0 - exp(-delta / tp))
	_smooth.basis = Basis(_smooth.basis.get_rotation_quaternion().slerp(want.basis.get_rotation_quaternion(), 1.0 - exp(-delta / tr)))
	var out := _smooth
	if _kick > 0.001:
		out.basis = out.basis * Basis(Vector3.RIGHT, 0.055 * _kick)
		out.origin += out.basis.z * 0.012 * _kick
	global_transform = out


func trigger(_i: int, value: float) -> void:
	if value < 0.25:
		_trigger_free = true
	# frozen fingers feel less and need more
	var brk := minf(BREAK + 0.22 * arms.clumsy(), 0.92)
	if phase == Phase.LATCHED and _trigger < WALL and value >= WALL:
		haptic(hand, 0.12, 0.012)
	var before := _trigger
	_trigger = value
	if not _working and _trigger_free and before < brk and value >= brk:
		_trigger_free = false
		_let_off()


func trigger_pressed(_i: int) -> void:
	# Bot input has no trigger travel.
	if not Game.xr_active and _trigger_free and not _working:
		_trigger = 1.0
		_trigger_free = false
		_let_off()


func trigger_released(_i: int) -> void:
	_trigger = 0.0
	_trigger_free = true


# ---- spanning
## The palm on the string, every frame.
func pull(palm: Transform3D, delta: float) -> void:
	if phase != Phase.DRAWING and phase != Phase.LATCHED:
		return
	var p := global_transform.affine_inverse() * palm.origin
	if _pull_offset == INF:
		_pull_offset = p.z - Geo.BRACE_Z - travel
	var easy: bool = Settings.value("access/easy_span")
	var want := (p.z - Geo.BRACE_Z - _pull_offset) * (2.0 if easy else 1.0)
	draw_to(want, delta, 1.0 if easy else 1.22)


## Moves the string towards a travel in metres. The nearer to full draw, the slower it follows the hand.
func draw_to(want: float, delta: float, limit := 1.0) -> void:
	want = clampf(want, 0.0, Geo.DRAW * limit)
	if phase == Phase.DRAWING:
		var x := travel / Geo.DRAW
		var tau: float = lerpf(0.014, 0.085, x * x) * pull_weight() * (1.0 + 1.5 * arms.weakness())
		travel += (want - travel) * (1.0 - exp(-delta / tau))
		if travel < Geo.DRAW * 0.997 and want >= Geo.DRAW and travel > Geo.DRAW * 0.985:
			travel = Geo.DRAW
		if travel >= Geo.DRAW * 0.997:
			_latch(want / Geo.DRAW)
		_strain(travel / Geo.DRAW, delta)
	elif phase == Phase.LATCHED:
		_over = want / Geo.DRAW
		if _over > 1.0:
			_strain(_over, delta)
			travel = minf(want, Geo.MAX_TRAVEL)
		else:
			travel = Geo.DRAW
		if _over > RISK:
			_over_t += delta
			var warn := clampf(_over_t / OVERDRAW_GRACE, 0.0, 1.0)
			if _haptic_t == 0.0:
				haptic(string.hand, clampf(0.55 + 0.45 * warn, 0.0, 1.0), 0.04)
				haptic(hand, clampf(0.40 + 0.60 * warn, 0.0, 1.0), 0.04)
			if Settings.value("game/overdraw") and _over_t > OVERDRAW_GRACE:
				var rate := (0.75 + 12.0 * (_over - RISK)) * (1.0 + 3.0 * wear) * maxf(1.0 + arms.stat(&"wear"), 0.3)
				if _rng.randf() < 1.0 - exp(-rate * delta):
					snap()
		else:
			_over_t = maxf(_over_t - delta, 0.0)
	_push()


func _latch(want_ratio := 1.0) -> void:
	travel = Geo.DRAW
	phase = Phase.LATCHED
	_over = maxf(want_ratio, 1.0)
	_over_t = 0.0
	_trigger_free = _trigger < 0.25
	var sh := string.hand
	haptic(hand, 1.0, 0.035)
	haptic(sh, 1.0, 0.035)
	Events.bow_latched.emit(global_transform * nock_point())
	if sh >= 0 and want_ratio <= 1.10:
		_free_string.call_deferred(sh)


func _free_string(h: int) -> void:
	if string.hand != h:
		return
	Game.ask(Game.player, &"drop", [h])
	if string.hand == h:
		string.let_go(h, Vector3.ZERO, Vector3.ZERO)


func string_released(_i: int) -> void:
	_pull_offset = INF
	if phase == Phase.DRAWING:
		_spring_back()
	elif phase == Phase.LATCHED:
		travel = Geo.DRAW
		_push()
	if hand < 0 and not stowed and settled and snow_height(global_position) == -INF:
		release()


## The string goes forward with nothing to push.
func _spring_back() -> void:
	var x := travel / Geo.DRAW
	phase = Phase.REST
	travel = 0.0
	if x > DRY:
		_dry_fire(x)
	elif x > 0.06:
		_buzz = x * 0.3
		_buzz_t = 0.0
	_push()


func _dry_fire(x: float) -> void:
	_buzz = x
	_buzz_t = 0.0
	_kick = x * 0.8
	wear = minf(wear + 0.085 * x * x * maxf(1.0 + arms.stat(&"wear"), 0.3), 1.0)
	haptic(hand, 0.9 * x, 0.09)
	var p := global_transform * Geo.nock(0.0)
	Events.bow_dry_fire.emit(p)
	Events.noise.emit(p, 38.0 * x * loudness(), &"twang")
	if Settings.value("game/overdraw") and wear > 0.75 and _rng.randf() < (wear - 0.75) * 1.6 * x:
		snap()


## The ski splits.
func snap() -> void:
	if phase == Phase.BROKEN:
		return
	var p := global_transform * (Geo.PROD + Vector3(0.18, 0, 0.05))
	phase = Phase.BROKEN
	travel = 0.0
	_buzz = 1.0
	_buzz_t = 0.0
	_kick = 1.0
	_working = false
	_drop_desk_bolt()
	if loaded:
		var b := loaded
		loaded = null
		b.release(global_transform.basis * Vector3(0.6, 1.0, -1.5))
	haptic(hand, 1.0, 0.25)
	haptic(string.hand, 1.0, 0.25)
	refresh()
	Events.bow_snapped.emit(p)
	Events.noise.emit(p, 30.0, &"twang")
	if hand >= 0 or string.hand >= 0:
		Game.ask(Game.player, &"hurt", [arms.SNAP_HURT, &"snap", p])


func repair_cost() -> Dictionary:
	return {&"wood": 1, &"wire": 1}


## New splint and lashing. Payment is the caller's business.
func repair() -> bool:
	if phase != Phase.BROKEN and wear < 0.15:
		return false
	if phase == Phase.BROKEN:
		phase = Phase.REST
		repairs += 1
	wear = 0.0
	travel = 0.0
	refresh()
	return true


# ---- loading and shooting
func wants_bolt() -> bool:
	return phase == Phase.LATCHED and loaded == null and visible and not stowed


## Distance and alignment of a bolt transform relative to the rail segment (nock to muzzle).
func rail_fit(xf: Transform3D) -> Dictionary:
	var local := global_transform.affine_inverse() * xf
	var p := local.origin
	var radial := Vector2(p.x, p.y - Geo.AXIS_Y).length()
	var along_err := maxf(maxf(RAIL_FRONT.z - p.z, p.z - RAIL_BACK.z), 0.0)
	var straight := local.basis.z.normalized().dot(Vector3.BACK)
	return {radial = radial, along_err = along_err, dist = sqrt(radial * radial + along_err * along_err), straight = straight}


func try_seat_bolt(bolt: Item) -> bool:
	if not wants_bolt() or bolt == null or not is_instance_valid(bolt) or bolt.kind != &"bolt":
		return false
	if bolt.get("broken") or bolt.get("seated") or bolt.get("flying"):
		return false
	var fit := rail_fit(bolt.global_transform)
	if fit.radial < 0.09 and fit.along_err <= 0.05 and fit.straight > 0.62:
		seat(bolt)
		return true
	return false


func seat(b: Node3D, restoring := false) -> void:
	if not restoring and not wants_bolt():
		return
	var h: int = b.hand
	loaded = b
	b.seated = true
	b.stowed = false
	b.visible = not stowed
	b.freeze = true
	b.collision_layer = 0
	b.set_physics_process(false)
	b.set_process(false)
	b._view(true)
	b.global_transform = global_transform * seat_pose()
	if restoring: return
	haptic(h, 0.7, 0.025)
	haptic(hand, 0.35, 0.02)
	Events.bolt_seated.emit(b.global_position)
	if h >= 0:
		_free_hand.call_deferred(b, h)


func _free_hand(b: Node3D, h: int) -> void:
	if b.hand != h:
		return
	Game.ask(Game.player, &"drop", [h])
	if b.hand == h:
		b.let_go(h, Vector3.ZERO, Vector3.ZERO)


## Takes the bolt out again (bow put away for the day, night over).
func unload() -> Node3D:
	var b := loaded
	loaded = null
	if b:
		b.seated = false
	return b


func _let_off() -> void:
	if phase != Phase.LATCHED or string.hand >= 0:
		return
	var b := loaded
	phase = Phase.REST
	travel = 0.0
	if b == null:
		_dry_fire(1.0)
		_push()
		return
	loaded = null
	_buzz = 0.8
	_buzz_t = 0.0
	_kick = 1.0
	wear = minf(wear + 0.006 * maxf(1.0 + arms.stat(&"wear"), 0.3), 1.0)
	var xf := muzzle()
	var v := -xf.basis.z * muzzle_speed()
	arms.shots += 1
	b.launch(arms.shots, xf, v)
	haptic(hand, 1.0, 0.07)
	haptic(fore.hand, 0.8, 0.06)
	Events.bolt_fired.emit({id = b.id, pos = xf.origin, vel = v, head = b.head})
	Events.noise.emit(xf.origin, 35.0 * loudness(), &"twang")
	_push()


# ---- every frame
func _process(delta: float) -> void:
	if not visible:
		return
	if loaded:
		loaded.global_transform = global_transform * seat_pose()
	if _kick > 0.0:
		_kick = maxf(_kick * exp(-delta / 0.07) - 0.002, 0.0)
	if _buzz > 0.0:
		_buzz_t += delta
		if _buzz * exp(-_buzz_t / 0.10) < 0.004:
			_buzz = 0.0
		_push()
	if _lens.visible:
		_run_sight(delta)
	if phase == Phase.BROKEN and hand >= 0:
		_mend_in_hand(delta)
	var tr := snappedf(_trigger, 0.02)
	if _shown.get("trigger", -1.0) != tr:
		_shown.trigger = tr
		_mat.set_shader_parameter("trigger", tr)


func _run_sight(delta: float) -> void:
	var on := hand >= 0 and sight_charge > 0.0
	if on:
		var eye: Variant = Game.ask(Game.player, &"head_position", [], global_position)
		var near: bool = (eye as Vector3).distance_to(global_transform * Vector3(0, 0.16, 0.05)) < 0.45
		on = near
		if near:
			sight_charge = maxf(sight_charge - delta / 480.0, 0.0)
	# a dying cell flickers first
	var light := 0.0 if not on else (1.0 if sight_charge > 0.06 or fmod(_sway_t, 0.9) > 0.25 else 0.25)
	if _shown.get("light", -1.0) != light:
		_shown.light = light
		_lens.material_override.set_shader_parameter("light", light)


## Everything the shader needs to bend the ski and hang the string on it.
func _push() -> void:
	if _mat == null:
		return
	var swing := 0.0
	if _buzz > 0.0:
		swing = _buzz * exp(-_buzz_t / 0.10) * cos(_buzz_t * TAU * 24.0)
	var theta := Geo.bend(travel) + swing * 0.09
	var l := Geo.tip(theta, -1.0)
	var r := Geo.tip(theta, 1.0)
	var n := Geo.nock(travel) + Vector3(0, 0, swing * 0.022)
	if phase == Phase.BROKEN:
		r = split(r)
		n = (l + r) * 0.5 + Vector3(0.03, -0.10, 0.05)
	_mat.set_shader_parameter("theta", theta)
	_mat.set_shader_parameter("tip_l", l)
	_mat.set_shader_parameter("tip_r", r)
	_mat.set_shader_parameter("nock", n)
	_mat.set_shader_parameter("hum", swing * 0.006 if phase != Phase.BROKEN else 0.0)
	_mat.set_shader_parameter("rod", travel)
	string.position = n


## The broken limb hangs from its last fibres. Same turn as in the shader.
static func split(p: Vector3) -> Vector3:
	var q := Geo.prod_frame().affine_inverse() * p
	var c := Vector3(Geo.FIXED + Geo.BREAK_AT, 0, 0.010)
	q = c + Basis.from_euler(Vector3(0.25, -0.75, -0.62)) * (q - c)
	return Geo.prod_frame() * q


func _strain(x: float, delta: float) -> void:
	_strain_t += delta
	_haptic_t += delta
	if _strain_t > 1.0 / 15.0:
		_strain_t = 0.0
		Events.bow_strain.emit(minf(x, 1.1), global_transform * Vector3(0, 0.06, -0.5))
	if _haptic_t > 0.03:
		_haptic_t = 0.0
		var f := x * x * 0.55 * minf(pull_weight(), 1.3)
		if x > 1.0:
			f += (x - 1.0) * 4.0
		haptic(string.hand, clampf(f, 0.02, 1.0), 0.035)
		haptic(hand, clampf(f * 0.55, 0.0, 1.0), 0.035)


func haptic(i: int, strength: float, seconds: float) -> void:
	if i >= 0:
		Game.ask(Game.player, &"haptic", [i, strength, seconds])


# ---- repair in the field: a stake held against the split ski, with wire in the pocket
func _field_parts() -> Array:
	var wood: Item
	var wire: Item
	for it: Variant in Game.ask(Game.player, &"carried", [], []):
		if it is Item and it.kind == &"wood" and wood == null: wood = it
		if it is Item and it.kind == &"wire" and wire == null: wire = it
	return [wood, wire] if wood and wire else []


func _mend_in_hand(delta: float) -> void:
	if not Game.xr_active:
		return
	_mend_prompt_cd = maxf(_mend_prompt_cd - delta, 0.0)
	var other: Variant = Game.ask(Game.player, &"held", [1 - hand])
	if other is Item and other.kind == &"wood":
		var dist := to_local(other.global_position).distance_to(Geo.PROD + Vector3(0.12, 0, 0))
		if dist < 0.45:
			var has_wire := not _field_parts().is_empty()
			if not has_wire:
				_mend_t = maxf(_mend_t - delta, 0.0)
				if _mend_prompt_cd <= 0.0:
					Events.prompt.emit("Needs copper wire to bind the ski.", 3.0)
					_mend_prompt_cd = 5.0
				return
			if dist < 0.16:
				if _mend_t == 0.0 and _mend_prompt_cd <= 0.0:
					Events.prompt.emit("Hold the stake to the split ski to bind it.", 3.0)
					_mend_prompt_cd = 5.0
				_mend_t += delta
				if fmod(_mend_t, 0.4) < delta:
					haptic(1 - hand, 0.4, 0.03)
				if _mend_t > REPAIR * 0.6:
					_mend_t = 0.0
					if _mend():
						Events.prompt.emit("Ski bound.", 2.0)
			else:
				_mend_t = maxf(_mend_t - delta, 0.0)
				if _mend_prompt_cd <= 0.0:
					Events.prompt.emit("Hold the stake to the split ski to bind it.", 3.0)
					_mend_prompt_cd = 5.0
			return
	_mend_t = maxf(_mend_t - delta, 0.0)


func _mend() -> bool:
	var parts := _field_parts()
	if parts.is_empty():
		return false
	for it: Item in parts:
		if it.hand >= 0:
			Game.ask(Game.player, &"drop", [it.hand])
		arms.remove_item(it)
	if repair():
		Game.ask(Game.audio, &"play", [&"camp/install", global_position, -4.0])
		return true
	return false


# ---- assisted loading
func desk_work_time() -> float:
	if string.hand >= 0:
		return 0.0
	if _working:
		return _work_total
	if phase == Phase.BROKEN:
		return 0.0 if _field_parts().is_empty() else REPAIR
	var has_bolt: bool = loaded == null and arms.bolt_count() > 0
	if phase == Phase.LATCHED:
		return load_time() if has_bolt else 0.0
	return span_time() + (load_time() if has_bolt else 0.0)


func desk_work(t: float) -> void:
	if not _working:
		_work_total = desk_work_time()
		if _work_total <= 0.0:
			return
		_working = true
		_work_kind = &"mend" if phase == Phase.BROKEN else &"span"
		_work_span = span_time() if phase != Phase.LATCHED else 0.0
		if phase == Phase.REST:
			phase = Phase.DRAWING
	var now := t * _work_total
	_work_p = now
	if _work_kind == &"mend":
		return
	if now < _work_span or phase == Phase.DRAWING:
		if phase == Phase.DRAWING:
			var want := _heave(now / maxf(_work_span, 0.01)) * Geo.DRAW
			travel = maxf(travel, want)
			if now >= _work_span * 0.94:
				_latch()
			_strain(travel / Geo.DRAW, get_process_delta_time())
			_push()
	elif loaded == null and phase == Phase.LATCHED:
		var k := (now - _work_span) / load_time()
		if _desk_bolt == null and k > 0.38:
			_desk_bolt = arms.quiver_take(1 - hand if hand >= 0 else 0)
			if _desk_bolt:
				_desk_bolt.freeze = true
				_desk_bolt.collision_layer = 0
				_desk_bolt._view(true)
		if _desk_bolt and Game.xr_active:
			var above := Vector3(0, 0.11, 0.07) * (1.0 - smoothstep(0.38, 0.86, k))
			_desk_bolt.global_transform = global_transform * seat_pose().translated(above)
		if _desk_bolt and k > 0.86:
			var b := _desk_bolt
			_desk_bolt = null
			seat(b)


## Two heaves with a breath between them.
static func _heave(t: float) -> float:
	t = clampf(t / 0.94, 0.0, 1.0)
	if t < 0.12: return 0.0
	if t < 0.50: return 0.56 * smoothstep(0.12, 0.50, t)
	if t < 0.60: return 0.56 - 0.0 * t
	return lerpf(0.56, 1.0, smoothstep(0.60, 1.0, t))


func desk_work_done() -> void:
	desk_work(1.0)
	if _work_kind == &"mend":
		_mend()
	if _desk_bolt:
		var b := _desk_bolt
		_desk_bolt = null
		seat(b)
	_working = false


func desk_work_cancel() -> void:
	if not _working:
		return
	_working = false
	_drop_desk_bolt()
	if phase == Phase.DRAWING:
		if Game.xr_active:
			# Easing off the assist button safely lets the string down.
			phase = Phase.REST
			travel = 0.0
			_push()
		else:
			_spring_back()


func _drop_desk_bolt() -> void:
	if _desk_bolt:
		var b := _desk_bolt
		_desk_bolt = null
		if not arms.quiver_put(b):
			b.release()


## Bow in camera space, then the palms on it.
func desk_pose(action: StringName, work_t: float) -> Dictionary:
	var ms := Time.get_ticks_msec()
	var dt := clampf((ms - _pose_ms) * 0.001, 0.0, 0.1)
	_pose_ms = ms
	_aim = move_toward(_aim, 1.0 if action == &"aim" else 0.0, dt / 0.26)
	_work = move_toward(_work, 1.0 if action == &"work" else 0.0, dt / 0.30)
	var a := smoothstep(0.0, 1.0, _aim)
	var w := smoothstep(0.0, 1.0, _work)
	var i := hand if hand >= 0 else Defs.Hand.RIGHT
	var s := 1.0 if i == Defs.Hand.RIGHT else -1.0
	var idle := Transform3D(Basis.from_euler(Vector3(0.06, 0.16 * s, 0.10 * s)), Vector3(0.155 * s, -0.27, -0.36))
	var aim := _aim_pose()
	var work := Transform3D(Basis.from_euler(Vector3(-0.30, 0.12 * s, 0.0)), Vector3(0.075 * s, -0.345, -0.24))
	var bow := idle.interpolate_with(aim, a).interpolate_with(work, w)
	var o := 1 - i
	var off := fore_palm(o)
	if _working or work_t > 0.0:
		off = _work_hand(o, bow)
	return {main = bow * grip_for(i).affine_inverse(), off = bow * off}


## Eye behind the bolt, its tip in the middle of the view: the groove then points a little up, which is right for
## about thirty metres. With the sight, the eye is behind the lens and the 20 m mark in the middle.
func _aim_pose() -> Transform3D:
	if arms.has_upgrade(&"sight"):
		var up := Flight.drop_angle(muzzle_speed(), 20.0)
		var b := Basis(Vector3.RIGHT, up)
		return Transform3D(b, Vector3(0, 0, -0.17) - b * SIGHT)
	var pitch := 0.066
	var b2 := Basis(Vector3.RIGHT, pitch)
	return Transform3D(b2, Vector3(0, -0.0035, -0.80) - b2 * Vector3(0, Geo.AXIS_Y, -0.555))


const SIGHT := Vector3(0, 0.160, -0.015)       # middle of the sight's lens


func _work_hand(o: int, bow: Transform3D) -> Transform3D:
	var hook := string_palm(o)
	var under := fore_palm(o)
	if _work_kind == &"mend":
		var c := sin(_work_p * 5.0)
		return _side(o, Transform3D(Basis(Vector3.RIGHT, -0.5), Vector3(0.10, 0.11 + 0.03 * c, -0.47 + 0.03 * cos(_work_p * 5.0))))
	if _work_p < _work_span:
		return under.interpolate_with(hook, smoothstep(0.0, 0.10, _work_p / _work_span))
	var k := (_work_p - _work_span) / load_time()
	# over the shoulder to the quiver, back with a bolt, laid in from behind the tip
	var s := 1.0 if o == Defs.Hand.RIGHT else -1.0
	var quiver := bow.affine_inverse() * Transform3D(Basis.from_euler(Vector3(1.9, 0, 0.3 * s)), Vector3(0.20 * s, -0.02, 0.10))
	var hold := Transform3D(Basis.IDENTITY, Vector3(0, -0.036, -0.075))
	if o != Defs.Hand.RIGHT:
		var m := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
		hold = m * hold * m
	var lay := seat_pose() * hold.affine_inverse()
	var above := lay
	above.origin += Vector3(0.0, 0.10, -0.03)
	var out: Transform3D
	if k < 0.36:
		out = hook.interpolate_with(quiver, smoothstep(0.0, 0.36, k))
	elif k < 0.70:
		out = quiver.interpolate_with(above, smoothstep(0.38, 0.70, k))
	elif k < 0.88:
		out = above.interpolate_with(lay, smoothstep(0.70, 0.86, k))
	else:
		out = lay.interpolate_with(under, smoothstep(0.88, 1.0, k))
	if _desk_bolt:
		_desk_bolt.global_transform = global_transform * out * hold
	return out


# ---- save
func save_state() -> Dictionary:
	return {kind = kind, wear = wear, broken = phase == Phase.BROKEN, repairs = repairs, sight = sight_charge,
		spanned = phase == Phase.LATCHED, loaded = String(loaded.head) if loaded else ""}


func load_state(d: Dictionary) -> void:
	if loaded:
		arms.remove_item(unload())
	wear = float(d.get("wear", 0.0))
	repairs = int(d.get("repairs", 0))
	sight_charge = float(d.get("sight", 1.0))
	phase = Phase.BROKEN if d.get("broken", false) else (Phase.LATCHED if d.get("spanned", false) else Phase.REST)
	travel = Geo.DRAW if phase == Phase.LATCHED else 0.0
	_buzz = 0.0
	if phase == Phase.LATCHED and String(d.get("loaded", "")) != "":
		var b: Node3D = arms.spawn_item(&"bolt", global_transform, {head = StringName(d.loaded), frozen = true})
		seat(b, true)
	refresh()
