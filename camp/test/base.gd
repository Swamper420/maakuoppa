extends SceneTree
## Camp alone, with stand-ins for everyone else. Scripts that name the autoloads can only be loaded once those are up,
## so tests load() them in run().

var fails := 0
var game: Node
var events: Node
var settings: Node
var camp: Node
var player: Node
var machines: Node
var arms: Node


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	game = root.get_node("Game")
	events = root.get_node("Events")
	settings = root.get_node("Settings")
	await call(&"run")
	print("FAILED %d" % fails if fails else "ok")
	quit(1 if fails else 0)


func ok(v: bool, what: String) -> void:
	print(("  ok    " if v else "  FAIL  ") + what)
	if not v:
		fails += 1


func scene() -> void:
	var f: GDScript = load("res://camp/test/fakes.gd")
	player = f.Man.new()
	machines = f.Machines.new()
	arms = f.Arms.new()
	game.player = player
	game.machines = machines
	game.arms = arms
	game.world = f.Land.new()
	game.audio = f.Voice.new()
	game.atmosphere = Node3D.new()
	game.ui = Node.new()
	var main := Node3D.new()
	root.add_child(main)
	camp = (load("res://camp/camp.tscn") as PackedScene).instantiate()
	game.camp = camp
	for n: Node in [game.world, game.atmosphere, game.audio, arms, machines, camp, player, game.ui]:
		main.add_child(n)
	await process_frame


## Wait for something, at most this many game seconds.
func until(what: Callable, seconds := 30.0) -> bool:
	var t := 0.0
	while t < seconds:
		if what.call():
			return true
		await process_frame
		t += root.get_process_delta_time()
	return what.call()


func secs(s: float) -> void:
	await create_timer(s).timeout
