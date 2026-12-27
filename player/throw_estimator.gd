extends RefCounted
## Release velocity of a thrown object from a ring buffer of controller poses.
##
## People open their fingers 20-80 ms after the hand was fastest, and tracking noise makes any
## single-frame difference useless. So: find the moment of peak hand speed inside a short window
## before release, fit a cubic to the grip positions around that moment (a small
## Savitzky-Golay filter with real timestamps), and read the velocity there. The spin of the
## hand is fitted the same way and added through the lever arm between grip and ball.

const CAP := 32
const PEAK_WINDOW := 0.13      # s before release in which the fastest moment may lie
const GENTLE := 0.9            # m/s: below this it is a drop, use the plain current velocity

var _p := PackedVector3Array()
var _q: Array[Quaternion] = []
var _t := PackedFloat64Array()
var _n := 0
var _head := 0                 # next write slot

var peak_speed := 0.0          # info about the last estimate, for tests and haptics
var angular := Vector3.ZERO


func _init() -> void:
	_p.resize(CAP); _t.resize(CAP); _q.resize(CAP)
	for i in CAP: _q[i] = Quaternion.IDENTITY


func clear() -> void:
	_n = 0


func add(pos: Vector3, rot: Quaternion, t: float) -> void:
	if _n > 0:
		var last := (_head - 1 + CAP) % CAP
		if t <= _t[last] + 0.0005:   # same tracker sample seen twice
			return
		if t - _t[last] > 0.25 or pos.distance_to(_p[last]) > 1.0:   # tracking loss
			_n = 0
	_p[_head] = pos; _q[_head] = rot; _t[_head] = t
	_head = (_head + 1) % CAP
	_n = mini(_n + 1, CAP)


## 0 = newest
func _i(age: int) -> int:
	return (_head - 1 - age + CAP * 2) % CAP


const TS := 0.04   # time unit of the fit, keeps the normal equations well conditioned
var _c1 := Vector3.ZERO; var _c2 := Vector3.ZERO; var _c3 := Vector3.ZERO   # fitted polynomial
var _m := PackedFloat64Array()


## Least-squares polynomial (cubic when there is enough data) through samples of age a0..a1,
## time measured from `at`. Fills _c1.._c3; returns the velocity at `at`.
func _fit(a0: int, a1: int, at: float, lever: Vector3) -> Vector3:
	var n := a1 - a0 + 1
	_c1 = Vector3.ZERO; _c2 = Vector3.ZERO; _c3 = Vector3.ZERO
	if n < 2:
		return Vector3.ZERO
	var deg := 3 if n >= 6 else (2 if n >= 4 else 1)
	var c := _p[_i(a0)]
	var s := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var r := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for a in range(a0, a1 + 1):
		var k := _i(a); var x := (_t[k] - at) / TS; var y := _p[k] - c + _q[k] * lever; var xp := 1.0
		for j in deg * 2 + 1:
			s[j] += xp
			if j <= deg: r[j] += y * xp
			xp *= x
	# Gaussian elimination on the (deg+1)^2 Hankel matrix
	var m := deg + 1
	_m.resize(m * m)
	for i in m:
		for j in m: _m[i * m + j] = s[i + j]
	for i in m:
		var piv := _m[i * m + i]
		if absf(piv) < 1e-12:
			return Vector3.ZERO
		for k in range(i + 1, m):
			var f := _m[k * m + i] / piv
			for j in range(i, m): _m[k * m + j] -= f * _m[i * m + j]
			r[k] -= r[i] * f
	for i in range(m - 1, -1, -1):
		for j in range(i + 1, m): r[i] -= r[j] * _m[i * m + j]
		r[i] /= _m[i * m + i]
	_c1 = r[1]
	if deg > 1: _c2 = r[2]
	if deg > 2: _c3 = r[3]
	return _c1 / TS


func _vel_at(x: float) -> Vector3:
	return (_c1 + _c2 * (2.0 * x) + _c3 * (3.0 * x * x)) / TS


## Velocity of the point `lever` (grip-local) in the space the samples were added in.
## frames = throw/smoothing. release_t = now.
func estimate(lever: Vector3, frames: int, release_t: float) -> Vector3:
	peak_speed = 0.0
	if _n < 2:
		return Vector3.ZERO
	var w := clampi(frames, 2, _n)
	var half := w / 2
	# Coarse pass: chord speed over the window centred on every sample
	var best := 0; var best_v := 0.0
	for a in range(0, _n):
		if release_t - _t[_i(a)] > PEAK_WINDOW:
			break
		var lo := maxi(a - half, 0); var hi := mini(lo + maxi(w - 1, 1), _n - 1)
		if hi == lo:
			break
		var ka := _i(lo); var kb := _i(hi)
		var v := ((_p[ka] + _q[ka] * lever) - (_p[kb] + _q[kb] * lever)).length() / maxf(_t[ka] - _t[kb], 1e-4)
		if v > best_v * 1.01:   # prefer the later moment when speeds tie
			best_v = v; best = a
	# Fit a curve through a few more samples than the smoothing window: it has to beat noise and
	# still follow the arc. Then slide along it to the fastest instant between the frames.
	# Fast throws curve quickly, so they get a short window; slow lobs a long one.
	var win := clampf(0.85 / maxf(best_v, 0.1), 0.052, 0.17) * lerpf(1.0, frames / 5.0, 0.6)
	var tb := _t[_i(best)]
	var lo2 := best; var hi2 := best
	while true:
		var can_lo := lo2 > 0 and _t[_i(lo2 - 1)] - tb <= win * 0.5
		var can_hi := hi2 < _n - 1 and (_t[_i(lo2)] - _t[_i(hi2 + 1)] <= win or hi2 - lo2 < 5)
		if can_lo: lo2 -= 1
		if can_hi: hi2 += 1
		if not (can_lo or can_hi): break
	var at := _t[_i(best)]
	var vel := _fit(lo2, hi2, at, lever)
	var top := vel.length_squared(); var x_end := (release_t - at) / TS
	var ended := false; var best_x := 0.0
	for k in range(-7, 8):
		var x := k * 0.04 * win / TS
		if x > x_end + 0.001:
			ended = true; break
		var vv := _vel_at(x); var l2 := vv.length_squared()
		if l2 > top:
			top = l2; vel = vv; best_x = x
	if ended and best_x > x_end - 0.05 * win / TS:
		# still accelerating at release: the direction extrapolates well, the speed overshoots
		vel = vel.normalized() * _vel_at(best_x - 0.011 / TS).length()
	if vel.length() < GENTLE:
		vel = _fit(0, mini(w - 1, _n - 1), _t[_i(0)], lever)
	peak_speed = vel.length()
	angular = _spin(lo2, hi2)
	return vel


## Mean angular velocity over the samples (rad/s, same space).
func _spin(a0: int, a1: int) -> Vector3:
	var ka := _i(a0); var kb := _i(a1); var dt := _t[ka] - _t[kb]
	if dt < 1e-4:
		return Vector3.ZERO
	var d := (_q[ka] * _q[kb].inverse()).normalized()
	if d.w < 0.0: d = -d
	var ang := d.get_angle()
	return d.get_axis() * ang / dt if ang > 1e-4 else Vector3.ZERO


## Smoothed current velocity (shield swings, arm-swing walking, aim arc).
func current(lever: Vector3 = Vector3.ZERO, frames := 4) -> Vector3:
	if _n < 2:
		return Vector3.ZERO
	return _fit(0, mini(clampi(frames, 2, 3) if frames < 4 else frames, _n) - 1, _t[_i(0)], lever) if frames < 4 else _line(mini(frames, _n), lever)


func _line(n: int, lever: Vector3) -> Vector3:
	var a := _i(0); var b := _i(n - 1)
	return ((_p[a] + _q[a] * lever) - (_p[b] + _q[b] * lever)) / maxf(_t[a] - _t[b], 1e-4)
