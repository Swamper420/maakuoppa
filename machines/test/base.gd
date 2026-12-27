extends SceneTree
## Common ground of the tests: fakes around the real module, time by hand.

const Fakes := preload("res://machines/test/fakes.gd")
const DT := 1.0 / 60.0

var game: Node
var events: Node
var world: Node
var air: Node
var me: Node
var camp: Node
var arms: Node
var m: Node
var fails := 0
var started := false


func _process(_d: float) -> bool:
	if not started:
		started = true
		game = root.get_node("Game")
		events = root.get_node("Events")
		_go()
	return false


func _go() -> void:
	world = Fakes.World.new()
	air = Fakes.Atmosphere.new()
	me = Fakes.Player.new()
	camp = Fakes.Camp.new()
	arms = Fakes.Arms.new()
	var land := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = WorldBoundaryShape3D.new()
	land.add_child(shape)
	world.add_child(land)
	for x: Array in [["world", world], ["atmosphere", air], ["player", me], ["camp", camp], ["arms", arms]]:
		game.set(x[0], x[1])
		root.add_child(x[1])
	m = load("res://machines/machines.tscn").instantiate()
	m.manual = true
	game.machines = m
	root.add_child(m)
	await physics_frame
	await physics_frame
	await run()
	print("%s: %s" % [get_script().resource_path.get_file(), "OK" if fails == 0 else "%d FAILED" % fails])
	quit(1 if fails > 0 else 0)


func run() -> void:
	pass


func tick(seconds: float, until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		m.step(DT)
		air.clock += DT
		t += DT
		if until.is_valid() and until.call():
			return t
	return -1.0 if until.is_valid() else t


func fresh() -> void:
	m.clear()
	m.level = 0
	m.pin_count = 0
	m.director.on = false
	me.at = Vector3.ZERO
	me.stance = 0
	me.heat = 0.6
	me.noise = 0.0
	me.cover = 0.0
	me.still = 0.0
	me.alive = true
	me.in_dugout = false
	me.held_by = null
	me.hurts = 0
	world.dim = 1.0
	world.over = 0.0
	world.walls.clear()
	air.marks.clear()
	air.cold = -14.0
	air.wind = Vector3.ZERO


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])
