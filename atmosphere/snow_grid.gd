extends RefCounted
## What is missing from the snow, exact and independent of graphics: a sparse grid over the whole map that lives for the
## night. New snow fills everything at the same rate, so a cell stores its depth plus the fill clock when it was written
## and nothing needs to be updated while it snows.

const CELL := 0.0625
const N := 16                       # cells per side of a chunk (1 m)
const NONE := Vector2i(1 << 30, 0)

var fill := 0.0                     # metres of snow that settled into holes since the night began
var chunks := {}                    # Vector2i -> PackedFloat32Array
var _last_key := NONE
var _last: PackedFloat32Array


func clear() -> void:
	chunks.clear()
	fill = 0.0
	_last_key = NONE
	_last = PackedFloat32Array()


func cell(ix: int, iz: int) -> float:
	var k := Vector2i(ix >> 4, iz >> 4)
	if k != _last_key:
		_last_key = k
		_last = chunks.get(k, PackedFloat32Array())
	return 0.0 if _last.is_empty() else maxf(_last[(iz & 15) * N + (ix & 15)] - fill, 0.0)


func depth_at(x: float, z: float) -> float:
	var fx := x / CELL - 0.5
	var fz := z / CELL - 0.5
	var ix := floori(fx)
	var iz := floori(fz)
	fx -= ix
	fz -= iz
	return lerpf(lerpf(cell(ix, iz), cell(ix + 1, iz), fx), lerpf(cell(ix, iz + 1), cell(ix + 1, iz + 1), fx), fz)


## add: metres to take away (negative puts snow back). Otherwise the surface is pressed to at least `depth`.
## Along `dir` the shape is longer. Nothing goes deeper than `limit`.
func carve(x: float, z: float, radius: float, depth: float, limit: float, add: bool, dir := Vector2.ZERO) -> void:
	var long := 1.0
	var wide := 1.0
	if dir != Vector2.ZERO:
		long = 1.0 if radius < 0.2 else 1.4
		wide = 0.44 if radius < 0.2 else 0.8
	var reach := radius * long
	var x0 := floori((x - reach) / CELL)
	var x1 := floori((x + reach) / CELL)
	var z0 := floori((z - reach) / CELL)
	var z1 := floori((z + reach) / CELL)
	var soft := CELL * 0.4                       # the cell under the middle gets all of it, however small the mark is
	_last_key = NONE
	_last = PackedFloat32Array()                 # keep arrays unshared, so writing does not copy them
	for cz in range(z0 >> 4, (z1 >> 4) + 1):
		for cx in range(x0 >> 4, (x1 >> 4) + 1):
			var key := Vector2i(cx, cz)
			var a: PackedFloat32Array = chunks.get(key, PackedFloat32Array())
			if a.is_empty():
				a.resize(N * N)
			else:
				chunks.erase(key)
			for iz in range(maxi(z0, cz * N), mini(z1, cz * N + N - 1) + 1):
				var oz := (iz + 0.5) * CELL - z
				for ix in range(maxi(x0, cx * N), mini(x1, cx * N + N - 1) + 1):
					var ox := (ix + 0.5) * CELL - x
					var r: float
					if long == 1.0 and wide == 1.0:
						r = sqrt(ox * ox + oz * oz)
					else:
						var u := (ox * dir.x + oz * dir.y) / long
						var v := (oz * dir.x - ox * dir.y) / wide
						r = sqrt(u * u + v * v)
					var k := 1.0 - smoothstep(0.42, 1.0, maxf(r - soft, 0.0) / radius)
					if k <= 0.0:
						continue
					var i := (iz - cz * N) * N + ix - cx * N
					var was := maxf(a[i] - fill, 0.0)
					var now := was + depth * k if add else maxf(was, depth * k)
					a[i] = clampf(now, 0.0, maxf(limit, was)) + fill
			chunks[key] = a


## Largest depth in a small disc, for replaying marks at their present depth.
func deepest(x: float, z: float, radius: float) -> float:
	var m := depth_at(x, z)
	var r := radius * 0.6
	return maxf(m, maxf(maxf(depth_at(x + r, z), depth_at(x - r, z)), maxf(depth_at(x, z + r), depth_at(x, z - r))))
