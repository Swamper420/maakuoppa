extends RefCounted
## Geometry of the Mättääjä-3000, in its own frame: origin in the middle of the grip, bolt flies along -Z.
## The shader bends the ski with the same formula, so the numbers here and in shaders/arms.gdshader belong together.

const AXIS_Y := 0.088                       # height of the bolt axis over the grip
const LATCH_Z := -0.035                     # where the string sits when it is spanned
const DRAW := 0.40                          # travel of the string from brace to latch
const BRACE_Z := LATCH_Z - DRAW
const PROD := Vector3(0, 0.0625, -0.525)    # middle of the ski, at its neutral line
const CANT := 0.10                          # the prod leans back so the string rides lightly on the table
const FIXED := 0.045                        # half of the lashed, unbending middle
const LIMB := 0.385                         # bending length from there to the string notch
const TILLER := 1.15                        # curvature grows outwards
const STRING := 0.4311                      # half length of the string
const BOLT_LENGTH := 0.52
const SEAT := Vector3(0, AXIS_Y, LATCH_Z - 0.004 - BOLT_LENGTH * 0.5)   # middle of a bolt in the groove
const TIP_BEHIND := 0.010                   # the string leaves the belly of the ski, not its neutral line
const BREAK_AT := 0.13                      # where it splits, metres from the middle of the bending part

const GX := [0.0694318442, 0.3300094782, 0.6699905218, 0.9305681558]
const GW := [0.1739274226, 0.3260725774, 0.3260725774, 0.1739274226]
const STEPS := 72
const MAX_TRAVEL := DRAW * 1.15

static var _table := PackedFloat32Array()


## Point at length s along the bending part: (sideways, backwards), for an end slope of theta.
static func arc(s: float, theta: float) -> Vector2:
	var p := Vector2.ZERO
	for i in 4:
		var a: float = theta * pow(GX[i] * s / LIMB, TILLER)
		p += Vector2(cos(a), sin(a)) * float(GW[i]) * s
	return p


## End slope of the limbs for a string travel.
static func bend(travel: float) -> float:
	if _table.is_empty():
		_build()
	var f := clampf(travel / MAX_TRAVEL, 0.0, 1.0) * STEPS
	var i := mini(int(f), STEPS - 1)
	return lerpf(_table[i], _table[i + 1], f - i)


## Where the string leaves the ski, side -1 or 1, in the bow's frame.
static func tip(theta: float, side: float) -> Vector3:
	var p := arc(LIMB, theta)
	var n := Vector2(-sin(theta), cos(theta)) * TIP_BEHIND
	return prod_frame() * Vector3(side * (FIXED + p.x + n.x), 0, p.y + n.y)


static func prod_frame() -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, CANT), PROD)


## The string dips from the notches of the ski to the table and back.
static func nock(travel: float) -> Vector3:
	return Vector3(0, AXIS_Y - 0.004 * smoothstep(0.985, 1.0, travel / DRAW), BRACE_Z + travel)


static func _build() -> void:
	_table.resize(STEPS + 1)
	for i in STEPS + 1:
		var n := nock(0.0) + Vector3(0, 0, MAX_TRAVEL * i / STEPS)
		var lo := 0.0
		var hi := 2.4
		for k in 26:
			var m := (lo + hi) * 0.5
			var t := tip(m, 1.0)
			# straight string from the tip to the nock point: too long means the ski must bend more
			if t.distance_to(n) > STRING: lo = m
			else: hi = m
		_table[i] = lo
