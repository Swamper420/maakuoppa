extends Node3D
## What lies about in the forest: boulders, stumps, fallen trunks, junipers and the small growth that pokes through the snow.

const STRIDE := 8                  # kind, x, z, y of the soil, yaw, size, squash, seed
var data: PackedFloat32Array
var land: Node3D
var nav: RefCounted
var forest: Node3D
var forage: RefCounted


func load_from(all: Resource) -> void:
	data = all.get_meta("props")


func build() -> void:
	var wood := StaticBody3D.new()
	var rock := StaticBody3D.new()
	for body: StaticBody3D in [wood, rock]:
		body.collision_layer = Defs.L_WORLD
		body.collision_mask = 0
		body.set_meta("surface", &"wood" if body == wood else &"rock")
	for i in data.size() / STRIDE:
		var a := i * STRIDE
		var at := Vector3(data[a + 1], data[a + 3], data[a + 2])
		var size := data[a + 5]
		var node := CollisionShape3D.new()
		match int(data[a]):
			0:
				var ball := SphereShape3D.new()
				ball.radius = size * .86
				node.shape = ball
				node.position = at + Vector3.UP * size * .1
				rock.add_child(node)
				nav.add_boulder(node.position, ball.radius)
			1:
				var foot := CylinderShape3D.new()
				foot.radius = size
				foot.height = data[a + 6] + .2
				node.shape = foot
				node.position = at + Vector3.UP * (data[a + 6] * .5 - .1)
				wood.add_child(node)
				if land.snow(at.x, at.z) < data[a + 6] - .3:
					nav.add_boulder(at, size + .1)
			2:
				var trunk := CylinderShape3D.new()
				trunk.radius = size
				trunk.height = data[a + 6]
				node.shape = trunk
				var way := Vector3(cos(data[a + 4]), 0, sin(data[a + 4]))
				var from: Vector3 = at - way * data[a + 6] * .5
				var to: Vector3 = at + way * data[a + 6] * .5
				from.y = land.height(from.x, from.z) - land.snow(from.x, from.z) + size + .1
				to.y = land.height(to.x, to.z) - land.snow(to.x, to.z) + size + .1
				var axis := (to - from).normalized()
				var side := axis.cross(Vector3.UP).normalized()
				node.transform = Transform3D(Basis(side, axis, side.cross(axis)), (from + to) * .5)
				wood.add_child(node)
			_:
				node.free()
	add_child(wood)
	add_child(rock)
	await get_tree().process_frame


func dress() -> void:
	pass


func follow(_eye: Vector3) -> void:
	pass
