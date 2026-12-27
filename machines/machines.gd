extends Node3D
## The Directorate's units. Contract in docs/ARCHITECTURE.md. This node owns the pools, answers the units' questions about
## the world once, and passes sounds on. hunter.gd and drone.gd are the units, director.gd decides who is sent where.
##
## Additions to the contract:
##   release(machine)                      a scripted unit may think for itself again
##   sweep_line(from, to, n, gap) -> Array the line of night 6 in one call
##   signal cavity_found(unit, pos)        a probe of the line went into something hollow
##   spawn opts: route, script, alt, yaw, face (point) or facing (direction), asleep, sentry, ring (metres to wander), light
##   order "goto" also takes speed, near, facing, hold/seconds, scan; "post {pos, yaw}"; drones: "scan {pos}"

signal cavity_found(unit: Node3D, pos: Vector3)

const Hunter := preload("res://machines/hunter.gd")
const Drone := preload("res://machines/drone.gd")
const Senses := preload("res://machines/senses.gd")
const Effects := preload("res://machines/effects.gd")
const Director := preload("res://machines/director.gd")
const Lines := preload("res://machines/lines.gd")
const MAX_HUNTERS := 7
const MAX_DRONES := 5
const POOL_HUNTERS := 9              # wrecks stay until their unit is needed again
const POOL_DRONES := 7

var hunters: Array[Node3D] = []
var drones: Array[Node3D] = []
var units: Array[Node3D] = []
var senses := Senses.new()
var effects: Effects
var director := Director.new()
var level := 0                       # sector alert
var time := 0.0
var has_site := false
var soft_flash := false
var manual := false                  # tests call step() themselves
var pin_count := 0
var step_usec := 0.0                 # last frame's cost, for the bench

var _res := {}
var _rng := RandomNumberGenerator.new()
var _q := PhysicsRayQueryParameters3D.new()
var _paths := 0
var _quiet_until := 0.0
var _told := -1.0
var _shadowed: Node3D
var _line_hold := 0.0
var _cavities: Array[Vector3] = []
var _known := {height = false, snow = false, surface = false, trees = false, path = false, random = false, canopy = false, hole = false,
	tracks = false, stamp = false, add_track = false}      # which modules can do what
var _pit := Rect2()                  # over the dugout ground_height is its floor; the roof is found with a ray
var _pit_y := 0.0
var _warm := false


func _ready() -> void:
	_rng.seed = 7
	process_priority = 5
	_load()
	effects = Effects.new()
	effects.name = "Effects"
	add_child(effects)
	effects.setup(_res.wear)
	director.m = self
	Events.noise.connect(_on_noise)
	Events.night_started.connect(func(_n: int) -> void:
		pin_count = 0
		director.reset())
	Events.player_down.connect(func(_r: StringName) -> void: _stand_down())
	Settings.watch("access/reduce_flashes", self, func(v: bool) -> void: soft_flash = v)
	# one of each now, the rest in warm_up() or when they are needed
	_more(hunters, Hunter, 1)
	_more(drones, Drone, 1)


func _load() -> void:
	var wear := load("res://machines/textures/wear.png") as Texture2D
	_res.wear = wear
	_res.hunter = []
	for i in 3:
		_res.hunter.append(load("res://machines/gen/hunter_%d.res" % i))
	_res.drone = [load("res://machines/gen/drone_0.res"), load("res://machines/gen/drone_1.res")]
	_res.optic_glow = load("res://machines/gen/optic_glow.res")
	_res.lamp_glow = load("res://machines/gen/lamp_glow.res")
	_res.rotor_blur = load("res://machines/gen/rotor_blur.res")
	var a := ShaderMaterial.new()
	a.shader = load("res://machines/machine.gdshader")
	a.set_shader_parameter("wear", wear)
	_res.material = a
	var b := a.duplicate() as ShaderMaterial
	b.set_shader_parameter("lamp_color", Color(0.80, 0.90, 1.0))
	b.set_shader_parameter("frost_amount", 0.40)
	_res.drone_material = b
	var g := ShaderMaterial.new()
	g.shader = load("res://machines/glow.gdshader")
	_res.glow = g
	var l := g.duplicate() as ShaderMaterial
	l.set_shader_parameter("tint", Color(0.72, 0.86, 1.0))
	l.set_shader_parameter("radius", 0.42)
	l.set_shader_parameter("least", 0.006)
	l.set_shader_parameter("reach", 160.0)
	_res.lamp = l
	var r := ShaderMaterial.new()
	r.shader = load("res://machines/blur.gdshader")
	_res.blur = r


## Returns the last one made; null, and the pool as it was, when none can be: the unit's script does not compile, or this node
## has not been in the tree yet and has nothing to build one from.
func _more(pool: Array[Node3D], script: GDScript, n: int) -> Node3D:
	var u: Node3D = null
	for i in n:
		if _res.is_empty() or not script.can_instantiate():
			push_error("machines: no unit can be built%s" % [" before _ready" if _res.is_empty() else ", its script does not compile"])
			return null
		u = script.new()
		u.name = "%s%d" % ["Hunter" if script == Hunter else "Drone", pool.size() + 1]
		u.unit = pool.size() + 1
		u.build(self, _res)
		add_child(u)
		u.bind()
		pool.append(u)
		units.append(u)
	return u


# ================================================================================================== contract

func spawn(kind: StringName, pos: Vector3, opts := {}) -> Node3D:
	_ask_around()
	var drone := kind == &"drone"
	var pool := drones if drone else hunters
	if full(kind) and not _make_room(pool):
		push_warning("no room for another %s" % kind)
		return null
	var u: Node3D = null
	for x in pool:
		if not x.active:
			u = x
			break
	if u == null and pool.size() < (POOL_DRONES if drone else POOL_HUNTERS):
		u = _more(pool, Drone if drone else Hunter, 1)
	if u == null:
		# the oldest wreck makes way
		for x in pool:
			if not x.alive and (u == null or x.died_at < u.died_at):
				u = x
		if u == null:
			return null
		u.retire()
	if opts.has("facing"):
		opts = opts.duplicate()
		opts.yaw = atan2(-opts.facing.x, -opts.facing.z)
	u.kind = kind
	senses.refresh()
	u.start(pos, opts)
	return u


func full(kind: StringName) -> bool:
	if kind == &"drone":
		return count(&"drone") >= MAX_DRONES
	return count(&"hunter") + count(&"sentry") >= MAX_HUNTERS


## Someone far away and idle is called off, so that the night's script always gets its unit.
func _make_room(pool: Array[Node3D]) -> bool:
	var best: Node3D = null
	for u in pool:
		if u.active and u.alive and not u.script_mode and u.state in [&"patrol", &"scan"] and u._distance > 90.0 and (best == null or u._distance > best._distance):
			best = u
	if best:
		best.retire()
	return best != null


func clear() -> void:
	for u in units:
		if u.active:
			u.retire()
	effects.stop_all()
	_cavities.clear()
	_line_hold = 0.0
	director.reset()
	_told = -1.0
	_quiet_until = 0.0


func all() -> Array[Node3D]:
	var out: Array[Node3D] = []
	for u in units:
		if u.active:
			out.append(u)
	return out


func count(kind: StringName = &"") -> int:
	var n := 0
	for u in units:
		if u.active and u.alive and (kind == &"" or u.kind == kind):
			n += 1
	return n


func alert() -> int:
	return level


func set_alert(v: int, why: StringName = &"") -> void:
	v = clampi(v, 0, 3)
	if v == level:
		return
	var up := v > level
	level = v
	director.changed(up, why)
	Events.alert_changed.emit(v)


func order(machine: Node3D, what: StringName, args := {}) -> void:
	if machine and is_instance_valid(machine) and machine in units and machine.active:
		machine.order_to(what, args)


func release(machine: Node3D) -> void:
	if machine and is_instance_valid(machine) and machine in units:
		machine.script_mode = false


func threat() -> float:
	var t := 0.0
	for u in units:
		if not u.active or not u.alive or u.downed:
			continue
		var near := clampf(1.0 - (u._distance - 6.0) / 54.0, 0.0, 1.0)
		var x: float = maxf(u.suspicion * (0.35 + 0.65 * near), near * near * 0.45)
		if u.state in [&"attack", &"pin"]:
			x = maxf(x, 0.75 + 0.25 * near)
		elif u.state == &"track":
			x = maxf(x, 0.8)
		t = maxf(t, x)
	return clampf(t, 0.0, 1.0)


## Everything once in front of the camera, very briefly, while the screen is black.
func warm_up() -> void:
	if _warm or not is_inside_tree():
		return
	_warm = true
	while hunters.size() < POOL_HUNTERS or drones.size() < POOL_DRONES:
		if hunters.size() < POOL_HUNTERS and _more(hunters, Hunter, 1) == null or drones.size() < POOL_DRONES and _more(drones, Drone, 1) == null:
			return                         # said why; waiting for it would hang the loading screen
		await get_tree().process_frame
	var cam := get_viewport().get_camera_3d()
	var h := hunters[POOL_HUNTERS - 1]
	var d := drones[POOL_DRONES - 1]
	if cam == null or DisplayServer.get_name() == "headless" or h.active or d.active:
		return
	var at := cam.global_transform * Vector3(0, -1, -7)
	h.visible = true
	d.visible = true
	for mi: MeshInstance3D in h.meshes + [h.glow] + d.meshes + [d.blur, d.glow]:
		mi.visible = true
		mi.global_position = at
	for i in Hunter.B.COUNT:
		RenderingServer.skeleton_bone_set_transform(h.rig.skel, i, Transform3D.IDENTITY)
	for i in Drone.BONES:
		RenderingServer.skeleton_bone_set_transform(d.skel, i, Transform3D.IDENTITY)
	d.light.visible = true
	d.light.shadow_enabled = true
	d.light.global_transform = cam.global_transform
	for p: GPUParticles3D in effects.all():
		p.global_position = at
		p.restart()
		p.emitting = true
	for i in 4:
		await get_tree().process_frame
	for p: GPUParticles3D in effects.all():
		p.restart()
		p.emitting = false
	d.light.shadow_enabled = false
	for u: Node3D in [h, d]:
		if not u.active:
			u._park()


# ================================================================================================== every frame

func _process(delta: float) -> void:
	if not manual:
		step(minf(delta, 0.1))


func step(dt: float) -> void:
	var t0 := Time.get_ticks_usec()
	time += dt
	_paths = 0
	var live := false
	for u in units:
		if u.active:
			live = true
			break
	if live:
		_ask_around()
		senses.refresh()
		var eye := senses.head if senses.here else _eye()
		for u in units:
			if u.active:
				if not u.position.is_equal_approx(u.pos):
					_moved(u)
				u.step(dt, time, eye)
		if _line_hold > 0.0:
			_line_hold -= dt
			if _line_hold <= 0.0:
				_any_line(&"LINE_RESUME")
				for u in hunters:
					u.line_off = false
	director.step(dt)
	effects.step(dt)
	_lamps()
	var top := 0.0
	var who: Node3D = null
	for u in units:
		if u.active and u.alive and u.suspicion > top:
			top = u.suspicion
			who = u
	if absf(top - _told) > 0.02 or (top == 0.0) != (_told == 0.0):
		_told = top
		Events.detection.emit(top, who)
	step_usec = Time.get_ticks_usec() - t0


func _eye() -> Vector3:
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	return c.global_position if c else Vector3.ZERO


## Somebody put a unit somewhere by hand.
func _moved(u: Node3D) -> void:
	u.pos = u.position
	u.yaw = u.rotation.y
	if u.get("rig") and u.rig.mode == u.rig.WALK:
		u._halt()
		u._stage = 0
		u.rig.stand()


## One lamp of all casts shadows: the nearest that is lit.
func _lamps() -> void:
	var best: Node3D = null
	for d in drones:
		if d.active and d.light_on and (best == null or d._distance < best._distance):
			best = d
	if best != _shadowed:
		if _shadowed: _shadowed.light.shadow_enabled = false
		_shadowed = best
		if best: best.light.shadow_enabled = int(Settings.value("gfx/shadows")) > 0


func _on_noise(pos: Vector3, radius: float, source: StringName) -> void:
	if source == &"machine":
		return
	for u in units:
		if u.active and u.alive:
			u.heard(pos, radius, source)


func _stand_down() -> void:
	for u in hunters:
		if u.active and u.state in [&"attack", &"pin"]:
			if u.state == &"pin":
				u._let_go(false)
			u.suspicion = 0.2
			u._go_state(&"patrol")


# ================================================================================================== the world, asked once

func _ask_around() -> void:
	var w := Game.world
	var a := Game.atmosphere
	_known.height = w != null and w.has_method("ground_height")
	_known.snow = w != null and w.has_method("snow_depth")
	_known.surface = w != null and w.has_method("surface_at")
	_known.trees = w != null and w.has_method("trees_near")
	_known.path = w != null and w.has_method("path")
	_known.random = w != null and w.has_method("random_point")
	_known.canopy = w != null and w.has_method("canopy")
	_known.hole = a != null and a.has_method("hole_depth")
	_known.tracks = a != null and a.has_method("tracks_near")
	_known.stamp = a != null and a.has_method("stamp")
	_known.add_track = a != null and a.has_method("add_track")
	has_site = w != null and w.has_method("site")
	if w != null and w.has_method("pit_rect"):
		_pit = w.pit_rect()
		_pit_y = w.site(&"dugout").origin.y


## Top of the snow; over the dugout the level of its roof, not its floor.
func height(p: Vector3) -> float:
	if _pit.has_area() and _pit.has_point(Vector2(p.x, p.z)):
		return _pit_y
	return Game.world.ground_height(p.x, p.z) if _known.height else 0.0


func canopy(p: Vector3) -> float:
	return Game.world.canopy(p) if _known.canopy else 0.0


func hole(p: Vector3) -> float:
	return Game.atmosphere.hole_depth(p) if _known.hole else 0.0


func trees(p: Vector3, r: float) -> PackedVector3Array:
	return Game.world.trees_near(p, r) if _known.trees else PackedVector3Array()


func tracks(p: Vector3, r: float) -> Array:
	return Game.atmosphere.tracks_near(p, r, &"pekka") if _known.tracks else []


func site(n: StringName) -> Transform3D:
	return Game.world.site(n) if has_site else Transform3D.IDENTITY


func random_point(near: Vector3, r: float) -> Vector3:
	if _known.random:
		return Game.world.random_point(near, r, _rng)
	var a := _rng.randf() * TAU
	var p := near + Vector3(cos(a), 0, sin(a)) * r * sqrt(_rng.randf())
	p.y = height(p)
	return p


## Anywhere on the map, more often near the middle of things.
func somewhere() -> Vector3:
	return site(Defs.SITES[_rng.randi() % 9]).origin


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	if _known.path and _paths < 3:
		_paths += 1
		var p: PackedVector3Array = Game.world.path(from, to)
		if not p.is_empty():
			var e := p[p.size() - 1]
			if Vector2(e.x - to.x, e.z - to.z).length() > 0.4 and Vector2(e.x - to.x, e.z - to.z).length() < 3.5:
				p.append(to)
			return p
	return PackedVector3Array([to])


func ray(from: Vector3, to: Vector3, mask: int) -> Dictionary:
	_q.from = from
	_q.to = to
	_q.collision_mask = mask
	return get_world_3d().direct_space_state.intersect_ray(_q)


## [the surface a foot meets, how far it goes in]
func ground(at: Vector3, from_y: float, near: bool) -> Array:
	var h := height(at)
	var pit := _pit.has_area() and _pit.has_point(Vector2(at.x, at.z))
	if near or pit:
		var top := maxf(from_y, h + 0.6) if absf(from_y - h) < 6.0 else h + 1.5
		var hit := ray(Vector3(at.x, top, at.z), Vector3(at.x, minf(h, top) - 1.5, at.z), Defs.L_WORLD)
		if not hit.is_empty() and (hit.position.y > h + 0.12 or pit or not _known.height):
			return [hit.position, 0.07 if hit.collider.get_meta("surface", &"") == &"snow" else 0.0]
	if pit:
		return [Vector3(at.x, h, at.z), 0.0]
	var deep := 0.0
	if _known.snow:
		var s: float = Game.world.snow_depth(at.x, at.z)
		var gone := hole(at)
		h -= gone
		deep = clampf((s - gone) * 0.55, 0.0, 0.32)
		if _known.surface and deep > 0.03:
			var kind: StringName = Game.world.surface_at(Vector3(at.x, h, at.z))
			if kind == &"crust": deep = minf(deep, 0.05)
			elif kind == &"ice" or kind == &"rock": deep = 0.0
	return [Vector3(at.x, h, at.z), deep]


func footfall(u: Node3D, i: int, at: Vector3, dir: Vector3, weight: float, distance: float) -> void:
	Events.machine_step.emit(u, at, weight)
	if distance > 110.0:
		return
	if _known.stamp:
		var deep: float = u.rig.sink[i]
		if deep > 0.01:
			Game.atmosphere.stamp(at, 0.15, deep, dir)
	if _known.add_track:
		Game.atmosphere.add_track(at, dir, weight, &"machine")


func crash(u: Node3D, at: Vector3) -> void:
	Events.noise.emit(at, 45.0, &"machine")
	Game.ask(Game.audio, &"play", [&"machine_crash", at])
	if _known.stamp:
		Game.atmosphere.stamp(Vector3(at.x, height(at), at.z), 0.7 if u.kind == &"drone" else 0.55, 0.22, Vector3.ZERO)
	if u.kind == &"drone":
		effects.smoke(u, 45.0)
		effects.sparks(at, Vector3.UP, 1.5)
	if u._distance < 18.0:
		for i in 2:
			Game.ask(Game.player, &"haptic", [i, 0.5 * (1.0 - u._distance / 18.0), 0.12])


func whine(u: Node3D) -> void:
	Game.ask(Game.audio, &"play", [&"servo_start", u.global_position + Vector3.UP])


# ================================================================================================== talk

## Never from too far to matter, and routine only into silence. Who may interrupt whom, and what has to wait, is Audio's
## business (audio/speech.gd). Returns the seconds until the line is over, 0 when it is not said.
func say(u: Node3D, line: StringName) -> float:
	if u._distance > (110.0 if u.kind == &"drone" else 75.0) or (time < _quiet_until and int(Lines.RANK.get(line, 1)) == 0):
		return 0.0
	var seconds := 0.0
	var text: String = Lines.LINES[line]["fi" if int(Settings.value("audio/directorate")) == 1 else "en"]
	if Game.audio and Game.audio.has_method("speak"):
		seconds = Game.audio.speak(line, u)
	else:
		seconds = 1.0 + text.length() * 0.065
	if seconds > 0.0:
		_quiet_until = maxf(_quiet_until, time + seconds + 1.0)
		Events.machine_spoke.emit(u, line, text, seconds)
	return seconds


func _any_line(line: StringName) -> void:
	var best: Node3D = null
	for u in hunters:
		if u.active and u.can_talk() and u.order.get("what", &"") == &"line" and (best == null or u._distance < best._distance):
			best = u
	if best: say(best, line)


# ================================================================================================== what happens between units

func contact(u: Node3D, at: Vector3) -> void:
	director.contact(u, at)


func lost(u: Node3D) -> void:
	director.lost(u)


func pinned_one(_u: Node3D) -> int:
	pin_count += 1
	return pin_count


## Off the map, once nobody can see it go.
func dismiss(u: Node3D) -> void:
	if u._distance > 85.0 or senses.sight(senses.head, u.pos + Vector3.UP) < 0.02:
		u.retire()
	else:
		u.order_to(&"patrol", {route = PackedVector3Array([edge(u.pos), u.pos])})


func edge(p: Vector3) -> Vector3:
	var h := Defs.MAP_HALF - 8.0
	var e := p
	if absf(p.x) > absf(p.z): e.x = h * signf(p.x)
	else: e.z = h * signf(p.z + 0.001)
	if senses.here and Vector2(e.x - senses.head.x, e.z - senses.head.z).length() < 90.0:
		e = Vector3(-e.x, e.y, -e.z)
	e.y = height(e)
	return e


# ---------------------------------------------------------------- the sweep line

func sweep_line(from: Vector3, to: Vector3, n := 5, gap := 9.0) -> Array[Node3D]:
	var out: Array[Node3D] = []
	var ahead := to - from
	ahead.y = 0.0
	var side := ahead.normalized().cross(Vector3.UP)
	for i in n:
		var o := side * (i - (n - 1) * 0.5) * gap
		var a := from + o
		var b := to + o
		a.y = height(a)
		b.y = height(b)
		var u := spawn(&"hunter", a, {face = b})
		if u:
			order(u, &"line", {from = a, to = b, index = i, count = n})
			out.append(u)
	return out


func _in_line(u: Node3D) -> bool:
	return u.active and u.alive and not u.downed and u.order.get("what", &"") == &"line" and u.state == &"patrol"


func line_ready(u: Node3D) -> bool:
	for o in hunters:
		if o != u and _in_line(o) and o._stage < 2 and u.t_state < 60.0:
			return false
	if u.unit == _first_in_line():
		say(u, &"LINE_BEGIN")
	return true


func _first_in_line() -> int:
	for o in hunters:
		if _in_line(o): return o.unit
	return 0


## How far the slowest has come.
func line_front(u: Node3D) -> float:
	var s := INF
	for o in hunters:
		if o != u and _in_line(o) and o._stage == 3:
			s = minf(s, o.line_s)
	return s


## A probe goes into the snow. Hollow ground sounds different.
func probe(u: Node3D, at: Vector3) -> void:
	if _known.stamp:
		Game.atmosphere.stamp(at, 0.05, 0.4, Vector3.ZERO)
	Game.ask(Game.audio, &"play", [&"probe", at])
	var hollow := false
	if Game.camp and Game.camp.has_method("inside"):
		hollow = Game.camp.inside(at - Vector3(0, 1.1, 0))
	elif has_site:
		var l: Vector3 = site(&"dugout").affine_inverse() * at
		hollow = absf(l.x) < Defs.PIT_HALF.x and absf(l.z) < Defs.PIT_HALF.z
	if not hollow:
		return
	for c in _cavities:
		if c.distance_to(at) < 5.0:
			return
	_cavities.append(at)
	cavity_found.emit(u, at)
	say(u, &"LINE_HOLLOW")
	_line_hold = 32.0
	for o in hunters:
		if _in_line(o):
			o.line_off = true
