class_name Handle
extends Node3D
## A fixed thing a hand can hold and move: hatch, shutter bolt, valve, drawer, notebook corner.
## Connect to `moved`, or extend it. While held the hand model stays on the handle.

signal taken(hand: int)
signal moved(hand: int, palm: Transform3D, delta: float)
signal released(hand: int, velocity: Vector3)
signal pressed(hand: int)            # desktop: a plain press of the use key; VR: trigger while holding

var enabled := true
var hand := -1
var reach := 0.05
var pose: StringName = &"fist"
var break_distance := 0.45          # the hand slips off when it is this far away
var label := ""                     # desktop hint, e.g. "Open hatch"


func _enter_tree() -> void:
	Grab.add(self)


func _exit_tree() -> void:
	Grab.remove(self)


func grab_distance(palm: Vector3, _hand: int) -> float:
	if not enabled or hand >= 0:
		return INF
	return maxf(palm.distance_to(global_position) - reach, 0.0)


## World pose of the palm while holding. Default: at the node, as it is turned.
func palm_pose(_i: int) -> Transform3D:
	return global_transform.orthonormalized()


func grabbed(i: int) -> void:
	hand = i
	taken.emit(i)


func held(i: int, palm: Transform3D, delta: float) -> void:
	moved.emit(i, palm, delta)


func let_go(i: int, velocity: Vector3, _spin: Vector3) -> void:
	hand = -1
	released.emit(i, velocity)


func trigger(_i: int, _value: float) -> void: pass
func trigger_pressed(i: int) -> void: pressed.emit(i)
func trigger_released(_i: int) -> void: pass
