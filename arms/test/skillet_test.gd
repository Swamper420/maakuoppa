extends SceneTree
func _initialize() -> void: root.add_child.call_deferred(load("res://arms/test/skillet.gd").new())
