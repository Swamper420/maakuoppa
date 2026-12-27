extends "res://arms/test/base.gd"
## Loads the module alone, spawns every kind, looks for errors.
func run() -> void:
	check(arms.crossbow() is Item and arms.skillet() is Item, "bow and skillet are items")
	var kinds: Array = Defs.ITEMS.keys()
	for k: StringName in kinds:
		var it: Item = arms.spawn_item(k, Transform3D(Basis.IDENTITY, Vector3(0, 1, 0)))
		check(it != null and it.kind == k and it.visible and it.is_inside_tree(), "spawn " + k)
		if it and it != arms.crossbow() and it != arms.skillet():
			it.grabbed(0)
			it.held(0, Transform3D.IDENTITY, 0.01)
			var p: Transform3D = it.palm_pose(0)
			check(p.origin.length() < 0.001, "palm pose of " + k)
			it.let_go(0, Vector3.UP, Vector3.ZERO)
	for i in 30: await get_tree().physics_frame
	for it: Node in arms.get_children():
		if it is Item and it.visible and not it.stowed: check(it.global_position.y < 1.2, "falls " + it.kind)
	arms.clear_loose()
	var left := 0
	for it: Node in arms.get_children():
		if it is Item and it.visible: left += 1
	check(left == 2, "clear_loose leaves bow and skillet (%d)" % left)
	var before := arms.get_child_count()
	for n in 40:
		var it: Item = arms.spawn_item(&"puolukka", Transform3D.IDENTITY)
		arms.remove_item(it)
	check(arms.get_child_count() == before, "pool reuses")
