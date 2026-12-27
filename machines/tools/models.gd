extends RefCounted
## The machines themselves. Drawn in the standing pose of bones.gd, in metres, facing -Z. Nothing on them is there to be
## looked at: every part carries load, moves something, cools something or senses something.

const B := preload("res://machines/bones.gd")
const Forge := preload("res://machines/tools/forge.gd")
const LAMP_SPOT := 1.0

var f: Forge
var lod := 0


# ---------------------------------------------------------------- finishes

func _carbon(frost := 0.5) -> void: f.paint(Color(0.085, 0.088, 0.095), 0.0, 0.42, 1.0, frost)
func _resin(frost := 0.4) -> void: f.paint(Color(0.095, 0.097, 0.102), 0.0, 0.62, 0.0, frost)
func _steel(frost := 0.3) -> void: f.paint(Color(0.50, 0.51, 0.52), 0.92, 0.36, 0.0, frost)
func _dark(frost := 0.35) -> void: f.paint(Color(0.20, 0.205, 0.215), 0.88, 0.46, 0.0, frost)
func _chrome() -> void: f.paint(Color(0.72, 0.73, 0.75), 1.0, 0.16, 0.0, 0.05)
func _rubber(frost := 0.35) -> void: f.paint(Color(0.055, 0.055, 0.058), 0.0, 0.82, 0.0, frost)
func _glass() -> void: f.paint(Color(0.03, 0.03, 0.035), 0.0, 0.08, 0.0, 0.12)


# ---------------------------------------------------------------- shapes

static func at(p: Vector3, b := Basis.IDENTITY) -> Transform3D:
	return Transform3D(b, p)


## A turned part whose axis lies along x, centred on p. rows: (distance from the left end, radius)
func _hub(p: Vector3, width: float, rows: Array, n := 20) -> void:
	# lathe runs along -Y; this frame's -Y is +x
	f.lathe(at(p - Vector3(width * 0.5, 0, 0), Basis(Vector3(0, 1, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1))), rows, n)


func _bearing(p: Vector3, width: float, r: float, n := 20) -> void:
	_hub(p, width, [Vector2(0, r * 0.70), Vector2(width * 0.10, r * 0.74), Vector2(width * 0.12, r), Vector2(width * 0.42, r), Vector2(width * 0.43, r * 0.90),
		Vector2(width * 0.57, r * 0.90), Vector2(width * 0.58, r), Vector2(width * 0.88, r), Vector2(width * 0.90, r * 0.74), Vector2(width, r * 0.70)] if lod == 0 else
		[Vector2(0, r * 0.7), Vector2(width * 0.12, r), Vector2(width * 0.88, r), Vector2(width, r * 0.7)], n)


## Vertical shell of superellipse rings with a rolled edge. rows: [y, centre x, centre z, half width, half depth]
func _shell(o: Vector3, rows: Array, n := 24, square := 3.0, taper := 1.0, lip := 0.006) -> void:
	var rings: Array = []
	var add := func(r: Array, dy: float, inset: float) -> void:
		rings.append(Forge.oval(o + Vector3(r[1], r[0] + dy, r[2]), Vector3(r[3] - inset, 0, 0), Vector3(0, 0, r[4] - inset), f.sides(n, 6), square, taper))
	var last: Array = rows[rows.size() - 1]
	var dir := signf(rows[0][0] - last[0])
	if lod < 2:
		add.call(rows[0], 0.0, lip * 1.1)
	for i in rows.size():
		if lod == 2 and i > 0 and i < rows.size() - 1 and i != rows.size() / 2:
			continue
		var r: Array = rows[i]
		add.call(r, (-dir * lip if i == 0 else (dir * lip if i == rows.size() - 1 else 0.0)) if lod < 2 else 0.0, 0.0)
	if lod < 2:
		add.call(last, 0.0, lip * 1.1)
	f.edge = 1.0
	f.loft(rings, false, true)
	f.edge = 0.0


func _bolt(p: Vector3, dir: Vector3, r := 0.0052) -> void:
	if lod > 0:
		return
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.8 else Vector3.RIGHT).normalized()
	f.lathe(Transform3D(Basis(x, -dir, x.cross(-dir)), p), [Vector2(0, r), Vector2(r * 0.7, r)], 6)


func _bolts(c: Vector3, dir: Vector3, radius: float, n: int, r := 0.0045) -> void:
	var x := dir.cross(Vector3.UP if absf(dir.y) < 0.8 else Vector3.RIGHT).normalized()
	var y := dir.cross(x)
	for i in n:
		var a := TAU * i / n
		_bolt(c + (x * cos(a) + y * sin(a)) * radius, dir, r)


func _rod(a: Vector3, b: Vector3, r: float, n := 10, r2 := -1.0) -> void:
	var y := (a - b).normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.8 else Vector3.RIGHT).normalized()
	var l := a.distance_to(b)
	f.lathe(Transform3D(Basis(x, y, x.cross(y)), a), [Vector2(0, r), Vector2(l, r if r2 < 0.0 else r2)], n)


## Hydraulic cylinder on bone c from a, its rod on bone c + 1 up from e. Both hang straight down in the standing pose.
func _ram(c: int, a: Vector3, e: Vector3, r: float) -> void:
	if lod == 2:
		return
	var l := a.distance_to(e)
	var body := l * 0.60
	f.bone = c
	_dark()
	f.lathe(at(a), [Vector2(-0.012, r * 0.6), Vector2(-0.012, r * 0.8), Vector2(0.012, r * 0.8), Vector2(0.014, r), Vector2(0.030, r), Vector2(0.032, r * 0.88),
		Vector2(body - 0.022, r * 0.88), Vector2(body - 0.020, r * 1.06), Vector2(body, r * 1.06), Vector2(body + 0.003, r * 0.7)], 12)
	_steel()
	_hub(a, r * 2.6, [Vector2(0, r * 0.5), Vector2(r * 2.6, r * 0.5)], 8)
	if lod == 0:
		_rubber()
		f.tube([a + Vector3(0, -0.028, r), a + Vector3(0, -0.03, r + 0.012), a + Vector3(0, -0.06, r + 0.013), a + Vector3(0, -body + 0.03, r + 0.004)], 0.0035, 6)
	f.bone = c + 1
	_chrome()
	f.lathe(at(e + Vector3(0, body - 0.02 + (l - body) * 0.4, 0)), [Vector2(0, r * 0.52), Vector2(body - 0.02 + (l - body) * 0.4, r * 0.52)], 10)
	_steel()
	_hub(e, r * 2.2, [Vector2(0, r * 0.85), Vector2(r * 2.2, r * 0.85)], 10)


# ================================================================================================== the Hunter-Killer

func hunter(level: int) -> ArrayMesh:
	lod = level
	f = Forge.new()
	f.q = [0.60, 0.42, 0.24][lod]
	var v := f.mark()
	_leg()
	_arm()
	var map := {}
	for p: Array in [[B.THIGH_R, B.THIGH_L], [B.SHIN_R, B.SHIN_L], [B.FOOT_R, B.FOOT_L], [B.TOE_R, B.TOE_L], [B.UARM_R, B.UARM_L], [B.FARM_R, B.FARM_L],
			[B.HAND_R, B.HAND_L], [B.KNEE_CYL_R, B.KNEE_CYL_L], [B.KNEE_ROD_R, B.KNEE_ROD_L], [B.HIP_CYL_R, B.HIP_CYL_L], [B.HIP_ROD_R, B.HIP_ROD_L],
			[B.ELB_CYL_R, B.ELB_CYL_L], [B.ELB_ROD_R, B.ELB_ROD_L]]:
		map[p[0]] = p[1]
	f.mirror(v.x, v.y, map)
	if OS.has_environment("TRIS"): print("  limbs ", f.tris())
	_knee_guard()
	_umbilical()
	_probe()
	_pelvis()
	_chest()
	_head()
	return f.commit()


func _leg() -> void:
	var x := B.HIP_X
	# ---- foot: a wide plate on an ankle that carries everything
	f.bone = B.FOOT_R
	_steel()
	_bearing(Vector3(x, B.ANKLE_Y, 0), 0.088, 0.027, 14)
	_dark(0.6)
	var rings: Array = []
	for r: Array in [[0.100, 0.040, 0.026, 0.008], [0.086, 0.046, 0.032, 0.016], [0.030, 0.052, 0.040, 0.026], [-0.050, 0.056, 0.034, 0.018], [-0.108, 0.058, 0.028, 0.011]]:
		if lod == 2 and r[0] in [0.086, -0.050]: continue
		rings.append(Forge.oval(Vector3(x, r[2] , r[0]), Vector3(r[1], 0, 0), Vector3(0, r[3], 0), f.sides(16, 6), 4.0))
	f.loft(rings, false, true)
	_rubber(0.7)
	f.box(at(Vector3(x, 0.010, -0.005)), Vector3(0.118, 0.020, 0.205), 0.005)
	if lod == 0:
		_steel()
		for sx: float in [-0.042, 0.042]:
			for z: float in [-0.085, -0.03, 0.03, 0.08]:
				f.lathe(at(Vector3(x + sx, 0.002, z)), [Vector2(0, 0.006), Vector2(0.011, 0.001)], 5)
	# the yoke's web, front and back
	_dark(0.5)
	f.box(at(Vector3(x, 0.058, -0.052), Basis(Vector3.RIGHT, 0.42)), Vector3(0.022, 0.018, 0.085), 0.004)
	# toes
	f.bone = B.TOE_R
	var t := B.REST[B.TOE_R]
	_dark(0.7)
	rings = []
	for r: Array in [[0.012, 0.056, 0.011], [-0.050, 0.060, 0.010], [-0.082, 0.056, 0.007], [-0.096, 0.050, 0.004]]:
		rings.append(Forge.oval(Vector3(x, t.y + 0.003 - (0.011 - r[2]) * 0.3, t.z + r[0]), Vector3(r[1], 0, 0), Vector3(0, r[2], 0), f.sides(16, 6), 4.0))
	f.loft(rings, false, true)
	if lod < 2:
		_steel(0.3)
		_hub(Vector3(x, t.y + 0.006, t.z + 0.008), 0.100, [Vector2(0, 0.0080), Vector2(0.100, 0.0080)], 8)
		for sx: float in [-0.038, 0.038]:
			f.box(at(Vector3(x + sx, t.y - 0.002, t.z - 0.092), Basis(Vector3.RIGHT, -0.5)), Vector3(0.016, 0.010, 0.034), 0.003)
	_rubber(0.7)
	f.box(at(Vector3(x, 0.010, t.z - 0.038)), Vector3(0.110, 0.018, 0.092), 0.005)

	# ---- shin
	f.bone = B.SHIN_R
	_steel()
	_rod(Vector3(x, B.KNEE_Y - 0.02, 0.0), Vector3(x, B.ANKLE_Y + 0.01, 0.0), 0.021, 12)
	_dark()
	_bearing(Vector3(x, B.KNEE_Y, 0), 0.116, 0.045, 22)
	# yoke round the ankle
	for sx: float in [-0.037, 0.037]:
		f.box(at(Vector3(x + sx, B.ANKLE_Y + 0.028, 0)), Vector3(0.012, 0.085, 0.036), 0.004)
	_carbon(0.35)
	_shell(Vector3(x, 0, 0), [[0.520, 0, -0.030, 0.050, 0.036], [0.470, 0, -0.026, 0.054, 0.045], [0.380, 0, -0.018, 0.052, 0.046], [0.280, 0, -0.012, 0.044, 0.038], [0.185, 0, -0.008, 0.036, 0.030]], 24, 2.7)
	# calf fairing, only the outside: hoses need the rest
	_resin()
	f.box(at(Vector3(x, 0.300, 0.040), Basis(Vector3.RIGHT, -0.08)), Vector3(0.044, 0.18, 0.026), 0.007)
	if lod < 2:
		_dark()
		_rod(Vector3(x, 0.385, 0.052), Vector3(x, 0.235, 0.050), 0.0125, 12)
		_chrome()
		_rod(Vector3(x, 0.24, 0.050), Vector3(x, 0.125, 0.044), 0.0065, 8)
	for y: float in [0.45, 0.26]:
		for sx: float in [-1.0, 1.0]:
			_bolt(Vector3(x + sx * (0.049 if y > 0.4 else 0.040), y, -0.018), Vector3(sx, 0, 0))

	# ---- thigh
	f.bone = B.THIGH_R
	_steel()
	_rod(Vector3(x, B.HIP_Y - 0.03, 0), Vector3(x, B.KNEE_Y + 0.02, 0), 0.026, 12)
	_dark()
	_bearing(Vector3(x + 0.004, B.HIP_Y, 0), 0.118, 0.056, 24)
	_bolts(Vector3(x + 0.063, B.HIP_Y, 0), Vector3.RIGHT, 0.036, 8)
	for sx: float in [-0.050, 0.050]:
		f.box(at(Vector3(x + sx, B.KNEE_Y + 0.045, 0)), Vector3(0.014, 0.12, 0.050), 0.005)
	_carbon(0.35)
	_shell(Vector3(x, 0, 0), [[0.985, 0.006, -0.012, 0.060, 0.064], [0.930, 0.006, -0.012, 0.068, 0.074], [0.840, 0.004, -0.010, 0.066, 0.070], [0.740, 0.0, -0.010, 0.058, 0.058], [0.660, 0, -0.012, 0.050, 0.046]], 26, 2.8)
	for y: float in [0.94, 0.70]:
		for z: float in [-0.045, 0.03]:
			_bolt(Vector3(x + (0.072 if y > 0.8 else 0.053), y, z), Vector3.RIGHT)
	_dark()
	f.box(at(Vector3(x, B.HIP_RAM_END.y, 0.068)), Vector3(0.030, 0.035, 0.024), 0.004)
	f.box(at(Vector3(x + B.KNEE_RAM_TOP.x, B.KNEE_RAM_TOP.y, -0.070)), Vector3(0.036, 0.040, 0.022), 0.004)
	f.bone = B.SHIN_R
	f.box(at(Vector3(x + B.KNEE_RAM_END.x, B.KNEE_RAM_END.y + 0.008, -0.052)), Vector3(0.026, 0.045, 0.032), 0.004)
	_ram(B.KNEE_CYL_R, B.REST[B.KNEE_CYL_R], B.REST[B.KNEE_ROD_R], 0.0165)
	_ram(B.HIP_CYL_R, B.REST[B.HIP_CYL_R], B.REST[B.HIP_ROD_R], 0.0185)


func _arm() -> void:
	var s := B.REST[B.UARM_R]
	f.bone = B.CHEST
	_dark()
	_hub(s + Vector3(-0.052, 0, 0), 0.05, [Vector2(0, 0.055), Vector2(0.03, 0.055), Vector2(0.05, 0.046)], 20)
	f.bone = B.UARM_R
	_dark()
	_bearing(s, 0.088, 0.047, 20)
	_bolts(s + Vector3(0.0445, 0, 0), Vector3.RIGHT, 0.030, 6)
	_steel()
	_rod(s + Vector3(0, -0.03, 0), s + Vector3(0, -B.UARM + 0.01, 0), 0.018, 10)
	_carbon(0.6)
	_shell(s, [[-0.050, 0.004, -0.004, 0.040, 0.043], [-0.090, 0.004, -0.004, 0.043, 0.046], [-0.170, 0.002, -0.004, 0.038, 0.040], [-0.245, 0, -0.004, 0.032, 0.033]], 20, 2.7)
	f.bone = B.FARM_R
	var e := s - Vector3(0, B.UARM, 0)
	_dark()
	_bearing(e, 0.078, 0.034, 16)
	_steel()
	_rod(e + Vector3(0, -0.02, 0), e + Vector3(0, -B.FARM + 0.005, 0), 0.015, 10)
	_carbon(0.4)
	_shell(e, [[-0.042, 0, -0.006, 0.033, 0.036], [-0.090, 0, -0.006, 0.036, 0.040], [-0.180, 0, -0.004, 0.031, 0.034], [-0.268, 0, 0, 0.024, 0.026]], 20, 2.8)
	_ram(B.ELB_CYL_R, B.REST[B.ELB_CYL_R], B.REST[B.ELB_ROD_R], 0.0115)
	# ---- hand: two fingers against one, made for wrists and ankles
	f.bone = B.HAND_R
	var w := B.REST[B.HAND_R]
	_dark()
	_bearing(w, 0.046, 0.021, 12)
	f.box(at(w + Vector3(0, -0.050, 0)), Vector3(0.034, 0.066, 0.066), 0.007)
	for z: float in ([-0.022, 0.022] if lod < 2 else [0.0]):
		_resin()
		f.box(at(w + Vector3(-0.006, -0.105, z), Basis(Vector3.BACK, -0.14)), Vector3(0.018, 0.058, 0.021 if lod < 2 else 0.05), 0.005)
		if lod < 2:
			_steel()
			_hub(w + Vector3(-0.001, -0.134, z), 0.022, [Vector2(0, 0.0085), Vector2(0.022, 0.0085)], 8)
			_rubber()
			f.box(at(w + Vector3(-0.016, -0.156, z), Basis(Vector3.BACK, -0.55)), Vector3(0.016, 0.046, 0.019), 0.005)
	_resin()
	f.box(at(w + Vector3(-0.034, -0.088, 0), Basis(Vector3.BACK, 0.35)), Vector3(0.016, 0.056, 0.024), 0.005)
	if lod < 2:
		_rubber()
		f.box(at(w + Vector3(-0.036, -0.128, 0), Basis(Vector3.BACK, -0.25)), Vector3(0.014, 0.036, 0.022), 0.005)


## The left knee has the cover that the right one should have had.
func _knee_guard() -> void:
	f.bone = B.THIGH_L
	_resin()
	var c := Vector3(-B.HIP_X, 0, 0)
	_shell(c, [[0.690, 0, 0.056, 0.036, 0.020], [0.640, 0, 0.062, 0.040, 0.026], [0.585, 0, 0.062, 0.038, 0.024]], 16, 3.0)
	f.bone = B.SHIN_L
	_shell(c, [[0.535, 0, 0.052, 0.036, 0.022], [0.480, 0, 0.054, 0.036, 0.022], [0.410, 0, 0.048, 0.030, 0.016]], 16, 3.0)


## Behind the right knee: hydraulics and high voltage, looped wide so that the knee can bend, and nothing over them.
func _umbilical() -> void:
	var x := B.HIP_X
	f.bone = B.THIGH_R
	_dark()
	f.box(at(Vector3(x, 0.752, 0.070), Basis(Vector3.RIGHT, 0.5)), Vector3(0.112, 0.034, 0.052), 0.005)
	f.bone = B.SHIN_R
	f.box(at(Vector3(x, 0.402, 0.062), Basis(Vector3.RIGHT, -0.55)), Vector3(0.104, 0.034, 0.050), 0.005)
	# [x, bow out, radius, kind, group]   group 0 stays whole while the unit lives, 1 is cut for good by the first bolt
	var hoses := [[-0.036, 0.012, 0.0125, 0, 0], [-0.020, -0.010, 0.0085, 1, 1], [-0.004, 0.020, 0.0135, 0, 1], [0.008, -0.014, 0.0085, 1, 0], [0.024, 0.008, 0.0105, 2, 0], [0.037, -0.006, 0.0090, 1, 0]]
	if lod == 2:
		hoses = [[-0.030, 0.012, 0.024, 0, 0], [0.028, 0.012, 0.024, 0, 0]]
	for h: Array in hoses:
		var hx: float = x + h[0]
		var out: float = B.UMB_REST.z + h[1]
		var spread: float = h[0] * 0.30
		var path := [Vector3(hx - spread * 0.3, 0.770, 0.066), Vector3(hx, 0.722, 0.104 + h[1] * 0.4), Vector3(hx + spread, 0.655, out - 0.012), Vector3(hx + spread * 1.4, 0.575, out),
			Vector3(hx + spread, 0.498, out - 0.016), Vector3(hx, 0.434, 0.100 + h[1] * 0.4), Vector3(hx - spread * 0.3, 0.386, 0.058)]
		match int(h[3]):
			0: _rubber(0.30)
			1: f.paint(Color(0.30, 0.135, 0.060), 0.0, 0.66, 0.0, 0.25)
			2: f.paint(Color(0.42, 0.42, 0.42), 0.75, 0.48, 0.0, 0.2)
		if int(h[4]) == 0:
			f.weigh = _along.bind(B.UMB_C, B.UMB_C)
			f.tube(path, h[2], 7, 3)
		else:
			# two halves that meet in the middle until they do not
			f.weigh = _along.bind(B.UMB_A, B.UMB_B)
			f.tube([path[0], path[1], path[2], path[3]], h[2], 7, 3)
			f.tube([path[3], path[4], path[5], path[6]], h[2], 7, 3)
			f.paint(Color(0.62, 0.34, 0.20), 0.9, 0.35, 0.0, 0.0)
			f.tube([path[3] + Vector3(0, 0.012, 0), path[3] - Vector3(0, 0.012, 0)], h[2] * 0.45, 6, 1)
		if lod == 0:
			_steel(0.1)
			f.weigh = Callable()
			f.bone = B.THIGH_R
			_rod(path[0] + Vector3(0, 0.006, -0.004), (path[0] as Vector3).lerp(path[1], 0.35), h[2] * 1.35, 8)
			f.bone = B.SHIN_R
			_rod(path[6] - Vector3(0, 0.006, 0.004), (path[6] as Vector3).lerp(path[5], 0.35), h[2] * 1.35, 8)
	f.weigh = Callable()


static func _along(p: Vector3, upper: int, lower: int) -> Array:
	var u := (p.y - B.UMB_REST.y) / 0.185
	return [upper if u >= 0.0 else lower, B.THIGH_R if u >= 0.0 else B.SHIN_R, smoothstep(0.12, 1.0, absf(u))]


func _probe() -> void:
	var w := B.REST[B.HAND_L]
	f.bone = B.FARM_L
	_dark()
	f.box(at(w + Vector3(0, 0.105, 0.036)), Vector3(0.030, 0.17, 0.022), 0.005)
	f.bone = B.PROBE
	_steel(0.1)
	_rod(w + Vector3(0, 0.17, 0.038), w + Vector3(0, -0.055, 0.038), 0.0065, 8)
	_resin()
	f.box(at(w + Vector3(0, -0.062, 0.038)), Vector3(0.036, 0.022, 0.016), 0.004)
	_chrome()
	for sx: float in [-0.013, 0.013]:
		_rod(w + Vector3(sx, -0.07, 0.038), w + Vector3(sx, -0.125, 0.038), 0.0035, 6, 0.0008)


func _pelvis() -> void:
	f.bone = B.PELVIS
	var y := B.HIP_Y
	_dark()
	_hub(Vector3(0, y, 0), 0.115, [Vector2(0, 0.044), Vector2(0.115, 0.044)], 18)
	f.box(at(Vector3(0, y + 0.050, 0.010)), Vector3(0.190, 0.055, 0.110), 0.010)
	for sx: float in [-1.0, 1.0]:
		f.box(at(Vector3(sx * B.HIP_RAM_TOP.x, B.HIP_RAM_TOP.y - 0.006, 0.082)), Vector3(0.040, 0.046, 0.036), 0.005)
	_carbon(0.5)
	_shell(Vector3(0, y, 0), [[0.086, 0, 0.000, 0.122, 0.078], [0.060, 0, -0.002, 0.130, 0.086], [0.022, 0, -0.004, 0.126, 0.084]], 24, 4.2)
	_resin()
	f.box(at(Vector3(0, y - 0.012, -0.010)), Vector3(0.090, 0.070, 0.120), 0.010)
	# waist: a turning ring under a rubber bellows
	_steel()
	f.lathe(at(Vector3(0, y + 0.112, 0)), [Vector2(0, 0.078), Vector2(0.004, 0.084), Vector2(0.022, 0.084), Vector2(0.026, 0.078)], 28)
	f.bone = B.CHEST
	_rubber(0.1)
	var rows := []
	var n := 4 if lod == 0 else 2
	for i in n * 2 + 1:
		rows.append(Vector2(i * 0.075 / (n * 2), 0.066 if i % 2 == 0 else 0.076))
	f.lathe(at(Vector3(0, y + 0.182, 0)), rows, 16, false)
	# the feed from the cells to the legs runs outside the bellows
	if lod < 2:
		_rubber(0.3)
		for sx: float in [-1.0, 1.0]:
			f.weigh = func(p: Vector3) -> Array: return [B.PELVIS, B.CHEST, smoothstep(y + 0.08, y + 0.20, p.y)]
			f.tube([Vector3(sx * 0.045, y + 0.055, 0.080), Vector3(sx * 0.055, y + 0.105, 0.108), Vector3(sx * 0.060, y + 0.170, 0.108), Vector3(sx * 0.058, y + 0.225, 0.080)], 0.0095, 8, 3)
			f.weigh = Callable()


func _chest() -> void:
	f.bone = B.CHEST
	var o := B.REST[B.CHEST]
	_carbon(0.55)
	_shell(o, [[0.440, 0, 0.004, 0.142, 0.082], [0.418, 0, 0.004, 0.164, 0.104], [0.370, 0, 0.004, 0.172, 0.118], [0.200, 0, 0.004, 0.166, 0.120], [0.110, 0, 0.004, 0.140, 0.106], [0.068, 0, 0.002, 0.118, 0.090]], 30, 4.4)
	# ribs of the frame show at the sides
	_dark()
	for sx: float in [-1.0, 1.0]:
		f.box(at(o + Vector3(sx * 0.176, 0.215, 0.006), Basis(Vector3.BACK, sx * 0.20)), Vector3(0.022, 0.15, 0.060), 0.005)
		if lod == 0:
			for i in 4:
				_resin(0.2)
				f.box(at(o + Vector3(sx * 0.186, 0.165 + i * 0.030, 0.006), Basis(Vector3.BACK, sx * 0.2)), Vector3(0.010, 0.016, 0.050), 0.003)
	# front plate, held by six bolts
	f.bone = B.PLATE
	_carbon(0.45)
	_plate(o + Vector3(0, 0.0, 0.004), [[0.392, 0.126, 0.121], [0.370, 0.136, 0.130], [0.200, 0.130, 0.133], [0.140, 0.104, 0.124]])
	for y: float in [0.355, 0.275, 0.195]:
		for sx: float in [-1.0, 1.0]:
			_steel()
			_bolt(o + Vector3(sx * (0.116 if y > 0.25 else 0.108), y, -0.128 if y > 0.25 else -0.120), Vector3(sx * 0.25, 0, -1).normalized(), 0.006)
	f.bone = B.CHEST
	_resin()
	f.box(at(o + Vector3(0, 0.25, -0.112)), Vector3(0.20, 0.20, 0.014), 0.004)
	_rubber(0.1)
	if lod == 0:
		for i in 5:
			f.box(at(o + Vector3(0, 0.412 - i * 0.006, -0.102 - i * 0.0035), Basis(Vector3.RIGHT, -0.5)), Vector3(0.070 , 0.0028, 0.010), 0.001)
	# back: cells behind a door, cooling fins either side
	_dark()
	f.box(at(o + Vector3(0, 0.215, 0.118)), Vector3(0.205, 0.262, 0.046), 0.007)
	_resin(0.2)
	f.box(at(o + Vector3(0, 0.215, 0.139)), Vector3(0.165, 0.222, 0.012), 0.002)
	f.bone = B.BATTERY
	f.paint(Color(0.30, 0.31, 0.32), 0.3, 0.5, 0.0, 0.1)
	f.box(at(o + Vector3(0, 0.215, 0.147)), Vector3(0.140, 0.190, 0.020), 0.005)
	if lod == 0:
		_steel(0.0)
		for sx: float in [-0.045, 0.045]:
			f.box(at(o + Vector3(sx, 0.285, 0.158)), Vector3(0.022, 0.020, 0.008), 0.002)
		_rubber()
		f.box(at(o + Vector3(0, 0.180, 0.160)), Vector3(0.070, 0.016, 0.012), 0.004)
	f.bone = B.DOOR
	_carbon(0.4)
	f.box(at(o + Vector3(0, 0.215, 0.168)), Vector3(0.158, 0.212, 0.012), 0.004)
	_steel()
	_rod(o + Vector3(0.080, 0.30, 0.168), o + Vector3(0.080, 0.13, 0.168), 0.0065, 8)
	f.box(at(o + Vector3(-0.060, 0.215, 0.177)), Vector3(0.020, 0.045, 0.008), 0.003)
	f.bone = B.CHEST
	if lod < 2:
		_dark(0.6)
		for sx: float in [-1.0, 1.0]:
			for i in (6 if lod == 0 else 3):
				f.box(at(o + Vector3(sx * 0.130, 0.14 + i * (0.028 if lod == 0 else 0.056), 0.112), Basis(Vector3.UP, sx * 0.55)), Vector3(0.046, 0.007, 0.036), 0.002)
	# collar and neck
	_dark(0.6)
	f.lathe(at(o + Vector3(0, 0.462, 0)), [Vector2(0, 0.052), Vector2(0.006, 0.060), Vector2(0.026, 0.060)], 22)
	_dark(0.2)
	f.lathe(at(o + Vector3(0, 0.580, 0)), [Vector2(0, 0.050), Vector2(0.018, 0.050), Vector2(0.024, 0.036), Vector2(0.060, 0.034), Vector2(0.062, 0.030), Vector2(0.080, 0.030), Vector2(0.082, 0.034), Vector2(0.125, 0.034)], 16)
	if lod == 0:
		for sx: float in [-0.036, 0.036]:
			_chrome()
			_rod(o + Vector3(sx, 0.565, 0.010), o + Vector3(sx * 1.25, 0.455, 0.030), 0.0050, 8)
	if lod < 2:
		_rubber(0.4)
		for sx: float in [-1.0, 1.0]:
			f.weigh = func(p: Vector3) -> Array: return [B.CHEST, B.HEAD, smoothstep(o.y + 0.47, o.y + 0.58, p.y)]
			f.tube([o + Vector3(sx * 0.070, 0.425, 0.070), o + Vector3(sx * 0.062, 0.480, 0.094), o + Vector3(sx * 0.048, 0.545, 0.094), o + Vector3(sx * 0.040, 0.595, 0.075)], 0.0075, 8, 3)
			f.weigh = Callable()
	# antenna over the left shoulder
	f.bone = B.CHEST
	var a := B.REST[B.ANTENNA]
	_dark()
	f.box(at(a + Vector3(0.006, -0.020, -0.022)), Vector3(0.046, 0.036, 0.060), 0.005)
	f.bone = B.ANTENNA
	_rubber(0.5)
	f.lathe(at(a + Vector3(0, 0.060, 0)), [Vector2(0, 0.0075), Vector2(0.030, 0.012), Vector2(0.060, 0.014)], 10)
	_resin(0.7)
	_rod(a + Vector3(0, 0.50, 0), a + Vector3(0, 0.05, 0), 0.0030, 6, 0.0055)
	_rod(a + Vector3(0, 0.505, 0), a + Vector3(0, 0.485, 0), 0.006, 6)


## A curved panel in front of the chest. rows: [y, half width, distance forward]
func _plate(o: Vector3, rows: Array) -> void:
	var rings: Array = []
	var n := 14 if lod == 0 else (6 if lod == 1 else 2)
	# a thin closed loop per row: out across the front, back along the inside
	for r: Array in rows:
		var ring := PackedVector3Array()
		for i in n + 1:
			var u := i / float(n) * 2.0 - 1.0
			ring.append(o + Vector3(u * r[1], r[0], -r[2] * (1.0 - 0.16 * pow(absf(u), 2.4))))
		for i in n + 1:
			var u := 1.0 - i / float(n) * 2.0
			ring.append(o + Vector3(u * r[1] * 0.985, r[0], -r[2] * (1.0 - 0.16 * pow(absf(u), 2.4)) + 0.010))
		rings.append(ring)
	f.edge = 1.0
	f.loft(rings, false, true)
	f.edge = 0.0


func _head() -> void:
	f.bone = B.HEAD
	var o := B.REST[B.HEAD]
	# where the skillet lands: a flat round bottom with a steep wall, exactly as a pan leaves it
	var c := o + Vector3(0.004, 0.130, 0)
	f.dented = func(p: Vector3) -> float:
		if p.z > o.z - 0.085: return 0.0
		var r := Vector2(p.x - c.x, p.y - c.y).length()
		return (1.0 - smoothstep(0.046, 0.064, r)) * smoothstep(-0.085, -0.112, p.z - o.z)
	_carbon(0.6)
	var rings: Array = []
	# [z, half width, half height, centre y]
	for r: Array in [[0.120, 0.060, 0.034, 0.124], [0.114, 0.074, 0.046, 0.124], [0.060, 0.094, 0.058, 0.124], [-0.050, 0.108, 0.060, 0.124], [-0.118, 0.110, 0.047, 0.121], [-0.127, 0.106, 0.042, 0.121]]:
		if lod == 2 and r[0] in [0.120, 0.060, -0.118]: continue
		rings.append(Forge.oval(o + Vector3(0, r[3], r[0]), Vector3(r[1], 0, 0), Vector3(0, r[2], 0), f.sides(30, 8), 4.8, 0.90))
	f.loft(rings, false, true)
	# the front: one flat plate of hardened composite between two sensors
	_resin(0.30)
	_face(o + Vector3(0, 0.121, -0.127), 0.104, 0.040)
	for sx: float in [-1.0, 1.0]:
		var p := o + Vector3(sx * B.OPTIC_X, 0.122, -0.134)
		f.bone = B.OPTIC if sx > 0.0 else B.HEAD
		_glass()
		if lod < 2:
			f.box(at(p + Vector3(0, 0, 0.003)), Vector3(0.046, 0.034, 0.013), 0.004)
			var fr := Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0)), p + Vector3(0, 0, -0.002))
			_dark(0.0)
			f.lathe(fr, [Vector2(0, 0.0145), Vector2(0.005, 0.014), Vector2(0.005, 0.0115), Vector2(0.0015, 0.0110)], 14, true, false)
		f.paint(Color(0.4, 0.02, 0.01), 0.0, 0.10, 0.0, 0.0, 1.0)
		f.lens(p + Vector3(0, 0, -0.003), Vector3.FORWARD, 0.0110, 0.0022, 12, 2)
	f.bone = B.HEAD
	# one lip across, against falling snow
	_carbon(0.8)
	f.box(at(o + Vector3(0, 0.164, -0.128), Basis(Vector3.RIGHT, 0.10)), Vector3(0.200, 0.008, 0.044), 0.003)
	if lod < 2:
		_steel(0.2)
		for p: Vector2 in [Vector2(-0.040, 0.028), Vector2(0.040, 0.028), Vector2(-0.040, -0.028), Vector2(0.040, -0.028)]:
			_bolt(o + Vector3(p.x, 0.121 + p.y, -0.134), Vector3.FORWARD, 0.0048)
	f.dented = Callable()
	# microphones: four ports each side
	if lod == 0:
		_rubber(0.0)
		for sx: float in [-1.0, 1.0]:
			for i in 4:
				f.box(at(o + Vector3(sx * 0.099, 0.112 + (i % 2) * 0.022, 0.012 + (i / 2) * 0.024)), Vector3(0.006, 0.011, 0.013), 0.002)
	# lidar on top: a low dome of smoked glass as wide as the housing allows, sunk into a collar
	_dark(0.5)
	f.lathe(at(o + Vector3(0, 0.199, 0.0)), [Vector2(0, 0.071), Vector2(0.003, 0.076), Vector2(0.010, 0.079), Vector2(0.026, 0.088)], 24)
	f.bone = B.SPIN
	_glass()
	var dome: Array = []
	var k := 5 if lod == 0 else 3
	for i in k + 1:
		var a := PI * 0.5 * i / k
		var ring := Forge.oval(o + Vector3(0, 0.196 + sin(a) * 0.036, 0), Vector3(maxf(cos(a) * 0.069, 0.001), 0, 0), Vector3(0, 0, maxf(cos(a) * 0.069, 0.001)), f.sides(24, 8))
		# two flats where the mirrors look out: turning, they catch the light
		for n in ring.size():
			ring[n].z = o.z + clampf(ring[n].z - o.z, -0.052, 0.052)
		dome.append(ring)
	f.loft(dome, false, true)


## Faceplate with enough points in it to take a dent.
func _face(c: Vector3, hw: float, hh: float) -> void:
	var rows := 9 if lod == 0 else (4 if lod == 1 else 1)
	var n := f.sides(26, 8)
	var rings: Array = [Forge.oval(c + Vector3(0, 0, 0.003), Vector3(hw, 0, 0), Vector3(0, hh, 0), n, 4.8, 0.90)]
	for i in rows + 1:
		var k := maxf(1.0 - i / float(rows), 0.004)
		var z := -0.007 if i > 0 else -0.003
		rings.append(Forge.oval(c + Vector3(0, 0, z), Vector3(hw * k * (0.96 if i > 0 else 1.0), 0, 0), Vector3(0, hh * k * (0.95 if i > 0 else 1.0), 0), n, lerpf(2.0, 4.8, k), lerpf(1.0, 0.90, k)))
	f.loft(rings, false, true)


# ================================================================================================== glows

func optic_glow() -> ArrayMesh:
	return _quads([Vector3(-B.OPTIC_X, 0.122, -0.146), Vector3(B.OPTIC_X, 0.122, -0.146)])


func lamp_glow() -> ArrayMesh:
	return _quads([Vector3(0, 0, -0.12)])


## Quads that the shader turns to the eye. VERTEX is the lamp, UV the corner.
func _quads(points: Array) -> ArrayMesh:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for p: Vector3 in points:
		var i := v.size()
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			v.append(p)
			uv.append(c)
		ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m


# ================================================================================================== the thermal drone

static func _rotor_at(i: int) -> Vector3:
	var a := TAU * (i + 0.5) / 6.0
	return Vector3(sin(a), 0, cos(a)) * 0.37 + Vector3.UP * 0.05


func _titanium(frost := 0.45) -> void: f.paint(Color(0.40, 0.395, 0.385), 0.85, 0.44, 0.0, frost)


## bones: 0 hull, 1 gimbal yoke, 2 camera, 3..8 rotors
func drone(level: int) -> ArrayMesh:
	lod = level
	f = Forge.new()
	f.q = [1.0, 0.42][lod]
	f.bone = 0
	_titanium()
	var rings: Array = []
	for r: Array in [[0.205, 0.040, 0.022, 0.0], [0.190, 0.066, 0.036, 0.0], [0.110, 0.098, 0.050, 0.004], [0.0, 0.112, 0.056, 0.006], [-0.110, 0.096, 0.048, 0.002], [-0.180, 0.066, 0.034, -0.004], [-0.200, 0.046, 0.022, -0.006]]:
		rings.append(Forge.oval(Vector3(0, r[3], r[0]), Vector3(r[1], 0, 0), Vector3(0, r[2], 0), f.sides(26, 8), 2.9))
	f.loft(rings, false, true)
	# cell pack on top, with its latch
	_resin(0.8)
	f.box(at(Vector3(0, 0.068, 0.030)), Vector3(0.130, 0.040, 0.200), 0.010)
	if lod == 0:
		_steel(0.3)
		f.box(at(Vector3(0, 0.090, 0.120)), Vector3(0.050, 0.008, 0.016), 0.002)
		_dark(0.4)
		for i in 7:
			f.box(at(Vector3(0, -0.052, 0.050 + i * 0.016)), Vector3(0.090, 0.014, 0.004), 0.001)
		for sx: float in [-1.0, 1.0]:
			for z: float in [-0.10, 0.0, 0.10]:
				_bolt(Vector3(sx * 0.080, 0.040, z), Vector3(sx * 0.6, 0.8, 0).normalized())
	for i in 6:
		var p := _rotor_at(i)
		var d := Vector3(p.x, 0, p.z).normalized()
		f.bone = 0
		_carbon(0.6)
		f.tube([d * 0.080 + Vector3(0, -0.006, 0), d * 0.37 + Vector3(0, -0.004, 0)], 0.0125, 10, 1)
		_titanium(0.5)
		_rod(d * 0.105 + Vector3(0, -0.006, 0), d * 0.135 + Vector3(0, -0.006, 0), 0.0175, 10)
		f.lathe(at(p + Vector3(0, -0.008, 0)), [Vector2(-0.004, 0.012), Vector2(0, 0.024), Vector2(0.022, 0.026), Vector2(0.028, 0.022), Vector2(0.050, 0.022), Vector2(0.064, 0.014)], 14)
		if lod == 0:
			_rubber(0.2)
			f.tube([d * 0.10 + Vector3(0, 0.010, 0), d * 0.22 + Vector3(0, 0.012, 0), d * 0.34 + Vector3(0, 0.010, 0)], 0.0035, 5, 2)
		# two blades with twist
		f.bone = 3 + i
		_resin(0.0)
		f.lathe(at(p + Vector3(0, 0.010, 0)), [Vector2(0, 0.006), Vector2(0.004, 0.013), Vector2(0.016, 0.013)], 10)
		for s: float in [-1.0, 1.0]:
			rings = []
			for r: Array in [[0.010, 0.008, 0.0030, 0.45], [0.045, 0.0165, 0.0026, 0.38], [0.110, 0.0145, 0.0018, 0.22], [0.172, 0.0085, 0.0010, 0.12]]:
				if lod == 1 and r[0] == 0.110: continue
				var tilt := Basis(Vector3.RIGHT, r[3] * s)
				rings.append(Forge.oval(p + Vector3(s * r[0], 0.002, 0), tilt * Vector3(0, 0, r[1]), tilt * Vector3(0, r[2], 0), f.sides(8, 4)))
			f.loft(rings, false, true)
	# skids: two bows of tube
	f.bone = 0
	_titanium(0.4)
	if lod == 0:
		for sx: float in [-1.0, 1.0]:
			f.tube([Vector3(sx * 0.070, -0.040, -0.09), Vector3(sx * 0.125, -0.150, -0.12), Vector3(sx * 0.135, -0.225, -0.13), Vector3(sx * 0.135, -0.236, -0.05), Vector3(sx * 0.135, -0.236, 0.08), Vector3(sx * 0.135, -0.225, 0.15),
				Vector3(sx * 0.125, -0.150, 0.14), Vector3(sx * 0.070, -0.040, 0.11)], 0.0062, 7, 3)
		_resin(0.6)
		_rod(Vector3(0.05, 0.16, 0.14), Vector3(0.05, 0.03, 0.14), 0.0022, 5)
		_rod(Vector3(-0.05, 0.16, 0.14), Vector3(-0.05, 0.03, 0.14), 0.0022, 5)
	# gimbal: a yoke that turns, a head that tilts
	f.bone = 1
	_dark(0.2)
	f.lathe(at(Vector3(0, -0.050, -0.06)), [Vector2(0, 0.040), Vector2(0.022, 0.040), Vector2(0.028, 0.030)], 18)
	f.box(at(Vector3(0, -0.084, -0.06)), Vector3(0.170, 0.014, 0.040), 0.004)
	for sx: float in [-1.0, 1.0]:
		f.box(at(Vector3(sx * 0.081, -0.118, -0.06)), Vector3(0.012, 0.082, 0.036), 0.004)
	f.bone = 2
	var c := Vector3(0, -0.150, -0.06)
	_steel(0.2)
	_hub(c, 0.152, [Vector2(0, 0.018), Vector2(0.152, 0.018)], 14)
	_titanium(0.3)
	rings = []
	for r: Array in [[0.066, 0.034, 0.030], [0.058, 0.050, 0.045], [0.0, 0.060, 0.056], [-0.066, 0.060, 0.056], [-0.076, 0.056, 0.052]]:
		rings.append(Forge.oval(c + Vector3(0, 0, r[0]), Vector3(r[1], 0, 0), Vector3(0, r[2], 0), f.sides(20, 8), 3.0))
	f.loft(rings, false, true)
	# the lamp, and beside it the germanium eye
	var fwd := Basis(Vector3.RIGHT, Vector3(0, 0, 1), Vector3(0, -1, 0))
	_dark(0.0)
	f.lathe(Transform3D(fwd, c + Vector3(-0.022, 0, -0.072)), [Vector2(0, 0.034), Vector2(0.016, 0.034), Vector2(0.016, 0.029), Vector2(0.004, 0.027)], 20, true, false)
	f.paint(Color(0.6, 0.62, 0.65), 0.0, 0.1, 0.0, 0.0, 1.0)
	f.lens(c + Vector3(-0.022, 0, -0.077), Vector3.FORWARD, 0.0275, 0.004, 18, 2)
	_dark(0.0)
	f.lathe(Transform3D(fwd, c + Vector3(0.036, 0.006, -0.072)), [Vector2(0, 0.022), Vector2(0.022, 0.022), Vector2(0.022, 0.018), Vector2(0.010, 0.017)], 16, true, false)
	f.paint(Color(0.10, 0.075, 0.09), 0.6, 0.10, 0.0, 0.0)
	f.lens(c + Vector3(0.036, 0.006, -0.083), Vector3.FORWARD, 0.0175, 0.005, 14, 2)
	return f.commit()


func rotor_blur() -> ArrayMesh:
	f = Forge.new()
	for i in 6:
		var c := _rotor_at(i) + Vector3.UP * 0.004
		f.bone = 3 + i
		var n := f._v.size()
		f._add(c, Vector3.UP, Vector2.ZERO)
		for k in 20:
			var t := TAU * k / 20.0
			f._add(c + Vector3(cos(t), 0, sin(t)) * 0.176, Vector3.UP, Vector2(cos(t), sin(t)))
		for k in 20:
			f._i.append_array([n, n + 1 + k, n + 1 + (k + 1) % 20])
	return f.commit()
