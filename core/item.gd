class_name Item
extends RigidBody3D
## Anything Pekka can pick up. Modules extend this. The Player module drives it through the functions below;
## test hands and tracked hands use the same interface, so an item never needs to know which one it is.
##
## Hand frame: fingers along -Z, palm faces -Y, thumb of the right hand on -X. Origin in the middle of the palm.

signal taken(hand: int)
signal dropped(hand: int)

var kind: StringName = &""
var hand := -1                 # main hand holding it, -1 when loose
var stowed := false            # on the body or in the stash; hidden from hands unless the slot offers it
var grip := Transform3D.IDENTITY   # item in the palm frame of a right hand (mirrored in x for the left)
var pose: StringName = &"fist"     # finger pose: "fist|pinch|pistol|cradle|flat|bow"
var reach := 0.0               # grab radius around grab_point() on top of the hand's own
var slot: StringName = &"pocket"   # where it goes when stowed: "hip|back|quiver|pocket"


func _enter_tree() -> void:
	Grab.add(self)


func _exit_tree() -> void:
	Grab.remove(self)


func setup(item_kind: StringName) -> void:
	kind = item_kind
	mass = maxf(float(Defs.item(kind).get("kg", 0.2)), 0.02)
	collision_layer = Defs.L_ITEM
	collision_mask = Defs.L_SOLID | Defs.L_MACHINE | Defs.L_ITEM
	continuous_cd = true
	can_sleep = true


func grab_point() -> Vector3:
	return global_position


func grab_distance(palm: Vector3, _hand: int) -> float:
	if stowed or hand >= 0:
		return INF
	return maxf(palm.distance_to(grab_point()) - reach, 0.0)


func grip_for(i: int) -> Transform3D:
	if i == Defs.Hand.RIGHT:
		return grip
	var m := Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	return m * grip * m


func grabbed(i: int) -> void:
	hand = i
	freeze = true
	collision_layer = 0
	taken.emit(i)
	Events.item_grabbed.emit(self, i)


## Called every rendered frame while held. palm is the world pose of the palm. Override to lag, lever or aim.
func held(i: int, palm: Transform3D, _delta: float) -> void:
	global_transform = palm * grip_for(i)


func let_go(i: int, velocity: Vector3, spin: Vector3) -> void:
	hand = -1
	freeze = false
	collision_layer = Defs.L_ITEM
	linear_velocity = velocity
	angular_velocity = spin
	dropped.emit(i)
	Events.item_dropped.emit(self, i)


## Trigger while held, 0..1 every frame, plus edges.
func trigger(_i: int, _value: float) -> void: pass
func trigger_pressed(_i: int) -> void: pass
func trigger_released(_i: int) -> void: pass


## The free hand near a held item. Return a node with the grabbable interface (a second grip, the string, a
## magazine) or null.
func second_grip(_i: int, _palm: Vector3) -> Node3D:
	return null


## Bot poses. Where the hands go relative to the camera: {main: Transform3D, off: Transform3D or null}, in camera
## space, for the action "idle|aim|work". work_t is 0..1 through the work action. Empty = use the default pose.
func desk_pose(_action: StringName, _work_t: float) -> Dictionary:
	return {}


## Assisted interaction while holding the action button: seconds the action needs (0 = nothing to do) and the call that does it.
func desk_work_time() -> float: return 0.0
func desk_work(_t: float) -> void: pass       # progress 0..1, called every frame while held
func desk_work_done() -> void: pass
func desk_work_cancel() -> void: pass


func stow(s: StringName) -> void:
	stowed = true
	freeze = true
	collision_layer = 0
	Events.item_stowed.emit(self, s)


func unstow() -> void:
	stowed = false


## For the save file. Override together with load_state.
func save_state() -> Dictionary: return {kind = kind}
func load_state(_d: Dictionary) -> void: pass
