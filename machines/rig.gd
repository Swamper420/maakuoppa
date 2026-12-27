extends RefCounted
## Body of a Hunter-Killer: where the feet stand, how the weight moves over them, where every part is.
## The brain only says how fast, which way and what posture. Everything here is in world space.
## Three ways to be: walking on planted feet (gait), falling and lying (thirteen points held by rods), and
## getting up again (a few poses in between). All of them end in the same limbs and the same bones.

const B := preload("res://machines/bones.gd")
const REACH := B.THIGH + B.SHIN - 0.012
enum { WALK, FALL, RISE, STILL }

var host: Node3D                 # hunter.gd: ground(), pos, yaw, speed …
var mode := WALK
var bone: Array[Transform3D] = []
var skel: RID
var spin := 0.0

# posture, set by the brain; the body follows with its own inertia
var crouch_to := 0.0             # 0 standing .. 1 kneeling low
var lean_to := 0.0
var look := Vector3.INF          # world point for the head, or INF: use look_yaw / look_pitch relative to the heading
var look_yaw := 0.0
var look_pitch := -0.06
var look_rate := 2.6             # rad/s
var arm_raise := [0.0, 0.0]      # 0 hanging .. 1 forearm level in front
var hand_goal := [Vector3.INF, Vector3.INF]    # world, overrides
var probe_to := 0.0
var limp := 0.0
var alertness := 0.0             # 0 calm .. 1: higher stiffness, faster corrections
var stiff := 0.0                 # locked by a cell head
var detail := 2                  # 2 all moving parts, 1 without rams, 0 far

# state of the parts, set by the hunter
var cut := false                 # umbilical severed at least once: two hoses hang for good
var live := true                 # the rest of the bundle holds
var antenna := true
var door := 0.0
var dent := 0.0
var gone := {}                   # bone -> true, removed as salvage

var pel := Transform3D.IDENTITY
var che := Transform3D.IDENTITY
var hea := Transform3D.IDENTITY
var foot := [Transform3D.IDENTITY, Transform3D.IDENTITY]     # ankles
var hand := [Transform3D.IDENTITY, Transform3D.IDENTITY]
var toe_bend := [0.0, 0.0]
var knee_pole := [Vector3.FORWARD, Vector3.FORWARD]
var elbow_pole := [Vector3.BACK, Vector3.BACK]
var knee := [Vector3.ZERO, Vector3.ZERO]
var elbow := [Vector3.ZERO, Vector3.ZERO]
var head_yaw := 0.0
var head_pitch := 0.0

# gait
var phase := 0.0
var plant := [Vector3.ZERO, Vector3.ZERO]      # soles
var plant_yaw := [0.0, 0.0]
var sink := [0.0, 0.0]
var swing := [-1.0, -1.0]        # progress, -1 planted
var swing_t := [0.4, 0.4]
var from := [Vector3.ZERO, Vector3.ZERO]
var from_yaw := [0.0, 0.0]
var to := [Vector3.ZERO, Vector3.ZERO]
var to_sink := [0.0, 0.0]
var rise := [0.0, 0.0]
var probed := [0, 0]
var _base := 0.0                 # smoothed height under the body
var _dip := 0.0
var _dip_v := 0.0
var _lat := 0.0
var _lat_v := 0.0
var _lean := 0.0
var _roll := 0.0
var _crouch := 0.0
var _raise := [0.0, 0.0]
var _hv := 0.0
var _pv := 0.0
var _probe := 0.0
var _swing_hand := 0.0
var _umb := B.UMB_REST
var _umb_v := Vector3.ZERO
var _cut_a := B.UMB_REST
var _t := 0.0
# servo corrections: a small new target now and then, reached at once and held
var _tick := 0.0
var _servo := Vector3.ZERO
var _servo_to := Vector3.ZERO

# falling
var pt := PackedVector3Array()
var pp := PackedVector3Array()
var _rods := PackedFloat32Array()
var _fall_t := 0.0
var _twitch := 0.0
var _plane := Plane(Vector3.UP, 0.0)
var _landed := false
var _acc := 0.0
# rising
var _rise_t := 0.0
var _rise_len := 3.4
var _key := {}

enum { P_HL, P_HR, P_SL, P_SR, P_HEAD, P_KL, P_AL, P_KR, P_AR, P_EL, P_WL, P_ER, P_WR }
const ROD := [
	[P_HL, P_HR], [P_SL, P_SR], [P_HL, P_SL], [P_HR, P_SR], [P_HL, P_SR], [P_HR, P_SL],
	[P_HEAD, P_SL], [P_HEAD, P_SR], [P_HL, P_KL], [P_KL, P_AL], [P_HR, P_KR], [P_KR, P_AR],
	[P_SL, P_EL], [P_EL, P_WL], [P_SR, P_ER], [P_ER, P_WR],
]
const FAT := [0.13, 0.13, 0.15, 0.15, 0.12, 0.075, 0.08, 0.075, 0.08, 0.055, 0.05, 0.055, 0.05]


func _init() -> void:
	bone.resize(B.COUNT)
	bone.fill(Transform3D.IDENTITY)
	pt.resize(13)
	pp.resize(13)


func reset() -> void:
	mode = WALK
	cut = false
	live = true
	antenna = true
	door = 0.0
	dent = 0.0
	limp = 0.0
	stiff = 0.0
	gone.clear()
	crouch_to = 0.0
	_crouch = 0.0
	lean_to = 0.0
	alertness = 0.0
	look = Vector3.INF
	look_yaw = 0.0
	look_pitch = -0.06
	arm_raise = [0.0, 0.0]
	hand_goal = [Vector3.INF, Vector3.INF]
	probe_to = 0.0
	_probe = 0.0
	head_yaw = host.yaw
	head_pitch = 0.0
	_dip = 0.0
	_dip_v = 0.0
	_lat = 0.0
	_lat_v = 0.0
	_lean = 0.0
	phase = randf()
	_t = randf() * 50.0
	stand()


## Put both feet down under the body.
func stand() -> void:
	mode = WALK
	var right := Basis(Vector3.UP, host.yaw).x
	var y := 0.0
	for i in 2:
		var g: Array = host.ground(host.pos + right * (B.HIP_X * (-1.0 if i == 0 else 1.0)))
		plant[i] = g[0]
		sink[i] = g[1]
		plant[i].y -= sink[i]
		plant_yaw[i] = host.yaw
		swing[i] = -1.0
		y += plant[i].y * 0.5
	_base = y
	_umb = _rest_umb()
	_solve(0.0)


# ================================================================================================== per frame

func step(dt: float) -> void:
	_t += dt
	match mode:
		WALK: _gait(dt); _body(dt)
		FALL: _fall(dt)
		RISE: _rise(dt)
		STILL: return
	_solve(dt)


func _gait(dt: float) -> void:
	var v: float = host.speed
	var fwd := Basis(Vector3.UP, host.yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, host.yaw).x
	var vel: Vector3 = host.velocity
	if v > 0.12:
		var stride := (0.42 + 0.235 * v) * 2.0 * (1.0 - 0.12 * limp)
		var f := v / stride
		var sf := lerpf(0.40, 0.60, smoothstep(1.8, 3.1, v))
		var before := phase
		phase = fposmod(phase + f * dt, 1.0)
		for i in 2:
			var at := 0.5 * i + (0.06 * limp if i == 1 else 0.0)
			if swing[i] < 0.0 and (fposmod(phase - at, 1.0) < fposmod(before - at, 1.0) or _late(i, vel, fwd)):
				if swing[1 - i] < 0.0 or v > 2.2:
					_lift(i, sf / f * (0.86 if i == 1 and limp > 0.0 else 1.0))
	elif swing[0] < 0.0 and swing[1] < 0.0:
		# standing: put a foot right when it is in the wrong place
		var worst := -1
		var err := 0.10
		for i in 2:
			var want: Vector3 = host.pos + right * (B.HIP_X * (-1.0 if i == 0 else 1.0))
			var e := Vector2(want.x - plant[i].x, want.z - plant[i].z).length() + absf(wrapf(host.yaw - plant_yaw[i], -PI, PI)) * 0.28
			if e > err:
				err = e
				worst = i
		if worst >= 0 and stiff <= 0.0:
			_lift(worst, 0.46)
			phase = 0.5 * worst + 0.05
	for i in 2:
		if swing[i] < 0.0:
			continue
		var side := -1.0 if i == 0 else 1.0
		var s: float = swing[i] + dt / swing_t[i]
		swing[i] = s
		if (probed[i] == 0) or (probed[i] == 1 and s > 0.62):
			probed[i] += 1
			var left_t: float = maxf(1.0 - s, 0.0) * swing_t[i]
			var stance_t: float = swing_t[i] * lerpf(1.45, 0.65, smoothstep(1.8, 3.1, v))
			var aim: Vector3 = host.pos + vel * (left_t + stance_t * 0.5) + right * side * (B.HIP_X - 0.012 * minf(v, 3.0))
			var g: Array = host.ground(aim)
			to[i] = g[0]
			to_sink[i] = g[1]
			to[i].y -= g[1]
			if probed[i] == 1:
				var mid: Vector3 = host.ground((from[i] + to[i]) * 0.5 + Vector3.UP * 0.5)[0]
				var over := mid.y - maxf(from[i].y, to[i].y)
				rise[i] = clampf(maxf(0.075 + 0.02 * v + 0.62 * maxf(sink[i], g[1]), over + 0.09 if over > 0.02 else 0.0), 0.06, 0.6)
				if i == 1:
					rise[i] *= 1.0 - 0.45 * limp
		if s >= 1.0:
			_land(i, v)


func _late(i: int, vel: Vector3, fwd: Vector3) -> bool:
	return vel.dot(fwd) > 0.1 and (host.pos - plant[i]).dot(fwd) > 0.62


func _lift(i: int, seconds: float) -> void:
	swing[i] = 0.0
	swing_t[i] = clampf(seconds, 0.17, 0.75)
	from[i] = plant[i]
	from_yaw[i] = plant_yaw[i]
	to[i] = plant[i]
	probed[i] = 0


func _land(i: int, v: float) -> void:
	swing[i] = -1.0
	plant[i] = to[i]
	sink[i] = to_sink[i]
	plant_yaw[i] = host.yaw
	var hit := (0.34 + 0.20 * v) * (1.0 + 0.35 * limp * i) * (1.0 - 0.35 * minf(sink[i] / 0.3, 1.0))
	_dip_v -= hit
	host.stepped(i, plant[i] + Vector3.UP * sink[i], Basis(Vector3.UP, host.yaw) * Vector3.FORWARD, clampf(0.55 + 0.15 * v, 0.4, 1.2))


## Weight, balance, posture, gaze.
func _body(dt: float) -> void:
	var v: float = host.speed
	var yaw: float = host.yaw
	var yb := Basis(Vector3.UP, yaw)
	var fwd := yb * Vector3.FORWARD
	var k := 1.0 - exp(-dt * 6.0)
	_crouch = lerpf(_crouch, crouch_to, 1.0 - exp(-dt * 3.2))
	# servo corrections
	_tick -= dt
	if _tick <= 0.0:
		_tick = randf_range(0.12, 0.7) * (1.0 - 0.6 * alertness)
		var a := 0.006 + 0.008 * alertness
		_servo_to = Vector3(randf_range(-a, a), randf_range(-a, a) * 1.6, randf_range(-a, a) * 0.6)
	_servo = _servo.move_toward(_servo_to, dt * 0.12)
	# landing: the whole mass on a damped spring
	var steps := maxi(1, ceili(dt / 0.02))
	var h := dt / steps
	var one: float = (1.0 if swing[0] >= 0.0 else 0.0) - (1.0 if swing[1] >= 0.0 else 0.0)   # +1: standing on the right leg
	var lat_to := one * lerpf(0.055, 0.030, clampf((v - 1.0) / 2.4, 0.0, 1.0)) + (0.025 * limp if one > 0.0 else -0.02 * limp)
	for n in steps:
		_dip_v += (-300.0 * _dip - 19.0 * _dip_v) * h
		_dip += _dip_v * h
		_lat_v += ((lat_to - _lat) * 90.0 - 13.0 * _lat_v) * h
		_lat += _lat_v * h
	# height under the body: what the standing legs give
	var y0: float = plant[0].y if swing[0] < 0.0 else lerpf(from[0].y, to[0].y, smoothstep(0.3, 1.0, swing[0]))
	var y1: float = plant[1].y if swing[1] < 0.0 else lerpf(from[1].y, to[1].y, smoothstep(0.3, 1.0, swing[1]))
	var under := (y0 + y1) * 0.5 if v < 0.12 else (y1 if one > 0.0 else (y0 if one < 0.0 else (y0 + y1) * 0.5)) * 0.35 + (y0 + y1) * 0.325
	_base = lerpf(_base, under, 1.0 - exp(-dt * 7.0))
	var run := smoothstep(1.9, 3.2, v)
	var cyc := cos(phase * TAU * 2.0)      # +1 in double support
	var hip_h := 1.012 - 0.018 * minf(v, 1.7) - 0.055 * run - 0.012 * cyc * minf(v, 1.0) + 0.030 * run * cyc - 0.42 * _crouch
	hip_h -= 0.03 * limp * (1.0 if one > 0.0 else 0.0)
	var o: Vector3 = host.pos + yb.x * _lat + fwd * (0.03 * v - 0.05 * _crouch)
	o.y = _base + hip_h + _dip
	_lean = lerpf(_lean, lean_to + 0.045 * v + 0.05 * run + 0.055 * float(host.accel) + 0.30 * _crouch + 0.05 * limp, k)
	_roll = lerpf(_roll, -one * 0.045 - 0.05 * limp * maxf(one, 0.0), 1.0 - exp(-dt * 9.0))
	var twist := sin(phase * TAU + 0.35) * minf(v * 0.10, 0.2)
	var pb := yb * Basis(Vector3.UP, twist) * Basis(Vector3.BACK, _roll) * Basis(Vector3.RIGHT, -_lean * 0.45)
	# never ask more of a standing leg than it has: this is what makes the body vault over the foot
	for i in 2:
		if swing[i] >= 0.0:
			continue
		var a := _ankle_planted(i, fwd)
		var hip := o + pb.x * (B.HIP_X * (-1.0 if i == 0 else 1.0))
		var flat := Vector2(hip.x - a.x, hip.z - a.z).length_squared()
		var top := a.y + sqrt(maxf(REACH * REACH - flat, 0.05)) - (hip.y - o.y)
		o.y = minf(o.y, top)
	pel = Transform3D(pb, o)
	var cb := yb * Basis(Vector3.UP, -twist * 0.85 + _servo.y) * Basis(Vector3.BACK, _roll * -0.5 + _servo.z) * Basis(Vector3.RIGHT, -_lean + _servo.x)
	che = Transform3D(cb, o + pb.y * B.WAIST_UP)
	# feet
	for i in 2:
		if swing[i] < 0.0:
			var behind: float = (host.pos - plant[i]).dot(fwd)
			var p := clampf((behind - 0.16) / 0.42, 0.0, 1.0) * 0.75
			_place_foot(i, plant[i], plant_yaw[i], p, true)
		else:
			var s: float = clampf(swing[i], 0.0, 1.0)
			var deep := clampf(maxf(sink[i], to_sink[i]) / 0.3, 0.0, 1.0)
			var u := smoothstep(0.0, 1.0, lerpf(s, smoothstep(0.12, 0.94, s), 0.35 + 0.5 * deep))
			var q: Vector3 = from[i].lerp(to[i], u)
			q.y = lerpf(from[i].y, to[i].y, smoothstep(0.15, 0.85, s)) + rise[i] * sin(PI * pow(s, 0.78))
			var pitch := 0.75 * (1.0 - smoothstep(0.0, 0.55, s)) * minf(v, 1.0) - 0.20 * smoothstep(0.5, 0.85, s) * (1.0 - smoothstep(0.93, 1.0, s)) * minf(v, 1.2)
			_place_foot(i, q, lerp_angle(from_yaw[i], yaw, u), pitch * (1.0 - 0.5 * limp * i), false)
		knee_pole[i] = (Basis(Vector3.UP, (yaw + plant_yaw[i]) * 0.5 if absf(yaw - plant_yaw[i]) < 1.0 else yaw) * Vector3.FORWARD + yb.x * (0.06 if i == 1 else -0.06)).normalized()
	_gaze(dt, yaw)
	_arms(dt, v, run)


func _ankle_planted(i: int, fwd: Vector3) -> Vector3:
	var behind: float = (host.pos - plant[i]).dot(fwd)
	var p := clampf((behind - 0.16) / 0.42, 0.0, 1.0) * 0.75
	var f := Basis(Vector3.UP, plant_yaw[i]) * Vector3.FORWARD
	return plant[i] + f * (0.12 - 0.12 * cos(p) + 0.09 * sin(p)) + Vector3.UP * (0.025 + 0.085 * cos(p) + 0.12 * sin(p))


## The sole's middle under the ankle at q, heel raised by p about the ball of the foot.
func _place_foot(i: int, q: Vector3, yaw: float, p: float, _down: bool) -> void:
	var fb := Basis(Vector3.UP, yaw)
	var f := fb * Vector3.FORWARD
	if p > 0.0:
		foot[i] = Transform3D(fb * Basis(Vector3.RIGHT, -p), q + f * (0.12 - 0.12 * cos(p) + 0.09 * sin(p)) + Vector3.UP * (0.025 + 0.085 * cos(p) + 0.12 * sin(p)))
		toe_bend[i] = p
	else:
		foot[i] = Transform3D(fb * Basis(Vector3.RIGHT, -p), q + Vector3.UP * B.ANKLE_Y)
		toe_bend[i] = 0.0


## The head is a stabilised instrument: it ignores the body's sway and moves in quick, measured turns.
func _gaze(dt: float, yaw: float) -> void:
	hea.origin = che * Vector3(0, B.NECK_UP, 0)
	var ty := yaw + look_yaw
	var tp := look_pitch
	if look != Vector3.INF:
		var d := look - (hea.origin + Vector3.UP * 0.12)
		ty = atan2(-d.x, -d.z)
		tp = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.15, 0.7)
	# the neck turns 100 degrees each way
	var rel := clampf(wrapf(ty - yaw, -PI, PI), -1.75, 1.75)
	ty = yaw + rel
	var acc := 26.0 + 30.0 * alertness
	var want := clampf(wrapf(ty - head_yaw, -PI, PI) * 9.0, -look_rate, look_rate)
	_hv = move_toward(_hv, want, acc * dt)
	head_yaw += _hv * dt
	want = clampf((tp - head_pitch) * 8.0, -look_rate * 0.7, look_rate * 0.7)
	_pv = move_toward(_pv, want, acc * dt)
	head_pitch += _pv * dt
	head_yaw = yaw + clampf(wrapf(head_yaw - yaw, -PI, PI), -1.9, 1.9)
	hea.basis = Basis(Vector3.UP, head_yaw + _servo.y * 0.5) * Basis(Vector3.RIGHT, head_pitch + _servo.x * 0.5)


func _arms(dt: float, v: float, run: float) -> void:
	var ph := sin(phase * TAU + 0.5)
	_probe = move_toward(_probe, probe_to, dt * 2.6)
	for i in 2:
		_raise[i] = lerpf(_raise[i], arm_raise[i], 1.0 - exp(-dt * 5.0))
		var side := -1.0 if i == 0 else 1.0
		var sw := ph * side * (0.10 * minf(v, 1.7) + 0.12 * run)
		var r: float = _raise[i]
		var bend := 0.10 + 0.30 * run + 0.10 * alertness
		var local := B.SHOULDER * Vector3(side, 1, 1) + Vector3(side * 0.045, -0.585 + bend * 0.42, -bend * 0.62 - sw)
		var up := B.SHOULDER * Vector3(side, 1, 1) + Vector3(-side * 0.05, -0.26, -0.44)
		local = local.lerp(up, r)
		var wb := che.basis * Basis(Vector3.RIGHT, lerpf(bend * 1.1 + sw * 0.9, 1.45, r))
		var goal := che * local
		if hand_goal[i] != Vector3.INF:
			goal = hand[i].origin.lerp(hand_goal[i], 1.0 - exp(-dt * 11.0))
			var d := (goal - che * (B.SHOULDER * Vector3(side, 1, 1))).normalized()
			wb = _aim(d, che.basis.x)
		hand[i] = Transform3D(wb, goal)
		elbow_pole[i] = (che.basis * Vector3(side * 0.35, -0.25, 1.0)).normalized()


## Basis whose -Y points along d, X as close to x as possible.
static func _aim(d: Vector3, x: Vector3) -> Basis:
	var y := -d
	var z := x.cross(y)
	if z.length_squared() < 1e-6:
		z = Vector3.BACK
	z = z.normalized()
	return Basis(y.cross(z), y, z)


# ================================================================================================== limbs and bones

func _joint(a: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var d := t - a
	var l := clampf(d.length(), 0.08, l1 + l2 - 0.002)
	d = d.normalized()
	var c := (l1 * l1 + l * l - l2 * l2) / (2.0 * l)
	var h := sqrt(maxf(l1 * l1 - c * c, 0.0))
	var p := (pole - d * pole.dot(d)).normalized()
	return a + d * c + p * h


func _solve(dt: float) -> void:
	bone[B.PELVIS] = pel
	bone[B.CHEST] = che
	bone[B.HEAD] = hea
	var cb := che.basis
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var j := i * 3
		# leg
		var hip := pel * Vector3(B.HIP_X * side, 0, 0)
		var an: Vector3 = foot[i].origin
		var d := an - hip
		if d.length_squared() > REACH * REACH:
			an = hip + d.normalized() * REACH
			foot[i].origin = an
		var kn := _joint(hip, an, B.THIGH, B.SHIN, knee_pole[i])
		knee[i] = kn
		var x := (hip - an).cross(-knee_pole[i]).normalized()
		bone[B.THIGH_L + j] = Transform3D(_aim((kn - hip).normalized(), x), hip)
		bone[B.SHIN_L + j] = Transform3D(_aim((an - kn).normalized(), x), kn)
		bone[B.FOOT_L + j] = foot[i]
		bone[B.TOE_L + i] = Transform3D(foot[i].basis * Basis(Vector3.RIGHT, toe_bend[i]), foot[i] * B.TOE)
		# arm
		var sh := che * (B.SHOULDER * Vector3(side, 1, 1))
		var wr: Vector3 = hand[i].origin
		d = wr - sh
		if d.length() > B.UARM + B.FARM - 0.01:
			wr = sh + d.normalized() * (B.UARM + B.FARM - 0.01)
			hand[i].origin = wr
		var el := _joint(sh, wr, B.UARM, B.FARM, elbow_pole[i])
		elbow[i] = el
		x = (sh - wr).cross(elbow_pole[i]).normalized()
		bone[B.UARM_L + j] = Transform3D(_aim((el - sh).normalized(), x), sh)
		bone[B.FARM_L + j] = Transform3D(_aim((wr - el).normalized(), x), el)
		bone[B.HAND_L + j] = hand[i]
	bone[B.PROBE] = Transform3D(hand[0].basis, hand[0] * Vector3(0, -0.20 * _probe, 0))
	_bundle(dt)
	bone[B.DENT] = Transform3D(hea.basis, hea * Vector3(0, 0, 0.034 * dent))
	bone[B.OPTIC] = hea
	bone[B.BATTERY] = che
	bone[B.PLATE] = che
	bone[B.SPIN] = Transform3D(hea.basis * Basis(Vector3.UP, spin), hea * Vector3(0, 0.27, 0))
	bone[B.ANTENNA] = Transform3D(cb * Basis(Vector3.RIGHT, clampf(_dip_v * 0.05, -0.12, 0.12)), che * Vector3(-0.135, 0.40, 0.135))
	bone[B.DOOR] = Transform3D(cb * Basis(Vector3.UP, 1.9 * door), che * Vector3(0.075, 0.21, 0.168))
	if detail > 1:
		for i in 2:
			var side := -1.0 if i == 0 else 1.0
			var j := i * 3
			var k := i * 2
			_ram(B.KNEE_CYL_L + k, bone[B.THIGH_L + j] * Vector3(B.KNEE_RAM_TOP.x * side, B.KNEE_RAM_TOP.y - B.HIP_Y, B.KNEE_RAM_TOP.z),
				bone[B.SHIN_L + j] * Vector3(B.KNEE_RAM_END.x * side, B.KNEE_RAM_END.y - B.KNEE_Y, B.KNEE_RAM_END.z), bone[B.THIGH_L + j].basis.x)
			_ram(B.HIP_CYL_L + k, pel * Vector3(B.HIP_RAM_TOP.x * side, B.HIP_RAM_TOP.y - B.HIP_Y, B.HIP_RAM_TOP.z),
				bone[B.THIGH_L + j] * Vector3(0, B.HIP_RAM_END.y - B.HIP_Y, B.HIP_RAM_END.z), pel.basis.x)
			_ram(B.ELB_CYL_L + k, bone[B.UARM_L + j] * B.ELB_RAM_TOP,
				bone[B.FARM_L + j] * (B.ELB_RAM_END + Vector3(0, B.UARM, 0)), bone[B.UARM_L + j].basis.x)


func _ram(b: int, a: Vector3, e: Vector3, x: Vector3) -> void:
	var m := _aim((e - a).normalized(), x)
	bone[b] = Transform3D(m, a)
	bone[b + 1] = Transform3D(m, e)


func _rest_umb() -> Vector3:
	var t := bone[B.THIGH_R]
	var s := bone[B.SHIN_R]
	return (t * Vector3(0, -0.44, 0.165) + s * Vector3(0, 0.045, 0.165)) * 0.5


## The bundle behind the right knee: pushed out when the knee bends, and swinging a little late.
func _bundle(dt: float) -> void:
	var t := bone[B.THIGH_R]
	var s := bone[B.SHIN_R]
	var back := (t.basis.z + s.basis.z).normalized()
	var bend := 1.0 - t.basis.y.dot(s.basis.y)
	var want := (t * Vector3(0, -0.475, 0) + s * Vector3(0, 0.005, 0)) * 0.5 + back * (0.165 + 0.075 * minf(bend, 1.2))
	if dt <= 0.0 or dt > 0.06:
		_umb = want
		_umb_v = Vector3.ZERO
	else:
		var n := maxi(1, ceili(dt / 0.012))
		var h := dt / n
		for i in n:
			_umb_v += ((want - _umb) * 900.0 - _umb_v * 26.0) * h
			_umb += _umb_v * h
		var off := _umb - want
		if off.length_squared() > 0.0016:
			_umb = want + off.normalized() * 0.04
	var m := Basis(t.basis.x, (t.basis.y + s.basis.y).normalized(), back).orthonormalized()
	bone[B.UMB_C] = Transform3D(m, _umb)
	if not live:
		# every hose torn: the ends part
		bone[B.UMB_C] = Transform3D(m, _umb + t.basis.y * 0.02 + back * 0.05)
	if cut:
		var drop := t * Vector3(0.015, -0.36, 0.125) + Vector3.DOWN * 0.11
		_cut_a = _cut_a.lerp(drop, clampf(dt * 14.0, 0.0, 1.0)) if _cut_a.distance_squared_to(drop) < 0.09 else drop
		bone[B.UMB_A] = Transform3D(t.basis * Basis(Vector3.RIGHT, 0.3), _cut_a)
		var low := s * Vector3(-0.01, -0.13, 0.17)
		bone[B.UMB_B] = Transform3D(s.basis * Basis(Vector3.RIGHT, -0.9), low)
	else:
		bone[B.UMB_A] = bone[B.UMB_C]
		bone[B.UMB_B] = bone[B.UMB_C]


## Hand the bones to the renderer, relative to origin.
func commit(origin: Vector3, count: int) -> void:
	for i in count:
		var b := bone[i]
		if gone.has(i) or (i == B.ANTENNA and not antenna):
			RenderingServer.skeleton_bone_set_transform(skel, i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), b.origin - origin))
		else:
			RenderingServer.skeleton_bone_set_transform(skel, i, Transform3D(b.basis, b.origin - origin - b.basis * B.REST[i]))


# ================================================================================================== going down

## Pressure is gone on one side. kick is what the hit gives, m/s.
func fall(kick: Vector3) -> void:
	mode = FALL
	_fall_t = 0.0
	_twitch = 0.0
	_landed = false
	_acc = 0.0
	hand_goal = [Vector3.INF, Vector3.INF]
	pt[P_HL] = pel * Vector3(-B.HIP_X, 0, 0)
	pt[P_HR] = pel * Vector3(B.HIP_X, 0, 0)
	pt[P_SL] = che * (B.SHOULDER * Vector3(-1, 1, 1))
	pt[P_SR] = che * B.SHOULDER
	pt[P_HEAD] = hea * Vector3(0, 0.12, -0.02)
	pt[P_KL] = knee[0]
	pt[P_AL] = foot[0].origin
	pt[P_KR] = knee[1]
	pt[P_AR] = foot[1].origin
	pt[P_EL] = elbow[0]
	pt[P_WL] = hand[0].origin
	pt[P_ER] = elbow[1]
	pt[P_WR] = hand[1].origin
	_rods.resize(ROD.size())
	for i in ROD.size():
		_rods[i] = pt[ROD[i][0]].distance_to(pt[ROD[i][1]])
	var fwd := Basis(Vector3.UP, host.yaw) * Vector3.FORWARD
	var right := Basis(Vector3.UP, host.yaw).x
	var v: Vector3 = host.velocity + kick
	for i in 13:
		var high := clampf((pt[i].y - _base) / 1.6, 0.0, 1.1)
		var push := v * minf(high + 0.25, 1.0) + fwd * (1.15 * high) + right * (0.28 * high)
		if i == P_AL or i == P_AR:
			push = Vector3.ZERO
		pp[i] = pt[i] - push / 120.0
	# the ground it will land on: a plane through three soundings
	var a: Vector3 = host.ground(host.pos)[0]
	var b: Vector3 = host.ground(host.pos + fwd * 1.5 - right * 0.4)[0]
	var c: Vector3 = host.ground(host.pos + fwd * 1.5 + right * 0.4)[0]
	if absf(b.y - a.y) > 1.0: b.y = a.y
	if absf(c.y - a.y) > 1.0: c.y = a.y
	_plane = Plane((b - a).cross(c - a).normalized(), a)
	if _plane.normal.y < 0.0:
		_plane = -_plane


func _fall(dt: float) -> void:
	_acc = minf(_acc + dt, 0.12)
	while _acc >= 1.0 / 120.0:
		_acc -= 1.0 / 120.0
		_verlet(1.0 / 120.0)
	_from_points()
	if _fall_t > 3.2 and _twitch <= 0.0:
		mode = STILL


func _verlet(h: float) -> void:
	_fall_t += h
	var fwd := Basis(Vector3.UP, host.yaw) * Vector3.FORWARD
	var g := Vector3.DOWN * 9.81 * h * h
	var damp := 0.996 if not _landed else 0.93
	for i in 13:
		var p := pt[i]
		pt[i] = p + (p - pp[i]) * damp + g
		pp[i] = p
	# the arms come up to meet the ground, late
	if _fall_t > 0.22 and not _landed:
		for i: int in [P_WL, P_WR]:
			pt[i] += (fwd * 26.0 + Vector3.DOWN * 4.0) * h * h
	# keep it falling on its face: roll the shoulders level over the hips
	if not _landed:
		var tilt := pt[P_SL].y - pt[P_SR].y
		pt[P_SL].y -= tilt * 0.02
		pt[P_SR].y += tilt * 0.02
	if _twitch > 0.0:
		_twitch -= h
	for n in 5:
		for r in ROD.size():
			var a: int = ROD[r][0]
			var b: int = ROD[r][1]
			var d := pt[b] - pt[a]
			var l := d.length()
			if l < 1e-5:
				continue
			var e := d * ((l - _rods[r]) / l * 0.5)
			pt[a] += e
			pt[b] -= e
		# the good leg holds for a moment; the other folds at once
		if _fall_t < 0.55:
			_prop(P_HL, P_AL, REACH * lerpf(0.97, 0.6, _fall_t / 0.55))
		# knees only bend one way, and never fold flat
		_prop(P_HL, P_AL, 0.42)
		_prop(P_HR, P_AR, 0.42)
		_prop(P_SL, P_WL, 0.34)
		_prop(P_SR, P_WR, 0.34)
		_prop(P_HEAD, P_HL, 0.62)
		_prop(P_HEAD, P_HR, 0.62)
		for i in 13:
			var soft: float = 0.13 if i <= P_HEAD else 0.09
			var deep: float = _plane.distance_to(pt[i]) - FAT[i] + soft
			if deep < 0.0:
				if not _landed and i <= P_HEAD and i >= P_SL and _fall_t > 0.3:
					_landed = true
					host.crashed(pt[i])
				pt[i] -= _plane.normal * deep * 0.6
				var slide := pt[i] - pp[i]
				pp[i] += (slide - _plane.normal * slide.dot(_plane.normal)) * 0.35 + _plane.normal * slide.dot(_plane.normal) * 0.7


func _prop(a: int, b: int, least: float) -> void:
	var d := pt[b] - pt[a]
	var l := d.length()
	if l < least and l > 1e-4:
		var e := d * ((l - least) / l * 0.5)
		pt[a] += e
		pt[b] -= e


## A dead motor fires once.
func twitch(power: float) -> void:
	if mode == STILL:
		mode = FALL
	if mode != FALL or _fall_t < 1.2:
		return
	_twitch = 0.5
	var i: int = [P_KL, P_AL, P_WL, P_WR, P_EL, P_HEAD, P_AL, P_KL].pick_random()
	pp[i] -= Vector3(randf_range(-1, 1), randf_range(0.6, 1.6), randf_range(-1, 1)) * power * 0.011
	if randf() < 0.4:
		pp[P_AR] -= Vector3(randf_range(-1, 1), 0.5, randf_range(-1, 1)) * power * 0.006


func _from_points() -> void:
	var hips := (pt[P_HL] + pt[P_HR]) * 0.5
	var neck := (pt[P_SL] + pt[P_SR]) * 0.5
	var up := (neck - hips).normalized()
	var x := (pt[P_HR] - pt[P_HL]).normalized()
	x = (x - up * x.dot(up)).normalized()
	var pb := Basis(x, up, x.cross(up))
	pel = Transform3D(pb, hips)
	var xs := (pt[P_SR] - pt[P_SL]).normalized()
	xs = (xs - up * xs.dot(up)).normalized()
	var cb := Basis(xs, up, xs.cross(up))
	che = Transform3D(cb, neck - cb * Vector3(0, B.SHOULDER.y, 0))
	var no := che * Vector3(0, B.NECK_UP, 0)
	var hu := (pt[P_HEAD] - no)
	hu = (hu.normalized() * 0.7 + up * 0.6).normalized()
	var hx := (cb.x - hu * cb.x.dot(hu)).normalized()
	hea = Transform3D(Basis(hx, hu, hx.cross(hu)), no)
	head_yaw = host.yaw
	for i in 2:
		var hip := pel * Vector3(B.HIP_X * (-1.0 if i == 0 else 1.0), 0, 0)
		var kn := pt[P_KL + i * 2]
		var an := pt[P_AL + i * 2]
		foot[i] = Transform3D(_aim(((an - kn).normalized() * 0.75 - pb.z * 0.25 - up * 0.3).normalized(), pb.x), an)
		toe_bend[i] = 0.0
		var pole := kn - (hip + an) * 0.5
		var fr := -pb.z - up * 0.2
		knee_pole[i] = (pole.normalized() * minf(pole.length() * 12.0, 1.0) + fr * 0.25).normalized() if pole.dot(fr) > -0.02 else fr.normalized()
		var sh := che * (B.SHOULDER * Vector3(-1.0 if i == 0 else 1.0, 1, 1))
		var el := pt[P_EL + i * 2]
		var wr := pt[P_WL + i * 2]
		hand[i] = Transform3D(_aim((wr - el).normalized(), cb.x), wr)
		pole = el - (sh + wr) * 0.5
		elbow_pole[i] = pole.normalized() if pole.length() > 0.02 else cb.z


# ================================================================================================== getting up

func get_up(seconds := 3.4) -> void:
	_rise_t = 0.0
	_rise_len = seconds
	mode = RISE
	var up := pel.basis.y
	host.yaw = atan2(-up.x, -up.z)        # it lies face down, head first
	var yb := Basis(Vector3.UP, host.yaw)
	var c := pel.origin
	host.pos = Vector3(c.x, 0, c.z) + yb * Vector3(0, 0, -0.12)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var g: Array = host.ground(host.pos + yb.x * B.HIP_X * side)
		plant[i] = g[0] - Vector3(0, g[1], 0)
		sink[i] = g[1]
		plant_yaw[i] = host.yaw
		swing[i] = -1.0
	_base = (plant[0].y + plant[1].y) * 0.5
	host.pos.y = _base
	_key = {pel = pel, che = che, hea = hea, f0 = foot[0], f1 = foot[1], h0 = hand[0], h1 = hand[1]}
	head_yaw = host.yaw
	_dip = 0.0
	_dip_v = 0.0


func _rise(dt: float) -> void:
	_rise_t += dt / _rise_len
	var t := clampf(_rise_t, 0.0, 1.0)
	var yb := Basis(Vector3.UP, host.yaw)
	var o: Vector3 = Vector3(host.pos.x, _base, host.pos.z)
	# each stage with a pause in it: it checks a joint before it trusts it
	var a := smoothstep(0.02, 0.26, t)      # hands under the shoulders, push
	var b := smoothstep(0.32, 0.58, t)      # left knee under, right foot forward
	var c := smoothstep(0.66, 0.97, t)      # stand
	var shake := sin(_t * 61.0) * 0.006 * (1.0 - c) * (a + 0.2)
	var kneel_all := Transform3D(yb * Basis(Vector3.RIGHT, -1.12), o + yb * Vector3(0.0, 0.50, 0.10))
	var kneel_one := Transform3D(yb * Basis(Vector3.RIGHT, -0.62), o + yb * Vector3(-0.03, 0.60, 0.06))
	var stood := Transform3D(yb * Basis(Vector3.RIGHT, -0.03), o + yb * Vector3(0, 0.99, 0))
	pel = _key.pel.interpolate_with(kneel_all, a).interpolate_with(kneel_one, b).interpolate_with(stood, c)
	pel.origin.x += shake
	var cb := pel.basis * Basis(Vector3.RIGHT, lerpf(0.0, 0.18, a) * (1.0 - c))
	che = Transform3D(cb, pel * Vector3(0, B.WAIST_UP, 0))
	hea.origin = che * Vector3(0, B.NECK_UP, 0)
	var hb: Basis = _key.hea.basis.orthonormalized().slerp((yb * Basis(Vector3.RIGHT, -0.35)).orthonormalized(), smoothstep(0.1, 0.4, t))
	hea.basis = hb.slerp(yb, c)
	head_pitch = 0.0
	# feet: drawn up under the body, then planted
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var key: Transform3D = _key.f0 if i == 0 else _key.f1
		var tucked := Transform3D(yb * Basis(Vector3.RIGHT, -1.0), o + yb * Vector3(B.HIP_X * side, 0.14, 0.42))
		var set_down := Transform3D(Basis(Vector3.UP, plant_yaw[i]), plant[i] + Vector3.UP * B.ANKLE_Y)
		if i == 1:
			var mid := key.interpolate_with(tucked, a).interpolate_with(set_down, b)
			mid.origin.y += sin(PI * b) * 0.10
			foot[i] = mid
		else:
			var mid := key.interpolate_with(tucked, a).interpolate_with(set_down, smoothstep(0.70, 0.90, t))
			foot[i] = mid
		knee_pole[i] = (yb * Vector3(side * 0.1, -0.5 * (1.0 - c), -1.0)).normalized()
		toe_bend[i] = 0.0
		var hk: Transform3D = _key.h0 if i == 0 else _key.h1
		var down := o + yb * Vector3(0.27 * side, 0.02, -0.50)
		var hang := che * (B.SHOULDER * Vector3(side, 1, 1) + Vector3(side * 0.045, -0.54, -0.06))
		var w := hk.origin.lerp(down, a).lerp(hang, smoothstep(0.50, 0.85, t) if i == 0 else smoothstep(0.60, 0.92, t))
		hand[i] = Transform3D(_aim((w - che * (B.SHOULDER * Vector3(side, 1, 1))).normalized(), cb.x), w)
		elbow_pole[i] = (che.basis * Vector3(side * 0.7, 0.1, 1.0)).normalized()
	if t >= 1.0:
		mode = WALK
		_lean = 0.0
		_crouch = 0.0
		_lat = 0.0
		_lat_v = 0.0


func done_rising() -> bool:
	return mode == WALK


func umbilical() -> Vector3:
	return bone[B.UMB_C].origin


func dome() -> Vector3:
	return hea * Vector3(0, 0.27, 0)
