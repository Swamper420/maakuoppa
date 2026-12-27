extends Handle
## A part on a wreck that comes off if you hold on and pull for a moment.

var owner_unit: Node3D
var spec: Dictionary
var what: StringName
var pulled := 0.0            # 0..1
var auto := false            # desktop: one press, and the hands do the work
var _start := Vector3.INF
var _need := 1.3


func setup(unit: Node3D, d: Dictionary) -> void:
	owner_unit = unit
	spec = d
	what = d.kind
	label = d.label
	reach = 0.07
	pose = &"fist"
	top_level = true
	enabled = false
	_need = {&"battery": 1.6, &"wire": 1.8, &"hydraulic": 2.0}.get(what, 1.1)
	pressed.connect(func(_i: int) -> void: auto = true)


func reset() -> void:
	pulled = 0.0
	auto = false
	enabled = false
	_start = Vector3.INF


func _process(delta: float) -> void:
	if owner_unit == null or not enabled:
		return
	var t: Transform3D = owner_unit.part_transform(spec)
	# it gives a little before it comes
	if hand >= 0 or auto:
		t.origin += t.basis.z * 0.03 * pulled + Vector3(sin(pulled * 70.0), 0, cos(pulled * 53.0)) * 0.003
	global_transform = t
	if auto:
		_work(delta, 1.0)


func grabbed(i: int) -> void:
	super(i)
	_start = Vector3.INF


func held(i: int, palm: Transform3D, delta: float) -> void:
	super(i, palm, delta)
	if _start == Vector3.INF:
		_start = palm.origin
	# leaning into it helps
	_work(delta, 0.6 + clampf(palm.origin.distance_to(_start) * 9.0, 0.0, 1.0))


func _work(delta: float, force: float) -> void:
	if not enabled:
		return
	var before := pulled
	pulled += delta / _need * force
	if hand >= 0 and int(before * 7.0) != int(pulled * 7.0):
		Game.ask(Game.player, &"haptic", [hand, 0.25 + 0.4 * pulled, 0.03])
	if int(before * 3.0) != int(pulled * 3.0):
		Game.ask(Game.audio, &"play", [&"salvage_pull", global_position, -4.0, 0.9 + 0.2 * randf()])
	if pulled >= 1.0:
		_free()


func _free() -> void:
	enabled = false
	auto = false
	var i := hand
	var xf := global_transform
	owner_unit.take_part(spec)
	Events.noise.emit(xf.origin, 6.0, &"clang")
	var item: Variant = Game.ask(Game.arms, &"spawn_item", [what, xf])
	if i >= 0:
		Game.ask(Game.player, &"drop", [i])
		if item is Item:
			Game.ask(Game.player, &"give", [item, i])
	elif item is Item and Game.player and Game.player.has_method("give"):
		Game.player.give(item)
