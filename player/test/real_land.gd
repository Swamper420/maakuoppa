extends Node
## Player on World's own land, without looking: started by real_test.sh as an extra scene around main. Prints what the feet find.
func _ready() -> void:
	get_tree().root.add_child.call_deferred((load("res://core/main.tscn") as PackedScene).instantiate())
	while Game.state != Game.State.MENU: await get_tree().process_frame
	Game.set_state(Game.State.PLAYING)
	var p: Node = Game.player; var bad := 0
	for n: StringName in Defs.SITES:
		if n == &"dugout": continue
		var s: Transform3D = Game.world.site(n); p.place(s); p.bot_input({move = Vector2(0, 1), look = Vector2(p.yaw, 0), run = false, stance = 0})
		var from: Vector3 = p.global_position; await get_tree().create_timer(2.0).timeout
		var g: Vector3 = p.global_position; var top: float = Game.world.ground_height(g.x, g.z); var fine: bool = absf(g.y - top) < 1.6 and is_finite(g.y); bad += int(not fine)
		print("  %-7s %s moved %.2f m  feet %.2f under the snow top, depth %.2f, %s, canopy %.2f" % [n, "ok  " if fine else "FAIL", from.distance_to(g), top - g.y, p.snow, p.surface, Game.world.canopy(g)])
	var d: Transform3D = Game.world.site(&"dugout"); p.in_dugout = true; p.place(d.translated_local(Vector3(0, -1.75, 0)), 0); p.bot_input({move = Vector2.ZERO, dig = true, stance = 0}); await get_tree().create_timer(1.5).timeout
	print("  dugout floor %.2f under the site, on %s, hole %.2f, stance %d" % [d.origin.y - p.global_position.y, p.surface, p.land.hole(p.global_position), p.stance]); p.in_dugout = false
	p.place(d); p.bot_input({dig = false}); await get_tree().create_timer(1.0).timeout; print("  dugout roof %.2f under the site, on %s" % [d.origin.y - p.global_position.y, p.surface])
	print("PASS" if bad == 0 else "FAIL %d" % bad); get_tree().quit(int(bad > 0))
