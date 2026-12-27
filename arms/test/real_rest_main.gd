extends SceneTree
func _initialize() -> void: root.add_child.call_deferred(load("res://arms/test/real_rest.gd").new())
