extends Node3D
## One hand: skeleton of a palm, five digits of three joints and a cuff, dressed in a mitten or bare.
## Frame of core/item.gd: fingers -Z, palm -Y, thumb of the right hand -X, origin on the palm.

const MIRROR := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
const CUFF := 16
# index, middle, ring, little, thumb: [spread towards the thumb, bend of each joint] in radians
const POSES := {
	&"open": [[.12, .22, .34, .20], [.02, .26, .38, .22], [-.08, .30, .42, .24], [-.18, .34, .44, .26], [.0, .10, .22, .15]],
	&"flat": [[.10, .02, .04, .02], [.02, .02, .04, .02], [-.08, .02, .04, .02], [-.20, .04, .05, .03], [.0, -.05, .05, .0]],
	&"fist": [[.03, 1.28, 1.42, .75], [.0, 1.34, 1.45, .80], [-.02, 1.36, 1.45, .80], [-.05, 1.36, 1.40, .75], [-.35, .55, .60, .55]],
	&"pinch": [[-.02, .88, .72, .35], [-.03, .92, .78, .38], [-.05, 1.00, .90, .45], [-.08, 1.06, 1.0, .5], [-.42, .42, .28, .20]],
	# food and small things between the finger pads and the thumb, out in front where he sees them and where they reach the mouth first
	&"offer": [[.00, .46, .40, .24], [-.01, .50, .42, .25], [-.03, .56, .46, .27], [-.06, .64, .52, .30], [-.40, .52, .22, .12]],
	&"pistol": [[.08, .42, .55, .30], [.0, 1.18, 1.32, .72], [-.02, 1.24, 1.34, .74], [-.05, 1.26, 1.30, .70], [-.28, .40, .42, .35]],
	&"cradle": [[.12, .58, .72, .40], [.03, .62, .78, .42], [-.05, .66, .80, .44], [-.14, .72, .80, .44], [.05, .10, .30, .25]],
	&"bow": [[.03, .80, 1.15, .55], [.0, .84, 1.18, .58], [-.02, .92, 1.22, .60], [-.05, 1.0, 1.25, .62], [-.10, .25, .45, .35]],
	&"claw": [[.10, .38, .62, .42], [.02, .42, .66, .44], [-.06, .46, .68, .44], [-.15, .50, .68, .44], [.0, .25, .40, .30]],
}
const TEXTURES := {"mitten": ["knit", "leather"], "skin": ["skin_c", "skin_n"], "coat": ["cloth", "leather"]}

static var _mats := {}

var side := 1
var skel: Skeleton3D
var mitten: MeshInstance3D
var bare: MeshInstance3D
var _want := PackedFloat32Array()
var _now := PackedFloat32Array()
var _thumb := Quaternion.IDENTITY
var _cuff := Quaternion.IDENTITY
var _set := false


static func material(kind: String) -> ShaderMaterial:
	if not _mats.has(kind):
		var m := ShaderMaterial.new(); m.shader = load("res://player/shaders/%s.gdshader" % kind)
		for t: String in TEXTURES.get(kind, []): m.set_shader_parameter(t, load("res://player/tex/%s.png" % t))
		m.set_shader_parameter("noise_tex", load("res://player/tex/noise.png"))
		_mats[kind] = m
	return _mats[kind]


static func clear_cache() -> void:
	_mats.clear()


func build(p_side: int) -> void:
	side = p_side; var s := "r" if side == 1 else "l"
	skel = Skeleton3D.new(); add_child(skel)
	mitten = _part("mitten_" + s, "mitten"); bare = _part("bare_" + s, "skin")
	bare.visible = false
	for b: Dictionary in mitten.mesh.get_meta("bones"):
		var i := skel.add_bone(b.name); skel.set_bone_parent(i, int(b.parent))
		var c: Array = b.basis; var x := Transform3D(Basis(Vector3(c[0], c[1], c[2]), Vector3(c[3], c[4], c[5]), Vector3(c[6], c[7], c[8])), Vector3(b.pos[0], b.pos[1], b.pos[2]))
		if side == 0: x = Transform3D(MIRROR * x.basis * MIRROR, MIRROR * x.origin)
		skel.set_bone_rest(i, x)
	skel.reset_bone_poses()
	_thumb = skel.get_bone_rest(13).basis.get_rotation_quaternion()
	var skin := skel.create_skin_from_rest_transforms()
	for m: MeshInstance3D in [mitten, bare]: m.skin = skin; m.skeleton = NodePath("..")
	_want.resize(20); _now.resize(20)
	pose(&"open"); _now = _want.duplicate(); _write()


func _part(mesh: String, mat: String) -> MeshInstance3D:
	var m := MeshInstance3D.new(); m.mesh = load("res://player/mesh/%s.res" % mesh); m.material_override = material(mat)
	m.layers = Defs.R_VIEW; m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.custom_aabb = AABB(Vector3.ONE * -0.3, Vector3.ONE * 0.6)
	skel.add_child(m)
	return m


func dress(on: bool) -> void:
	if mitten.visible != on: mitten.visible = on; bare.visible = not on; _set = false


## Named pose; index 0..1 squeezes the trigger finger further.
func pose(name_: StringName, index := 0.0) -> void:
	var a: Array = POSES.get(name_, POSES[&"fist"])
	for d in 5:
		for k in 4: _want[d * 4 + k] = a[d][k]
	if name_ == &"pistol": _want[1] += 0.12 * index; _want[2] += 0.38 * index


## A free hand under real fingers: each digit between open and fist.
func curl(grip: float, trigger: float, thumb: float) -> void:
	var o: Array = POSES[&"open"]; var f: Array = POSES[&"fist"]
	for d in 5:
		var t := trigger if d == 0 else (thumb if d == 4 else grip)
		for k in 4: _want[d * 4 + k] = lerpf(o[d][k], f[d][k], t)


func animate(delta: float, bend := Quaternion.IDENTITY) -> void:
	var e := 1.0 - exp(-delta * 20.0); var moving := not _set
	for i in 20:
		var d := _want[i] - _now[i]
		if absf(d) > 0.002: _now[i] += d * e; moving = true
	if moving: _write()
	if _cuff.angle_to(bend) > 0.004: _cuff = bend; skel.set_bone_pose_rotation(CUFF, bend)


func _write() -> void:
	_set = true
	var m := -1.0 if side == 0 else 1.0
	var stiff := 0.86 if mitten.visible else 1.0        # wool between the joints
	for d in 5:
		var b := 1 + d * 3; var i := d * 4
		var q := Quaternion(Vector3.UP, _now[i] * m) * Quaternion(Vector3.RIGHT, -_now[i + 1] * stiff)
		skel.set_bone_pose_rotation(b, _thumb * q if d == 4 else q)
		skel.set_bone_pose_rotation(b + 1, Quaternion(Vector3.RIGHT, -_now[i + 2] * stiff))
		skel.set_bone_pose_rotation(b + 2, Quaternion(Vector3.RIGHT, -_now[i + 3] * stiff))
