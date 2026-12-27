extends SceneTree
## Can a person stand up in the maakuoppa, and see? The real dugout, the real headset rig, tracked eyes from 1.50 to 1.90 m in both
## postures, on a grid over the room, the firing step, the doorway and the ramp. Measured against what is drawn, not what is solid.
##   tools/run.sh --headless --script res://camp/test/headroom_test.gd        --verbose for every height

const HEIGHTS := [1.50, 1.62, 1.75, 1.90]
const FACE := 0.09               # nothing drawn nearer to the eyes than this
const SQUASH := 0.04             # nobody of these heights is pressed down where he should stand

class Land extends Node3D:
	func is_built() -> bool: return true
	func ground_height(x: float, z: float) -> float: return -2.10 if absf(x) < 2.0 and z > -2.0 and z < 4.0 else 0.0
	func pit_rect() -> Rect2: return Rect2(-3, -3, 6, 8)
	func soil_height(x: float, z: float) -> float: return ground_height(x, z) - 0.6
	func snow_depth(_x: float, _z: float) -> float: return 0.6
	func surface_at(_p: Vector3) -> StringName: return &"snow"
	func canopy(_p: Vector3) -> float: return 0.0
	func site(_n: StringName) -> Transform3D: return Transform3D.IDENTITY

var fails := 0
var game: Node
var settings: Node
var player: Node
var dugout: Node3D
var plan: GDScript
var drawn := TriangleMesh.new()
var dirs: Array[Vector3] = []


func _initialize() -> void: _go.call_deferred()


func ok(c: bool, what: String) -> void:
	if not c: fails += 1
	print(("  ok   " if c else "  FAIL ") + what)


func _go() -> void:
	await process_frame
	game = root.get_node("Game"); settings = root.get_node("Settings")
	plan = load("res://camp/plan.gd")
	game.xr_active = true
	var land := Land.new(); root.add_child(land); game.world = land
	dugout = (load("res://camp/dugout.gd") as GDScript).new(); root.add_child(dugout)
	player = (load("res://player/player.tscn") as PackedScene).instantiate(); root.add_child(player); game.player = player
	player.set_process(false)
	game.set_state(game.State.PLAYING)
	player.in_dugout = true
	var faces := PackedVector3Array()
	for id: String in ["room", "outside"]:
		faces.append_array((load("res://camp/bake/%s.res" % id) as Mesh).get_faces())
	drawn.create_from_faces(faces)
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				if x or y or z: dirs.append(Vector3(x, y, z).normalized())
	await physics_frame
	await physics_frame
	await _standing()
	await _walking()
	await _leaning()
	_through_the_slit()
	print("PASS" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)


# ---------------------------------------------------------------- tools
## The headset is so high above the real floor. Seated, it is lower and the game adds the rest.
func headset(eye: float, seated := false, cm := 139.0) -> void:
	settings.put("vr/posture", int(seated)); settings.put("vr/player_height", cm)
	player.rig._posture = -1
	player.rig.cam.position = Vector3(0, eye, 0)


func frames(n: int, dt := 0.0125) -> void:
	for k in n: player._process(dt)


func stand(x: float, z: float) -> void:
	player.place(Transform3D(Basis.IDENTITY, Vector3(x, floor_y(x, z), z)), 0)
	frames(20, 0.03)


## The boards and earth he stands on there.
func floor_y(x: float, z: float) -> float:
	if z > plan.HZ: return lerpf(plan.FLOOR, 0.0, clampf((z - plan.HZ) / (plan.RAMP_END - plan.HZ), 0.0, 1.0))
	return plan.FLOOR + (plan.STEP_H if z < plan.STEP_Z else 0.0)


func up() -> float:
	var e: Vector3 = player.head_position()
	var hit := drawn.intersect_ray(e, Vector3.UP)
	return INF if hit.is_empty() else hit.position.y - e.y


## Nearest thing drawn, in 26 directions.
func nearest() -> float:
	var e: Vector3 = player.head_position(); var best := INF
	for d in dirs:
		var hit := drawn.intersect_ray(e, d)
		if hit: best = minf(best, hit.position.distance_to(e))
	return best


## Is there a roof over the eyes at all, or are they through it?
func through() -> bool:
	var e: Vector3 = player.head_position()
	return absf(e.x) < plan.HX and absf(e.z) < plan.HZ and up() == INF


func dark() -> float: return player.feel.veil.dark


func clear_of(x: float, z: float) -> bool:
	for b: AABB in [plan.BENCH, plan.BUNK, plan.SHELF]:
		if Rect2(b.position.x, b.position.z, b.size.x, b.size.z).grow(0.24).has_point(Vector2(x, z)): return false
	return true


# ---------------------------------------------------------------- the room
func _standing() -> void:
	dugout.set_hatch(true); dugout.set_shutter(true)
	await physics_frame
	await physics_frame
	var spots: Array[Vector2] = []
	for i in 11:
		for j in 14:
			var p := Vector2(-1.25 + 0.25 * i, -1.42 + 0.22 * j)
			if clear_of(p.x, p.y): spots.append(p)
	for k in 9: spots.append(Vector2(0.0, plan.HZ + 0.02 + k * 0.25))
	var cases: Array = []
	for h: float in HEIGHTS:
		cases.append([h, false, 0.0, h])
		cases.append([h - 0.42, true, roundf(h / 0.935 * 100.0), h])
	cases.append([1.80, false, roundf(1.90 / 0.935 * 100.0), 1.90])          # a floor 10 cm wrong, put right
	for c: Array in cases:
		headset(c[0], c[1], c[2])
		var low := INF; var close := INF; var press := 0.0; var black := 0; var out := 0; var where := Vector2.ZERO; var worst := Vector2.ZERO
		for p in spots:
			stand(p.x, p.y)
			var e: Vector3 = player.head_position()
			var u := up(); var n := nearest()
			if u < low: low = u; where = p
			close = minf(close, n)
			var short: float = c[3] - (e.y - player.global_position.y)
			if short > press: press = short; worst = p
			black += int(dark() > 0.05); out += int(through())
		ok(out == 0 and black == 0 and close > FACE and press < SQUASH,
			"eyes %.2f %s entered %d cm: %d spots, roof %.2f above the eyes at %s, nearest thing %.2f, pressed down %.2f at %s, through the roof %d, dark %d" % [c[3], "seated  " if c[1] else "standing", c[2], spots.size(), low, where, close, press, worst, out, black])


# ---------------------------------------------------------------- walking with the stick, frame by frame
func _walking() -> void:
	for h: float in HEIGHTS:
		headset(h)
		stand(0.0, -0.9)
		var close := INF; var black := 0; var jump := 0.0; var last: float = player.head_position().y; var out := 0; var at := 0.0
		for way: Array in [[Vector3(0, 0, -1), 80], [Vector3(0, 0, 1), 700], [Vector3(0, 0, -1), 780]]:
			for k in int(way[1]):
				_step(way[0])
				close = minf(close, nearest()); black += int(dark() > 0.05); out += int(through())
				var y: float = player.head_position().y; 
				if player.global_position.z < plan.RAMP_END and absf(y - last) > jump: jump = absf(y - last); at = player.global_position.z
				last = y
			if way[1] == 700: ok(player.global_position.z > plan.RAMP_END, "eyes %.2f: up the ramp and out, at z %.2f" % [h, player.global_position.z])
		ok(player.global_position.z < 0.0, "eyes %.2f: and home again, at z %.2f" % [h, player.global_position.z])
		ok(out == 0 and black == 0 and close > FACE and jump < 0.05, "eyes %.2f: nearest thing on the way %.2f, dark frames %d, largest step of the view %.3f at z %.2f" % [h, close, black, jump, at])


func _step(dir: Vector3) -> void:
	var rig: Node = player.rig; var dt := 0.0125
	var before: Vector3 = player.global_position
	rig.sense(dt); player.wish = dir
	player._move(dt)
	var d: Vector3 = player.global_position - before
	player.velocity = d / dt; player.speed = Vector2(d.x, d.z).length() / dt
	rig.place_view(dt); player.feel.update(dt)


## A bolt from the step reaches the knee of whoever stands three metres out, and the eye sees him.
func _through_the_slit() -> void:
	dugout.set_shutter(true)
	var space := dugout.get_world_3d().direct_space_state; var blocked := 0
	for h: float in [1.50, 1.60, 1.70]:
		for x in [-0.25, 0.0, 0.25]:
			for y in [0.25, 0.45, 0.6]:
				var q := PhysicsRayQueryParameters3D.create(Vector3(x, plan.FLOOR + plan.STEP_H + h, -1.45), Vector3(x - 0.16, y, -4.8), 17)
				blocked += int(not space.intersect_ray(q).is_empty())
	ok(blocked == 0, "clear shot through the slit, %d of 27 blocked" % blocked)


# ---------------------------------------------------------------- leaning and walking for real, into things
func _leaning() -> void:
	for h: float in HEIGHTS:
		for g: Array in [[Vector2(0.4, 0.0), Vector3(1.4, 0, 0), "over the bench and into the wall"], [Vector2(-0.4, 0.2), Vector3(-1.6, 0, 0), "over the bunk and into the wall"], [Vector2(0.0, -1.35), Vector3(0, 0, -1.0), "to the slit and into it"],
				[Vector2(0.9, 1.1), Vector3(0, 0, 1.2), "into the shelf"], [Vector2(0.0, 0.6), Vector3(0, 0.35, 0), "on his toes"], [Vector2(0.0, 1.3), Vector3(0.9, 0, 0.9), "into the doorpost"]]:
			headset(h); stand(g[0].x, g[0].y)
			var close := INF; var black := 0.0; var out := 0; var spot := Vector3.ZERO
			for k in 100:
				player.rig.cam.position = Vector3(0, h, 0) + g[1] * minf(k / 70.0, 1.0)
				frames(1)
				if nearest() < close: close = nearest(); spot = player.head_position()
				black = maxf(black, dark()); out += int(through())
				var e: Vector3 = player.head_position()
				out += int(absf(e.x) > plan.HX or e.z < -plan.HZ)
			ok(out == 0 and close > 0.05 and black < 0.5, "eyes %.2f %s: nearest %.2f at %.2v, darkness %.2f, outside %d" % [h, g[2], close, spot, black, out])
	await process_frame
