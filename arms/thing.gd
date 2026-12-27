extends Item
## An item of this module: shows a baked model, falls, and comes to rest in the snow.
## The snow surface is a height, not a collider, so resting is decided here. Hard ground uses physics.

const Models := preload("res://arms/models.gd")

var sink := 0.02                 # how far it goes into loose snow
var half := 0.02                 # from its middle to its lower side when it lies
var flat := Vector3.UP           # local axis that ends up vertical
var level := 0.7                 # how much it lies down when it lands, 0 stays as it fell
var settled := false
var model: MeshInstance3D
var _shape: CollisionShape3D
var _t := 0.0
var _from := Transform3D.IDENTITY
var _to := Transform3D.IDENTITY


func make(item_kind: StringName, box: Vector3, offset := Vector3.ZERO) -> void:
	setup(item_kind)
	name = String(item_kind).capitalize()
	model = MeshInstance3D.new()
	model.mesh = Models.mesh(item_kind)
	model.material_override = Models.material()
	model.layers = Defs.R_WORLD
	add_child(model)
	_shape = CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = box
	_shape.shape = b
	_shape.position = offset
	add_child(_shape)
	angular_damp = 1.5
	linear_damp = 0.05
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC
	Events.snow_dug.connect(_on_dug)


func grabbed(i: int) -> void:
	unstow()
	settled = false
	set_physics_process(false)
	_view(true)
	super(i)


func let_go(i: int, velocity: Vector3, spin: Vector3) -> void:
	super(i, velocity, spin)
	release(velocity)


## Fall from here.
func release(velocity := Vector3.ZERO) -> void:
	hand = -1
	stowed = false
	settled = false
	visible = true
	collision_layer = Defs.L_ITEM
	freeze = false
	sleeping = false
	linear_velocity = velocity
	_t = 0.0
	_view(false)
	set_physics_process(true)


func stow(s: StringName) -> void:
	hand = -1
	settled = false
	visible = false
	set_physics_process(false)
	super(s)


func unstow() -> void:
	stowed = false
	visible = true


## Lie here without falling, exactly as placed.
func rest(xf: Transform3D) -> void:
	global_transform = xf
	hand = -1
	stowed = false
	visible = true
	freeze = true
	settled = true
	collision_layer = Defs.L_ITEM
	_view(false)
	set_physics_process(false)


func _view(held_now: bool) -> void:
	model.layers = Defs.R_VIEW if held_now else Defs.R_WORLD
	model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if held_now else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Height of the snow surface, or -INF where only collision counts. In the dugout's opening ground_height is the bottom
## of the pit, under Camp's floor and roof, so there things rest on what is solid.
static func snow_height(p: Vector3) -> float:
	var w := Game.world
	if w == null or not w.has_method("ground_height") or Game.ask(Game.camp, &"inside", [p], false):
		return -INF
	if w.has_method("pit_rect") and (w.pit_rect() as Rect2).grow(0.05).has_point(Vector2(p.x, p.z)):
		return -INF
	var h: float = w.ground_height(p.x, p.z)
	if Game.atmosphere and Game.atmosphere.has_method("hole_depth"):
		h -= float(Game.atmosphere.hole_depth(Vector3(p.x, h, p.z)))
	return h


func _physics_process(delta: float) -> void:
	if hand >= 0 or stowed:
		set_physics_process(false)
		return
	if freeze:
		# going into the snow
		_t = minf(_t + delta / 0.14, 1.0)
		global_transform = _from.interpolate_with(_to, 1.0 - (1.0 - _t) * (1.0 - _t))
		if _t >= 1.0:
			settled = true
			set_physics_process(false)
		return
	var p := global_position
	var h := snow_height(p)
	if h == -INF:
		if p.y < -200.0: freeze = true
	elif p.y < h + half + 0.004:
		var s: StringName = Game.ask(Game.world, &"surface_at", [p], &"snow")
		if s in [&"snow", &"crust", &"moss"]:
			_land(h, sink * (0.35 if s == &"crust" else 1.0))
		elif p.y < h - 0.03:          # hard, but nothing solid there: hold it on the surface
			_land(h, 0.0)
	if not freeze and (sleeping or (_t > 8.0)):
		freeze = true
		settled = true
		set_physics_process(false)
	_t += delta if not freeze else 0.0


func _land(h: float, depth: float) -> void:
	_from = global_transform
	var v := linear_velocity
	freeze = true
	_t = 0.0
	var b := _from.basis.orthonormalized()
	var up := b * flat
	var want := Vector3.UP if up.y >= 0.0 else Vector3.DOWN
	var axis := up.cross(want)
	if axis.length_squared() > 1e-6:
		b = Basis(axis.normalized(), up.angle_to(want) * level) * b
	var tilt := absf((b * flat).y)
	_to = Transform3D(b, Vector3(_from.origin.x, h + half - depth * lerpf(1.6, 1.0, tilt), _from.origin.z))
	if depth > 0.003:
		mark_snow(Vector3(_from.origin.x, h, _from.origin.z), clampf(half * 2.0, 0.03, 0.14), depth, Vector3(v.x, 0, v.z),
			Vector3(v.x * 0.3, absf(v.y) * 0.35, v.z * 0.3), clampf(mass * absf(v.y) * 0.08, 0.02, 0.5))


## Atmosphere draws nothing by itself: press the snow, and throw a little of it up. fly: direction and speed of the powder.
static func mark_snow(at: Vector3, radius: float, depth: float, slide: Vector3, fly: Vector3, amount: float) -> void:
	Game.ask(Game.atmosphere, &"stamp", [at, radius, depth, slide])
	if amount > 0.03 and fly.length() > 0.2:
		Game.ask(Game.atmosphere, &"powder", [at, fly, amount])


## Snow was taken away next to it: fall again.
func _on_dug(pos: Vector3, _hand: int, _depth: float, _amount: float) -> void:
	if settled and hand < 0 and not stowed and pos.distance_squared_to(global_position) < 0.36:
		var h := snow_height(global_position)
		if h > -INF and h < global_position.y - half - 0.03:
			release()


## Where the hand model belongs while it holds this.
func palm_pose(i: int) -> Transform3D:
	return global_transform * grip_for(i).affine_inverse()
