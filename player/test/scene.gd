extends Node
## Main game, then a staged moment for a picture:  tools/run.sh --scene res://player/test/scene.tscn -- --pose=dig --site=start --shot=... --shot-after=9
## --pose= dig bury buried watch bare eat warm look bow walk run aim cold   --yaw --pitch (degrees, relative to the site)
var _t := 0.0
var _pose := ""
var _yaw := 0.0
func _ready() -> void:
	get_tree().root.add_child.call_deferred((load("res://core/main.tscn") as PackedScene).instantiate())
	while Game.state != Game.State.MENU: await get_tree().process_frame
	Game.ask(Game.ui, &"close")
	Events.fade.emit(0.0, 0.1)
	Game.set_state(Game.State.PLAYING)
	var p: Node = Game.player; _pose = Game.arg("pose", "look")
	Game.ask(Game.atmosphere, &"set_weather", [{temperature = float(Game.arg("air", "-14")), snowfall = 0.0, wind = 0.1, fog = 0.2, cloud = 0.45, moon = 0.8}])
	var st := Defs.Stance.PRONE if _pose in ["bury", "buried", "crawl"] else (Defs.Stance.CROUCH if _pose in ["dig", "crouch"] else Defs.Stance.STAND)
	var s: Transform3D = Game.world.site(StringName(Game.arg("site", "start"))); s = s.translated_local(Vector3(float(Game.arg("dx", "0")), 0, float(Game.arg("dz", "0")))); p.place(s, st); _yaw = p.yaw
	for k: StringName in [&"twig", &"puolukka", &"sammal"]: p.give(Game.ask(Game.arms, &"spawn_item", [k, s]))
	if _pose in ["bow", "aim"]: p.give(Game.ask(Game.arms, &"crossbow"))
	if _pose in ["skillet"]: p.give(Game.ask(Game.arms, &"skillet"))
	if _pose == "buried": p.set_buried(1.0); p.set_twig(true)
	if _pose == "bare" or Game.has_arg("bare"): p.body.mittens = false; p.body.frost[&"fingers_l"] = int(Game.arg("frost", "1")); p.body.chill[&"fingers_r"] = 0.6
	if Game.has_arg("wet"): p.body.wet_hands = 1.0; p.body.ice_hands = float(Game.arg("wet"))
	if Game.has_arg("core"): p.body.core = float(Game.arg("core"))
func _process(delta: float) -> void:
	if _pose == "": return
	_t += delta
	var pitch: float = {"dig": -48.0, "bury": -32.0, "watch": -58.0, "bare": -45.0, "look": -45.0, "body": -75.0, "buried": 0.0}.get(_pose, -6.0)
	Game.player.bot_input({look = Vector2(_yaw + deg_to_rad(float(Game.arg("yaw", "0"))), deg_to_rad(float(Game.arg("pitch", str(pitch))))), dig = _pose == "dig", bury = _pose == "bury", eat = _pose == "eat" and fmod(_t, 4.0) > 2.0,
		warm = _pose in ["warm", "bare"], move = Vector2(0, 1) if _pose in ["walk", "run", "crawl"] else Vector2.ZERO, run = _pose == "run", weapon = "bow" if _pose in ["bow", "aim"] else ("skillet" if _pose == "skillet" else ""), aim = _pose == "aim"})
