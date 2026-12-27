extends RefCounted
## Ballistics of a pine bolt: gravity and quadratic drag against the moving air. Deterministic.

const G := Vector3(0, -9.81, 0)
const DRAG := 0.0026            # 1/m: ½ ρ Cd A / m for 60 g, 12 mm, bark vanes, air at −20 °C
const MASS := 0.06
const SUBSTEP := 1.0 / 180.0


static func accel(vel: Vector3, wind: Vector3) -> Vector3:
	var rel := vel - wind
	return G - rel * rel.length() * DRAG


## Velocity after dt (midpoint). The matching displacement is (old + new) / 2 · dt.
static func advance(vel: Vector3, wind: Vector3, dt: float) -> Vector3:
	return vel + accel(vel + accel(vel, wind) * dt * 0.5, wind) * dt


## Angle in radians the bolt has fallen below the groove line at this distance.
static func drop_angle(speed: float, distance: float) -> float:
	var v := Vector3(0, 0, -speed)
	var p := Vector3.ZERO
	while -p.z < distance and v.z < -1.0:
		var w := advance(v, Vector3.ZERO, SUBSTEP)
		p += (v + w) * 0.5 * SUBSTEP
		v = w
	return atan2(-p.y, maxf(-p.z, 0.01))
