extends Node3D
## What Pekka sees of himself: two hands, the sleeves up to the shoulder, the coat, legs and felt boots, the watch.

const Hand := preload("res://player/hand_model.gd")
const Watch := preload("res://player/watch.gd")
const WRIST := Vector3(0, 0.017, 0.060)      # in the palm frame
const FORE := 0.262           # as modelled, cuff to elbow
const UPPER := 0.28
const SHOULDER := Vector3(0.185, 0.115, 0.050)
const GONE := Basis(Vector3(0.0001, 0, 0), Vector3(0, 0.0001, 0), Vector3(0, 0, 0.0001))

var player: CharacterBody3D
var hands: Array = []
var watch: MeshInstance3D
var skel: Skeleton3D
var coat: MeshInstance3D
var snow := 0.0                    # clinging to the mittens
var _torso := Transform3D.IDENTITY
var _gap := [0.088, 0.088]
var _marked: Node3D
var _mark := ShaderMaterial.new()
var _said := Vector4.ZERO
var _lie := 0.0


func _ready() -> void:
	for i in 2:
		var h := Hand.new(); h.name = "Left" if i == 0 else "Right"; add_child(h); h.top_level = true; h.build(i); hands.append(h)
	skel = Skeleton3D.new(); skel.name = "Coat"; skel.top_level = true; add_child(skel)
	for n: String in ["chest", "skirt", "thigh_l", "thigh_r", "shin_l", "shin_r", "fore_l", "fore_r", "upper_l", "upper_r"]:
		var b := skel.add_bone(n)
		if n.begins_with("upper"): skel.set_bone_rest(b, Transform3D(Basis.IDENTITY, Vector3(0, 0, FORE)))
	skel.reset_bone_poses()
	coat = MeshInstance3D.new(); coat.mesh = load("res://player/mesh/coat.res"); coat.material_override = Hand.material("coat"); coat.layers = Defs.R_VIEW
	coat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF; coat.custom_aabb = AABB(Vector3.ONE * -1.7, Vector3.ONE * 3.4)
	skel.add_child(coat); coat.skin = skel.create_skin_from_rest_transforms(); coat.skeleton = NodePath("..")
	watch = Watch.new(); watch.name = "Watch"; add_child(watch); watch.top_level = true
	_mark.shader = preload("res://player/shaders/mark.gdshader")
	Events.snow_dug.connect(func(_p: Vector3, _h: int, _d: float, amount: float) -> void: snow = minf(snow + amount * 0.8, 0.42))


func torso() -> Transform3D: return _torso
func shoulder(i: int) -> Vector3: return _torso * (SHOULDER * Vector3(-1.0 if i == 0 else 1.0, 1, 1))
func wrist_position(i: int) -> Vector3: return player.hands.h[i].shown * WRIST


func toggle_mittens() -> void: player.body.mittens = not player.body.mittens


func update(delta: float) -> void:
	_update_pose(delta)
	if skel.visible:
		_weather(delta)
		watch.update(float(Game.ask(Game.camp, &"clock", [], 20.0)), player.land.air())


func update_paused(delta: float) -> void:
	_update_pose(delta)


func _update_pose(delta: float) -> void:
	var p := player; var head: Transform3D = p.head()
	_lie = move_toward(_lie, 1.0 if p.stance == Defs.Stance.PRONE else 0.0, delta * 3.0)
	var lean := lerpf(0.0, -0.10, float(p.stance == Defs.Stance.CROUCH)) - 1.36 * smoothstep(0.0, 1.0, _lie)
	var up := Basis(Vector3.UP, p.yaw) * Basis(Vector3.RIGHT, lean)
	var neck := head.origin + head.basis * Vector3(0, -0.09, 0.085)
	_torso = Transform3D(up, neck + up * Vector3(0, -0.27, 0.075))
	var on: bool = p.alive and Game.state != Game.State.BOOT and not (Game.state == Game.State.MENU and not Game.xr_active)
	var only_hands := Game.state == Game.State.MENU
	if skel.visible != on: skel.visible = on
	for h in hands: h.visible = on
	watch.visible = on
	if not on: return
	skel.global_transform = Transform3D(Basis.IDENTITY, _torso.origin)
	for i in 2: _arm(i, delta)
	_legs(only_hands)


# ---------------------------------------------------------------- arms
func _arm(i: int, delta: float) -> void:
	var x = player.hands.h[i]; var h: Node3D = hands[i]; var side := -1.0 if i == 0 else 1.0
	var on: bool = player.body.mittens
	h.dress(on)
	if x.obj == null and Game.xr_active: h.curl(x.grip, maxf(x.trig, x.grip * 0.7), clampf(x.grip * 1.2, 0.0, 1.0))
	else: h.pose(x.pose, x.trig)
	var palm: Transform3D = x.shown
	h.global_transform = palm
	var wrist := palm * WRIST; var sh := shoulder(i); var to := wrist - sh
	_gap[i] = move_toward(_gap[i], 0.088 if on else 0.004, delta * 0.2)
	var fore: float = FORE + _gap[i]
	var over := to.length() - (fore + UPPER) * 0.985
	if over > 0.0: sh += to.normalized() * over
	fore = FORE + float(_gap[i])
	var pole: Vector3 = _torso.basis * Vector3(0.70 * side, -1.0, 0.45)
	var el := elbow(sh, wrist, UPPER, fore, pole)
	var d := (el - wrist).normalized()
	# the cuff follows the forearm, a wrist only bends so far
	var back := palm.basis.z; var a := back.angle_to(d); var bend := Quaternion.IDENTITY
	if a > 0.01: bend = Quaternion(palm.basis.inverse() * back, palm.basis.inverse() * d).slerp(Quaternion.IDENTITY, clampf(1.0 - 1.25 / a, 0.0, 1.0))
	h.animate(delta, bend)
	var b := _aim(d, palm.basis.y)
	var o := wrist + d * float(_gap[i])
	_bone(6 + i, Transform3D(b, o)); _bone(8 + i, Transform3D(_aim((sh - el).normalized(), b.y), el))
	if i != int(Settings.value("vr/dominant_hand")):
		watch.set_hand(i)
		watch.global_transform = Transform3D(b, o)


func _bone(i: int, x: Transform3D) -> void:
	x.origin -= skel.global_position
	skel.set_bone_pose(i, x)


## +Z along d, +Y as near to face as it goes.
static func _aim(d: Vector3, face: Vector3) -> Basis:
	var x := face.cross(d); x = x.normalized() if x.length_squared() > 1e-6 else d.cross(Vector3.RIGHT).normalized()
	return Basis(x, d.cross(x), d)


## Two-bone IK: the middle joint, bent towards pole.
static func elbow(a: Vector3, c: Vector3, l1: float, l2: float, pole: Vector3) -> Vector3:
	var ac := c - a; var d := clampf(ac.length(), absf(l1 - l2) + 0.01, (l1 + l2) * 0.999); var dir := ac.normalized() if ac.length_squared() > 1e-8 else Vector3.DOWN
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d); var h := sqrt(maxf(l1 * l1 - x * x, 0.0))
	var s := pole - dir * pole.dot(dir); s = s.normalized() if s.length_squared() > 1e-8 else dir.cross(Vector3.RIGHT).normalized()
	return a + dir * x + s * h


# ---------------------------------------------------------------- coat and legs
func _legs(only_hands: bool) -> void:
	if only_hands:
		for i in 6: _bone(i, Transform3D(GONE, _torso.origin))
		return
	var flat := Basis(Vector3.UP, player.yaw); var s := smoothstep(0.0, 1.0, _lie)
	_bone(0, _torso)
	var waist := _torso * Vector3(0, -0.34, 0.0)
	var hang := flat.slerp(_torso.basis.orthonormalized(), 0.35 + 0.65 * s)
	_bone(1, Transform3D(hang, waist))
	var hip := waist + hang * Vector3(0, -0.10, 0.045)
	# the legs of a taller man are longer
	var long := maxf(1.0, (hip.y - player.global_position.y - 0.09) / 0.85) * (1.0 - s) + s
	var swing: float = sin(player._stride / 0.7 * PI) * clampf(player.speed / 1.5, 0.0, 1.0) * (1.0 if player._foot == 0 else -1.0)
	for i in 2:
		var side := -1.0 if i == 0 else 1.0
		var hj := hip + flat * Vector3(0.095 * side, 0, 0)
		var foot: Vector3 = player.global_position + flat * Vector3(0.11 * side, 0.09, 0.02 + swing * side * 0.22)
		foot = foot.lerp(hj + _torso.basis * Vector3(0.06 * side, -0.86, 0.0), s)
		var to := foot - hj
		if to.length() > 0.86 * long: foot = hj + to.normalized() * 0.86 * long
		var kn := elbow(hj, foot, 0.43 * long, 0.45 * long, (flat * Vector3(0.25 * side, 0.1, -1.0)).lerp(_torso.basis * Vector3(0.6 * side, 0, 0.4), s))
		var f1: Vector3 = (-(flat.z)).lerp(-_torso.basis.z, s)
		_bone(2 + i, Transform3D(_hang(hj - kn, f1) * Basis.from_scale(Vector3(1, long, 1)), hj)); _bone(4 + i, Transform3D(_hang(kn - foot, f1) * Basis.from_scale(Vector3(1, long, 1)), kn))


## +Y along up, -Z as near to ahead as it goes.
static func _hang(up: Vector3, ahead: Vector3) -> Basis:
	var y := up.normalized(); var x := y.cross(-ahead); x = x.normalized() if x.length_squared() > 1e-6 else Vector3.RIGHT
	return Basis(x, y, x.cross(y))


# ---------------------------------------------------------------- wet, ice, snow, frostbite
func _weather(delta: float) -> void:
	var b: RefCounted = player.body; var buried: float = player.digger.buried
	snow = maxf(maxf(snow - delta * (0.08 if player.in_dugout else 0.012), 0.0), buried * 0.34)
	var now := Vector4(b.wet_hands, b.ice_hands, 0.06 + snow, maxf(b.chill[&"fingers_l"], b.chill[&"fingers_r"]) + b.frost[&"fingers_l"] + b.frost[&"fingers_r"])
	if (now - _said).length() < 0.01: return
	_said = now
	var m := Hand.material("mitten"); m.set_shader_parameter("wet", now.x); m.set_shader_parameter("ice", now.y); m.set_shader_parameter("snow", now.z)
	Hand.material("skin").set_shader_parameter("snow", snow * 0.7)
	Hand.material("coat").set_shader_parameter("snow", 0.10 + maxf(snow * 0.5, buried * 0.5))
	for i in 2:
		var part: StringName = &"fingers_l" if i == 0 else &"fingers_r"
		hands[i].bare.set_instance_shader_parameter("frost", float(b.frost[part])); hands[i].bare.set_instance_shader_parameter("chill", float(b.chill[part]))


## aid/outline: a faint sheen on the thing within reach.
func mark(n: Node3D) -> void:
	if n == _marked: return
	if is_instance_valid(_marked): _overlay(_marked, null)
	_marked = n
	_overlay(n, _mark)


func _overlay(n: Node3D, m: Material) -> void:
	if not is_instance_valid(n): return
	for q in n.find_children("*", "MeshInstance3D", true, false): (q as MeshInstance3D).material_overlay = m
