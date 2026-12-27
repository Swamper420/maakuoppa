extends Node
## Manual check with the real World and Camp: drops things on a grid over the dugout and reports where they end.
func _ready() -> void:
	var main: Node = load("res://core/main.tscn").instantiate()
	get_tree().root.add_child.call_deferred(main)
	while Game.state != Game.State.MENU: await get_tree().process_frame
	for i in 20: await get_tree().physics_frame
	var s: Transform3D = Game.world.site(&"dugout"); var items := []; var r: Rect2 = Game.world.pit_rect()
	print("site ", s.origin, " rect ", r)
	for z: float in [-5.5, -3.5, -2.6, -1.0, 1.0, 2.6, 4.0, 5.5, 7.0]:
		for x: float in [-3.6, -2.4, 0.0, 2.4]:
			var p: Vector3 = s * Vector3(x, 1.0, z)
			items.append([Vector2(x, z), Game.arms.spawn_item(&"battery", Transform3D(Basis.IDENTITY, p)), "top"])
	for p: Vector3 in [Vector3(0, -1.0, 0), Vector3(-0.8, -1.0, -0.6), Vector3(0.5, -1.0, 1.0)]:
		items.append([Vector2(p.x, p.z), Game.arms.spawn_item(&"battery", s * Transform3D(Basis.IDENTITY, p)), "room"])
	for i in 330: await get_tree().physics_frame
	for e: Array in items:
		var q: Vector3 = e[1].global_position
		print("%s %s  y %.2f  ground %.2f  settled %s inside_rect %s" % [e[2], e[0], q.y - s.origin.y, Game.world.ground_height(q.x, q.z) - s.origin.y, e[1].settled, r.has_point(Vector2(q.x, q.z))])
	get_tree().quit()
