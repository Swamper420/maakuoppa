extends RefCounted
## Stand-ins for the modules around Machines, simple enough to reason about.


class World extends Node3D:
	var soft := 0.0          # snow depth everywhere
	var dim := 1.0           # what sight() gives when nothing blocks
	var over := 0.0          # canopy
	var walls: Array[AABB] = []
	var trunks := PackedVector3Array()
	var home := Transform3D(Basis.IDENTITY, Vector3(60, 0, 60))
	func ground_height(_x: float, _z: float) -> float: return 0.0
	func snow_depth(_x: float, _z: float) -> float: return soft
	func surface_at(_p: Vector3) -> StringName: return &"snow"
	func canopy(_p: Vector3) -> float: return over
	func site(n: StringName) -> Transform3D: return home if n == &"dugout" else Transform3D(Basis.IDENTITY, Vector3(20, 0, -20))
	func trees_near(p: Vector3, r: float) -> PackedVector3Array:
		var out := PackedVector3Array()
		for t in trunks:
			if t.distance_to(p) < r: out.append(t)
		return out
	func path(_a: Vector3, b: Vector3) -> PackedVector3Array: return PackedVector3Array([b])
	func random_point(n: Vector3, r: float, g: RandomNumberGenerator) -> Vector3:
		var a := g.randf() * TAU
		return Vector3(n.x + cos(a) * r * 0.7, 0, n.z + sin(a) * r * 0.7)
	func sight(a: Vector3, b: Vector3) -> float:
		for w in walls:
			if w.intersects_segment(a, b): return 0.0
		return dim


class Atmosphere extends Node3D:
	var cold := -14.0
	var wind := Vector3.ZERO
	var marks: Array[Dictionary] = []
	var clock := 0.0
	func temperature() -> float: return cold
	func wind_at(_p: Vector3) -> Vector3: return wind
	func hole_depth(_p: Vector3) -> float: return 0.0
	func stamp(_p: Vector3, _r: float, _d: float, _dir := Vector3.ZERO) -> void: pass
	func add_track(p: Vector3, d: Vector3, w: float, who: StringName) -> void:
		if who == &"pekka": marks.append({pos = p, dir = d, born = clock, strength = w})
	func tracks_near(p: Vector3, r: float, _who := &"pekka") -> Array[Dictionary]:
		var out: Array[Dictionary] = []
		for t in marks:
			if t.pos.distance_to(p) < r: out.append({pos = t.pos, dir = t.dir, age = clock - t.born, strength = t.strength})
		return out


class Player extends Node3D:
	var stance := 0
	var velocity := Vector3.ZERO
	var alive := true
	var in_dugout := false
	var at := Vector3.ZERO
	var heat := 0.6
	var noise := 0.0
	var cover := 0.0
	var still := 0.0
	var hurts := 0
	var haptics := 0
	var held_by: Node3D
	func look_dir() -> Vector3: return Vector3.FORWARD
	func head_position() -> Vector3: return at + Vector3(0, [1.7, 1.05, 0.28][stance], -0.7 if stance == 2 else 0.0)
	func chest_position() -> Vector3: return at + Vector3(0, [1.3, 0.75, 0.15][stance], -0.35 if stance == 2 else 0.0)
	func feet_position() -> Vector3: return at
	func heat_signature() -> float: return heat
	func noise_level() -> float: return noise
	func buried() -> float: return cover
	func twig() -> bool: return true
	func stillness() -> float: return still
	func hurt(_a: float, _k: StringName, _f: Vector3) -> void: hurts += 1
	func pinned(by: Node3D) -> void: held_by = by
	func unpinned() -> void: held_by = null
	func haptic(_h: int, _s: float, _t: float) -> void: haptics += 1


class Camp extends Node3D:
	var shut := 1.0
	var rooms: Array[AABB] = []
	func sealed() -> float: return shut
	func inside(p: Vector3) -> bool:
		for r in rooms:
			if r.has_point(p): return true
		return false


class Arms extends Node3D:
	var made: Array[StringName] = []
	func spawn_item(kind: StringName, _xf: Transform3D, _o := {}) -> Node3D:
		made.append(kind)
		return null
