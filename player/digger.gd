extends RefCounted
## Snow by hand: clawing it out, finding what lies on the soil, and pulling it over himself.

const STROKE_BURY := 1.0 / 8.0
const LARDER := 0.50             # nobody has to dig deeper than this for food: the shrubs stand up into the snow
const NEED := 0.45               # metres of snow it takes to disappear

var player: CharacterBody3D
var land: RefCounted
var buried := 0.0
var strokes := 0                 # for the tally

var _said := -1.0
var _goal := 0.0
var _in := [false, false]
var _from := [Vector3.ZERO, Vector3.ZERO]
var _path := [0.0, 0.0]
var _took := [0.0, 0.0]
var _pull := [0.0, 0.0]
var _tick := [0.0, 0.0]


## How soft it is to the hand: 1 powder .. 0 nothing to dig.
func soft(p: Vector3) -> float:
	if land.depth(p.x, p.z) < 0.03: return 0.0
	match land.surface(p):
		&"snow": return 1.0
		&"crust": return 0.55
		&"moss": return 0.8
	return 0.0


## A whole stroke at once (assisted digging and bots). Returns the depth now missing.
func stroke(hand: int, at: Vector3, toward: Vector3, amount := 1.0) -> float:
	var k := soft(at) * amount
	if k <= 0.0:
		Events.hand_contact.emit(hand, land.surface(at), 1.0, at)
		return 0.0
	var take := 0.115 * k
	var d: float = land.dig(at, 0.19, take)
	_done(hand, at, toward, d, take)
	return d


func _done(hand: int, at: Vector3, toward: Vector3, d: float, take: float) -> void:
	strokes += 1
	at.y = land.top(at.x, at.z) - d
	Events.snow_dug.emit(at, hand, d, take)
	Events.noise.emit(at, 7.0 * (1.3 if land.surface(at) == &"crust" else 1.0), &"dig")
	player.body.wet(clampf(take * 9.0, 0.0, 1.0))
	player.effort_pulse(0.55, 0.7)
	player.throw_snow(at + Vector3(0, 0.05, 0), toward, take)
	uncover(at)


## VR: the hand moves through the snow and takes away what it really moved.
func claw(hand: int, palm: Transform3D, vel: Vector3, delta: float) -> bool:
	var p := palm.origin - palm.basis.y * 0.02 - palm.basis.z * 0.05       # the fingers do the work
	var surf: float = land.surface_y(p.x, p.z); var deep := surf + 0.015 - p.y
	var speed := vel.length()
	if deep <= 0.0 or deep > 0.6:
		if _in[hand]: _end(hand, p, vel)
		return false
	var k := soft(p)
	if not _in[hand]:
		_in[hand] = true; _from[hand] = p; _path[hand] = 0.0; _took[hand] = 0.0
		Events.hand_contact.emit(hand, land.surface(p), speed, p)
		player.haptic(hand, clampf(0.2 + speed * 0.25, 0.0, 1.0), 0.03)
	if k <= 0.0: return true
	if speed > 0.25:
		# a scooping hand moves palm or fingertips first, an edgewise one just slices
		var scoop := maxf(absf(palm.basis.y.dot(vel.normalized())), 0.35)
		_path[hand] += speed * delta
		_tick[hand] -= speed * delta
		if _tick[hand] <= 0.0:            # grains giving way, one tick per centimetre and a half
			_tick[hand] = randf_range(0.010, 0.022)
			player.haptic(hand, clampf((0.16 + 0.9 * deep) * (0.6 + 0.4 * randf()) * (1.4 if k < 0.7 else 1.0), 0.0, 0.9), 0.012)
		var part := scoop * k * minf(deep + 0.03, 0.10) * speed * delta / 0.30
		if part > 0.0:
			_took[hand] += part
			land.dig(p, 0.12, part)
		if p.distance_to(_from[hand]) > 0.42: _end(hand, p, vel); return true
	elif _path[hand] > 0.10: _end(hand, p, vel)
	return true


func _end(hand: int, p: Vector3, vel: Vector3) -> void:
	_in[hand] = false
	if _took[hand] > 0.012:
		var d: float = land.hole(_from[hand].lerp(p, 0.5))
		_done(hand, _from[hand].lerp(p, 0.5), vel.normalized() if vel.length() > 0.3 else player.flat_dir() * -1.0, d, minf(_took[hand], 0.16))
	_took[hand] = 0.0; _path[hand] = 0.0


## Berries and moss on the soil under a finished hole become real things.
func uncover(at: Vector3) -> void:
	for f: Dictionary in Game.ask(Game.world, &"forage_near", [at, 0.42], []):
		var pos: Vector3 = f.pos
		# The shrubs stand a hand's breadth above the soil and spread as wide: the hole need not be dug to the bottom,
		# nor exactly there. What he uncovers lies where he dug.
		var way := Vector3(at.x - pos.x, 0, at.z - pos.z); var open := false
		for k in 3:
			var p := pos + way.limit_length(0.13 * k)
			var need: float = land.depth(p.x, p.z); need = minf(need - maxf(0.14, need * 0.28), LARDER)
			if land.hole(p) >= need:
				pos = Vector3(p.x, pos.y, p.z); open = true
				break
		if not open: continue
		if not Game.ask(Game.world, &"take_forage", [f.id], false): continue
		# the last of it crumbles away by itself: a bowl wide enough to see into and to reach into, not a shaft
		land.stamp(pos, 0.44, land.hole(pos))
		player.throw_snow(Vector3(pos.x, land.surface_y(pos.x, pos.z) + 0.08, pos.z), player.flat_dir() * -1.0, 0.05)
		var kind: StringName = f.kind; var n := clampi(roundi(float(f.get("amount", 1))), 1, 4)
		for q in n:
			var a := q * 2.4 + float(f.id); var o := Vector3(cos(a), 0, sin(a)) * (0.0 if n == 1 else 0.075)
			# on top of what snow is left there, never under it
			var y: float = maxf(pos.y, land.top(pos.x + o.x, pos.z + o.z) - land.hole(pos + o)) + 0.03
			Game.ask(Game.arms, &"spawn_item", [kind, Transform3D(Basis(Vector3.UP, a), Vector3(pos.x + o.x, y, pos.z + o.z)), {forage = true}])
		Events.forage_found.emit(kind, pos)


# ---------------------------------------------------------------- burying
func can_bury() -> bool:
	var p := player.global_position
	return player.stance == Defs.Stance.PRONE and not player.in_dugout and land.depth(p.x, p.z) >= NEED and soft(p) > 0.4


func bury(amount := 1.0) -> bool:
	if not can_bury(): return false
	_goal = minf(_goal + STROKE_BURY * amount, 1.0)
	player.body.wet(0.35 * amount)
	player.effort_pulse(0.35, 0.6)
	var p := player.global_position
	Events.noise.emit(p, 4.0, &"dig")
	# what he drags in ends on his back and legs, never in front of his eyes
	var f: Vector3 = player.flat_dir(); var side := f.cross(Vector3.UP) * (0.16 if strokes % 2 == 0 else -0.16)
	strokes += 1
	land.pile(p - f * (0.42 + 0.17 * float(strokes % 5)) + side, 0.34, 0.055 * amount)
	var at := p + f * 0.35 + side * 2.0
	land.dig(at, 0.16, 0.03 * amount)
	at.y = land.surface_y(at.x, at.z) + 0.06
	player.throw_snow(at, -f, 0.06)
	return true


## VR: a hand dragging through the top of the snow toward the chest.
func drag(hand: int, palm: Vector3, vel: Vector3, delta: float) -> bool:
	if not can_bury(): _pull[hand] = 0.0; return false
	var chest: Vector3 = player.chest_position(); var to := chest - palm; to.y = 0.0
	var toward := vel.dot(to.normalized()) if to.length() > 0.05 else 0.0
	var low: bool = palm.y < land.surface_y(palm.x, palm.z) + 0.14
	if low and toward > 0.35 and to.length() < 1.1:
		_pull[hand] += toward * delta
		if randf() < delta * 40.0: player.haptic(hand, 0.25 + 0.3 * randf(), 0.014)
		if _pull[hand] > 0.26: _pull[hand] = -0.10; bury()
		return true
	_pull[hand] = move_toward(_pull[hand], 0.0, delta * 0.5)
	return false


func update(delta: float, speed: float) -> void:
	if _goal > 0.0:
		if player.stance != Defs.Stance.PRONE: _goal = maxf(_goal - delta * 3.0, 0.0)
		elif speed > 0.08: _goal = maxf(_goal - delta * (0.4 + speed * 2.0), 0.0)
	buried = move_toward(buried, _goal, delta * (0.45 if _goal > buried else 3.0))
	if absf(buried - _said) > 0.03 or (buried != _said and (buried == 0.0 or buried == 1.0)):
		_said = buried; Events.buried_changed.emit(buried)


func reset(v := 0.0) -> void:
	_goal = v; buried = v; _in = [false, false]; _path = [0.0, 0.0]; _took = [0.0, 0.0]; _pull = [0.0, 0.0]; _tick = [0.0, 0.0]
