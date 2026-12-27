extends RefCounted
## What Player needs to know about the ground, from World and Atmosphere when they are there, with a small stand-in
## (flat snow, a coarse grid of holes) so that the module also runs alone.

const CELL := 0.1

var fallback_depth := 0.6                # snow on the stand-in land
var in_dugout := false                  # kept by Player
var _holes := {}


## In the dugout, or anywhere over its opening. The land is a pit there: Camp's floor and roof are solid things to stand on,
## and there is no snow to sink into, press or dig, whatever ground_height() says.
func indoors(p: Vector3) -> bool:
	if in_dugout: return true
	return Game.world != null and Game.world.has_method("pit_rect") and (Game.world.pit_rect() as Rect2).has_point(Vector2(p.x, p.z))


func top(x: float, z: float) -> float:
	return Game.world.ground_height(x, z) if Game.world and Game.world.has_method("ground_height") else 0.0


## 0 indoors.
func depth(x: float, z: float) -> float:
	if indoors(Vector3(x, 0, z)): return 0.0
	return Game.world.snow_depth(x, z) if Game.world and Game.world.has_method("snow_depth") else fallback_depth


func surface(p: Vector3) -> StringName:
	return Game.world.surface_at(p) if Game.world and Game.world.has_method("surface_at") else &"snow"


func canopy(p: Vector3) -> float:
	return Game.world.canopy(p) if Game.world and Game.world.has_method("canopy") else 0.0


func air() -> float:
	return Game.atmosphere.temperature() if Game.atmosphere and Game.atmosphere.has_method("temperature") else -14.0


func wind(p: Vector3) -> float:
	return Game.atmosphere.wind_at(p).length() if Game.atmosphere and Game.atmosphere.has_method("wind_at") else 0.0


## How much snow is missing here, dug or pressed.
func hole(p: Vector3) -> float:
	if indoors(p): return 0.0
	if Game.atmosphere and Game.atmosphere.has_method("hole_depth"):
		return Game.atmosphere.hole_depth(p)
	return _holes.get(Vector2i(floori(p.x / CELL), floori(p.z / CELL)), 0.0)


## Height of the snow as it now lies; -INF where there is none to speak of, indoors.
func surface_y(x: float, z: float) -> float:
	if indoors(Vector3(x, 0, z)): return -INF
	return top(x, z) - minf(hole(Vector3(x, 0, z)), depth(x, z))


func dig(p: Vector3, radius: float, amount: float) -> float:
	if indoors(p): return 0.0
	if Game.atmosphere and Game.atmosphere.has_method("dig"):
		return Game.atmosphere.dig(p, radius, amount)
	return _lower(p, radius, amount, true)


func stamp(p: Vector3, radius: float, amount: float, dir := Vector3.ZERO) -> void:
	if indoors(p): return
	if Game.atmosphere and Game.atmosphere.has_method("stamp"):
		Game.atmosphere.stamp(p, radius, amount, dir)
	else:
		_lower(p, radius, amount, false)


## Snow heaped up, over his back.
func pile(p: Vector3, radius: float, height: float) -> void:
	if not indoors(p): Game.ask(Game.atmosphere, &"pile", [p, radius, height])


func track(p: Vector3, dir: Vector3, weight: float) -> void:
	if not indoors(p): Game.ask(Game.atmosphere, &"add_track", [p, dir, weight, &"pekka"])


func _lower(p: Vector3, radius: float, amount: float, add: bool) -> float:
	var n := ceili(radius / CELL); var c := Vector2i(floori(p.x / CELL), floori(p.z / CELL)); var full := depth(p.x, p.z)
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var f := 1.0 - smoothstep(0.4, 1.0, Vector2(x, y).length() * CELL / maxf(radius, 0.01))
			if f > 0.0:
				var k := c + Vector2i(x, y); var was: float = _holes.get(k, 0.0)
				_holes[k] = minf(was + amount * f if add else maxf(was, amount * f), full)
	return _holes.get(c, 0.0)
