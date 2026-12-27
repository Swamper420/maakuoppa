extends RefCounted
## What blocks a walk and what blocks a look. Trunks come from the forest's grid, buildings and boulders are added as they are built.

const Forest := preload("forest.gd")
const S := Forest.STRIDE
const CELL := 2.0
const SIDE := 238              # cells per side, 476 m
const HALF := 238.0
const BODY := .5               # half the width of what walks here

var land: Node3D
var forest: Node3D
var _star := AStarGrid2D.new()
var _hard := PackedByteArray()          # boxes, boulders, slopes: 1 cannot be crossed
var _boxes: Array = []                  # [Transform3D inverse, half size, see-through 0..1]
var _box_cells := {}                    # Vector2i of 8 m -> indices
var _round: Array[Vector4] = []         # boulders
var _round_cells := {}
var _stamps := PackedInt32Array()
var _query := 0
var _pit := Rect2()


## Something solid. see: how much light passes, 0 for a wall, .7 for a lattice.
func add_box(frame: Transform3D, size: Vector3, see := 0.0) -> void:
	_boxes.append([frame.affine_inverse(), size * .5, see])
	var reach := Vector2(size.x * absf(frame.basis.x.x) + size.y * absf(frame.basis.y.x) + size.z * absf(frame.basis.z.x),
		size.x * absf(frame.basis.x.z) + size.y * absf(frame.basis.y.z) + size.z * absf(frame.basis.z.z)) * .5
	_note(_box_cells, frame.origin, reach, _boxes.size() - 1)


func add_boulder(at: Vector3, radius: float) -> void:
	_round.append(Vector4(at.x, at.y, at.z, radius))
	_note(_round_cells, at, Vector2(radius, radius), _round.size() - 1)


func _note(cells: Dictionary, at: Vector3, reach: Vector2, index: int) -> void:
	for i in range(floori((at.x - reach.x) / 8), floori((at.x + reach.x) / 8) + 1):
		for j in range(floori((at.z - reach.y) / 8), floori((at.z + reach.y) / 8) + 1):
			var key := Vector2i(i, j)
			if not cells.has(key):
				cells[key] = PackedInt32Array()
			cells[key].append(index)


# ---------------------------------------------------------------- walking

static func _at(id: Vector2i) -> Vector2:
	return Vector2(id.x * CELL + CELL * .5 - HALF, id.y * CELL + CELL * .5 - HALF)


static func _id(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x + HALF) / CELL), 0, SIDE - 1), clampi(int((z + HALF) / CELL), 0, SIDE - 1))


## Runs on a worker thread.
func build(pit: Rect2) -> void:
	_pit = pit
	_hard.resize(SIDE * SIDE)
	_stamps.resize(forest.count)
	var cost := PackedFloat32Array()
	cost.resize(SIDE * SIDE)
	var solid := PackedByteArray()
	solid.resize(SIDE * SIDE)
	for j in SIDE:
		for i in SIDE:
			var p := _at(Vector2i(i, j))
			var k := j * SIDE + i
			var rise: float = absf(land.height(p.x + 1, p.y) - land.height(p.x - 1, p.y)) + absf(land.height(p.x, p.y + 1) - land.height(p.x, p.y - 1))
			cost[k] = 1.0 + rise * .55 + maxf(land.snow(p.x, p.y) - .5, 0) * .8
			if rise > 1.9:
				_hard[k] = 1
	var in_pit := pit.grow(1.5)
	for j in range(_id(0, in_pit.position.y).y, _id(0, in_pit.end.y).y + 1):
		for i in range(_id(in_pit.position.x, 0).x, _id(in_pit.end.x, 0).x + 1):
			_hard[j * SIDE + i] = 0
			cost[j * SIDE + i] = 6
	for box: Array in _boxes:
		var frame: Transform3D = (box[0] as Transform3D).affine_inverse()
		var half: Vector3 = box[1]
		var ground: float = land.height(frame.origin.x, frame.origin.z)
		if frame.origin.y - half.y > ground + 2.3 or frame.origin.y + half.y < ground + .35:
			continue
		var reach := half.length() + 1
		var from := _id(frame.origin.x - reach, frame.origin.z - reach)
		var to := _id(frame.origin.x + reach, frame.origin.z + reach)
		for j in range(from.y, to.y + 1):
			for i in range(from.x, to.x + 1):
				var p := _at(Vector2i(i, j))
				var l: Vector3 = box[0] * Vector3(p.x, frame.origin.y, p.y)
				if absf(l.x) < half.x + .85 and absf(l.z) < half.z + .85:
					_hard[j * SIDE + i] = 1
	for b in _round:
		if b.w < .32:
			continue
		var reach := b.w * .9 + .8
		var from := _id(b.x - reach, b.z - reach)
		var to := _id(b.x + reach, b.z + reach)
		for j in range(from.y, to.y + 1):
			for i in range(from.x, to.x + 1):
				if _at(Vector2i(i, j)).distance_to(Vector2(b.x, b.z)) < reach:
					_hard[j * SIDE + i] = 1
	solid = _hard.duplicate()
	var data: PackedFloat32Array = forest.data
	for t in forest.count:
		var a: int = t * S
		var reach := data[a + 8] + BODY + .62
		var from := _id(data[a] - reach, data[a + 1] - reach)
		var to := _id(data[a] + reach, data[a + 1] + reach)
		for j in range(from.y, to.y + 1):
			for i in range(from.x, to.x + 1):
				if _at(Vector2i(i, j)).distance_to(Vector2(data[a], data[a + 1])) < reach:
					solid[j * SIDE + i] = 1
	# Pockets that nobody can reach are solid too, so that every walkable point has a way to every other.
	var reached := PackedByteArray()
	reached.resize(SIDE * SIDE)
	var home := _id(pit.get_center().x, pit.position.y - 6)
	var open := PackedInt32Array([home.y * SIDE + home.x])
	reached[open[0]] = 1
	while not open.is_empty():
		var k := open[open.size() - 1]
		open.resize(open.size() - 1)
		for step: int in [-1, 1, -SIDE, SIDE]:
			var n := k + step
			if n < 0 or n >= reached.size() or (absi(step) == 1 and n / SIDE != k / SIDE) or reached[n] or solid[n]:
				continue
			reached[n] = 1
			open.append(n)
	_star.region = Rect2i(0, 0, SIDE, SIDE)
	_star.cell_size = Vector2.ONE
	_star.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_star.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_star.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_star.update()
	for j in SIDE:
		for i in SIDE:
			var k := j * SIDE + i
			if reached[k]:
				if cost[k] > 1.05:
					_star.set_point_weight_scale(Vector2i(i, j), cost[k])
			else:
				_star.set_point_solid(Vector2i(i, j), true)


func walkable(x: float, z: float) -> bool:
	return absf(x) < HALF and absf(z) < HALF and not _star.is_point_solid(_id(x, z))


func _free_near(id: Vector2i, rings: int) -> Vector2i:
	if not _star.is_point_solid(id):
		return id
	for r in range(1, rings + 1):
		var best := Vector2i(-1, -1)
		var least := INF
		for i in range(-r, r + 1):
			for j in ([-r, r] if absi(i) < r else range(-r, r + 1)):
				var p := id + Vector2i(i, j)
				if _star.is_in_boundsv(p) and not _star.is_point_solid(p) and i * i + j * j < least:
					least = i * i + j * j
					best = p
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)


func floor_at(x: float, z: float) -> float:
	if _pit.has_point(Vector2(x, z)):
		return land.height(_pit.position.x - 2, _pit.position.y - 2)     # over the roof of the dugout, not into it
	return land.height(x, z)


func path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var edge := HALF - .5
	from = from.clamp(Vector3(-edge, from.y, -edge), Vector3(edge, from.y, edge))
	to = to.clamp(Vector3(-edge, to.y, -edge), Vector3(edge, to.y, edge))
	var a := _free_near(_id(from.x, from.z), 5)
	var b := _free_near(_id(to.x, to.z), 6)
	if a.x < 0 or b.x < 0:
		return out
	var ids := _star.get_id_path(a, b)
	if ids.is_empty():
		return out
	var points := PackedVector2Array([Vector2(from.x, from.z)])
	for i in range(1, ids.size() - 1):
		points.append(_at(ids[i]))
	# The last step goes to the very point asked for, if a body fits there.
	points.append(Vector2(to.x, to.z) if b == _id(to.x, to.z) else _at(b))
	# Pull the string: skip corners as long as the straight way is free.
	var i := 0
	out.append(Vector3(points[0].x, floor_at(points[0].x, points[0].y), points[0].y))
	while i < points.size() - 1:
		var j := mini(i + 1, points.size() - 1)
		var step := 4
		while j < points.size() - 1:
			var k := mini(j + step, points.size() - 1)
			if points[i].distance_squared_to(points[k]) < 400 and clear(points[i], points[k]):
				j = k
			elif step > 1:
				step = 1
			else:
				break
		i = j
		out.append(Vector3(points[i].x, floor_at(points[i].x, points[i].y), points[i].y))
	return out


## Can a body walk the straight line?
func clear(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var length := d.length()
	var steps := int(length / 1.2) + 1
	for i in steps + 1:
		var p := a + d * (i / float(steps))
		if _hard[int((p.y + HALF) / CELL) * SIDE + int((p.x + HALF) / CELL)]:
			return false
	var data: PackedFloat32Array = forest.data
	var least := 1.0 / maxf(length * length, .01)
	for i in range(clampi(int((minf(a.x, b.x) + 255) / 8), 0, 63), clampi(int((maxf(a.x, b.x) + 257) / 8), 0, 63) + 1):
		for j in range(clampi(int((minf(a.y, b.y) + 255) / 8), 0, 63), clampi(int((maxf(a.y, b.y) + 257) / 8), 0, 63) + 1):
			for t: int in forest.cells[j * 64 + i]:
				var k := t * S
				var px := data[k] - a.x
				var pz := data[k + 1] - a.y
				var u := clampf((px * d.x + pz * d.y) * least, 0, 1)
				px -= d.x * u
				pz -= d.y * u
				var room := data[k + 8] + .42
				if px * px + pz * pz < room * room:
					return false
	return true


func random_point(near: Vector3, radius: float, rng: RandomNumberGenerator) -> Vector3:
	for i in 30:
		var turn := rng.randf() * TAU
		var r := radius * sqrt(rng.randf())
		var x := near.x + cos(turn) * r
		var z := near.z + sin(turn) * r
		if absf(x) < HALF - 2 and absf(z) < HALF - 2 and walkable(x, z) and not _pit.has_point(Vector2(x, z)):
			return Vector3(x, land.height(x, z), z)
	var id := _free_near(_id(near.x, near.z), 30)
	var p := _at(id) if id.x >= 0 else Vector2(near.x, near.z)
	return Vector3(p.x, land.height(p.x, p.y), p.y)


# ---------------------------------------------------------------- looking

func sight(from: Vector3, to: Vector3) -> float:
	var dx := to.x - from.x
	var dy := to.y - from.y
	var dz := to.z - from.z
	var flat := dx * dx + dz * dz
	var length := sqrt(flat)
	# Land. Both ends may lie a hand's breadth in the snow.
	var steps := int(length / 2.6)
	if steps > 1 and minf(from.y, to.y) < 24.0:
		var part := 1.0 / steps
		for i in range(1, steps):
			var t := i * part
			if land.height(from.x + dx * t, from.z + dz * t) > from.y + dy * t + .06:
				return 0.0
	_query += 1
	var data: PackedFloat32Array = forest.data
	var cells: Array[PackedInt32Array] = forest.cells
	var through := 1.0
	var least := 1.0 / maxf(flat, .01)
	# Walk along the longer axis in columns of the 8 m grid, three rows wide enough for any crown.
	var ax := from.x + 256.0
	var az := from.z + 256.0
	var wide := absf(dx) >= absf(dz)
	var u0 := ax if wide else az
	var u1 := u0 + (dx if wide else dz)
	var slope := (dz / dx if absf(dx) > .001 else 0.0) if wide else (dx / dz if absf(dz) > .001 else 0.0)
	var v0 := az if wide else ax
	var c0 := clampi(int((minf(u0, u1) - 3.2) / 8), 0, 63)
	var c1 := clampi(int((maxf(u0, u1) + 3.2) / 8), 0, 63)
	var lo := minf(u0, u1)
	var hi := maxf(u0, u1)
	for c in range(c0, c1 + 1):
		var va := v0 + (clampf(c * 8.0, lo, hi) - u0) * slope
		var vb := v0 + (clampf(c * 8.0 + 8.0, lo, hi) - u0) * slope
		var r0 := clampi(int((minf(va, vb) - 3.2) / 8), 0, 63)
		var r1 := clampi(int((maxf(va, vb) + 3.2) / 8), 0, 63)
		for r in range(r0, r1 + 1):
			for tree: int in cells[r * 64 + c if wide else c * 64 + r]:
				var k := tree * S
				var px := data[k] - from.x
				var pz := data[k + 1] - from.z
				var t := (px * dx + pz * dz) * least
				if t <= 0.0 or t >= 1.0:
					continue
				px -= dx * t
				pz -= dz * t
				var d2 := px * px + pz * pz
				if d2 > 12.0:
					continue
				var tall := data[k + 2]
				var up := (from.y + dy * t - data[k + 9]) / tall
				if up > 1.0 or up < 0.0:
					continue
				var foot := data[k + 8] * (1.0 - .9 * up)
				if d2 < foot * foot and tall > 2.4:
					return 0.0
				var kind := int(data[k + 4])
				var bare: float = Forest.BARE[kind]
				if up < bare - .04:
					continue
				var crown: float = Forest.CROWN[kind] * data[k + 3] * clampf((1.0 - up) / (1.0 - bare), .05, 1.0)
				if d2 < crown * crown:
					through *= 1.0 - Forest.DENSE[kind] * (1.0 - sqrt(d2) / crown)
					if through < .02:
						return 0.0
	# Boulders and buildings.
	var key := Vector2i(floori(from.x / 8), floori(from.z / 8))
	var last := Vector2i(floori(to.x / 8), floori(to.z / 8))
	var spans := maxi(int(length / 5.0) + 1, 1)
	var before := Vector2i(9999, 0)
	for i in spans + 1:
		var t := i / float(spans)
		key = Vector2i(floori((from.x + dx * t) / 8), floori((from.z + dz * t) / 8))
		if key == before:
			continue
		before = key
		if _round_cells.has(key):
			for n: int in _round_cells[key]:
				var b := _round[n]
				var p := Vector3(b.x, b.y, b.z) - from
				var whole := flat + dy * dy
				var s := clampf((p.x * dx + p.y * dy + p.z * dz) / maxf(whole, .01), 0, 1)
				if (p - Vector3(dx, dy, dz) * s).length_squared() < b.w * b.w * .72:
					return 0.0
		if _box_cells.has(key):
			for n: int in _box_cells[key]:
				if _hits(_boxes[n], from, to):
					if _boxes[n][2] <= 0.0:
						return 0.0
					through *= _boxes[n][2]
	return through


static func _hits(box: Array, from: Vector3, to: Vector3) -> bool:
	var a: Vector3 = box[0] * from
	var d: Vector3 = box[0] * to - a
	var half: Vector3 = box[1]
	var t0 := 0.0
	var t1 := 1.0
	for k in 3:
		if absf(d[k]) < 1e-6:
			if absf(a[k]) > half[k]:
				return false
			continue
		var p := (-half[k] - a[k]) / d[k]
		var q := (half[k] - a[k]) / d[k]
		t0 = maxf(t0, minf(p, q))
		t1 = minf(t1, maxf(p, q))
		if t0 > t1:
			return false
	return true


## A roof over this point: 1 inside a building.
func roofed(pos: Vector3) -> bool:
	var key := Vector2i(floori(pos.x / 8), floori(pos.z / 8))
	if _box_cells.has(key):
		for n: int in _box_cells[key]:
			if _boxes[n][2] <= 0.0 and _hits(_boxes[n], pos, pos + Vector3.UP * 4):
				return true
	return false


## Name of the solid whose top a foot at pos stands on, or empty.
func boulder_at(pos: Vector3) -> bool:
	var key := Vector2i(floori(pos.x / 8), floori(pos.z / 8))
	if _round_cells.has(key):
		for n: int in _round_cells[key]:
			var b := _round[n]
			if Vector2(pos.x - b.x, pos.z - b.z).length_squared() < b.w * b.w * .7 and pos.y > b.y - b.w * .3:
				return true
	return false
