extends Node3D
signal uplink_fell()
signal depot_cut()
const Anchor := preload("anchor.gd")
var world: Node3D
var cradles: Array[Transform3D] = []
var _anchors: Array[Node3D] = []
var _cabinet: StaticBody3D
var _wood := StaticBody3D.new()


func _box(site: StringName, at: Vector3, size: Vector3, see := 0.0) -> void:
	var frame: Transform3D = world.site(site) * Transform3D(Basis.IDENTITY, at)
	var node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	node.shape = shape
	node.transform = frame
	_wood.add_child(node)
	var look := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	look.mesh = mesh
	look.transform = frame
	add_child(look)
	world.nav.add_box(frame, size, see)


func build() -> void:
	_wood.collision_layer = Defs.L_WORLD
	_wood.collision_mask = 0
	_wood.set_meta("surface", &"wood")
	add_child(_wood)
	_box(&"cabin", Vector3(0, 1.2, 2.5), Vector3(5.6, 2.4, .2))
	_box(&"cabin", Vector3(-2.7, 1.2, 0), Vector3(.2, 2.4, 5))
	_box(&"cabin", Vector3(2.7, 1.2, 0), Vector3(.2, 2.4, 5))
	_box(&"cabin", Vector3(-1.6, 1.2, -2.5), Vector3(2.2, 2.4, .2))
	_box(&"cabin", Vector3(1.6, 1.2, -2.5), Vector3(2.2, 2.4, .2))
	_box(&"cabin", Vector3(0, 2.6, 0), Vector3(6.4, .3, 6))
	_box(&"mast", Vector3(0, 20, 0), Vector3(.8, 40, .8), .5)
	_box(&"stand", Vector3(0, 4, 0), Vector3(2, .2, 2))
	for i in 3:
		var anchor := Anchor.new()
		anchor.setup(&"anchor", 260, 1.0)
		var ball := CollisionShape3D.new()
		ball.shape = BoxShape3D.new()
		anchor.add_child(ball)
		var turn := TAU * i / 3
		anchor.position = world.site(&"uplink") * Vector3(sin(turn) * 11, .4, cos(turn) * 11)
		add_child(anchor)
		_anchors.append(anchor)
		anchor.broke.connect(func() -> void:
			if uplink_anchors_left() == 0: uplink_fell.emit())
	_cabinet = Anchor.new()
	(_cabinet as Anchor).setup(&"cabinet", 220, .8)
	var box := CollisionShape3D.new()
	box.shape = BoxShape3D.new()
	_cabinet.add_child(box)
	_cabinet.position = world.site(&"depot") * Vector3(8, .6, 6)
	add_child(_cabinet)
	(_cabinet as Anchor).broke.connect(depot_cut.emit)
	for i in 4:
		cradles.append(world.site(&"depot") * Transform3D(Basis.IDENTITY, Vector3(-6 + i * 4, .5, 0)))


func follow(_eye: Vector3) -> void:
	pass


func floor_under(_pos: Vector3) -> StringName:
	return &""


func mast_cabinet_points() -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	for i in 3:
		out.append(world.site(&"mast") * Transform3D(Basis.IDENTITY, Vector3(-2 + i * .3, 1.2, -2)))
	return out


func uplink_anchor(i: int) -> Node3D:
	return _anchors[i] if i >= 0 and i < _anchors.size() else null


func uplink_anchors_left() -> int:
	return _anchors.filter(func(a: Node3D) -> bool: return not a.broken).size()


func depot_cabinet() -> Node3D:
	return _cabinet


func repair() -> void:
	for a in _anchors:
		a.repair()
	(_cabinet as Anchor).repair()
