extends RefCounted
## OpenXR controller in tracking space. Use the aim direction (including roll)
## and the grip position. Artificial turning and walking never enter throw velocity.
const Estimator := preload("res://player/throw_estimator.gd")

var tracker: XRControllerTracker
var name: StringName
var pose := Transform3D.IDENTITY
var tracked := false
var grip := false
var press := false
var release := false
var trigger := false
var click := false
var action := false
var tap := false
var stance := false
var stick := Vector2.ZERO
var est := Estimator.new()
var _side: float
var _ready := false


func _init(i: int) -> void:
	name = &"left_hand" if i == 0 else &"right_hand"
	_side = -1.0 if i == 0 else 1.0


func reset() -> void:
	_ready = false
	est.clear()


func button(key: StringName) -> bool:
	if not tracked: return false
	var v: Variant = tracker.get_input(key)
	return v if v is bool else (v is float and v > 0.55)


func _analog(key: StringName, fallback: StringName) -> float:
	var v: Variant = tracker.get_input(key)
	if v is float and v > 0.02: return v
	return 1.0 if button(fallback) else 0.0


func _pose(key: StringName) -> XRPose:
	if not tracker or not tracker.has_pose(key): return null
	var p := tracker.get_pose(key)
	return p if p and p.has_tracking_data else null


func read(hand, t: float, active: bool) -> void:
	tracker = XRServer.get_tracker(name) as XRControllerTracker
	var aim := _pose(&"aim")
	var handle := _pose(&"grip")
	if not aim: aim = _pose(&"default")
	tracked = aim != null or handle != null
	if tracked:
		pose = (aim if aim else handle).get_adjusted_transform()
		if handle: pose.origin = handle.get_adjusted_transform().origin
		if not aim: pose.basis *= Basis(Vector3.RIGHT, deg_to_rad(-55.0))
		pose.basis *= Basis(Vector3.BACK, -_side * PI / 2.0)
		est.add(pose.origin, pose.basis.get_rotation_quaternion(), t)
	var g := _analog(&"grip", &"grip_click") if tracked else 0.0
	var tr := _analog(&"trigger", &"trigger_click") if tracked else 0.0
	var a := button(&"ax_button")
	stance = false
	stick = Vector2.ZERO
	if tracked and active:
		var v: Variant = tracker.get_input(&"primary")
		# WMR and Vive wands have no lower/upper face button pair.
		match tracker.profile:
			"/interaction_profiles/microsoft/motion_controller", "/interaction_profiles/samsung/odyssey_controller":
				a = button(&"secondary_click")
				stance = button(&"primary_click")
			"/interaction_profiles/htc/vive_controller":
				if button(&"primary_click") and v is Vector2:
					a = v.length() < 0.42
					stance = v.y < -0.5
					if a: v = Vector2.ZERO
		var dz: float = Settings.value("ctl/deadzone")
		if v is Vector2 and v.length() > dz:
			stick = v.normalized() * clampf((v.length() - dz) / (0.95 - dz), 0.0, 1.0)
	else:
		reset()
	# The press that selected Continue must never shoot, grab or turn.
	if not _ready:
		_ready = active and tracked and not a and tr < 0.25 and g < 0.25 and stick.length() < 0.25
		g = 0.0
		tr = 0.0
		a = false
		stick = Vector2.ZERO
		grip = false
	hand.grip = g
	hand.trig = tr
	var down := g > (0.22 if grip else 0.48)
	press = down and not grip
	release = grip and not down
	grip = down
	down = tr > (0.3 if trigger else 0.55)
	click = down and not trigger
	trigger = down
	tap = a and not action
	action = a
