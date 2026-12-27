extends RefCounted
## Food under the snow. bake_land.py proposed some thousand believable spots; every night has its own draw of them.

const STRIDE := 6                  # kind, x, z, y of the soil, worth, mark
const KINDS: Array[StringName] = [&"puolukka", &"sammal", &"mushroom"]
enum { HEATH, STUMP, SPRUCE, BOULDER }

var all: PackedFloat32Array
var spots: Array[Dictionary] = []  # of this night: id, kind, pos, amount, mark
var _taken := {}


func load_from(data: Resource) -> void:
	all = data.get_meta("forage")


func reset(night: int, start: Vector3, home: Vector3, patch: Vector3) -> void:
	_taken.clear()
	spots.clear()
	# Reserve the first dig before scattering so the spacing and total still apply.
	if night == 1:
		spots.append({id = 9999, kind = &"puolukka", pos = patch, amount = 4, mark = HEATH})
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([1939, night])
	var early := clampf(1.0 - (night - 1) / 6.0, 0, 1)
	var goal := int(lerpf(62, 88, early))
	if night == 5:
		goal = 60                  # the hungry night
	var order := range(all.size() / STRIDE)
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi() % (i + 1)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	# First what must be there, then the rest: near the start, around home, then anywhere, never two on one spot.
	var parts := [[start, 24.0, 6 if night == 1 else 5], [home, 55.0, int(lerpf(8, 22, early))], [Vector3.ZERO, 999.0, goal]]
	var used := PackedInt32Array()
	for part: Array in parts:
		var middle: Vector3 = part[0]
		var want: int = part[2] if part[1] < 900 else goal - spots.size()
		for i: int in order:
			if want <= 0:
				break
			var a := i * STRIDE
			var at := Vector3(all[a + 1], all[a + 3], all[a + 2])
			var reach: float = part[1]
			if Vector2(at.x - middle.x, at.z - middle.z).length() > reach or i in used:
				continue
			var kind := int(all[a])
			if kind == 2 and rng.randf() < .5:
				continue
			var crowded := false
			for other in spots:
				if (other.pos as Vector3).distance_squared_to(at) < 5.0:
					crowded = true
					break
			if crowded:
				continue
			used.append(i)
			var amount: int = [2, 1, 2][kind] + int(all[a + 4] * [4.4, 2.4, 2.4][kind])
			spots.append({id = night * 10000 + i, kind = KINDS[kind], pos = at, amount = amount, mark = int(all[a + 5])})
			want -= 1


func near(pos: Vector3, radius: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spot in spots:
		var at: Vector3 = spot.pos
		if absf(at.x - pos.x) <= radius and absf(at.z - pos.z) <= radius and not _taken.has(spot.id):
			if Vector2(at.x - pos.x, at.z - pos.z).length_squared() <= radius * radius:
				out.append({id = spot.id, kind = spot.kind, pos = at, amount = spot.amount})
	return out


func take(id: int) -> bool:
	if _taken.has(id):
		return false
	for spot in spots:
		if spot.id == id:
			_taken[id] = true
			return true
	return false
