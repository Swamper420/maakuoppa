extends RefCounted
## What the machines can know. One snapshot of Pekka per frame, and the honest sums that turn it into evidence.
## Nothing outside this file may read the player's position to decide where a machine goes.

const LIDAR_RANGE := 60.0
const SIZE := [1.0, 0.62, 0.33]          # what a lidar gets back from a man, by stance
const HEAT_FLOOR := 0.12
const HEAT_RATE := 0.40                  # certainty per second at 0.6 and 25 m

var here := false                        # there is somebody to look for
var head := Vector3.ZERO
var chest := Vector3.ZERO
var feet := Vector3.ZERO
var stance := 0
var buried := 0.0
var still := 0.0
var heat := 0.0
var noise := 0.0
var inside := false
var sealed := 0.0
var temperature := -14.0
var wind := Vector3.ZERO
var sharp := 1.0                         # difficulty
var tracks := true
var canopy := 0.0

var _sight := false
var _canopy := false
var _far := Vector3.INF


func refresh() -> void:
	var p := Game.player
	here = p != null and p.has_method("head_position")
	_sight = Game.world != null and Game.world.has_method("sight")
	_canopy = Game.world != null and Game.world.has_method("canopy")
	sharp = float(Defs.difficulty().senses)
	tracks = bool(Settings.value("game/tracks"))
	temperature = Game.ask(Game.atmosphere, &"temperature", [], -14.0)
	if not here:
		return
	head = p.head_position()
	chest = p.chest_position()
	feet = p.feet_position()
	stance = int(p.stance)
	buried = p.buried()
	still = p.stillness()
	heat = p.heat_signature()
	noise = p.noise_level()
	inside = bool(p.in_dugout)
	sealed = float(Game.ask(Game.camp, &"sealed", [], 1.0)) if inside else 0.0
	wind = Game.ask(Game.atmosphere, &"wind_at", [chest], Vector3.ZERO)
	if not p.alive:
		here = false
	if _far == Vector3.INF or _far.distance_squared_to(head) > 0.25:
		_far = head
		canopy = clampf(Game.world.canopy(head), 0.0, 1.0) if _canopy else 0.0


func sight(from: Vector3, to: Vector3) -> float:
	return Game.world.sight(from, to) if _sight else 1.0


# ---------------------------------------------------------------- lidar: shape

## The size of what comes back, before distance: 1 is a man standing in the open and moving.
func shape(from: Vector3) -> float:
	if not here or buried > 0.88:
		return 0.0
	var s: float = SIZE[stance]
	s *= pow(1.0 - buried, 1.2)
	s *= lerpf(1.0, 0.75, still)
	if inside:
		# only what shows through an open hatch or shutter
		s *= 0.35 * (1.0 - sealed)
	if s < 0.01 or from.distance_to(chest) > LIDAR_RANGE * s * sharp:
		return 0.0
	var e := 0.35 * sight(from, head) + 0.45 * sight(from, chest) + 0.20 * sight(from, feet + Vector3(0, 0.2, 0))
	# foliage thins the return, it does not hide the shape: 0.57, the forest at 25 m, still gives three quarters
	return s * sqrt(e)


## One pass of the fan over him: 0 nothing, 1 beyond doubt.
func lidar(from: Vector3) -> float:
	var s := shape(from)
	if s <= 0.0:
		return 0.0
	var reach := LIDAR_RANGE * s * sharp
	return clampf((reach - from.distance_to(chest)) / (reach * 0.55), 0.0, 1.0)


# ---------------------------------------------------------------- sound

## How clearly a noise is heard at `ear`: 0 not at all .. 1 beside it. `keen` > 1 for a unit that stands and listens.
func hear(ear: Vector3, pos: Vector3, radius: float, keen := 1.0) -> float:
	var d := ear.distance_to(pos)
	var w := wind.length()
	var r := radius * keen * sqrt(sharp)
	if w > 0.3 and d > 0.5:
		# wind covers sound, and carries what is left of it downwind
		r *= clampf(1.0 - w * 0.055, 0.35, 1.0) * (1.0 + 0.25 * wind.dot((ear - pos) / d) / maxf(w, 1.0))
	if d >= r:
		return 0.0
	return 1.0 - d / r


# ---------------------------------------------------------------- heat

## Snow at -34 is a darker background than snow at -11.
func contrast() -> float:
	return clampf(1.0 + (-14.0 - temperature) * 0.0175, 0.85, 1.4)


## What a thermal camera at `from` makes of him, before distance.
func warmth(from: Vector3) -> float:
	if not here:
		return 0.0
	var h := heat * (1.0 - 0.75 * canopy)
	if inside:
		h = maxf(heat, 0.35) * (1.0 - sealed) * 0.8
	if h < HEAT_FLOOR:
		return 0.0
	h *= contrast()
	if sight(from, head if stance == 0 else chest + Vector3(0, 0.15, 0)) < 0.02:
		return 0.0
	return h


## Certainty gained per second.
func heat_rate(vis: float, distance: float) -> float:
	if vis < HEAT_FLOOR:
		return 0.0
	var near := clampf(25.0 / maxf(distance, 8.0), 0.3, 1.8)
	return HEAT_RATE * (vis - HEAT_FLOOR) / (0.6 - HEAT_FLOOR) * near * near * sharp
