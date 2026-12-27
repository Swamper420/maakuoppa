extends Node3D
## Every site and the walks between them at standing eye height, in the weather of the night that uses them, in one run:
##   T=170 tools/run.sh --size 960x720 --scene res://world/test/survey.tscn -- --out=/abs/dir [--only=cabin,depot] [--walks] [--no-camp] [--cams="name:site:x,z,yaw,pitch[,night[,eye[,fov]]];..."]
## Prints draw calls and triangles of every picture.

const LOOKS := {
	start = [[&"start", 0, 0, 0, -8, 1], [&"start", 0, 1.2, 0, -38, 1], [&"start", 5, 7, 35, -10, 1]],
	dugout = [[&"dugout", -14, -36, 201, -4, 1], [&"dugout", 6, -16, 160, -6, 1], [&"dugout", 5, 11, 25, -8, 1], [&"dugout", 0, 3, 0, 0, 1]],
	ridge = [[&"ridge", 0, 0, 0, -4, 1], [&"ridge", 14, 14, 45, -2, 1]],
	mast = [[&"mast", -4, 62, 0, 8, 2], [&"mast", -6, 22, -15, 6, 2], [&"mast", -4, 6, -25, -8, 2], [&"mast", 5, -7, 145, -5, 2]],
	cabin = [[&"cabin", -5, -48, 186, 0, 3], [&"cabin", -7, -14, 206, -3, 3], [&"cabin", 8, 9, 40, -6, 3], [&"cabin", 0, .6, 0, -5, 3], [&"cabin", 0, -2, 180, -10, 3]],
	lake = [[&"lake", 0, 0, 0, -2, 7], [&"lake", 0, 0, 90, -2, 7]],
	depot = [[&"depot", 0, -48, 180, -1, 4], [&"depot", -9, -17, 210, -5, 4], [&"depot", 0, -6, 180, -12, 4], [&"depot", 10, 9, 50, -5, 4]],
	uplink = [[&"uplink", 6, 60, 5, 3, 7.9], [&"uplink", 4, 25, 8, 6, 7.9], [&"uplink", 2, 9, 10, 0, 7.9], [&"uplink", 4, 45, 5, 3, 7]],
	stand = [[&"stand", 5, 24, 12, 3, 5], [&"stand", -4, -7, 210, 6, 5], [&"stand", 0, 0, 0, -8, 5, 5.8]],
	bog = [[&"bog", 0, 0, 0, -4, 6], [&"bog", 0, 0, 130, -4, 6]],
	menu = [[&"menu", 0, 0, 0, 0, 1], [&"menu", 0, 0, 60, 0, 1]],
}
const WALKS := [[&"start", &"dugout", 1], [&"dugout", &"mast", 2], [&"dugout", &"cabin", 3], [&"dugout", &"depot", 4], [&"cabin", &"uplink", 7], [&"dugout", &"stand", 5]]

var _cam := Camera3D.new()
var _list := []


func _ready() -> void:
	Game.main = self
	for part: String in ["Atmosphere", "World", "Camp"]:
		if part == "Camp" and Game.has_arg("no-camp"):
			continue
		var node: Node = load("res://%s/%s.tscn" % [part.to_lower(), part.to_lower()]).instantiate()
		node.name = part
		Game.set(part.to_lower(), node)
		add_child(node)
	_cam.far = 900
	add_child(_cam)
	_cam.make_current()
	await Game.world.build()
	Game.set_state(Game.State.MENU)
	var only := Game.arg("only").split(",", false)
	if Game.has_arg("cams"):
		for text in Game.arg("cams").split(";", false):
			var a := text.split(":")
			var v := a[2].split_floats(",")
			var row := [StringName(a[1]), v[0], v[1], v[2], v[3], v[4] if v.size() > 4 else 1.0]
			if v.size() > 5: row.append(v[5])
			if v.size() > 6: row.append(v[6])
			_list.append([a[0], row])
	else:
		for name: String in LOOKS:
			if only.is_empty() or name in only:
				for i in LOOKS[name].size():
					_list.append(["%s_%d" % [name, i], LOOKS[name][i]])
	for shot: Array in _list:
		var l: Array = shot[1]
		var xf: Transform3D = Game.world.site(l[0])
		var thing: Node3D = Game.world.sites.get_node_or_null(NodePath(l[0]))      # or the name of a landmark: HayBarn, FallenSpruce ...
		if thing:
			xf = thing.transform
		elif str(l[0]).begins_with("blaze"):                                      # blaze7: the seventh marked trunk
			var marks: PackedVector3Array = Game.world.blazes()
			xf = Transform3D(Basis.IDENTITY, marks[int(str(l[0]).substr(5)) % marks.size()])
		var at := xf * Vector3(l[1], 0, l[2])
		at.y = Game.world.ground_height(at.x, at.z) + (l[6] if l.size() > 6 else 1.65)
		if l[0] == &"dugout" and Game.world.pit_rect().has_point(Vector2(at.x, at.z)):
			at.y = xf.origin.y + .1
		await _take(shot[0], Transform3D(xf.basis * Basis(Vector3.UP, deg_to_rad(l[3])) * Basis(Vector3.RIGHT, deg_to_rad(l[4])), at), l[5], l[7] if l.size() > 7 else 80.0)
	if Game.has_arg("walks"):
		for walk: Array in WALKS:
			var way: PackedVector3Array = Game.world.path(Game.world.site(walk[0]) * Vector3(0, 0, -7), Game.world.site(walk[1]).origin)
			var long := 0.0
			for i in way.size() - 1:
				long += way[i].distance_to(way[i + 1])
			for part in 4:
				var left := long * (part + .5) / 4
				for i in way.size() - 1:
					var step := way[i].distance_to(way[i + 1])
					if left > step:
						left -= step
						continue
					var at := way[i].lerp(way[i + 1], left / step)
					at.y = Game.world.ground_height(at.x, at.z) + 1.65
					var to := way[i + 1] - way[i]
					await _take("walk_%s_%s_%d" % [walk[0], walk[1], part], Transform3D(Basis.looking_at(Vector3(to.x, -.05 * to.length(), to.z)), at), walk[2], 80.0)
					break
	get_tree().quit()


func _take(name: String, xf: Transform3D, night: float, fov: float) -> void:
	var data: GDScript = load("res://camp/nights.gd")
	var tonight: Dictionary = data.TABLE[int(night)]
	var weather: Dictionary = tonight.weather
	if night > 7.5:
		weather = tonight.turns[1].weather
	Game.atmosphere.set_weather(weather, 0.0)
	Game.atmosphere.set_hour(23.0)
	if get_meta("night", 0) != int(night):
		set_meta("night", int(night))
		Game.world.reset_forage(int(night))
		if Game.camp and Game.camp.get("things"):
			Game.camp.things.place(tonight.duplicate(true))
	_cam.fov = fov
	_cam.global_transform = xf
	await get_tree().create_timer(.5).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_jpg(Game.arg("out").path_join(name + ".jpg"), .9)
	print("%-24s draws %3d  prims %6d  at %.1f %.1f %.1f" % [name, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), xf.origin.x, xf.origin.y, xf.origin.z])
