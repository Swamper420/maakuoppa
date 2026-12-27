extends Node3D
## Stand-in for Arms: plain items, so that hands, slots and digging can be tested alone.

class Thing extends Item:
	var worked := 0
	var pulls := 0
	func setup(k: StringName) -> void:
		super(k)
		var c := CollisionShape3D.new(); var s := SphereShape3D.new(); s.radius = 0.05; c.shape = s; add_child(c)
		slot = &"back" if k == &"crossbow" else (&"hip" if k == &"skillet" else (&"quiver" if k == &"bolt" else &"pocket"))
		if k in [&"twig", &"puolukka", &"sammal"]: pose = &"pinch"
	func desk_work_time() -> float: return 0.5 if kind == &"crossbow" else 0.0
	func desk_work_done() -> void: worked += 1
	func trigger_pressed(_i: int) -> void: pulls += 1

var bow: Thing
var pan: Thing
var made := 0
var quiver := 3


func _ready() -> void:
	bow = spawn_item(&"crossbow", Transform3D(Basis.IDENTITY, Vector3(1, 1.2, -1))); pan = spawn_item(&"skillet", Transform3D(Basis.IDENTITY, Vector3(1.4, 1.2, -1)))


func crossbow() -> Item: return bow
func skillet() -> Item: return pan
func spawn_item(kind: StringName, xf: Transform3D, _o := {}) -> Item:
	var t := Thing.new(); t.setup(kind); t.freeze = true; t.freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC; add_child(t); t.global_transform = xf; made += 1
	return t
func remove_item(it: Item) -> void: it.queue_free()
func quiver_take(_i: int) -> Item:
	if quiver <= 0: return null
	quiver -= 1; return spawn_item(&"bolt", Transform3D.IDENTITY)
func quiver_put(it: Item) -> bool: quiver += 1; it.queue_free(); return true
