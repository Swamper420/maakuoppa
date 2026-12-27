extends SceneTree
## Builds every mesh of the dugout and bakes its light. Run after changing plan.gd or anything here:
##   tools/run.sh --headless --script res://camp/tools/bake.gd
## Writes camp/bake/*.res. Light: three channels (lamp, sky through the slit, sky through the hatch) with one bounce, and occlusion.

const Forge := preload("res://camp/tools/forge.gd")
const Plan := preload("res://camp/plan.gd")
const F := Plan.FLOOR
const OUT := "res://camp/bake/"
# branch atlas
const SPRUCE := [Rect2(0.0, 0.08, 0.215, 0.92), Rect2(0.235, 0.08, 0.21, 0.92), Rect2(0.45, 0.08, 0.20, 0.92)]
const TWIG := Rect2(0.655, 0.0, 0.215, 1.0)
## Things on the shelf: tag = number + index / 64. The same table is in bench.gd.
const SLOTS := {wire = 1, battery = 2, carbon = 3, hydraulic = 4, optic = 5, antenna = 6, wood = 7, shard = 8, puolukka = 9, sammal = 10, ration = 11, mushroom = 12,
	warmer = 13, wool = 14, map = 15, ear = 16}

var room := Forge.new()
var leaf := Forge.new()
var stash := Forge.new()
var shut := Forge.new()
var lid := Forge.new()
var out := Forge.new()
var out_leaf := Forge.new()
var rng := RandomNumberGenerator.new()
var solid: TriangleMesh
var faces: PackedVector3Array
var light_of: Array = []             # per triangle of `solid`: direct light, for the bounce
var tone_of: PackedFloat32Array = []
var lit := {}

var _job: Forge
var _job_leaf := false
var _res: Array = []
var _portal := {}


func _initialize() -> void:
	rng.seed = 5
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	walls()
	roof()
	floor_()
	passage()
	bench()
	bunk()
	shelf()
	small_things()
	slit()
	hatch()
	mound_things()
	stash_things()
	var t := Time.get_ticks_msec()
	_light()
	print("light %d ms" % (Time.get_ticks_msec() - t))
	for e: Array in [["room", room], ["leaf", leaf], ["stash", stash], ["shutter", shut], ["lid", lid], ["outside", out], ["outside_leaf", out_leaf]]:
		_save(e[0], e[1].commit(lit.get(e[1], [])), e[1].triangles())
	_mound()
	_things()
	quit()


func _save(name: String, m: Mesh, tris: int) -> void:
	ResourceSaver.save(m, OUT + name + ".res", ResourceSaver.FLAG_COMPRESS)
	print("%-14s %6d triangles  %s" % [name, tris, m.get_aabb()])


func at(x: float, y: float, z: float, yaw := 0.0, pitch := 0.0, roll := 0.0) -> Transform3D:
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, roll)), Vector3(x, y, z))


func grey(lo: float, hi: float, warm := 0.0) -> Color:
	var k := rng.randf_range(lo, hi)
	return Color(k * (1.0 + warm), k, k * (1.0 - warm))


# ================================================================== the pit

## A wall of trunks laid on one another, moss between them. a..b along the wall at the floor, n into the room.
func log_wall(a: Vector3, b: Vector3, n: Vector3, y0: float, top: Callable, arc := 1.75, segs := 9) -> void:
	var y := y0
	var prev := 0.0
	var turned := Vector3.UP.cross(b - a).dot(n) < 0.0
	# the earth behind: no daylight between the trunks, however they lie
	room.use(Forge.EARTH, Color(0.8, 0.78, 0.76), 0.1)
	room.sheet(6, 3, func(u: float, w: float) -> Vector3:
		var p := a.lerp(b, u) - n * 0.075
		return Vector3(p.x, lerpf(y0 - 0.05, top.call(a.lerp(b, u)) + 0.05, w), p.z), Vector2(a.distance_to(b), 2.2), null, turned)
	while true:
		var r := rng.randf_range(0.055, 0.074)
		y += r * (1.0 if prev == 0.0 else 0.93)
		if y - r > maxf(top.call(a), top.call(b)) - 0.03:
			break
		room.use(Forge.BIRCH, grey(0.78, 1.0, rng.randf_range(0.0, 0.04)) if rng.randf() < 0.86 else grey(0.4, 0.55, 0.08), 0.30 + 0.22 * smoothstep(-0.9, 0.1, y))
		var lean := rng.randf_range(-0.012, 0.012)
		room.trunk(a + Vector3.UP * (y + lean) - n * (r - 0.02), b + Vector3.UP * (y - lean) - n * (r - 0.02), r * rng.randf_range(0.95, 1.08), r * rng.randf_range(0.92, 1.05), 7, segs, 0.007, n, arc, false)
		# moss stuffed into the gap below
		if prev > 0.0:
			var gap := y - r
			room.use(Forge.MOSS, grey(0.75, 1.15), 0.55)
			var ph := rng.randf() * 10.0
			room.sheet(segs + 7, 3, func(u: float, w: float) -> Vector3:
				var bulge := sin(w * PI) * (0.020 + 0.016 * sin(u * 31.0 + ph) + 0.010 * sin(u * 77.0 + ph * 2.0))
				return a.lerp(b, u) + Vector3.UP * (gap + (w - 0.5) * 0.062 + 0.006 * sin(u * 43.0 + ph)) - n * (0.030 - bulge), Vector2(a.distance_to(b), 0.09), null, turned)
		prev = r
		y += r


func post(x: float, z: float, y1: float, r := 0.055) -> void:
	room.use(Forge.PINE, grey(0.85, 1.1), 0.35)
	room.trunk(Vector3(x, F - 0.05, z), Vector3(x, y1, z), r * 1.08, r, 9, 7, 0.01)


func walls() -> void:
	const X := Plan.HX
	const Z := Plan.HZ
	var top := func(p: Vector3) -> float: return Plan.ceiling(p.z) + 0.05
	log_wall(Vector3(-X, 0, Z + 0.1), Vector3(-X, 0, -Z - 0.1), Vector3.RIGHT, F, top)
	log_wall(Vector3(X, 0, -Z - 0.1), Vector3(X, 0, Z + 0.1), Vector3.LEFT, F, top)
	# front: whole trunks up to the slit, short ones beside it, a lintel over it
	log_wall(Vector3(-X - 0.1, 0, -Z), Vector3(X + 0.1, 0, -Z), Vector3.BACK, F, func(_p: Vector3) -> float: return Plan.SLIT_LOW - 0.05)
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * Plan.SLIT_HX, 0, -Z)
		var b := Vector3(s * (X + 0.1), 0, -Z)
		log_wall(b if s < 0 else a, a if s < 0 else b, Vector3.BACK, Plan.SLIT_LOW - 0.04, func(_p: Vector3) -> float: return Plan.CEIL_FRONT + 0.05, 1.75, 4)
	room.use(Forge.PINE, grey(0.9, 1.0), 0.4)
	for y: float in [Plan.SLIT_HIGH + 0.068, Plan.SLIT_HIGH + 0.185, Plan.SLIT_HIGH + 0.300]:
		room.trunk(Vector3(-X, y, -Z + 0.02), Vector3(X, y - 0.004, -Z + 0.02), 0.062, 0.058, 10, 9, 0.004)
	# back, either side of the doorway, and the header
	for s: float in [-1.0, 1.0]:
		var a := Vector3(s * Plan.PASS_HX, 0, Z)
		var b := Vector3(s * (X + 0.1), 0, Z)
		log_wall(a if s < 0 else b, b if s < 0 else a, Vector3.FORWARD, F, func(_p: Vector3) -> float: return Plan.CEIL_BACK + 0.06, 1.75, 4)
	room.use(Forge.PINE, grey(0.9, 1.0), 0.45)
	room.trunk(Vector3(-0.8, Plan.CEIL_BACK + 0.045, Z), Vector3(0.8, Plan.CEIL_BACK + 0.04, Z), 0.06, 0.056, 10, 5, 0.004)
	for p: Vector2 in Plan.POSTS:
		post(p.x, p.y, Plan.ceiling(p.y) + 0.02, 0.05)


func roof() -> void:
	const X := Plan.HX
	const Z := Plan.HZ
	# the beam that carries everything
	room.use(Forge.PINE, Color(0.95, 0.92, 0.88), 0.35)
	room.trunk(Vector3(-X - 0.05, Plan.ceiling(Plan.BEAM_Z) - 0.055, Plan.BEAM_Z), Vector3(X + 0.05, Plan.ceiling(Plan.BEAM_Z) - 0.05, Plan.BEAM_Z), Plan.BEAM_R, 0.058, 10, 12, 0.006)
	var x := -X + 0.02
	while x < X:
		var r := rng.randf_range(0.036, 0.052)
		x += r
		room.use(Forge.PINE if rng.randf() < 0.7 else Forge.BIRCH, grey(0.7, 1.0, 0.03), 0.5)
		room.trunk(Vector3(x, Plan.CEIL_BACK + r, Z + 0.08), Vector3(x + rng.randf_range(-0.03, 0.03), Plan.CEIL_FRONT + r, -Z - 0.08), r, r * 0.86, 7, 9, 0.014, Vector3.DOWN, 1.9, false)
		x += r + rng.randf_range(0.012, 0.055)
	# earth, moss and snow lying on the boughs
	room.use(Forge.MOSS, Color(0.62, 0.60, 0.55), 0.62)
	room.sheet(26, 28, func(u: float, w: float) -> Vector3:
		var px := lerpf(-X - 0.1, X + 0.1, u)
		var pz := lerpf(-Z - 0.1, Z + 0.1, w)
		return Vector3(px, Plan.ceiling(pz) + 0.082 + 0.016 * sin(px * 17.0 + pz * 5.0) + 0.012 * sin(pz * 23.0 - px * 9.0), pz), Vector2(3.2, 3.6),
		func(u: float, w: float) -> Color: return Color.WHITE * (0.75 + 0.5 * absf(sin(u * 13.0 + w * 9.0))), true)
	# roots
	for i in 26:
		var p := Vector3(rng.randf_range(-1.4, 1.4), 0, rng.randf_range(-1.6, 1.6))
		p.y = Plan.ceiling(p.z) + 0.07
		var path := PackedVector3Array([p])
		var d := Vector3(rng.randf_range(-0.6, 0.6), -1.0, rng.randf_range(-0.6, 0.6)).normalized()
		var len := rng.randf_range(0.03, 0.055) * (2.0 if rng.randf() < 0.2 else 1.0)
		for k in 5:
			d = (d + Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.2, 0.55), rng.randf_range(-0.7, 0.7))).normalized()
			path.append(path[-1] + d * len)
		room.use(Forge.EARTH, Color(1.5, 1.2, 0.95), 0.5)
		room.tube(path, rng.randf_range(0.0025, 0.0045), 4, 0.0008)
	# spruce boughs above the poles, their ends hanging through
	for i in 120:
		var p := Vector3(rng.randf_range(-1.5, 1.5), 0, rng.randf_range(-1.65, 1.65))
		p.y = Plan.ceiling(p.z) + rng.randf_range(0.045, 0.075)
		var tip := i % 4 == 0
		leaf.use(0, grey(0.7, 1.1), rng.randf_range(0.2, 0.75))
		leaf.leaf(at(p.x, p.y, p.z, rng.randf() * TAU, PI / 2 + (rng.randf_range(0.25, 0.7) if tip else rng.randf_range(-0.05, 0.12))), 0.24, rng.randf_range(0.3, 0.55), SPRUCE[i % 3], 0.05)


func floor_() -> void:
	room.use(Forge.EARTH, Color(0.95, 0.92, 0.9), 0.05)
	room.sheet(34, 38, func(u: float, w: float) -> Vector3:
		var px := lerpf(-1.52, 1.52, u)
		var pz := lerpf(-1.72, 1.75, w)
		var y := F + 0.010 * sin(px * 5.0 + pz * 2.0) + 0.008 * sin(pz * 7.0 - px * 3.0) + 0.004 * sin(px * 19.0 + pz * 23.0)
		y -= 0.018 * exp(-(px * px * 5.0 + (pz - 0.3) * (pz - 0.3) * 0.7))        # trodden
		return Vector3(px, y, pz), Vector2(3.0, 3.4), func(u: float, w: float) -> Color:
			return Color.WHITE * (0.85 + 0.25 * sin(u * 9.0 + w * 4.0)))
	# spruce twigs over it, where he stands and kneels
	room.use(Forge.LITTER, Color(1.0, 1.0, 0.95), 0.08)
	room.sheet(26, 30, func(u: float, w: float) -> Vector3:
		var px := lerpf(-0.80, 0.98, u)
		var pz := lerpf(-1.2, 1.72, w)
		var rim := minf(minf(u, 1.0 - u), minf(w, 1.0 - w)) + 0.06 * sin(u * 17.0) * sin(w * 21.0)
		return Vector3(px, F - 0.03 + 0.036 * smoothstep(0.0, 0.14, rim) + 0.006 * sin(px * 31.0) * sin(pz * 27.0) - 0.014 * exp(-(px * px * 5.0 + (pz - 0.3) * (pz - 0.3) * 0.7)), pz), Vector2(1.8, 2.9))
	for i in 74:
		var px := rng.randf_range(-0.78, 0.92)
		var pz := rng.randf_range(-1.15, 1.75)
		leaf.use(0, Color(rng.randf_range(0.8, 1.25), rng.randf_range(0.65, 0.95), 0.55) if i % 3 else grey(0.8, 1.1), 0.05)
		leaf.leaf(at(px, F + 0.016 + 0.006 * (i % 4), pz, rng.randf() * TAU, -PI / 2 + rng.randf_range(-0.05, 0.03)), 0.22, rng.randf_range(0.26, 0.44), SPRUCE[i % 3], 0.012)
	# firing step: two trunks holding back stamped earth
	var top := F + Plan.STEP_H
	room.use(Forge.PINE, Color(0.95, 0.9, 0.86), 0.1)
	room.trunk(Vector3(-1.52, top - 0.052, Plan.STEP_Z + 0.02), Vector3(1.52, top - 0.050, Plan.STEP_Z + 0.02), 0.05, 0.046, 10, 10, 0.005)
	for y: float in [0.150, 0.250, 0.345]:
		room.trunk(Vector3(-1.52, top - y, Plan.STEP_Z + 0.03 + y * 0.13), Vector3(1.52, top - y + 0.002, Plan.STEP_Z + 0.03 + y * 0.13), 0.052, 0.05, 10, 10, 0.005)
	room.use(Forge.EARTH, Color(0.9, 0.88, 0.86), 0.12)
	room.sheet(26, 7, func(u: float, w: float) -> Vector3:
		var px := lerpf(-1.52, 1.52, u)
		return Vector3(px, top - 0.012 + 0.006 * sin(px * 15.0 + w * 8.0) - 0.012 * exp(-px * px * 6.0), lerpf(-1.72, Plan.STEP_Z, w)), Vector2(3.0, 0.55))
	room.sheet(22, 5, func(u: float, w: float) -> Vector3:
		var px := lerpf(-0.74, 0.9, u)
		return Vector3(px, lerpf(top - 0.13, F - 0.01, w) + 0.008 * sin(px * 21.0), lerpf(Plan.STEP_Z + 0.08, Plan.STEP_Z + Plan.STEP_RUN - 0.02, w)), Vector2(1.6, 0.5))
	for i in 10:
		leaf.use(0, grey(0.7, 1.0), 0.15)
		leaf.leaf(at(rng.randf_range(-0.8, 0.8), top + 0.004 + i * 0.0015, rng.randf_range(-1.6, -1.25), rng.randf() * TAU, -PI / 2), 0.2, 0.34, SPRUCE[i % 3], 0.01)


func passage() -> void:
	const P := Plan.PASS_HX
	var z1 := Plan.RAMP_END + 0.02
	for s: float in [-1.0, 1.0]:
		# the trunks run on into the ground: drawn in full, the stairs hide their feet
		var a := Vector3(s * P, 0, Plan.HZ)
		var b := Vector3(s * P, 0, z1)
		log_wall(b if s > 0 else a, a if s > 0 else b, Vector3(-s, 0, 0), F, func(p: Vector3) -> float: return minf(Plan.lid_y(maxf(p.z, 2.0)) - 0.02, Plan.CEIL_BACK + 0.22), 1.75, 6)
		room.use(Forge.PINE, grey(0.9, 1.05), 0.6)
		room.trunk(Vector3(s * (P + 0.03), Plan.lid_y(1.9) - 0.075, 1.9), Vector3(s * (P + 0.03), Plan.lid_y(Plan.LID_B.y + 0.03) - 0.07, Plan.LID_B.y + 0.03), 0.05, 0.046, 9, 6, 0.004)
	# header where the roof ends
	room.use(Forge.PINE, Color.WHITE, 0.6)
	room.trunk(Vector3(-P - 0.1, Plan.LID_A.x - 0.09, Plan.OPEN_Z - 0.03), Vector3(P + 0.1, Plan.LID_A.x - 0.09, Plan.OPEN_Z - 0.03), 0.055, 0.05, 9, 5, 0.004)
	room.use(Forge.MOSS, grey(0.8, 0.9), 0.7)
	room.sheet(10, 5, func(u: float, w: float) -> Vector3: return Vector3(lerpf(-P, P, u), Plan.CEIL_BACK + 0.16 + 0.012 * sin(u * 23.0 + w * 9.0), lerpf(Plan.HZ, Plan.OPEN_Z, w)), Vector2(1.1, 0.3), null, true)
	# end wall under the outer edge
	room.use(Forge.EARTH, Color.WHITE, 0.7)
	room.box(at(0, -0.12, z1 + 0.05), Vector3(P * 2 + 0.1, 0.34, 0.1), 0)
	# steps: a riser pole pegged in the slope and a tread of earth and twigs behind it
	var n := 9
	var run := Plan.RAMP_END - Plan.HZ
	for i in n:
		var z := Plan.HZ + run * i / n
		var y := F + (-F) * (i + 0.5) / n
		room.use(Forge.PINE, grey(0.8, 1.05), 0.15 + 0.6 * i / n)
		room.trunk(Vector3(-P - 0.02, y - 0.04, z + 0.05), Vector3(P + 0.02, y - 0.04 + rng.randf_range(-0.008, 0.008), z + 0.05), 0.043, 0.039, 9, 5, 0.005)
		room.use(Forge.EARTH, grey(0.8, 1.0), 0.1 + 0.85 * i / n)
		room.sheet(8, 3, func(u: float, w: float) -> Vector3: return Vector3(lerpf(-P, P, u), y - 0.012 + 0.008 * sin(u * 17.0 + i) - 0.014 * sin(u * PI), lerpf(z + 0.05, z + run / n + 0.08, w)), Vector2(1.1, 0.3))
		room.sheet(6, 1, func(u: float, w: float) -> Vector3: return Vector3(lerpf(-P, P, u), lerpf(y - 0.08, y - 0.24, w), z + 0.055 + 0.03 * w), Vector2(1.1, 0.16), null, true)
		if i < 5:
			leaf.use(0, grey(0.8, 1.0), 0.2 + 0.1 * i)
			leaf.leaf(at(rng.randf_range(-0.3, 0.3), y + 0.004, z + 0.2, rng.randf() * TAU, -PI / 2), 0.2, 0.36, SPRUCE[i % 3], 0.02)


# ================================================================== furniture

func bench() -> void:
	var b := Plan.BENCH
	var top := b.end.y
	var cx := b.get_center().x
	var z0 := b.position.z
	# a door laid flat: frame, sunk panels, hinges and handle still on it
	var y := top - 0.022
	var len := b.size.z
	var wide := b.size.x
	room.use(Forge.DOOR, Color(1.0, 0.98, 0.94))
	for x: float in [-1.0, 1.0]:
		room.box(at(cx + x * (wide * 0.5 - 0.05), y, b.get_center().z), Vector3(0.10, 0.044, len), 2)
	for k: Array in [[0.05, 0.10], [0.36, 0.13], [0.70, 0.10], [0.965, 0.115]]:
		room.box(at(cx, y, z0 + len * k[0]), Vector3(wide - 0.2, 0.044, k[1]), 0)
	for k: Array in [[0.085, 0.32], [0.40, 0.67], [0.73, 0.93]]:
		room.use(Forge.DOOR, grey(0.86, 0.98))
		room.box(at(cx, y - 0.006, z0 + len * (k[0] + k[1]) * 0.5), Vector3(wide - 0.19, 0.022, len * (k[1] - k[0])), 2)
	room.use(Forge.RUST, Color(1.0, 0.95, 0.9))
	for z: float in [0.14, 0.86]:
		room.box(at(b.end.x - 0.10, top + 0.002, z0 + len * z), Vector3(0.10, 0.004, 0.09), 0, 0.001)
		room.trunk(Vector3(b.end.x - 0.045, top + 0.003, z0 + len * z - 0.05), Vector3(b.end.x - 0.045, top + 0.003, z0 + len * z + 0.05), 0.008, 0.008, 8, 1, 0.0)
	room.use(Forge.TIN, Color(0.75, 0.62, 0.42))          # brass, worn
	room.box(at(b.position.x + 0.052, top + 0.002, z0 + len * 0.36), Vector3(0.036, 0.004, 0.17), 2, 0.001)
	room.tube(PackedVector3Array([Vector3(b.position.x + 0.052, top, z0 + len * 0.33), Vector3(b.position.x + 0.052, top + 0.045, z0 + len * 0.33), Vector3(b.position.x + 0.054, top + 0.052, z0 + len * 0.345), Vector3(b.position.x + 0.056, top + 0.050, z0 + len * 0.40)]), 0.008, 8)
	# legs
	room.use(Forge.BIRCH, Color(0.9, 0.88, 0.85), 0.1)
	for p: Array in [[b.position.x + 0.07, z0 + 0.12], [b.position.x + 0.08, b.end.z - 0.13]]:
		room.trunk(Vector3(p[0], F, p[1]), Vector3(p[0], top - 0.045, p[1]), 0.045, 0.042, 9, 5, 0.006)
	room.use(Forge.PINE, Color.WHITE)
	room.trunk(Vector3(b.position.x + 0.08, F + 0.18, z0 + 0.05), Vector3(b.position.x + 0.08, F + 0.17, b.end.z - 0.06), 0.028, 0.026, 7, 5, 0.006)
	_vice(at(b.position.x + 0.10, top, z0 + 0.20, PI / 2))
	_tools(top, z0)
	# under it: a crate; beside it the stump he sits on
	_crate(at(1.22, F, -0.52, 0.06), Vector3(0.44, 0.30, 0.52))
	room.use(Forge.BIRCH, Color(0.92, 0.9, 0.86), 0.05)
	room.trunk(Vector3(0.66, F, 0.40), Vector3(0.66, F + 0.40, 0.40), 0.15, 0.138, 14, 4, 0.004)
	room.use(Forge.HIDE, Color(0.8, 0.75, 0.7))
	room.sheet(12, 12, func(u: float, w: float) -> Vector3:
		var p := Vector2(u - 0.5, w - 0.5) * 0.42
		var r := p.length()
		return Vector3(0.66 + p.x, F + 0.414 - 1.9 * maxf(r - 0.135, 0.0) - 0.004 * sin(p.x * 60.0) * sin(p.y * 50.0), 0.40 + p.y), Vector2(0.42, 0.42))
	# the lamp: a diode on a scrap of board, a cell, wire over the beam
	var l := Plan.LED
	room.use(Forge.TIN, Color(0.25, 0.32, 0.22))
	room.box(at(l.x, l.y + 0.016, l.z, 0.4), Vector3(0.055, 0.003, 0.034), 0, 0.0008)
	room.use(Forge.TIN, Color(0.35, 0.35, 0.38))
	room.box(at(l.x + 0.012, l.y + 0.032, l.z + 0.002, 0.4), Vector3(0.066, 0.026, 0.020), 0, 0.004)
	room.use(Forge.RUST, Color(2.6, 1.25, 0.6))
	room.tube(PackedVector3Array([l + Vector3(-0.012, 0.016, 0.006), l + Vector3(-0.03, 0.055, 0.02), l + Vector3(-0.008, 0.10, 0.05), l + Vector3(0.0, 0.15, 0.2), l + Vector3(0.0, 0.19, 0.33), l + Vector3(0.0, 0.24, 0.40), l + Vector3(0.01, 0.20, 0.47)]), 0.0016, 5)
	room.tube(PackedVector3Array([l + Vector3(0.02, 0.016, -0.004), l + Vector3(0.038, 0.05, 0.02), l + Vector3(0.01, 0.10, 0.052), l + Vector3(0.004, 0.15, 0.2)]), 0.0014, 5)
	room.use(Forge.FROST)
	room.mark = -1.0
	room.lathe(at(l.x, l.y + 0.012, l.z, 0.0, PI), [Vector2(0.0065, 0.0), Vector2(0.0065, 0.006), Vector2(0.0045, 0.0105), Vector2(0.0, 0.012)], 8)
	room.mark = 0.0


## Stands on the bench; its jaws are across Z of x, the moving one towards -Z.
func _vice(x: Transform3D) -> void:
	room.use(Forge.RUST, Color(0.55, 0.62, 0.66))
	room.box(x * at(0, 0.018, 0), Vector3(0.13, 0.036, 0.15), 0, 0.008)
	room.lathe(x * at(0, 0.03, 0), [Vector2(0.05, 0.0), Vector2(0.036, 0.02), Vector2(0.036, 0.04)], 14)
	room.box(x * at(0, 0.092, 0.02), Vector3(0.062, 0.058, 0.13), 2, 0.012)
	room.box(x * at(0, 0.128, -0.045), Vector3(0.115, 0.046, 0.034), 0, 0.006)
	room.box(x * at(0, 0.128, -0.092), Vector3(0.115, 0.046, 0.030), 0, 0.006)
	room.box(x * at(0, 0.085, -0.115), Vector3(0.050, 0.044, 0.060), 2, 0.008)
	room.use(Forge.TIN, Color(0.75, 0.74, 0.72))
	for z: float in [-0.063, -0.0755]:
		room.box(x * at(0, 0.142, z), Vector3(0.105, 0.016, 0.006), 0, 0.001)
	room.trunk(x * Vector3(0, 0.082, -0.10), x * Vector3(0, 0.082, -0.185), 0.011, 0.011, 10, 1, 0.0)
	room.trunk(x * Vector3(-0.085, 0.072, -0.178), x * Vector3(0.055, 0.094, -0.178), 0.0052, 0.0052, 7, 1, 0.0)
	for e: Vector3 in [Vector3(-0.085, 0.072, -0.178), Vector3(0.055, 0.094, -0.178)]:
		room.box(x * Transform3D(Basis.IDENTITY, e), Vector3.ONE * 0.016, 0, 0.005)


func _tools(top: float, z0: float) -> void:
	# hammer
	var h := at(1.17, top + 0.013, z0 + 0.64, 1.9)
	room.use(Forge.LEATHER, Color(1.5, 1.35, 1.1))
	room.trunk(h * Vector3(-0.13, 0, 0), h * Vector3(0.15, 0.004, 0), 0.013, 0.0095, 9, 4, 0.0)
	room.use(Forge.RUST, Color(0.7, 0.72, 0.75))
	room.box(h * at(0.158, 0.006, 0), Vector3(0.026, 0.026, 0.092), 2, 0.004)
	# file, knife, awl in a row on a strip of felt
	room.use(Forge.WOOL, Color(0.55, 0.6, 0.55))
	room.box(at(1.10, top + 0.002, z0 + 0.98, 0.12), Vector3(0.26, 0.004, 0.24), 0, 0.001)
	for t: Array in [[-0.08, 0.085, 0.012, 0.105, 0.010], [-0.03, 0.060, 0.010, 0.13, 0.016], [0.025, 0.055, 0.009, 0.085, 0.005]]:
		var y := at(1.10, top + 0.013, z0 + 0.98, 0.12 + PI / 2) * at(0.0, 0.0, t[0])
		room.use(Forge.LEATHER, Color(1.35, 1.1, 0.85))
		room.trunk(y * Vector3(-t[1] * 1.6, 0, 0), y * Vector3(-0.005, 0, 0), t[2] * 0.8, t[2], 8, 3, 0.0)
		room.use(Forge.TIN, Color(0.62, 0.63, 0.65))
		room.box(y * at(t[3] * 0.5, 0, 0), Vector3(t[3], 0.0035, t[4]), 0, 0.001)
	room.use(Forge.LEATHER, Color(2.6, 1.0, 0.35))
	room.trunk(Vector3(1.04, top + 0.008, z0 + 1.075), Vector3(1.17, top + 0.008, z0 + 1.10), 0.0037, 0.0037, 6, 1, 0.0)
	# hand drill on the wall post
	var d := at(1.395, -0.52, -1.05, -PI / 2)
	room.use(Forge.TIN, Color(0.5, 0.5, 0.52))
	room.trunk(d * Vector3(0, -0.13, 0.03), d * Vector3(0, 0.10, 0.03), 0.006, 0.006, 8, 1, 0.0)
	room.lathe(d * at(0.0, 0.0, 0.045, 0, PI / 2), [Vector2(0.0, 0.0), Vector2(0.044, 0.0), Vector2(0.046, 0.004), Vector2(0.044, 0.008), Vector2(0.0, 0.008)], 18)
	room.lathe(d * at(0, -0.165, 0.03), [Vector2(0.004, 0.0), Vector2(0.011, 0.012), Vector2(0.013, 0.04)], 10)
	room.use(Forge.LEATHER, Color(1.3, 0.5, 0.35))
	room.lathe(d * at(0, 0.10, 0.03), [Vector2(0.008, 0.0), Vector2(0.018, 0.02), Vector2(0.019, 0.05), Vector2(0.012, 0.075), Vector2(0.0, 0.08)], 10)
	room.lathe(d * at(0.036, 0.02, 0.058, 0, PI / 2), [Vector2(0.007, 0.0), Vector2(0.010, 0.02), Vector2(0.007, 0.034), Vector2(0.0, 0.036)], 8)
	# a mug without its handle: pencils
	room.use(Forge.TIN, Color(1.9, 1.85, 1.7))
	var m := at(1.40, top, z0 + 1.28)
	room.lathe(m, [Vector2(0.036, 0.0), Vector2(0.038, 0.0), Vector2(0.041, 0.09), Vector2(0.040, 0.094), Vector2(0.037, 0.09), Vector2(0.034, 0.012), Vector2(0.0, 0.01)], 16)
	for k in 4:
		room.use(Forge.LEATHER, [Color(2.4, 0.9, 0.3), Color(0.7, 1.0, 0.7), Color(1.2, 1.0, 0.8), Color(2.2, 1.6, 0.7)][k])
		var a := k * 1.7
		room.trunk(m * Vector3(cos(a) * -0.02, 0.012, sin(a) * -0.02), m * Vector3(cos(a) * 0.03, 0.14 + 0.015 * k, sin(a) * 0.03), 0.0036, 0.0034, 6, 1, 0.0)
	# shavings
	for i in 26:
		var p := Vector3(rng.randf_range(0.95, 1.2), top + 0.004, z0 + rng.randf_range(0.25, 0.85))
		room.use(Forge.BOARDS, grey(1.3, 1.9, 0.1))
		var a := rng.randf() * TAU
		var c := PackedVector3Array()
		for k in 5: c.append(p + Vector3(cos(a), 0, sin(a)) * k * 0.005 + Vector3(0, 0.005 * absf(sin(k * 1.3)), 0))
		room.tube(c, 0.0016, 3)
	# rail for the papers: planed boards along the wall above the bench
	for k in 3:
		room.use(Forge.BOARDS, grey(0.82, 0.95, 0.04), 0.12)
		room.box(at(1.462, -0.675 + 0.205 * k, z0 + 0.86), Vector3(0.022, 0.20, 1.30), 2)


func _crate(x: Transform3D, s: Vector3) -> void:
	room.use(Forge.BOARDS, grey(0.8, 1.0, 0.04), 0.05)
	for k in 3:
		for side: float in [-1.0, 1.0]:
			room.box(x * at(side * s.x * 0.5, s.y * (0.17 + 0.33 * k), 0), Vector3(0.016, s.y * 0.30, s.z), 2)
			room.box(x * at(0, s.y * (0.17 + 0.33 * k), side * s.z * 0.5), Vector3(s.x, s.y * 0.30, 0.016), 0)
	room.box(x * at(0, 0.012, 0), Vector3(s.x, 0.016, s.z), 0)


func bunk() -> void:
	var b := Plan.BUNK
	var top := b.end.y
	room.use(Forge.BIRCH, Color(0.95, 0.93, 0.9), 0.12)
	room.trunk(Vector3(b.end.x - 0.045, top - 0.07, b.position.z), Vector3(b.end.x - 0.045, top - 0.06, b.end.z), 0.047, 0.043, 10, 9, 0.006)
	room.use(Forge.PINE, Color(0.95, 0.95, 0.92))
	for z: float in [b.position.z + 0.08, b.get_center().z, b.end.z - 0.08]:
		room.trunk(Vector3(b.end.x - 0.05, F, z), Vector3(b.end.x - 0.05, top - 0.10, z), 0.040, 0.038, 8, 3, 0.004)
	for z: float in [b.position.z + 0.02, b.end.z - 0.02]:
		room.trunk(Vector3(b.position.x, top - 0.10, z), Vector3(b.end.x, top - 0.10, z), 0.034, 0.032, 8, 4, 0.004)
	# spruce under the hide
	room.use(Forge.LITTER, Color(0.9, 1.0, 0.8))
	room.sheet(8, 20, func(u: float, w: float) -> Vector3: return Vector3(lerpf(b.position.x, b.end.x - 0.03, u), top - 0.085 + 0.012 * sin(u * 9.0 + w * 31.0), lerpf(b.position.z, b.end.z, w)), Vector2(0.7, 2.0))
	for i in 58:
		leaf.use(0, grey(0.8, 1.15), 0.05)
		var over := i % 2 == 0
		leaf.leaf(at(b.end.x - (0.10 if over else rng.randf_range(0.2, 0.6)), top - 0.075 + rng.randf() * 0.03, rng.randf_range(b.position.z + 0.05, b.end.z - 0.05), rng.randf_range(-2.0, -1.1) if over else rng.randf() * TAU, -PI / 2 + rng.randf_range(-0.1, 0.2)), 0.2, rng.randf_range(0.24, 0.36), SPRUCE[i % 3], 0.10 if over else 0.0)
	# reindeer hide, thick, its edge over the frame
	room.use(Forge.HIDE, Color(0.95, 0.92, 0.88))
	room.sheet(20, 44, func(u: float, w: float) -> Vector3:
		var edge := 0.03 * sin(w * 19.0) + 0.05 * sin(w * 7.0 + 1.0)
		var x := lerpf(b.position.x + 0.02, b.end.x + 0.04 + edge, u)
		var y := top - 0.028 + 0.016 * sin(u * 6.0 + w * 9.0) + 0.006 * sin(w * 47.0 + u * 31.0)
		y -= 0.05 * exp(-pow((w - 0.42) * 3.0, 2.0) - pow((u - 0.45) * 2.6, 2.0))      # the hollow he sleeps in
		var over := maxf(x - (b.end.x - 0.05), 0.0)
		return Vector3(x - over * 0.55, y - over * 1.9, lerpf(b.position.z + 0.05 + 0.03 * sin(u * 8.0), b.end.z - 0.34 + 0.04 * sin(u * 6.0), w)),
		Vector2(0.8, 1.6), func(u: float, w: float) -> Color: return Color.WHITE * (0.72 + 0.4 * smoothstep(0.0, 0.6, absf(u - 0.5) * 2.0 + 0.3 * sin(w * 9.0))))
	# wool blanket, thrown back towards the foot of the bunk
	room.use(Forge.WOOL, Color(2.1, 1.95, 1.8))
	room.sheet(26, 34, func(u: float, w: float) -> Vector3:
		var z := lerpf(b.position.z - 0.02, b.position.z + 1.02, w)
		var x := lerpf(b.position.x + 0.03, b.end.x + 0.17, u)
		var fold := 0.020 * sin(w * 13.0 + u * 5.0) + 0.014 * sin(u * 15.0 - w * 21.0) + 0.05 * smoothstep(0.86, 1.0, w) * (1.0 + 0.4 * sin(u * 11.0))
		var y := top + 0.012 + absf(fold) + 0.03 * sin(w * PI)
		var over := maxf(x - (b.end.x - 0.04), 0.0)
		return Vector3(x - over * 0.78 + 0.012 * sin(w * 29.0) * minf(over * 8.0, 1.0), y - over * 1.45, z), Vector2(0.9, 1.05))
	# a coat rolled up for the head
	room.use(Forge.LEATHER, Color(0.75, 0.95, 0.8))
	var roll := at(b.position.x + 0.36, top + 0.045, b.end.z - 0.20, 0.08)
	room.sheet(22, 16, func(u: float, w: float) -> Vector3:
		var a := u * TAU
		var k := pow(sin(clampf(w, 0.02, 0.98) * PI), 0.28)
		var r := (0.082 + 0.008 * sin(a * 3.0 + w * 9.0) + 0.006 * sin(w * 37.0)) * k
		return roll * Vector3((w - 0.5) * 0.56, sin(a) * r * 0.72, cos(a) * r * 1.2), Vector2(0.5, 0.56))
	# calendar: a trunk with a face cut flat, and a notch for every day; seven to a group
	var cy := -0.62
	room.use(Forge.BOARDS, Color(1.25, 1.15, 1.0), 0.05)
	room.box(at(-1.452, cy, 0.30), Vector3(0.03, 0.062, 1.30), 2)
	var z := -0.32
	for i in 93:
		if i % 7 == 0: z += 0.0095
		z += 0.0098
		room.use(Forge.EARTH, Color(0.35, 0.3, 0.28))
		var tall := 0.034 if i % 7 else 0.052
		room.box(at(-1.4362, cy - (0.052 - tall) * 0.5 + rng.randf_range(-0.002, 0.002), z, 0, rng.randf_range(-0.10, 0.10)), Vector3(0.0016, tall, 0.0030), 1, 0.0002)
	# the photograph, face to the wall, on its nail
	room.use(Forge.CARD, Color(0.98, 0.95, 0.88))
	room.box(at(-1.443, -0.30, 0.78, 0, 0.05), Vector3(0.003, 0.135, 0.095), 1, 0.0008)
	room.use(Forge.RUST)
	room.trunk(Vector3(-1.47, -0.240, 0.782), Vector3(-1.428, -0.238, 0.782), 0.0018, 0.0026, 6, 1, 0.0)
	# a string under the roof with mittens
	room.use(Forge.HIDE, Color(0.7, 0.65, 0.55))
	var s0 := Vector3(-1.39, 0.23, -0.50)          # over the foot of the bunk, out of the way of faces
	var s1 := Vector3(-1.37, 0.24, 0.30)
	var line := PackedVector3Array()
	for k in 9: line.append(s0.lerp(s1, k / 8.0) - Vector3(0, 0.07 * sin(PI * k / 8.0), 0))
	room.tube(line, 0.0018, 4)
	for k in 2:
		_mitten(at(line[3 + k * 2].x, line[3 + k * 2].y + 0.01, line[3 + k * 2].z, 0.5 + 0.2 * k, 0, 0.06 - 0.1 * k), 1.0 if k else -1.0)


func _mitten(x: Transform3D, side: float) -> void:
	room.use(Forge.WOOL, Color(1.7, 1.55, 1.3), 0.25)
	room.sheet(14, 12, func(u: float, w: float) -> Vector3:
		var a := -u * TAU
		var r := lerpf(0.040, 0.050, smoothstep(0.0, 0.5, w)) * sqrt(maxf(1.0 - pow(maxf(w - 0.6, 0.0) / 0.4, 2.0), 0.0004))
		return x * Vector3(cos(a) * r, -w * 0.21, sin(a) * r * 0.34 + 0.004 * sin(w * 20.0)), Vector2(0.2, 0.2))
	room.sheet(9, 7, func(u: float, w: float) -> Vector3:
		var a := -u * TAU * side
		var r := 0.017 * sqrt(maxf(1.0 - pow(maxf(w - 0.6, 0.0) / 0.4, 2.0), 0.0004))
		return x * Vector3(side * (0.036 + w * 0.034) + cos(a) * r, -0.085 - w * 0.062, sin(a) * r * 0.7), Vector2(0.1, 0.08))


func shelf() -> void:
	var s := Plan.SHELF
	for k in 3:
		room.use(Forge.BOARDS, grey(0.75, 0.95, 0.04), 0.08)
		room.box(at(s.get_center().x, s.position.y + 0.38 * k, s.get_center().z), Vector3(s.size.x, 0.024, s.size.z), 0)
	for x: float in [s.position.x + 0.012, s.end.x - 0.012]:
		room.use(Forge.BOARDS, grey(0.7, 0.85, 0.04), 0.08)
		room.box(at(x, s.get_center().y - 0.02, s.get_center().z + 0.02), Vector3(0.022, s.size.y + 0.1, s.size.z - 0.05), 1)
	for t: Array in [[0.70, 0.042, 0.105], [0.81, 0.050, 0.085], [0.93, 0.038, 0.12]]:
		_tin(at(t[0], s.position.y + 0.38 + 0.012, s.position.z + 0.12), t[1], t[2], Color(0.95, 0.9, 0.82))
	# coffee tin for berries, lid off: red once
	_tin(at(0.72, s.position.y + 0.012 + 0.76, s.position.z + 0.11), 0.062, 0.135, Color(0.85, 0.22, 0.16))
	# kettle nobody can use
	var k := at(1.37, s.position.y + 0.012 + 0.76, s.position.z + 0.13)
	room.use(Forge.RUST, Color(0.42, 0.42, 0.45))
	room.lathe(k, [Vector2(0.0, 0.0), Vector2(0.078, 0.0), Vector2(0.086, 0.012), Vector2(0.084, 0.06), Vector2(0.060, 0.098), Vector2(0.034, 0.108), Vector2(0.034, 0.112), Vector2(0.036, 0.116), Vector2(0.0, 0.124)], 18)
	room.tube(PackedVector3Array([k * Vector3(-0.07, 0.03, 0), k * Vector3(-0.105, 0.055, 0), k * Vector3(-0.125, 0.10, 0)]), 0.013, 8, 0.008)
	var h := PackedVector3Array()
	for i in 9:
		var a := PI * i / 8.0
		h.append(k * Vector3(0, 0.085 + sin(a) * 0.10, cos(a) * 0.066))
	room.tube(h, 0.0028, 5)


func _tin(x: Transform3D, r: float, h: float, c: Color) -> void:
	room.use(Forge.TIN, c)
	room.lathe(x, [Vector2(0.0, 0.001), Vector2(r - 0.002, 0.0), Vector2(r, 0.003), Vector2(r, h * 0.33), Vector2(r - 0.0012, h * 0.35), Vector2(r, h * 0.37), Vector2(r, h * 0.63), Vector2(r - 0.0012, h * 0.65), Vector2(r, h * 0.67), Vector2(r, h - 0.003), Vector2(r + 0.0015, h), Vector2(r - 0.001, h), Vector2(r - 0.002, h - 0.004), Vector2(r - 0.002, h * 0.12)], 18)


func small_things() -> void:
	# thermometer on the doorpost, facing the room
	var t := at(-Plan.PASS_HX - 0.035, -0.42, Plan.HZ - 0.078, PI)
	room.use(Forge.CARD, Color(1.25, 1.22, 1.1))
	room.box(t, Vector3(0.042, 0.22, 0.007), 1, 0.002)
	for i in 17:       # -50 .. +30 in fives
		room.use(Forge.EARTH, Color(0.3, 0.3, 0.3))
		room.box(t * at(0.0085 if i % 2 else 0.0075, -0.084 + i * 0.0105, 0.0037), Vector3(0.004 if i % 2 else 0.008, 0.0009, 0.0004), 0, 0.0)
	room.use(Forge.TIN, Color(6.0, 0.35, 0.25))
	room.lathe(t * at(0, -0.099, 0.006), [Vector2(0.0, 0.0), Vector2(0.0034, 0.002), Vector2(0.0034, 0.006), Vector2(0.0012, 0.0095)], 8)
	for ring: Array in [[40.0, -0.0895], [41.0, -0.084]]:
		room.mark = ring[0]
		for i in 4:
			var a := TAU * i / 4.0
			room.v(t * Vector3(cos(a) * 0.0013, ring[1], 0.006 + sin(a) * 0.0013), t.basis * Vector3(cos(a), 0, sin(a)), Vector2(0.5 + 0.01 * i, 0.5 + ring[1]))
	room.mark = 0.0
	var q := room.pos.size() - 8
	for i in 4:
		var j := (i + 1) % 4
		room.idx.append_array([q + i, q + 4 + j, q + 4 + i, q + i, q + j, q + 4 + j, q + i, q + 4 + i, q + 4 + j, q + i, q + 4 + j, q + j])
	# one ski in the corner. The other is the bow
	room.use(Forge.LEATHER, Color(1.5, 1.25, 0.95), 0.1)
	var ski := func(u: float, w: float) -> Vector3:
		var y := lerpf(0.0, 1.72, w)
		var bend := 0.05 * sin(w * PI) - 0.13 * pow(maxf(w - 0.86, 0.0) / 0.14, 2.0)
		var half := 0.036 * (1.0 if w < 0.9 else sqrt(maxf(1.0 - pow((w - 0.9) / 0.1, 2.0), 0.01)))
		return Vector3(-1.36 + bend * 0.5 - 0.04 * w, F + Plan.STEP_H + 0.01 + y * 0.92, -1.36 + (u - 0.5) * 2.0 * half - 0.14 * w)
	room.sheet(2, 22, ski, Vector2(0.075, 1.7), null, true)
	room.sheet(2, 22, func(u: float, w: float) -> Vector3: return ski.call(u, w) + Vector3(-0.012, 0, 0), Vector2(0.075, 1.7))
	# the shelf by the bunk for the notebook: a board on two pegs
	room.use(Forge.BOARDS, Color(0.95, 0.9, 0.85), 0.05)
	room.box(at(-1.38, -0.765, -0.98), Vector3(0.24, 0.022, 0.40), 2)
	room.use(Forge.PINE)
	for z: float in [-1.12, -0.84]:
		room.trunk(Vector3(-1.5, -0.80, z), Vector3(-1.27, -0.785, z), 0.013, 0.011, 7, 2, 0.0)
	# a pencil hanging beside it on a string
	room.use(Forge.HIDE, Color(0.75, 0.7, 0.6))
	room.tube(PackedVector3Array([Vector3(-1.275, -0.752, -0.86), Vector3(-1.245, -0.80, -0.855), Vector3(-1.243, -0.90, -0.853), Vector3(-1.244, -0.955, -0.853)]), 0.0011, 4)
	room.use(Forge.LEATHER, Color(2.5, 1.0, 0.35))
	room.trunk(Vector3(-1.244, -0.955, -0.853), Vector3(-1.240, -1.075, -0.850), 0.0036, 0.0036, 6, 1, 0.0)


# ================================================================== what the hands have collected

func slot(kind: String, i: int) -> void:
	stash.mark = SLOTS[kind] + i / 64.0


## Things that appear with the real numbers of the stash. dugout.gdshader hides those above the count.
func stash_things() -> void:
	var s := Plan.SHELF
	var y0 := s.position.y + 0.012
	var y1 := y0 + 0.38
	var y2 := y0 + 0.76
	var z := s.position.z + 0.12
	# spools of copper: on the lowest board, two high
	for i in 12:
		slot("wire", i)
		var x := at(0.70 + (i % 6) * 0.125, y0 + (0.0 if i < 6 else 0.082), z + 0.035 * (i % 2) - 0.02, i * 0.9)
		stash.use(Forge.BOARDS, Color(0.8, 0.75, 0.7))
		for h: float in [0.0, 0.066]:
			stash.lathe(x * at(0, h, 0), [Vector2(0.0, 0.0), Vector2(0.056, 0.0), Vector2(0.056, 0.010), Vector2(0.0, 0.010)], 12)
		stash.use(Forge.RUST, Color(3.2, 1.45, 0.75))
		var rows := []
		for k in 7: rows.append_array([Vector2(0.040, 0.011 + k * 0.0078), Vector2(0.044, 0.0149 + k * 0.0078)])
		rows.append(Vector2(0.040, 0.0655))
		stash.lathe(x, rows, 12)
	# cell packs: middle board, standing like books
	for i in 9:
		slot("battery", i)
		stash.use(Forge.TIN, Color(0.42, 0.44, 0.47))
		var x := at(1.03 + i * 0.049, y1 + 0.075, z + 0.01, rng.randf_range(-0.04, 0.04))
		stash.box(x, Vector3(0.043, 0.150, 0.105), 1, 0.005)
		stash.use(Forge.PAPER, Color(1.3, 0.75, 0.2))
		stash.box(x * at(0, 0.02, -0.0532), Vector3(0.030, 0.045, 0.001), 1, 0.0)
		stash.use(Forge.RUST, Color(2.8, 1.35, 0.7))
		stash.box(x * at(0.010, 0.078, -0.02), Vector3(0.010, 0.008, 0.014), 0, 0.001)
		stash.box(x * at(-0.010, 0.078, -0.02), Vector3(0.010, 0.008, 0.014), 0, 0.001)
	# armour plate: leaning under the shelf against the wall
	for i in 10:
		slot("carbon", i)
		stash.use(Forge.TIN, grey(0.13, 0.17))
		stash.box(at(0.80 + 0.055 * (i % 3), F + 0.165, 1.62 - i * 0.017, rng.randf_range(-0.08, 0.08), 0.10 + 0.012 * i, rng.randf_range(-0.05, 0.05)), Vector3(0.30, 0.31, 0.006), 0, 0.0015)
	# actuators: on the floor beside them
	for i in 6:
		slot("hydraulic", i)
		var x := at(1.12 + (i % 3) * 0.085, F + 0.034 + (0.066 if i > 2 else 0.0), 1.53, 0.0, PI / 2 - 0.02)
		stash.use(Forge.TIN, Color(0.30, 0.31, 0.33))
		stash.lathe(x * at(0, -0.12, 0), [Vector2(0.0, 0.0), Vector2(0.030, 0.0), Vector2(0.032, 0.004), Vector2(0.032, 0.15), Vector2(0.026, 0.158), Vector2(0.0, 0.158)], 12)
		stash.use(Forge.TIN, Color(1.4, 1.4, 1.45))
		stash.trunk(x * Vector3(0, 0.03, 0), x * Vector3(0, 0.14, 0), 0.011, 0.011, 9, 1, 0.0)
		stash.use(Forge.LEATHER, Color(0.25, 0.25, 0.27))
		stash.tube(PackedVector3Array([x * Vector3(0.0, -0.09, -0.03), x * Vector3(0.0, -0.10, -0.055), x * Vector3(0.012, -0.04, -0.068), x * Vector3(0.02, 0.04, -0.050)]), 0.0065, 6)
	# optics: top board, their dead eyes to the wall but one
	for i in 6:
		slot("optic", i)
		var x := at(0.86 + i * 0.066, y2 + 0.026, z + 0.02 * (i % 2), (0.3 if i == 2 else PI + rng.randf_range(-0.6, 0.6)), -PI / 2)
		stash.use(Forge.TIN, Color(0.16, 0.16, 0.18))
		stash.lathe(x * at(0, -0.02, 0), [Vector2(0.0, 0.0), Vector2(0.024, 0.0), Vector2(0.026, 0.004), Vector2(0.026, 0.045), Vector2(0.021, 0.047), Vector2(0.019, 0.040)], 14)
		stash.use(Forge.TIN, Color(0.35, 0.05, 0.05))
		stash.lathe(x * at(0, -0.02, 0), [Vector2(0.019, 0.040), Vector2(0.012, 0.045), Vector2(0.0, 0.047)], 14)
	# antennas: in the corner by the shelf, upright
	for i in 5:
		slot("antenna", i)
		var x := at(0.60 + 0.012 * i, F + 0.75, 1.40 - 0.05 * i, i * 1.3, rng.randf_range(-0.05, 0.05), 0.06)
		stash.use(Forge.TIN, Color(0.55, 0.55, 0.57))
		stash.trunk(x * Vector3(0, -0.75, 0), x * Vector3(0, -0.10, 0), 0.0045, 0.0035, 6, 1, 0.0)
		for k in 5:
			stash.trunk(x * Vector3(-0.07 + 0.008 * k, -0.42 + k * 0.07, 0), x * Vector3(0.07 - 0.008 * k, -0.42 + k * 0.07, 0), 0.002, 0.002, 5, 1, 0.0)
	# pine stakes: in the crate under the bench
	for i in 14:
		slot("wood", i)
		stash.use(Forge.BOARDS, grey(1.0, 1.35, 0.06))
		var x := at(1.08 + (i % 7) * 0.046, F + 0.22 + (i / 7) * 0.05, -0.50 + 0.02 * (i % 3), rng.randf_range(-0.04, 0.04), -0.40 + rng.randf_range(-0.05, 0.05))
		stash.box(x, Vector3(0.030, 0.030, 0.62), 2, 0.004)
	# shards: in a tin lid on the bench
	stash.use(Forge.TIN, Color(0.9, 0.88, 0.8))
	stash.mark = 0.0
	var top := Plan.BENCH.end.y
	stash.lathe(at(1.36, top, 0.10), [Vector2(0.0, 0.001), Vector2(0.075, 0.0), Vector2(0.077, 0.016), Vector2(0.075, 0.016), Vector2(0.073, 0.003), Vector2(0.0, 0.003)], 18)
	for i in 16:
		slot("shard", i)
		stash.use(Forge.TIN, Color(2.1, 2.05, 1.9) if i % 3 else Color(0.5, 0.75, 1.5))
		var r := 0.052 * sqrt(rng.randf())
		var a := rng.randf() * TAU
		stash.box(at(1.36 + cos(a) * r, top + 0.007 + 0.0035 * (i / 4), 0.10 + sin(a) * r, rng.randf() * TAU, rng.randf_range(-0.3, 0.3), rng.randf_range(-0.3, 0.3)), Vector3(rng.randf_range(0.016, 0.034), 0.0045, rng.randf_range(0.012, 0.024)), 0, 0.001)
	# berries: the coffee tin fills
	for i in 8:
		slot("puolukka", i)
		var h := 0.018 + i * 0.0145
		for k in 13:
			var a := k * 2.4
			var r := 0.0135 * sqrt(k) + 0.002
			stash.use(Forge.TIN, Color(0.85, 0.06, 0.05) * rng.randf_range(0.7, 1.2), 0.25)
			var c := at(0.72 + cos(a) * r, y2 + h + rng.randf_range(-0.003, 0.004), s.position.z + 0.11 + sin(a) * r)
			stash.lathe(c * at(0, -0.006, 0), [Vector2(0.0, 0.0), Vector2(0.005, 0.002), Vector2(0.0066, 0.006), Vector2(0.005, 0.0103), Vector2(0.0, 0.012)], 6)
	# moss: hung to dry from the shelf
	for i in 6:
		slot("sammal", i)
		stash.use(Forge.MOSS, Color(1.7, 1.7, 1.4), 0.3)
		var c := Vector3(0.78 + 0.13 * i, y1 - 0.075, s.position.z + 0.02)
		stash.sheet(8, 6, func(u: float, w: float) -> Vector3:
			var a := -u * TAU
			var r := 0.036 * sin(clampf(w, 0.03, 0.97) * PI) * (1.0 + 0.3 * sin(a * 3.0 + i))
			return c + Vector3(cos(a) * r, 0.055 - w * 0.12, sin(a) * r * 0.7), Vector2(0.2, 0.12))
	for i in 5:
		slot("ration", i)
		stash.use(Forge.TIN, Color(1.5, 1.52, 1.55))
		stash.box(at(1.28, y2 + 0.014 + i * 0.027, z + 0.005, 0.1 * (i % 3) - 0.1), Vector3(0.085, 0.025, 0.12), 2, 0.004)
	for i in 4:
		slot("mushroom", i)
		stash.use(Forge.LEATHER, Color(3.2, 1.9, 0.5), 0.2)
		stash.lathe(at(0.80 + 0.035 * i, y2, z - 0.07 + 0.02 * (i % 2)), [Vector2(0.004, 0.0), Vector2(0.007, 0.02), Vector2(0.019, 0.036), Vector2(0.015, 0.037), Vector2(0.0, 0.028)], 8)
	# bed-warmer: two packs and their wires, on the bunk
	slot("warmer", 0)
	var w0 := at(-1.10, Plan.BUNK.end.y + 0.040, 1.02, 0.5)
	for k in 2:
		stash.use(Forge.TIN, Color(0.42, 0.44, 0.47))
		stash.box(w0 * at(0.0, 0.0, -0.03 + 0.06 * k), Vector3(0.155, 0.045, 0.05), 0, 0.006)
	stash.use(Forge.RUST, Color(2.8, 1.35, 0.7))
	stash.tube(PackedVector3Array([w0 * Vector3(0.078, 0.01, -0.03), w0 * Vector3(0.12, 0.02, -0.01), w0 * Vector3(0.12, 0.01, 0.02), w0 * Vector3(0.078, 0.01, 0.03)]), 0.0024, 5)
	stash.use(Forge.WOOL, Color(1.5, 0.8, 0.6))
	stash.box(w0 * at(-0.01, 0, 0), Vector3(0.05, 0.051, 0.118), 0, 0.012)
	slot("wool", 0)
	stash.use(Forge.WOOL, Color(1.6, 1.5, 1.3))
	stash.box(at(1.02, y2 + 0.020, z + 0.03, 0.2), Vector3(0.11, 0.035, 0.17), 2, 0.014)
	# the map, folded, on the board by the notebook
	slot("map", 0)
	stash.use(Forge.PAPER, Color(0.95, 1.0, 0.9))
	stash.box(at(-1.42, -0.749, -0.84, 0.1), Vector3(0.12, 0.010, 0.10), 2, 0.001)
	# listening antenna: wire up through the roof, and an earpiece
	slot("ear", 0)
	stash.use(Forge.TIN, Color(0.55, 0.55, 0.57))
	stash.trunk(Vector3(1.38, -0.30, -1.30), Vector3(1.38, Plan.CEIL_FRONT + 0.04, -1.30), 0.007, 0.006, 8, 1, 0.0)
	stash.box(at(1.38, -0.36, -1.30), Vector3(0.075, 0.13, 0.045), 1, 0.006)
	stash.use(Forge.LEATHER, Color(0.3, 0.3, 0.32))
	stash.tube(PackedVector3Array([Vector3(1.36, -0.42, -1.30), Vector3(1.34, -0.55, -1.29), Vector3(1.35, -0.62, -1.24), Vector3(1.38, -0.56, -1.20), Vector3(1.40, -0.44, -1.19)]), 0.003, 5)
	stash.mark = 0.0


# ================================================================== slit, hatch, outside

func slit() -> void:
	const Y0 := Plan.SLIT_LOW
	const Y1 := Plan.SLIT_HIGH
	const X := Plan.SLIT_HX
	# the shutter: a board between two rails, with a peg to push
	var h := Y1 - Y0 + 0.05
	for k in 2:
		shut.use(Forge.BOARDS, grey(0.72, 0.85, 0.04), 0.35)
		shut.box(at(0, (k - 0.5) * h * 0.5, 0), Vector3(X * 2 + 0.05, h * 0.5 - 0.002, 0.022), 0)
	for x: float in [-0.38, 0.0]:
		shut.use(Forge.BOARDS, grey(0.6, 0.7, 0.05), 0.2)
		shut.box(at(x, 0, 0.018), Vector3(0.045, h - 0.03, 0.014), 1)
	shut.use(Forge.LEATHER, Color(1.6, 1.4, 1.15))
	shut.trunk(Vector3(X - 0.12, 0, 0.012), Vector3(X - 0.12, 0, 0.082), 0.013, 0.018, 9, 3, 0.001)
	room.use(Forge.BOARDS, Color(0.72, 0.68, 0.62), 0.3)
	for y: float in [Y0 - 0.034, Y1 + 0.012]:
		room.box(at(0.42, y, -Plan.HZ + 0.052), Vector3(1.92, 0.022, 0.060), 0)
	# the embrasure, boards on four sides, frost on all of it. Inside and outside meet here: the outer half is lit by the moon.
	for m: Array in [[room, -0.08, 0.20], [out, -0.255, 0.15]]:
		var f: Forge = m[0]
		f.use(Forge.BOARDS, Color(0.62, 0.60, 0.57), 0.85)
		f.box(at(0, Y0 - 0.012, -Plan.HZ + m[1]), Vector3(X * 2 + 0.05, 0.024, m[2]), 0)
		f.box(at(0, Y1 + 0.012, -Plan.HZ + m[1]), Vector3(X * 2 + 0.05, 0.024, m[2]), 0)
		for s: float in [-1.0, 1.0]:
			f.box(at(s * (X + 0.012), (Y0 + Y1) * 0.5, -Plan.HZ + m[1]), Vector3(0.024, Y1 - Y0 + 0.04, m[2]), 2)
	out.use(Forge.PINE, Color.WHITE, 0.95)
	out.trunk(Vector3(-0.95, Y1 + 0.075, -Plan.HZ - 0.27), Vector3(0.95, Y1 + 0.07, -Plan.HZ - 0.27), 0.055, 0.05, 9, 8, 0.008)
	for s: float in [-1.0, 1.0]:
		out.trunk(Vector3(s * (X + 0.075), -0.25, -Plan.HZ - 0.26), Vector3(s * (X + 0.075), Y1 + 0.05, -Plan.HZ - 0.26), 0.05, 0.045, 9, 3, 0.006)


func hatch() -> void:
	# in the frame of the lid: hinge along z at x = 0, boards along z
	var w := Plan.LID_HX * 2
	var n := 8
	for i in n:
		lid.use(Forge.BOARDS, grey(0.55, 0.85, 0.05), 0.45)
		lid.box(at((i + 0.5) * w / n, 0.0, Plan.LID_LEN * 0.5 + rng.randf_range(-0.012, 0.012)), Vector3(w / n - 0.004, 0.030, Plan.LID_LEN), 2)
	for z: float in [0.28, Plan.LID_LEN * 0.5, Plan.LID_LEN - 0.29]:
		lid.use(Forge.BOARDS, grey(0.6, 0.7, 0.05), 0.25)
		lid.box(at(w * 0.5, -0.032, z), Vector3(w - 0.10, 0.034, 0.10), 0)
	# hinges of belting, rope loop outside
	for z: float in [0.28, Plan.LID_LEN - 0.29]:
		lid.use(Forge.LEATHER, Color(0.55, 0.5, 0.48))
		lid.box(at(0.06, 0.019, z), Vector3(0.24, 0.007, 0.075), 0, 0.002)
	lid.use(Forge.HIDE, Color(0.85, 0.75, 0.6), 0.3)
	var loop := PackedVector3Array()
	for i in 9:
		var a := PI * i / 8.0
		loop.append(Vector3(w - 0.10 + 0.012 * sin(a * 2.0), 0.050 + sin(a) * 0.092, Plan.LID_GRIP - cos(a) * 0.085))
	lid.tube(loop, 0.0105, 7)
	# boughs tied over it
	var l := Forge.new()
	for i in 34:
		l.use(0, grey(0.75, 1.0), rng.randf_range(0.45, 1.0))
		l.leaf(at(rng.randf_range(0.05, w - 0.1), rng.randf_range(0.075, 0.13), rng.randf_range(0.1, Plan.LID_LEN - 0.15), rng.randf_range(-0.9, 0.9) + (PI if i % 2 else 0.0), -PI / 2 + rng.randf_range(0.02, 0.22)), rng.randf_range(0.26, 0.36), rng.randf_range(0.5, 0.8), SPRUCE[i % 3], 0.10)
	_save("lid_leaf", l.commit(_sway(l, func(_p: Vector3) -> float: return 0.25)), l.triangles())
	# what lies on the lid: a thin pillow of snow, its edges ragged
	var snow := Forge.new()
	snow.sheet(18, 28, func(u: float, v: float) -> Vector3:
		var rim := minf(minf(u, 1.0 - u) * 1.2, minf(v, 1.0 - v) * 2.0) + 0.025 * sin(u * 23.0) * sin(v * 31.0)
		return Vector3(lerpf(-0.03, w + 0.03, u), -0.03 + 0.10 * smoothstep(0.0, 0.10, rim) + 0.022 * sin(u * 7.0 + v * 5.0) * smoothstep(0.05, 0.3, rim), lerpf(-0.04, Plan.LID_LEN + 0.04, v)), Vector2(1, 1))
	_snow("lid_snow", snow, 0.35)


func _sway(f: Forge, k: Callable) -> Array:
	var o := []
	for p in f.pos: o.append(Vector4(0, 0, 0, k.call(p)))
	return o


func mound_things() -> void:
	# dead juniper: many thin stems from one root on either side of the slit, a few over it
	for r: Array in [[Vector3(0.66, 0.0, -2.16), 34, 1.0], [Vector3(-0.74, 0.0, -2.12), 20, 0.8], [Vector3(0.05, 0.66, -1.90), 15, 0.62]]:
		for i in int(r[1]):
			out_leaf.use(0, Color(rng.randf_range(1.3, 1.9), rng.randf_range(0.95, 1.2), rng.randf_range(0.6, 0.8)), rng.randf_range(0.1, 0.6))
			var root: Vector3 = r[0]
			if root.y == 0.0: root.y = Plan.hump(root.x, root.z) - 0.05
			var x := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, rng.randf_range(0.15, 1.15)) * Basis(Vector3.UP, rng.randf() * TAU), root + Vector3(rng.randf_range(-0.06, 0.06), 0, rng.randf_range(-0.05, 0.05)))
			var h := rng.randf_range(0.45, 0.85) * float(r[2])
			# keep the view open: nothing stands before the middle of the opening
			var tip := x * Vector3(0, h, 0)
			if absf(tip.x) < 0.42 and tip.y < Plan.SLIT_HIGH + 0.11 and tip.z < -1.9: continue
			out_leaf.leaf(x, h * 0.42, h, TWIG if i % 3 else SPRUCE[i % 3], 0.06)
	# hanging over the upper edge of the slit
	for i in 11:
		out_leaf.use(0, Color(1.5, 1.05, 0.7), 0.45)
		out_leaf.leaf(at(-0.55 + i * 0.11, Plan.SLIT_HIGH + 0.17, -1.98, rng.randf_range(-0.3, 0.3), PI - rng.randf_range(0.25, 0.7)), 0.16, rng.randf_range(0.12, 0.20), TWIG, 0.03)
	# more boughs round the hatch and a few stuck in the mound
	for i in 40:
		var p := Vector3(rng.randf_range(0.70, 1.05) * (1.0 if i % 2 else -1.0), 0, rng.randf_range(1.7, 4.3))
		p.y = Plan.hump(p.x, p.z) + 0.03
		out_leaf.use(0, grey(0.75, 1.05), rng.randf_range(0.4, 1.0))
		out_leaf.leaf(at(p.x, p.y, p.z, rng.randf() * TAU, -PI / 2 + rng.randf_range(0.05, 0.3)), 0.30, rng.randf_range(0.5, 0.75), SPRUCE[i % 3], 0.10)
	for i in 12:
		var p := Vector3(rng.randf_range(-1.9, 1.9), 0, rng.randf_range(-1.6, 1.6))
		p.y = Plan.hump(p.x, p.z) - 0.05
		out_leaf.use(0, Color(1.3, 1.0, 0.7), 0.5)
		out_leaf.leaf(at(p.x, p.y, p.z, rng.randf() * TAU, rng.randf_range(-0.3, 0.3)), 0.14, rng.randf_range(0.16, 0.34), TWIG, 0.03)
	# frame under the lid's edge
	for s: float in [-1.0, 1.0]:
		out.use(Forge.PINE, Color(0.9, 0.9, 0.88), 0.9)
		out.trunk(Vector3(s * (Plan.PASS_HX + 0.075), Plan.lid_y(1.86) - 0.065, 1.86), Vector3(s * (Plan.PASS_HX + 0.075), Plan.lid_y(Plan.LID_B.y + 0.07) - 0.06, Plan.LID_B.y + 0.07), 0.055, 0.05, 9, 6, 0.004)
	out.use(Forge.PINE, Color(0.9, 0.9, 0.88), 0.95)
	out.trunk(Vector3(-0.75, Plan.lid_y(Plan.LID_B.y + 0.05) - 0.075, Plan.LID_B.y + 0.05), Vector3(0.75, Plan.lid_y(Plan.LID_B.y + 0.05) - 0.075, Plan.LID_B.y + 0.05), 0.05, 0.05, 9, 4, 0.004)
	out.trunk(Vector3(-0.75, Plan.lid_y(1.86) - 0.055, 1.88), Vector3(0.75, Plan.lid_y(1.86) - 0.055, 1.88), 0.05, 0.05, 9, 4, 0.004)


## The snow on top. COLOR for Atmosphere's snow material: r depth / 1.4, g litter, b lost sky, a crust.
func _mound() -> void:
	var f := Forge.new()
	var step := 0.14
	var e := Plan.EDGE.grow(0.45)
	var xs := Plan.cuts(e.position.x, e.end.x, step, [-Plan.PASS_HX, Plan.PASS_HX])
	var zs := Plan.cuts(e.position.y, e.end.y, step, [Plan.SLIT_OUT, -1.72, Plan.OPEN_Z, Plan.LID_B.y])
	for z in zs:
		for x in xs:
			var d := 0.03
			f.v(Vector3(x, Plan.hump(x, z), z), Vector3(Plan.hump(x - d, z) - Plan.hump(x + d, z), 2.0 * d, Plan.hump(x, z - d) - Plan.hump(x, z + d)).normalized(), Vector2(x, z))
	for j in zs.size() - 1:
		for i in xs.size() - 1:
			var mid := Vector2(xs[i] + xs[i + 1], zs[j] + zs[j + 1]) * 0.5
			if Plan.in_opening(mid.x, mid.y) or Plan.in_slit(mid.x, mid.y): continue
			var q := j * xs.size() + i
			f.quad(q, q + 1, q + xs.size() + 1, q + xs.size())
	f.sheet(16, 10, Plan.brow, Vector2(1, 1), null, true)
	_snow("mound", f, 0.42)


func _snow(name: String, f: Forge, depth: float) -> void:
	for i in f.pos.size():
		f.col[i] = Color(depth / 1.4, 0.0, 0.0, 0.12)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = f.pos
	a[Mesh.ARRAY_NORMAL] = f.nor
	a[Mesh.ARRAY_TEX_UV] = f.uv
	a[Mesh.ARRAY_COLOR] = f.col
	a[Mesh.ARRAY_INDEX] = f.idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	_save(name, m, f.triangles())


## Props of the errands: the feeder at the mast and the box at the cabin, whole and dealt with.
func _things() -> void:
	for done in 2:
		var f := Forge.new()
		f.use(Forge.PINE, Color(0.9, 0.9, 0.9), 0.5)
		f.trunk(Vector3(0, -0.4, 0), Vector3(0, 1.0, 0), 0.06, 0.055, 10, 4, 0.004)
		f.use(Forge.TIN, Color(0.4, 0.42, 0.44), 0.4)
		f.box(at(0, 0.84, 0.075), Vector3(0.20, 0.26, 0.06), 1, 0.006)
		if done == 0:
			for k in 6:
				var c := PackedVector3Array()
				for i in 25:
					var a := TAU * i / 24.0
					c.append(Vector3(sin(a) * (0.17 + 0.006 * k), 0.52 + cos(a) * (0.17 + 0.005 * k), 0.085 + 0.016 * (k % 3) + 0.012 * sin(a * 2.0 + k)))
				f.use(Forge.LEATHER, Color(0.22, 0.22, 0.24), 0.5)
				f.tube(c, 0.0085, 6)
			f.use(Forge.RUST, Color(3.0, 1.4, 0.7), 0.1)
			f.tube(PackedVector3Array([Vector3(0.02, 0.74, 0.10), Vector3(0.0, 0.72, 0.16), Vector3(0.01, 0.75, 0.21), Vector3(0.03, 0.80, 0.23)]), 0.006, 6)
		else:
			f.use(Forge.LEATHER, Color(0.22, 0.22, 0.24), 0.4)
			f.tube(PackedVector3Array([Vector3(0.02, 0.74, 0.10), Vector3(0.05, 0.60, 0.14), Vector3(0.04, 0.42, 0.13)]), 0.0085, 6)
		_save("thing_strip" + ("_broken" if done else ""), f.commit(), f.triangles())
		var b := Forge.new()
		b.use(Forge.BOARDS, Color(0.7, 0.68, 0.64), 0.45)
		var s := Vector3(0.80, 0.40, 0.45)
		for k in 3:
			for side: float in [-1.0, 1.0]:
				b.box(at(side * (s.x * 0.5 - 0.01), 0.07 + 0.13 * k, 0), Vector3(0.02, 0.126, s.z), 2)
				b.box(at(0, 0.07 + 0.13 * k, side * (s.z * 0.5 - 0.01)), Vector3(s.x - 0.04, 0.126, 0.02), 0)
		b.box(at(0, 0.02, 0), Vector3(s.x - 0.04, 0.02, s.z - 0.04), 0)
		var top := at(0, 0.41, -s.z * 0.5, 0, -1.95 if done else 0.0) * at(0, 0, s.z * 0.5)
		for k in 3:
			b.use(Forge.BOARDS, grey(0.65, 0.8, 0.03), 0.2 if done else 0.8)
			b.box(top * at(0, 0, (k - 1) * s.z / 3.0), Vector3(s.x + 0.03, 0.022, s.z / 3.0 - 0.003), 0)
		b.use(Forge.RUST)
		b.box(top * at(0, -0.02, s.z * 0.5), Vector3(0.05, 0.09, 0.006), 1, 0.001)
		_save("thing_map" + ("_broken" if done else ""), b.commit(), b.triangles())


# ================================================================== light

func _light() -> void:
	# what stops light: everything of the room, and a shell behind it so that nothing leaks between the trunks
	faces = PackedVector3Array()
	for f: Forge in [room, stash]:
		for i in f.idx.size():
			var tag := f.tag[f.idx[i - i % 3]].y
			if tag > -0.5 and tag < 0.5: faces.append(f.pos[f.idx[i]])
	while tone_of.size() < faces.size() / 3: tone_of.append(0.3)
	var shell := Forge.new()
	const X := Plan.HX + 0.06
	const Z := Plan.HZ + 0.06
	for s: float in [-1.0, 1.0]:
		shell.box(at(s * (X + 0.05), -0.72, 0), Vector3(0.1, 2.9, Z * 2.2))
		shell.box(at(s * ((Plan.PASS_HX + X) * 0.5 + 0.03), -0.82, Z + 0.05), Vector3(X - Plan.PASS_HX, 2.7, 0.1))
		shell.box(at(s * ((Plan.SLIT_HX + X) * 0.5 + 0.02), 0.13, -Z - 0.08), Vector3(X - Plan.SLIT_HX, 0.9, 0.1))
		shell.box(at(s * (Plan.PASS_HX + 0.11), -0.80, (Plan.HZ + Plan.RAMP_END) * 0.5 + 0.1), Vector3(0.1, 2.6, Plan.RAMP_END - Plan.HZ + 0.2))
	shell.box(at(0, -1.1 + Plan.SLIT_LOW * 0.5 - 0.03, -Z - 0.08), Vector3(X * 2, 2.2 + Plan.SLIT_LOW, 0.1))
	shell.box(at(0, Plan.SLIT_HIGH + 0.18, -Z - 0.08), Vector3(X * 2, 0.3, 0.1))
	shell.box(at(0, (Plan.CEIL_BACK + Plan.CEIL_FRONT) * 0.5 + 0.15, 0.0, 0, atan2(Plan.CEIL_FRONT - Plan.CEIL_BACK, Z * 2)), Vector3(X * 2, 0.06, Z * 2 + 0.3))
	shell.box(at(0, F - 0.1, 0), Vector3(X * 2, 0.1, Z * 2))
	for i in shell.idx: faces.append(shell.pos[i])
	while tone_of.size() < faces.size() / 3: tone_of.append(0.1)
	solid = TriangleMesh.new()
	solid.create_from_faces(faces)
	_portal = {
		slit = _grid(Vector3(-Plan.SLIT_HX, Plan.SLIT_LOW, -Plan.HZ - 0.19), Vector3(Plan.SLIT_HX * 2, 0, 0), Vector3(0, Plan.SLIT_HIGH - Plan.SLIT_LOW, 0), 6, 2),
		hatch = _grid(Vector3(-Plan.PASS_HX, Plan.lid_y(1.98) + 0.02, 1.98), Vector3(Plan.PASS_HX * 2, 0, 0), Vector3(0, Plan.lid_y(Plan.LID_B.y - 0.05) - Plan.lid_y(1.98), Plan.LID_B.y - 0.05 - 1.98), 3, 5),
	}
	light_of.resize(faces.size() / 3)
	WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_light_face, light_of.size()))
	for e: Array in [[room, false], [stash, false], [leaf, true], [shut, false]]:
		_job = e[0]
		_job_leaf = e[1]
		_res = []
		_res.resize(_job.pos.size())
		WorkerThreadPool.wait_for_group_task_completion(WorkerThreadPool.add_group_task(_light_vertex, _res.size()))
		lit[_job] = _res
	for e: Forge in [lid, out]:
		var o := []
		for p in e.pos:
			var under: bool = e == lid and p.y < -0.012
			o.append(Vector4(lerpf(0.13, 0.04, clampf(p.z / Plan.LID_LEN, 0.0, 1.0)) if under else 0.0, 0, 0, 0.10 if under else 0.85))
		lit[e] = o
	lit[out_leaf] = _sway(out_leaf, func(p: Vector3) -> float: return clampf((p.y - 0.1) * 2.0, 0.0, 1.0))


func _grid(o: Vector3, a: Vector3, b: Vector3, na: int, nb: int) -> Array:
	var pts := []
	for i in na:
		for j in nb: pts.append(o + a * ((i + 0.5) / na) + b * ((j + 0.5) / nb))
	var n := a.cross(b)
	return [pts, n.normalized(), n.length() / pts.size()]


func _clear(p: Vector3, q: Vector3) -> bool:
	return solid.intersect_segment(p, q).is_empty()


func _direct(p: Vector3, n: Vector3, two_sided := false) -> Vector3:
	var r := Vector3.ZERO
	var l := Plan.LED - p
	var d := l.length()
	var c := n.dot(l / d)
	if two_sided: c = absf(c) * 0.6 + 0.3
	if c > 0.0:
		var hits := 0
		for o: Vector3 in [Vector3(0.014, -0.014, 0), Vector3(-0.012, -0.014, 0.012), Vector3(0, -0.014, -0.014)]:
			if _clear(p, Plan.LED + o): hits += 1
		var down := lerpf(0.35, 1.0, smoothstep(-0.5, 0.4, l.y / d))             # the diode looks down
		r.x = c * hits / 3.0 * down / (d * d + 0.02) * 0.72
	var k := 1
	for id: String in ["slit", "hatch"]:
		var s: Array = _portal[id]
		var sum := 0.0
		for q: Vector3 in s[0]:
			var t := q - p
			var e := t.length()
			if e < 0.05: continue
			t /= e
			var cs := n.dot(t)
			if two_sided: cs = absf(cs) * 0.6 + 0.3
			if cs <= 0.0: continue
			var f: float = cs * absf(s[1].dot(t)) * s[2] / (e * e + s[2]) / PI
			if f > 0.00005 and _clear(p, p + t * (e - 0.01)): sum += f
		r[k] = sum
		k += 1
	return r


func _light_face(i: int) -> void:
	var a := faces[i * 3]
	var b := faces[i * 3 + 1]
	var c := faces[i * 3 + 2]
	var n := (c - a).cross(b - a).normalized()
	light_of[i] = _direct((a + b + c) / 3.0 + n * 0.006, n) * tone_of[i]


func _light_vertex(i: int) -> void:
	var p := _job.pos[i]
	var n := _job.nor[i]
	if _job == shut: p += Vector3(0, (Plan.SLIT_LOW + Plan.SLIT_HIGH) * 0.5, -Plan.HZ + 0.035)
	if n.length() < 0.5: n = Vector3.UP
	var o := p + n * (0.03 if _job_leaf else 0.012)
	var sum := _direct(o, n, _job_leaf)
	# hemisphere, evenly spread, turned by a hash of the vertex
	var t := n.cross(Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).normalized()
	var u := n.cross(t)
	var turn := fposmod(sin(i * 12.9898) * 43758.5, 1.0)
	const N := 40
	var open := 0.0
	var bounce := Vector3.ZERO
	for k in N:
		var z := sqrt((k + 0.5) / N)
		var a := TAU * (fposmod(k * 0.61803, 1.0) + turn)
		var d := (t * cos(a) + u * sin(a)) * sqrt(1.0 - z * z) + n * z
		var hit := solid.intersect_ray(o, d)
		if hit.is_empty():
			open += 1.0
			continue
		open += clampf(o.distance_to(hit.position) / 0.55, 0.0, 1.0)
		bounce += light_of[hit.face_index]
	# the second and later bounces: the same again, dimmer
	sum += bounce / N * 1.45
	_res[i] = Vector4(sum.x, sum.y, sum.z, open / N)
