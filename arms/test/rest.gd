extends "res://arms/test/base.gd"
## Where things come to rest: sunk into snow outside, on Camp's floor and roof in the pit.
const Target := preload("res://arms/test/target.gd")

func plate(at: Vector3) -> void:
	var b := StaticBody3D.new(); b.collision_layer = Defs.L_WORLD; b.set_meta("surface", &"wood")
	var s := CollisionShape3D.new(); s.shape = BoxShape3D.new(); s.shape.size = Vector3(3, 0.1, 5.6); b.add_child(s)
	add_child(b); b.position = at

func run() -> void:
	var w: Node3D = load("res://arms/test/fake_world.gd").new(); add_child(w); Game.world = w
	plate(Vector3(0, -1.80, 1.1))                    # the room's floor, top at -1.75
	var out: Array = []; var room: Array = []; var roof: Array = []
	for k: StringName in [&"battery", &"wire", &"puolukka", &"bolt", &"skillet"]:
		out.append(arms.spawn_item(k, Transform3D(Basis.IDENTITY, Vector3(5 + out.size(), 0.6, 0))))
	for k: StringName in [&"battery", &"wire", &"puolukka", &"bolt"]:
		room.append(arms.spawn_item(k, Transform3D(Basis.IDENTITY, Vector3(-1.0 + room.size() * 0.6, -1.0, 1.0))))
	await ticks(180)
	for it: Item in out: check(it.settled and it.global_position.y < 0.06 and it.global_position.y > -0.08, "%s lies in the snow (%.3f)" % [it.kind, it.global_position.y])
	for it: Item in room: check(it.global_position.y > -1.76 and it.global_position.y < -1.60, "%s lies on the floor of the room (%.3f)" % [it.kind, it.global_position.y])
	plate(Vector3(0, -0.05, 1.1))                    # and its roof, flush with the land
	await ticks(1)
	for k: StringName in [&"battery", &"carbon", &"bolt"]:
		roof.append(arms.spawn_item(k, Transform3D(Basis.IDENTITY, Vector3(-0.8 + roof.size() * 0.6, 0.5, 1.0))))
	var b: Node3D = arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true})
	b.launch(1, Transform3D(Basis(Vector3.RIGHT, -0.6), Vector3(0, 4.0, 6.0)), Basis(Vector3.RIGHT, -0.6) * Vector3(0, 0, -46))
	await ticks(180)
	for it: Item in roof: check(it.global_position.y > -0.02 and it.global_position.y < 0.12, "%s stays on the roof (%.3f)" % [it.kind, it.global_position.y])
	check(b.global_position.y > -0.3 and not b.flying, "a bolt shot at the roof stops there (%.2f)" % b.global_position.y)
	var o: Node3D = arms.spawn_item(&"bolt", Transform3D.IDENTITY, {frozen = true})
	o.launch(2, Transform3D(Basis(Vector3.RIGHT, -0.6), Vector3(9, 4.0, 6.0)), Basis(Vector3.RIGHT, -0.6) * Vector3(0, 0, -46))
	await ticks(60)
	var nock: Vector3 = o.global_transform * Vector3(0, 0, 0.26)
	check(o.stuck and nock.y > 0.0 and nock.y < 0.06, "in snow only the nock shows (%.3f)" % nock.y)
