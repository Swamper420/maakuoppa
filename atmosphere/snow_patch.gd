extends MeshInstance3D
## The ground right around the player, fine enough to have real holes in it. A clipmap whose vertices always sit on fixed
## world positions, so nothing swims; each ring melts into the next coarser one at its edge. World's own land dips out of
## sight underneath (see "Who draws the ground" in docs/ARCHITECTURE.md).

const HALF := 10.0                  # m
const RINGS := [[0.03125, 1.25], [0.0625, 2.5], [0.125, 5.0], [0.25, 10.0]]      # cell, half size
const SNAP := 0.25

var center := Vector2(1e6, 0)
var triangles := 0


func _init() -> void:
	name = "SnowPatch"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	custom_aabb = AABB(Vector3(-HALF - 1, -300, -HALF - 1), Vector3(HALF * 2 + 2, 600, HALF * 2 + 2))
	visible = false
	mesh = _build()


func _build() -> ArrayMesh:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()          # x cell, y half size of the ring
	var idx := PackedInt32Array()
	for r in RINGS.size():
		var c: float = RINGS[r][0]
		var n := int(RINGS[r][1] / c)
		var hole := int(RINGS[r - 1][1] / c) if r > 0 else 0
		var seen := {}
		var at := func(i: int, j: int) -> int:
			var k := Vector2i(i, j)
			if not seen.has(k):
				seen[k] = v.size()
				v.append(Vector3(i * c, 0, j * c))
				uv.append(Vector2(c, RINGS[r][1]))
			return seen[k]
		for j in range(-n, n):
			for i in range(-n, n):
				if i >= -hole and i < hole and j >= -hole and j < hole:
					continue
				var a: int = at.call(i, j)
				var b: int = at.call(i + 1, j)
				var d: int = at.call(i, j + 1)
				var e: int = at.call(i + 1, j + 1)
				idx.append_array([a, b, e, a, e, d])
	triangles = idx.size() / 3
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = idx
	var out_mesh := ArrayMesh.new()
	out_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return out_mesh


## Returns true when the patch moved.
func follow(p: Vector3) -> bool:
	if absf(p.x - center.x) < 0.16 and absf(p.z - center.y) < 0.16:
		return false
	center = Vector2(snappedf(p.x, SNAP), snappedf(p.z, SNAP))
	position = Vector3(center.x, 0, center.y)
	return true


## World's grid lines between which its land gives way: vertices strictly inside sink, so the cells along the edge dive under the patch.
func gap() -> Vector4:
	return Vector4(ceilf(center.x - HALF + 1.0), ceilf(center.y - HALF + 1.0), floorf(center.x + HALF - 1.0), floorf(center.y + HALF - 1.0))
