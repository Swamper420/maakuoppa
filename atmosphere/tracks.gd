extends RefCounted
## Tracks as machines read them. Fixed ring of marks with a spatial hash; no node, no allocation per step.

const CAP := 6000
const CELL := 4.0

var pos := PackedVector3Array()
var dir := PackedVector3Array()
var weight := PackedFloat32Array()
var time := PackedFloat32Array()
var at_fill := PackedFloat32Array()
var who: Array[StringName] = []
var count := 0                      # ever added
var _hash := {}


func _init() -> void:
	pos.resize(CAP)
	dir.resize(CAP)
	weight.resize(CAP)
	time.resize(CAP)
	at_fill.resize(CAP)
	who.resize(CAP)


func clear() -> void:
	count = 0
	_hash.clear()


static func _key(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func add(p: Vector3, d: Vector3, w: float, by: StringName, now: float, fill: float) -> void:
	var i := count % CAP
	if count >= CAP:
		var old := _key(pos[i])
		var l: PackedInt32Array = _hash[old]
		l.remove_at(l.find(i))
		if l.is_empty():
			_hash.erase(old)
		else:
			_hash[old] = l
	count += 1
	pos[i] = p
	d.y = 0.0
	dir[i] = d.normalized()
	weight[i] = clampf(w, 0.05, 2.0)
	time[i] = now
	at_fill[i] = fill
	who[i] = by
	var k := _key(p)
	var list: PackedInt32Array = _hash.get(k, PackedInt32Array())
	list.append(i)
	_hash[k] = list


## A boot leaves about 16 cm; when that much new snow lies in it nothing can be read any more.
func strength(i: int, fill: float) -> float:
	return clampf(1.0 - (fill - at_fill[i]) / (0.16 * weight[i]), 0.0, 1.0) * minf(0.4 + 0.6 * weight[i], 1.0)


func near(p: Vector3, radius: float, by: StringName, now: float, fill: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var r2 := radius * radius
	for cz in range(floori((p.z - radius) / CELL), floori((p.z + radius) / CELL) + 1):
		for cx in range(floori((p.x - radius) / CELL), floori((p.x + radius) / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _hash.has(k):
				continue
			for i: int in _hash[k]:
				var dx := pos[i].x - p.x
				var dz := pos[i].z - p.z
				if dx * dx + dz * dz > r2 or (by != &"" and who[i] != by):
					continue
				var s := strength(i, fill)
				if s > 0.03:
					out.append({pos = pos[i], dir = dir[i], age = now - time[i], strength = s, who = who[i]})
	return out
