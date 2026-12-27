extends Handle
## What the free hand can take on the bow: the fore-end, or the string.

var bow: Node3D
var is_string := false
var palm_at := Transform3D.IDENTITY    # the real palm, last frame
var offset := Vector3.ZERO             # where it took hold, in the bow's frame


func _init() -> void:
	pose = &"cradle"
	reach = 0.055
	break_distance = 0.34


func grab_distance(palm: Vector3, i: int) -> float:
	if hand >= 0 or bow == null or not bow.offers(self, i):
		return INF
	var p: Vector3 = bow.to_local(palm)
	if is_string:
		var n: Vector3 = bow.nock_point()
		# fingers hook the string near its middle
		return maxf(p.distance_to(Vector3(clampf(p.x, -0.07, 0.07), n.y, n.z)) - 0.075, 0.0)
	return maxf(p.distance_to(Vector3(0, 0.030, clampf(p.z, -0.43, -0.16))) - reach, 0.0)


func grabbed(i: int) -> void:
	palm_at = palm_pose(i)
	super(i)
	bow.grip_taken(self, i)


func held(i: int, palm: Transform3D, delta: float) -> void:
	palm_at = palm
	super(i, palm, delta)
	if is_string:
		bow.pull(palm, delta)


func let_go(i: int, velocity: Vector3, spin: Vector3) -> void:
	super(i, velocity, spin)
	if is_string:
		bow.string_released(i)


func palm_pose(i: int) -> Transform3D:
	return bow.global_transform * (bow.string_palm(i) if is_string else bow.fore_palm(i))
