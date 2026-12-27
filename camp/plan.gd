extends RefCounted
## Dimensions of the maakuoppa, in the frame of site "dugout": origin on the snow surface above the middle of the room,
## -Z is where the slit looks. Shared by the collision, the handles and tools/bake.gd, so that all three agree.

const FLOOR := -1.75
const HX := 1.5
const HZ := 1.7
# ceiling: underside of the roof poles, a lean-to that rises towards the slit
const CEIL_BACK := 0.08
const CEIL_FRONT := 0.26
# snow on the roof
const HUMP_BACK := 0.44
const HUMP_FRONT := 0.60
const SKIRT := 1.7             # how far the mound runs out beyond the walls
const EDGE := Rect2(-3.0, -3.0, 6.0, 8.0)     # World's land is level again from here on (x, z)
# way in
const RAMP_END := 3.9
const PASS_HX := 0.56          # half width of the passage and the opening
const OPEN_Z := 1.95           # inner edge of the opening
const LID_A := Vector2(0.42, 1.93)    # y, z of the lid's plane at its inner edge
const LID_B := Vector2(0.08, 3.95)    # and at its outer edge
const LID_HX := 0.62
const LID_OPEN := 1.92         # rad, leaning on the mound
# slit
const SLIT_HX := 0.50
const SLIT_LOW := -0.07
const SLIT_HIGH := 0.19
const WALL := 0.22
const STEP_H := 0.24           # firing step under the slit
const STEP_Z := -1.18
# furniture
const BENCH := AABB(Vector3(0.90, FLOOR, -0.98), Vector3(0.60, 0.84, 1.62))
const BUNK := AABB(Vector3(-1.5, FLOOR, -0.72), Vector3(0.74, 0.46, 1.98))
const SHELF := AABB(Vector3(0.62, FLOOR + 0.45, 1.44), Vector3(0.86, 1.12, 0.26))
const LED := Vector3(0.62, -0.06, -0.28)


static func ceiling(z: float) -> float:
	return remap(clampf(z, -HZ, HZ), HZ, -HZ, CEIL_BACK, CEIL_FRONT)


static func lid_y(z: float) -> float:
	return remap(z, LID_A.y, LID_B.y, LID_A.x, LID_B.x)


## Snow surface of the mound above the surrounding land. World leaves the land open out to EDGE; the mound covers all of it
## and dives under the land just beyond.
static func hump(x: float, z: float) -> float:
	var top := remap(clampf(z, -HZ, OPEN_Z), OPEN_Z, -HZ, HUMP_BACK, HUMP_FRONT)
	if z > OPEN_Z:
		top = lid_y(minf(z, LID_B.y)) + 0.02
	var out := Vector2(maxf(absf(x) - (HX if z < OPEN_Z else 0.85), 0.0), maxf(-z - 1.9, z - LID_B.y + 0.25)).max(Vector2.ZERO)
	var k := clampf(out.length() / SKIRT, 0.0, 1.0)
	var y := top * (1.0 - k * k * (3.0 - 2.0 * k))
	# never level, and lower over the middle where the poles have sagged
	y += (0.035 * sin(x * 2.3 + z * 1.1) + 0.025 * sin(z * 3.1 - x * 1.7 + 0.8)) * (1.0 - k)
	y -= 0.05 * exp(-(x * x + z * z) * 0.8)
	# the embrasure in front of the slit
	var wide := lerpf(0.62, 1.25, clampf((-z - 1.7) / 1.6, 0.0, 1.0))
	if z < -1.72:
		y = lerpf(0.0, y, smoothstep(wide, wide + 0.42, absf(x)))
	var over := maxf(absf(x) - EDGE.end.x, maxf(EDGE.position.y - z, z - EDGE.end.y))
	return maxf(y, 0.015) - 0.10 * smoothstep(-0.05, 0.45, over)


static func in_opening(x: float, z: float) -> bool:
	return absf(x) < PASS_HX and z > OPEN_Z and z < LID_B.y


## Positions from..to about `step` apart that always include `at`.
static func cuts(from: float, to: float, step: float, at: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var stops: Array = [from] + at + [to]
	for i in stops.size() - 1:
		var n := maxi(1, int(ceil((stops[i + 1] - stops[i]) / step)))
		for k in n:
			out.append(lerpf(stops[i], stops[i + 1], k / float(n)))
	out.append(to)
	return out
