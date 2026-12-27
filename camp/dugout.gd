extends Node3D
## The maakuoppa itself: collision, hatch, shutter, what is seen inside and out, and how it takes a machine on its roof.
## Lives in the frame of site "dugout".

const Plan := preload("res://camp/plan.gd")
const SURFACE_COLOR := preload("res://camp/assets/color.jpg")
const SURFACE_DETAIL := preload("res://camp/assets/detail.jpg")
const BRANCH := preload("res://camp/assets/branch.png")
const BAKE := "res://camp/bake/"

signal bunk_used(hand: int)
signal notebook_used(hand: int)
signal warmer_used(hand: int)
signal tin_used(hand: int)

const STASH_SLOTS := {
	&"wire": 1, &"battery": 2, &"carbon": 3, &"hydraulic": 4,
	&"optic": 5, &"antenna": 6, &"wood": 7, &"shard": 8,
	&"puolukka": 9, &"sammal": 10, &"ration": 11, &"mushroom": 12,
}
const SLOT_WARMER := 13
const SLOT_WOOL := 14
const SLOT_MAP := 15
const SLOT_EAR := 16
const BUNK_COOLDOWN := 0.75

var hatch_open := 0.0            # 0 shut .. 1 as far as it goes
var shutter_open := 0.0
var warmer_on := false
var has_warmer := false

var room: Node3D                 # everything only visible from within
var lid: Node3D                  # turns about its long left edge
var lid_body: AnimatableBody3D
var shutter: Node3D
var shutter_body: AnimatableBody3D
var hatch_out: Handle
var hatch_in: Handle
var shutter_handle: Handle
var bunk: Handle
var notebook: Handle
var warmer: Handle
var tin: Handle
var lamp: OmniLight3D

var _lid_angle := 0.0
var _lid_vel := 0.0
var _lid_last := 0.0
var _lid_goal := -1.0            # pressed: the hand is Pekka's, not the player's
var _lid_rate := 1.0
var _slide := 0.0
var _slide_goal := -1.0
var _slide_rate := 0.55
var _hatch_said := false
var _shutter_said := false
var _scrape := 0.0
var _load := 0.0                 # weight on the roof, fading
var _load_pos := Vector3.ZERO
var _creak := 0.0
var _bunk_pull := Vector3.ZERO
var _bunk_fired := false
var _bunk_cd := 0.0
var _env_timer := 0.0
var _inside_temp := -14.0
var _weather_hint := {temperature = -14.0, cloud = 0.35, moon = 0.75, snowfall = 0.0}
var _mats: Array[ShaderMaterial] = []
var _shown := true
var _openings := Vector2(-1, -1)
var inside_mat: ShaderMaterial
var _cord: MeshInstance3D


func _ready() -> void:
	_collision()
	_build_lid()
	_build_shutter()
	_build_room()
	_dress()
	Events.machine_step.connect(_on_machine_step)


func _exit_tree() -> void:
	clear_cache()


# ------------------------------------------------------------------ queries

func sealed() -> float:
	return clampf(1.0 - maxf(hatch_open * 1.6, shutter_open), 0.0, 1.0)


func contains(p: Vector3) -> bool:
	var l := to_local(p)
	if l.y < Plan.FLOOR - 0.4:
		return false
	if absf(l.x) <= Plan.HX + 0.05 and absf(l.z) <= Plan.HZ + 0.05:
		return l.y < Plan.ceiling(l.z) + 0.12
	return absf(l.x) <= Plan.PASS_HX + 0.05 and l.z > 0.0 and l.z < Plan.LID_B.y and l.y < Plan.lid_y(l.z) - 0.05


# ------------------------------------------------------------------ each frame

func _process(delta: float) -> void:
	_drive_lid(delta)
	_drive_shutter(delta)
	_load = move_toward(_load, 0.0, delta * 0.7)
	_scrape = maxf(_scrape - delta, 0.0)
	_bunk_cd = maxf(_bunk_cd - delta, 0.0)
	var cam := get_viewport().get_camera_3d()
	var became_shown := false
	if cam:
		var l := to_local(cam.global_position)
		var near := contains(cam.global_position) or (l.length() < 24.0 and (hatch_open > 0.0 or shutter_open > 0.0))
		if near != _shown:
			_shown = near
			room.visible = near
			became_shown = near
	if _shown:
		var o := Vector2(shutter_open, clampf(hatch_open * 1.3, 0.0, 1.0))
		if o != _openings:
			_openings = o
			for m in _mats:
				m.set_shader_parameter("openings", o)
		_env_timer += delta
		if became_shown or _env_timer >= 0.25:
			var step := _env_timer
			_env_timer = 0.0
			_update_env(step, false)


func reset_handles() -> void:
	_bunk_cd = 0.0
	_bunk_fired = false


func set_weather(w: Dictionary) -> void:
	_weather_hint = w.duplicate()
	_update_env(0.0, true)


## Updates shelf counts, upgrade props, thermometer and sky bounce on the dugout shaders.
func sync_visuals(stash: Dictionary, flags := {}, upgrades := {}) -> void:
	var counts := PackedFloat32Array()
	counts.resize(24)
	for kind: StringName in STASH_SLOTS:
		counts[STASH_SLOTS[kind]] = float(maxi(0, int(stash.get(kind, 0))))
	var has_warm := has_warmer or bool(upgrades.get(&"bed_warmer", false)) or bool(upgrades.get(&"warmer", false)) or _has_arms_upgrade([&"bed_warmer", &"warmer", &"bedwarmer"])
	var has_wool := int(stash.get(&"wool", 0)) > 0 or bool(flags.get(&"wool", false)) or bool(upgrades.get(&"mitten_lining", false)) or _has_arms_upgrade([&"mitten_lining"])
	var has_map := bool(flags.get(&"map", false)) or bool(upgrades.get(&"map", false))
	var has_ear := bool(upgrades.get(&"listening_antenna", false)) or bool(upgrades.get(&"ear", false)) or _has_arms_upgrade([&"listening_antenna", &"ear"])
	counts[SLOT_WARMER] = 1.0 if has_warm else 0.0
	counts[SLOT_WOOL] = 1.0 if has_wool else 0.0
	counts[SLOT_MAP] = 1.0 if has_map else 0.0
	counts[SLOT_EAR] = 1.0 if has_ear else 0.0
	if inside_mat:
		inside_mat.set_shader_parameter("counts", counts)
	_update_env(0.0, true)


func _has_arms_upgrade(ids: Array[StringName]) -> bool:
	for id: StringName in ids:
		if Game.ask(Game.arms, &"has_upgrade", [id], false):
			return true
	return false


func _update_env(delta: float, snap: bool) -> void:
	var out_temp := float(Game.ask(Game.atmosphere, &"temperature", [], float(_weather_hint.get("temperature", -14.0))))
	var sheltered := clampf(out_temp * 0.2 + 3.0, -6.0, 2.0) + (4.5 if warmer_on else 0.0)
	var target_temp := lerpf(out_temp, sheltered, sealed())
	if snap:
		_inside_temp = target_temp
	else:
		_inside_temp = lerpf(_inside_temp, target_temp, 1.0 - exp(-maxf(delta, 0.0) * 0.6))
	if inside_mat:
		inside_mat.set_shader_parameter("temperature", _inside_temp)
	var sky := _sky_color()
	for m in _mats:
		m.set_shader_parameter("sky_color", sky)


func _sky_color() -> Vector3:
	var snow_mat: Variant = Game.ask(Game.atmosphere, &"snow_material", [], null)
	if snow_mat is ShaderMaterial:
		var up: Variant = (snow_mat as ShaderMaterial).get_shader_parameter("amb_up")
		if up is Vector3 and (up as Vector3).length_squared() > 0.0001:
			var low: Variant = (snow_mat as ShaderMaterial).get_shader_parameter("amb_low")
			var moon_a: Variant = (snow_mat as ShaderMaterial).get_shader_parameter("amb_moon")
			var c: Vector3 = (up as Vector3) * 0.72 + ((low as Vector3) if low is Vector3 else (up as Vector3)) * 0.28 + ((moon_a as Vector3) if moon_a is Vector3 else Vector3.ZERO) * 0.22
			return c.clamp(Vector3(0.03, 0.04, 0.06), Vector3(0.85, 0.90, 0.95))
	var w: Dictionary = Game.ask(Game.atmosphere, &"weather", [], _weather_hint)
	var hour := float(Game.ask(Game.atmosphere, &"hour", [], 22.0))
	var moon := float(w.get("moon", 0.75))
	var cloud := float(w.get("cloud", 0.35))
	var snow_f := float(w.get("snowfall", 0.0))
	var dawn := smoothstep(28.9, 30.3, hour)
	var brightness := lerpf(0.55, 1.15, moon * (1.0 - 0.35 * snow_f)) * lerpf(0.85, 1.15, cloud)
	var fallback := Vector3(0.115, 0.15, 0.21) * brightness + Vector3(0.24, 0.31, 0.42) * dawn
	return fallback.clamp(Vector3(0.03, 0.04, 0.06), Vector3(0.85, 0.90, 0.95))


func _drive_lid(delta: float) -> void:
	var before := _lid_last
	var h := hatch_out if hatch_out.hand >= 0 else hatch_in
	if h.hand >= 0 and _lid_goal < 0.0:
		pass                                  # moved by _on_lid_moved
	elif _lid_goal >= 0.0:
		_lid_vel = move_toward(_lid_vel, _lid_rate, delta * 4.0)
		_lid_angle = move_toward(_lid_angle, _lid_goal, _lid_vel * delta)
		if is_equal_approx(_lid_angle, _lid_goal):
			_landed(_lid_vel)
			_lid_goal = -1.0
	elif _lid_angle > 0.0 and _lid_angle < Plan.LID_OPEN:
		# Planks and snow, 25 kg on a metre of lever, against a stone on a cord. The two balance at sixty degrees.
		_lid_vel += -(cos(_lid_angle) - 0.46) * 13.0 * delta
		_lid_vel *= exp(-0.8 * delta)
		_lid_angle += _lid_vel * delta
		if _lid_angle <= 0.0 or _lid_angle >= Plan.LID_OPEN:
			_lid_angle = clampf(_lid_angle, 0.0, Plan.LID_OPEN)
			_landed(absf(_lid_vel))
	_lid_angle = maxf(_lid_angle, _head_room())
	if _lid_angle != before:
		_lid_last = _lid_angle
		lid.rotation.z = _lid_angle
		hatch_open = _lid_angle / Plan.LID_OPEN
		_place_cord()
		var solid := _lid_angle < 0.02 or _lid_angle > 1.4
		lid_body.collision_layer = Defs.L_WORLD if solid else 0
		if before == 0.0:
			_snow_off(0.35)
		if not _hatch_said and _lid_angle > 0.12:
			_hatch_said = true
			Events.hatch.emit(true, lid.global_position)
			Events.noise.emit(lid.global_position, 4.0, &"hatch")
			_snow_off(1.0)


## The lid cannot close through a head.
func _head_room() -> float:
	var p: Variant = Game.ask(Game.player, &"head_position", [], null)
	if p == null:
		return 0.0
	var l := (lid.get_parent() as Node3D).to_local(p)
	if l.z < 0.1 or l.z > Plan.LID_LEN - 0.1 or l.x < 0.08 or l.x > Plan.LID_HX * 2.0 or l.y < -0.16 or l.y > 0.9:
		return 0.0
	return minf(atan2(l.y + 0.16, l.x), 1.3)


func _landed(speed: float) -> void:
	_lid_vel = 0.0
	if _lid_angle <= 0.0:
		if _hatch_said:
			_hatch_said = false
			Events.hatch.emit(false, lid.global_position)
		Events.noise.emit(lid.global_position, clampf(3.0 + speed * 4.5, 3.0, 18.0), &"hatch")
		_snow_off(clampf(speed * 0.4, 0.1, 1.0))
		if contains(Game.ask(Game.player, &"head_position", [], Vector3.INF)):
			sift(global_transform * Vector3(0, 0.1, 1.6), clampf(speed * 0.3, 0.1, 0.8))
	else:
		Events.noise.emit(lid.global_position, clampf(2.0 + speed * 2.0, 2.0, 9.0), &"hatch")


var _pull_from := Vector3.INF
var _pull_angle := 0.0

func _on_lid_taken(_hand: int) -> void:
	_pull_from = Vector3.INF


func _on_lid_moved(hand: int, palm: Transform3D, delta: float, h: Handle) -> void:
	if _lid_goal >= 0.0:
		return
	if _pull_from == Vector3.INF:
		_pull_from = palm.origin
		_pull_angle = _lid_angle
	var want: float
	if h == hatch_in and _pull_angle > 1.0:
		var move_local := to_local(palm.origin) - to_local(_pull_from)
		var pull := maxf(move_local.dot(Vector3(0.0, -0.82, -0.57).normalized()), 0.0)
		want = _pull_angle - pull * 4.0       # hauling the cord downward and inward
	else:
		var l := (lid.get_parent() as Node3D).to_local(palm.origin)
		want = atan2(l.y + (0.08 if h == hatch_in else -0.05), maxf(l.x, 0.02)) if l.x > 0.0 else Plan.LID_OPEN
	want = clampf(want, 0.0, Plan.LID_OPEN)
	# Heavy: it follows, it does not snap. Lighter as the stone takes over.
	var rate := lerpf(1.5, 3.4, clampf(_lid_angle / 1.2, 0.0, 1.0))
	var before := _lid_angle
	_lid_angle = move_toward(_lid_angle, want, rate * delta)
	_lid_vel = (_lid_angle - before) / maxf(delta, 0.001)
	if _lid_angle != before:
		Game.ask(Game.player, &"haptic", [hand, 0.18 + 0.3 * absf(cos(_lid_angle)), 0.03])
	if _lid_angle <= 0.0 and before > 0.0:
		_landed(absf(_lid_vel))


## The inner grip hangs on a cord from the free edge: under the lid when shut, down the wall of the passage when open.
func _place_cord() -> void:
	var edge := to_local(lid.global_transform * Vector3(Plan.LID_HX * 2 - 0.2, -0.06, 0.55)) if is_inside_tree() else Vector3.ZERO
	var k := smoothstep(0.5, 1.3, _lid_angle)
	hatch_in.position = (edge + Vector3(0, -0.05, 0)).lerp(Vector3(-0.42, -0.22, 2.62), k)
	if _cord:
		var way := hatch_in.position - edge
		var y := way.normalized()
		var x := y.cross(Vector3.BACK).normalized()
		_cord.transform = Transform3D(Basis(x, way, x.cross(y)), edge + way * 0.5)


func press_hatch(_hand := -1, quiet := false) -> void:
	var opening := _lid_angle < 0.7 if _lid_goal < 0.0 else _lid_goal == 0.0
	_lid_goal = Plan.LID_OPEN if opening else 0.0
	_lid_rate = 0.7 if quiet else 1.5
	_lid_vel = 0.2


func set_hatch(open: bool) -> void:
	_lid_goal = -1.0
	_lid_vel = 0.0
	_lid_angle = Plan.LID_OPEN if open else 0.0
	_lid_last = _lid_angle
	lid.rotation.z = _lid_angle
	hatch_open = 1.0 if open else 0.0
	_hatch_said = open
	_place_cord()
	lid_body.collision_layer = Defs.L_WORLD


func set_shutter(open: bool) -> void:
	_slide_goal = -1.0
	_slide = 1.0 if open else 0.0
	_place_shutter()
	_shutter_said = open


func press_shutter(_hand := -1) -> void:
	if _slide_goal >= 0.0:
		_slide_rate = 2.6                    # hurried: heard
		return
	_slide_goal = 0.0 if _slide > 0.5 else 1.0
	_slide_rate = 0.5


func _drive_shutter(delta: float) -> void:
	if _slide_goal < 0.0:
		return
	var before := _slide
	_slide = move_toward(_slide, _slide_goal, _slide_rate * delta)
	_slid(before, delta)
	if _slide == _slide_goal:
		_slide_goal = -1.0


func _on_shutter_moved(hand: int, palm: Transform3D, delta: float) -> void:
	if _slide_goal >= 0.0:
		return
	var before := _slide
	var x := to_local(palm.origin).x - _shutter_grip
	_slide = move_toward(_slide, clampf(x / _travel(), 0.0, 1.0), 4.0 * delta)
	if _slide != before:
		Game.ask(Game.player, &"haptic", [hand, clampf(absf(_slide - before) / maxf(delta, 0.001) * 0.15, 0.03, 0.4), 0.02])
	_slid(before, delta)


var _shutter_grip := 0.0

func _travel() -> float:
	return Plan.SLIT_HX * 2.0 - 0.04


func _slid(before: float, delta: float) -> void:
	if _slide == before:
		return
	_place_shutter()
	var speed := absf(_slide - before) / maxf(delta, 0.001)
	if speed > 0.9 and _scrape <= 0.0:         # wood on frozen wood
		_scrape = 0.5
		Events.noise.emit(shutter.global_position, clampf(3.0 + speed * 2.2, 4.0, 12.0), &"hatch")
	if not _shutter_said and _slide > 0.1:
		_shutter_said = true
		Events.shutter.emit(true, shutter.global_position)
	elif _shutter_said and _slide <= 0.01:
		_shutter_said = false
		Events.shutter.emit(false, shutter.global_position)


func _place_shutter() -> void:
	shutter.position.x = _slide * _travel()
	shutter_open = _slide


# ------------------------------------------------------------------ the roof

func on_roof(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.x) < Plan.HX + 0.4 and l.z > -2.1 and l.z < Plan.LID_B.y and l.y > -0.3 and l.y < 1.6


func _on_machine_step(_machine: Node3D, pos: Vector3, weight: float) -> void:
	var l := to_local(pos)
	if l.length() > 9.0:
		return
	var over := on_roof(pos)
	var k := clampf(weight if weight <= 2.0 else weight / 180.0, 0.3, 1.5)
	if over:
		_load = 1.0
		_load_pos = pos
		sift(pos, k)
	elif l.length() < 5.0:
		sift(global_transform * Vector3(clampf(l.x, -1.2, 1.2), 0, clampf(l.z, -1.4, 1.4)), k * 0.25)
	if Game.player and Game.player.get("in_dugout") == true:
		var s := k * (0.55 if over else 0.2 * (1.0 - l.length() / 9.0))
		Game.ask(Game.player, &"haptic", [0, s, 0.08])
		Game.ask(Game.player, &"haptic", [1, s, 0.08])


## Snow through the logs above a point.
func sift(pos: Vector3, amount: float) -> void:
	var l := to_local(pos)
	l.y = Plan.ceiling(l.z)
	Game.ask(Game.atmosphere, &"sift", [to_global(l), 0.5 + amount * 2.2])


func _snow_off(amount: float) -> void:
	var down := (lid.global_basis * Vector3(1, -0.4 * _lid_angle, 0)).normalized()
	for z: float in [0.5, 1.4]:
		Game.ask(Game.atmosphere, &"powder", [lid.global_transform * Vector3(0.9, 0.12, z), down, amount])


# ------------------------------------------------------------------ building

func _box(parent: Node3D, center: Vector3, size: Vector3, basis_ := Basis.IDENTITY, surface: StringName = &"wood") -> void:
	var body := parent.get_node_or_null(NodePath("Solid_" + surface)) as StaticBody3D
	if body == null:
		body = StaticBody3D.new()
		body.name = "Solid_" + surface
		body.collision_layer = Defs.L_WORLD
		body.collision_mask = 0
		body.set_meta(&"surface", surface)
		parent.add_child(body)
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.transform = Transform3D(basis_, center)
	body.add_child(cs)


func _collision() -> void:
	const P := Plan
	var t := P.WALL
	var deep := P.FLOOR - 0.15
	_box(self, Vector3(0, P.FLOOR - 0.15, 0), Vector3(P.HX * 2 + 0.4, 0.3, P.HZ * 2 + 0.4), Basis.IDENTITY, &"moss")
	# ramp
	var run := P.RAMP_END - P.HZ
	var a := atan2(-P.FLOOR, run)
	var slope := Basis(Vector3.RIGHT, -a)
	var mid := Vector3(0, P.FLOOR * 0.5, P.HZ + run * 0.5)
	_box(self, mid - slope.y * 0.15, Vector3(P.PASS_HX * 2 + 0.3, 0.3, Vector2(run, P.FLOOR).length() + 0.1), slope, &"wood")
	_box(self, Vector3(0, -0.14, P.RAMP_END + 0.55), Vector3(5.6, 0.24, 1.1), Basis.IDENTITY, &"snow")
	_box(self, Vector3(0, -0.24, -2.55), Vector3(5.6, 0.30, 1.2), Basis.IDENTITY, &"snow")
	# walls, up to the poles
	for s: float in [-1.0, 1.0]:
		_wall(s * (P.HX + t * 0.5), 0.0, t, P.HZ * 2 + t * 2, deep, P.CEIL_FRONT + 0.05)
		_wall(s * (P.PASS_HX + 0.02 + t * 0.5), (P.HZ + P.RAMP_END) * 0.5 + 0.1, t, run, deep, 0.02)
		_wall(s * (P.PASS_HX + 0.02 + t * 0.5), P.HZ + 0.45, t, 0.9, 0.0, P.lid_y(P.HZ + 0.9) - 0.02)
		_wall(s * (P.PASS_HX + P.HX + 0.1) * 0.5, P.HZ + t * 0.5, P.HX - P.PASS_HX + 0.1, t, deep, P.CEIL_BACK + 0.06)
		_wall(s * (P.SLIT_HX + P.HX + 0.1) * 0.5, -P.HZ - t * 0.5, P.HX - P.SLIT_HX + 0.1, t, P.SLIT_LOW - 0.1, P.CEIL_FRONT + 0.1)
	_wall(0.0, -P.HZ - t * 0.5, P.HX * 2 + t * 2, t, deep, P.SLIT_LOW)
	_wall(0.0, -P.HZ - t * 0.5, P.HX * 2 + t * 2, t, P.SLIT_HIGH, P.CEIL_FRONT + 0.1)
	# the lintel and the rails of the shutter stand out from the wall; and the slit is for eyes and bolts, not for heads
	_box(self, Vector3(0, (P.SLIT_HIGH + P.CEIL_FRONT) * 0.5, -P.HZ + 0.04), Vector3(P.HX * 2, P.CEIL_FRONT - P.SLIT_HIGH, 0.08))
	_box(self, Vector3(0.42, P.SLIT_LOW - 0.034, -P.HZ + 0.052), Vector3(1.92, 0.022, 0.06))
	_box(self, Vector3(0, (P.SLIT_LOW + P.SLIT_HIGH) * 0.5, -P.HZ - 0.03), Vector3(P.SLIT_HX * 2, P.SLIT_HIGH - P.SLIT_LOW, 0.1), Basis.IDENTITY, &"head")
	(get_node(^"Solid_head") as StaticBody3D).collision_layer = Defs.L_HEAD
	for q: Vector2 in P.POSTS:
		_wall(q.x, q.y, 0.10, 0.10, deep, P.ceiling(q.y))
	# roof: solid enough for a hundred and eighty kilos. Its underside is the poles as they are drawn, sag and all, and the beam is
	# there too: the headset is kept out of them by these boxes (player/vr_rig.gd).
	var tilt := Basis(Vector3.RIGHT, atan2(P.CEIL_FRONT - P.CEIL_BACK, P.HZ * 2))
	_box(self, Vector3(0, (P.CEIL_FRONT + P.CEIL_BACK) * 0.5 - 0.02, 0) + tilt.y * 0.14, Vector3(P.HX * 2 + t * 2, 0.28, P.HZ * 2 + 0.2), tilt)
	_box(self, Vector3(0, P.ceiling(P.BEAM_Z) - 0.055, P.BEAM_Z), Vector3(P.HX * 2, P.BEAM_R * 2.0, P.BEAM_R * 2.0))
	# header and boards between the room and the opening
	_box(self, Vector3(0, P.CEIL_BACK + 0.10, P.HZ), Vector3(P.PASS_HX * 2 + 0.5, 0.24, 0.12))
	_box(self, Vector3(0, P.CEIL_BACK + 0.21, (P.HZ + P.OPEN_Z) * 0.5 + 0.02), Vector3(P.PASS_HX * 2 + 0.5, 0.14, P.OPEN_Z - P.HZ))
	# firing step, with a slope a boot can take
	_box(self, Vector3(0, P.FLOOR + P.STEP_H * 0.5, (-P.HZ + P.STEP_Z) * 0.5), Vector3(P.HX * 2, P.STEP_H, P.STEP_Z + P.HZ))
	var sb := Basis(Vector3.RIGHT, atan2(P.STEP_H, P.STEP_RUN))
	_box(self, Vector3(0, P.FLOOR + P.STEP_H * 0.5, P.STEP_Z + P.STEP_RUN * 0.5) - sb.y * 0.05, Vector3(P.HX * 2, 0.1, Vector2(P.STEP_RUN, P.STEP_H).length()), sb, &"moss")
	for b: AABB in [P.BENCH, P.BUNK]:
		_box(self, b.get_center(), b.size)
	for y: float in [0.0, 0.38, 0.76]:
		_box(self, Vector3(P.SHELF.get_center().x, P.SHELF.position.y + y, P.SHELF.get_center().z), Vector3(P.SHELF.size.x, 0.03, P.SHELF.size.z))
	# mound
	var body := StaticBody3D.new()
	body.name = "Mound"
	body.collision_layer = Defs.L_WORLD
	body.collision_mask = 0
	body.set_meta(&"surface", &"snow")
	var cs := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.backface_collision = true
	shape.set_faces(mound_faces(0.3))
	cs.shape = shape
	body.add_child(cs)
	add_child(body)


func _wall(x: float, z: float, wide: float, long: float, from: float, to: float) -> void:
	_box(self, Vector3(x, (from + to) * 0.5, z), Vector3(wide, to - from, long))


## The mound as a triangle soup, with the opening left out.
static func mound_faces(step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var e := Plan.EDGE.grow(0.45)
	var xs := Plan.cuts(e.position.x, e.end.x, step, [-Plan.PASS_HX, Plan.PASS_HX])
	var zs := Plan.cuts(e.position.y, e.end.y, step, [Plan.SLIT_OUT, -1.72, Plan.OPEN_Z, Plan.LID_B.y])
	for i in xs.size() - 1:
		for j in zs.size() - 1:
			var mid := Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.5
			if Plan.in_opening(mid.x, mid.y) or Plan.in_slit(mid.x, mid.y):
				continue
			var q: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := xs[i + c.x]
				var z := zs[j + c.y]
				q.append(Vector3(x, Plan.hump(x, z), z))
			out.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	for i in 4:
		for j in 3:
			var q: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				q.append(Plan.brow((i + c.x) / 4.0, (j + c.y) / 3.0))
			out.append_array([q[0], q[1], q[2], q[0], q[2], q[3]])
	return out


## The baked meshes and their materials.
func _dress() -> void:
	inside_mat = _material("dugout")
	var leaf := ShaderMaterial.new()
	leaf.shader = load("res://camp/shaders/dugout_leaf.gdshader")
	leaf.set_shader_parameter("branch", BRANCH)
	_mats = [inside_mat, leaf]
	var outside := outside_material()
	var twigs := ShaderMaterial.new()
	twigs.shader = load("res://camp/shaders/outside_leaf.gdshader")
	twigs.set_shader_parameter("branch", BRANCH)
	_show("room", room, inside_mat, false)
	_show("leaf", room, leaf, false)
	_show("stash", room, inside_mat, false)
	_show("shutter", shutter, inside_mat, false)
	_show("lid", lid, outside, true)
	_show("lid_leaf", lid, twigs, false)
	_show("outside", self, outside, false)
	_show("outside_leaf", self, twigs, true)
	_snow_meshes = [_show("mound", self, null, true), _show("lid_snow", lid, null, false)]
	_cord = MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.008
	c.bottom_radius = 0.008
	c.height = 1.0
	c.radial_segments = 6
	c.rings = 1
	_cord.mesh = c
	var hemp := StandardMaterial3D.new()
	hemp.albedo_color = Color(0.30, 0.25, 0.18)
	hemp.roughness = 1.0
	hemp.emission_enabled = true          # the lamp of the room, which is baked and does not reach things that move
	hemp.emission = Color(0.30, 0.19, 0.08)
	hemp.emission_energy_multiplier = 0.16
	_cord.material_override = hemp
	add_child(_cord)
	# a birch toggle at its end, for a mitten
	var toggle := MeshInstance3D.new()
	var peg := CylinderMesh.new()
	peg.top_radius = 0.015
	peg.bottom_radius = 0.017
	peg.height = 0.13
	peg.radial_segments = 8
	peg.rings = 1
	toggle.mesh = peg
	toggle.rotation.z = PI / 2
	var birch := hemp.duplicate() as StandardMaterial3D
	birch.albedo_color = Color(0.62, 0.54, 0.42)
	birch.emission = Color(0.62, 0.40, 0.19)
	toggle.material_override = birch
	hatch_in.add_child(toggle)
	_place_cord()
	snow_material()


var _snow_meshes: Array = []

## The snow on the mound is the snow of the land, when Atmosphere is there to make it.
func snow_material() -> void:
	var m: Variant = Game.ask(Game.atmosphere, &"snow_material", [], null)
	if m == null:
		var plain := StandardMaterial3D.new()
		plain.albedo_color = Color(0.80, 0.83, 0.88)
		plain.roughness = 0.95
		m = plain
	for mi: MeshInstance3D in _snow_meshes:
		if mi:
			mi.material_override = m


static func _material(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://camp/shaders/%s.gdshader" % shader)
	m.set_shader_parameter("surface_color", SURFACE_COLOR)
	m.set_shader_parameter("surface_detail", SURFACE_DETAIL)
	return m


static var _outside: ShaderMaterial

static func outside_material() -> ShaderMaterial:
	if _outside == null:
		_outside = _material("outside")
	return _outside


static func clear_cache() -> void:
	_outside = null


func _show(id: String, parent: Node3D, mat: Material, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = id.to_pascal_case()
	mi.mesh = load(BAKE + id + ".res")
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


func _handle(parent: Node3D, at: Vector3, reach_: float, text: String) -> Handle:
	var h := Handle.new()
	h.position = at
	h.reach = reach_
	h.label = text
	parent.add_child(h)
	return h


func _build_lid() -> void:
	var frame := Node3D.new()
	frame.name = "LidFrame"
	frame.position = Vector3(-Plan.LID_HX, Plan.LID_A.x, Plan.LID_A.y)
	frame.rotation.x = atan2(Plan.LID_A.x - Plan.LID_B.x, Plan.LID_B.y - Plan.LID_A.y)
	add_child(frame)
	lid = Node3D.new()
	lid.name = "Lid"
	frame.add_child(lid)
	lid_body = AnimatableBody3D.new()
	lid_body.sync_to_physics = false
	lid_body.collision_layer = Defs.L_WORLD
	lid_body.collision_mask = 0
	lid_body.set_meta(&"surface", &"wood")
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(Plan.LID_HX * 2, 0.08, Plan.LID_LEN)
	cs.shape = s
	cs.position = Vector3(Plan.LID_HX, 0.0, Plan.LID_LEN * 0.5)
	lid_body.add_child(cs)
	lid.add_child(lid_body)
	hatch_out = _handle(lid, Vector3(Plan.LID_HX * 2 - 0.14, 0.07, Plan.LID_GRIP), 0.24, "Hatch")
	hatch_in = _handle(self, Vector3.ZERO, 0.24, "Hatch")
	for h: Handle in [hatch_out, hatch_in]:
		h.break_distance = 0.7
		h.moved.connect(_on_lid_moved.bind(h))
		h.taken.connect(_on_lid_taken)
		h.pressed.connect(press_hatch)
	_place_cord()


func _build_shutter() -> void:
	shutter = Node3D.new()
	shutter.name = "Shutter"
	shutter.position = Vector3(0, (Plan.SLIT_LOW + Plan.SLIT_HIGH) * 0.5, -Plan.HZ + 0.035)
	add_child(shutter)
	shutter_body = AnimatableBody3D.new()
	shutter_body.sync_to_physics = false
	shutter_body.collision_layer = Defs.L_WORLD
	shutter_body.collision_mask = 0
	shutter_body.set_meta(&"surface", &"wood")
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(Plan.SLIT_HX * 2 + 0.06, Plan.SLIT_HIGH - Plan.SLIT_LOW + 0.06, 0.03)
	cs.shape = s
	shutter_body.add_child(cs)
	shutter.add_child(shutter_body)
	_shutter_grip = Plan.SLIT_HX - 0.12
	shutter_handle = _handle(shutter, Vector3(_shutter_grip, 0, 0.05), 0.17, "Shutter")
	shutter_handle.pose = &"pinch"
	shutter_handle.moved.connect(_on_shutter_moved)
	shutter_handle.pressed.connect(press_shutter)


func _release_hand(h: Handle, hand: int) -> void:
	if hand >= 0 and h.hand == hand:
		Game.ask(Game.player, &"drop", [hand])
		if h.hand == hand:
			h.let_go(hand, Vector3.ZERO, Vector3.ZERO)


func _emit_bunk(hand: int) -> void:
	if _bunk_cd > 0.0:
		return
	_bunk_cd = BUNK_COOLDOWN
	bunk_used.emit(hand)


func _build_room() -> void:
	room = Node3D.new()
	room.name = "Room"
	add_child(room)
	bunk = _handle(room, Vector3(Plan.BUNK.get_center().x + 0.2, Plan.BUNK.end.y + 0.08, 0.15), 0.2, "Lie down")
	bunk.break_distance = 0.6
	bunk.taken.connect(func(_h: int) -> void:
		_bunk_pull = Vector3.INF
		_bunk_fired = false)
	bunk.moved.connect(func(h: int, palm: Transform3D, _d: float) -> void:
		if _bunk_fired:
			return
		if _bunk_pull == Vector3.INF:
			_bunk_pull = palm.origin
		elif _bunk_pull.distance_to(palm.origin) > 0.28:      # the blanket is drawn over him
			_bunk_fired = true
			_release_hand(bunk, h)
			_emit_bunk(h))
	bunk.pressed.connect(func(h: int) -> void:
		_release_hand(bunk, h)
		_emit_bunk(h))
	notebook = _handle(room, Vector3(-1.36, -0.72, -0.98), 0.12, "Notebook")
	notebook.pressed.connect(func(h: int) -> void:
		_release_hand(notebook, h)
		notebook_used.emit(h))
	notebook.taken.connect(func(h: int) -> void:
		_release_hand(notebook, h)
		notebook_used.emit(h))
	warmer = _handle(room, Vector3(-1.1, Plan.BUNK.end.y + 0.12, 1.02), 0.12, "Bed-warmer")
	warmer.enabled = false
	warmer.pressed.connect(func(h: int) -> void:
		_release_hand(warmer, h)
		warmer_used.emit(h))
	warmer.taken.connect(func(h: int) -> void:
		_release_hand(warmer, h)
		warmer_used.emit(h))
	tin = _handle(room, Vector3(0.72, Plan.SHELF.position.y + 0.86, Plan.SHELF.position.z + 0.10), 0.18, "Take food")
	tin.pressed.connect(func(h: int) -> void:
		_release_hand(tin, h)
		tin_used.emit(h))
	tin.taken.connect(func(h: int) -> void:
		_release_hand(tin, h)
		tin_used.emit(h))
	lamp = OmniLight3D.new()
	lamp.position = Plan.LED
	lamp.light_color = Color(1.0, 0.78, 0.52)
	lamp.light_energy = 0.55
	lamp.omni_range = 4.2
	lamp.omni_attenuation = 1.4
	lamp.shadow_enabled = false
	room.add_child(lamp)
