extends Node
## Test case base: the module alone in an empty tree. Override run().
var ok := true
var arms: Node


func check(c: bool, what: String) -> void:
	if not c: ok = false
	print(("ok   " if c else "FAIL ") + what)


func near(a: float, b: float, eps: float, what: String) -> void:
	check(absf(a - b) <= eps, "%s: %.4f, expected %.4f ± %.4f" % [what, a, b, eps])


func _ready() -> void:
	arms = load("res://arms/arms.tscn").instantiate()
	arms.name = "Arms"
	Game.arms = arms
	add_child(arms)
	await get_tree().process_frame
	await run()
	print("RESULT ", "PASS" if ok else "FAIL")
	get_tree().quit(0 if ok else 1)


func run() -> void: pass
func ticks(n: int) -> void:
	for i in n: await get_tree().physics_frame
