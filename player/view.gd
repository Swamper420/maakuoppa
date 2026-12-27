extends Node3D
var player: CharacterBody3D
var _boxes: Array = []
func _ready() -> void:
	for i in 2:
		var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = Vector3(0.09, 0.03, 0.18); m.mesh = b; m.top_level = true; add_child(m); _boxes.append(m)
func torso() -> Transform3D:
	var h: Transform3D = player.head(); var up := Basis(Vector3.UP, player.yaw)
	if player.stance == Defs.Stance.PRONE: up = up * Basis(Vector3.RIGHT, -1.35)
	return Transform3D(up, h.origin + up * Vector3(0, -0.33, 0.04))
func update(_d: float) -> void:
	for i in 2: _boxes[i].global_transform = player.hands.h[i].shown
func toggle_mittens() -> void: player.body.mittens = not player.body.mittens
func mark(_n: Node3D) -> void: pass
