extends StaticBody3D
## A stand-in for a machine part.
var hits: Array = []
var answer := {stop = true, stick = true, broke = false, surface = &"cable"}
func on_hit(info: Dictionary) -> Dictionary:
	hits.append(info)
	return answer
static func make(size: Vector3, layer := Defs.L_MACHINE) -> StaticBody3D:
	var b: StaticBody3D = load("res://arms/test/target.gd").new()
	b.collision_layer = layer
	b.set_meta("zone", &"umbilical")
	var s := CollisionShape3D.new(); s.shape = BoxShape3D.new(); s.shape.size = size
	b.add_child(s)
	return b
