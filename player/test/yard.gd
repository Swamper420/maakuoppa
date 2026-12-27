extends Node3D
## Player alone on the stand-in land, with the off-screen tools:
##   tools/run.sh --scene res://player/test/yard.tscn -- --pose=dig --shot=/abs.png --shot-after=2
## --pose= idle look dig bury buried warm eat twig watch bare frozen cold bow   --yaw= --pitch= degrees   --air=-14 --night-light

var _pose := ""
var _t := 0.0


func _enter_tree() -> void:
	Game.main = self


func _ready() -> void:
	var xr := XRServer.find_interface("OpenXR")
	if not Game.has_arg("flat") and xr and (xr.is_initialized() or xr.initialize()): Game.xr_active = true; get_viewport().use_xr = true
	var w: Node = (load("res://player/test/fake_land.gd") as GDScript).new(); w.name = "World"; add_child(w); Game.world = w
	var a: Node = (load("res://player/test/fake_arms.gd") as GDScript).new(); a.name = "Arms"; add_child(a); Game.arms = a
	var env := WorldEnvironment.new(); var e := Environment.new(); e.background_mode = Environment.BG_COLOR
	var day := Game.has_arg("day")
	e.background_color = Color(0.35, 0.42, 0.52) if day else Color(0.020, 0.028, 0.042)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.55, 0.65, 0.85); e.ambient_light_energy = 0.5 if day else 0.10
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC; env.environment = e; add_child(env)
	var s := DirectionalLight3D.new(); s.rotation_degrees = Vector3(-38, float(Game.arg("moon", "150")), 0); s.light_color = Color(0.72, 0.82, 1.0); s.light_energy = 1.1 if day else 0.30; s.shadow_enabled = true; add_child(s)
	var p: Node = (load("res://player/player.tscn") as PackedScene).instantiate(); p.name = "Player"; Game.player = p; add_child(p)
	for k in ["shot", "bench", "quit-after", "cam"]:
		if Game.has_arg(k): add_child((load("res://core/dev_harness.gd") as GDScript).new()); break
	await get_tree().process_frame
	Game.set_state(Game.State.PLAYING)
	_pose = Game.arg("pose", "idle")
	var st := Defs.Stance.PRONE if _pose in ["bury", "buried", "prone", "crawl"] else (Defs.Stance.CROUCH if _pose in ["dig", "crouch"] else Defs.Stance.STAND)
	p.place(Transform3D(Basis.IDENTITY, w.site(&"start").origin), st)
	p.give(a.spawn_item(&"puolukka", Transform3D.IDENTITY)); p.give(a.spawn_item(&"twig", Transform3D.IDENTITY))
	if _pose == "bow": p.give(a.bow)
	if _pose == "buried": p.set_buried(1.0); p.set_twig(true)
	if _pose == "cold": p.body.core = float(Game.arg("core", "33.2"))
	if _pose == "bare" or Game.has_arg("bare"): p.body.mittens = false
	if _pose == "frozen": p.body.wet_hands = 1.0; p.body.ice_hands = 1.0


func _process(delta: float) -> void:
	if _pose == "" or Game.xr_active: return
	_t += delta
	var pitch: float = {"dig": -50.0, "bury": -35.0, "watch": -62.0, "bare": -48.0, "frozen": -48.0, "look": -48.0, "body": -75.0, "buried": 0.0}.get(_pose, -5.0)
	Game.player.bot_input({look = Vector2(deg_to_rad(float(Game.arg("yaw", "0"))), deg_to_rad(float(Game.arg("pitch", str(pitch))))),
		dig = _pose == "dig", bury = _pose == "bury", eat = _pose == "eat" and _t > 0.5, twig = _pose == "twig" and _t > 0.5, warm = _pose == "warm" or _pose in ["bare", "frozen", "look"],
		move = Vector2(0, 1) if _pose in ["walk", "run", "crawl"] else Vector2.ZERO, run = _pose == "run", weapon = "bow" if _pose == "bow" else "", aim = Game.has_arg("aim")})
