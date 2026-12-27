extends Node3D
## Reach the workbench with either controller. The ledger and recipes live on the UI board.

const Plan := preload("res://camp/plan.gd")

var camp: Node
var work := Handle.new()


func _ready() -> void:
	work.position = Plan.BENCH.get_center()
	work.position.y = Plan.BENCH.end.y + 0.06
	work.label = "Workbench"
	work.reach = 0.33
	work.pressed.connect(_open)
	work.taken.connect(_open)
	add_child(work)


func _open(hand: int) -> void:
	if hand >= 0 and work.hand == hand:
		Game.ask(Game.player, &"drop", [hand])
		if work.hand == hand:
			work.let_go(hand, Vector3.ZERO, Vector3.ZERO)
	if Game.playing() and camp._is_in():
		camp.unload(false)
		Game.ask(Game.ui, &"open_menu", ["bench"])
