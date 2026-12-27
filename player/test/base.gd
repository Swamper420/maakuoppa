extends SceneTree
## Small frame for the tests of this module. Autoloads are nodes here, not names.

var fails := 0
var game: Node
var events: Node
var player: Node
var land: Node
var arms: Node


func _initialize() -> void: _go.call_deferred()


func _go() -> void:
	await process_frame
	game = root.get_node("Game"); events = root.get_node("Events")
	await run()
	print("PASS" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)


func run() -> void: pass


func ok(c: bool, what: String) -> void:
	if not c: fails += 1
	print(("  ok   " if c else "  FAIL ") + what)


func near(v: float, lo: float, hi: float, what: String) -> void:
	ok(v >= lo and v <= hi, "%s = %.4f  (%.3f .. %.3f)" % [what, v, lo, hi])


func scene(flat := true) -> void:
	land = (load("res://player/test/fake_land.gd") as GDScript).new(); land.flat = flat; root.add_child(land); game.world = land
	arms = (load("res://player/test/fake_arms.gd") as GDScript).new(); root.add_child(arms); game.arms = arms
	player = (load("res://player/player.tscn") as PackedScene).instantiate(); root.add_child(player); game.player = player
	game.set_state(game.State.PLAYING)
	await physics_frame
	player.place(land.site(&"start"))


## Runs frames until so many seconds of game time are over.
func secs(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()
