extends Node3D
## Puts a slip into the world as one quad: a small viewport rendered only when the text changes. VR only.

const PX_PER_M := 1000.0         # canvas pixels per metre at scale 1

var vp: SubViewport
var slip: Control
var quad: MeshInstance3D
var _mat: ShaderMaterial


func setup(s: Control, priority := 95) -> void:
	slip = s
	slip.unit = 1.35
	top_level = true
	vp = SubViewport.new()
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp.add_child(slip)
	add_child(vp)
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://ui/vr/panel.gdshader")
	_mat.set_shader_parameter("tex", vp.get_texture())
	_mat.render_priority = priority
	quad = MeshInstance3D.new()
	quad.mesh = QuadMesh.new()
	quad.material_override = _mat
	quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(quad)
	visible = false


## metres: width of one design unit in the world
func refresh(metres: float) -> void:
	var s: Vector2 = slip.layout()
	vp.size = Vector2i(s).max(Vector2i(8, 8))
	(quad.mesh as QuadMesh).size = s / slip.unit * metres
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE


func set_fade(a: float) -> void:
	_mat.set_shader_parameter("fade", a)
