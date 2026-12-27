extends Node
## Darkness. A rectangle on the screen, a full-view triangle pair in VR; nothing at all while the level is zero.

var level := 0.0
var goal := 0.0
var _speed := 1.0
var _rect: ColorRect
var _layer: CanvasLayer
var _mesh: MeshInstance3D
var _mat: ShaderMaterial


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Game.xr_active:
		_mat = ShaderMaterial.new()
		_mat.shader = preload("res://ui/field/fade.gdshader")
		_mat.render_priority = 90
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		_mesh = MeshInstance3D.new()
		_mesh.mesh = q
		_mesh.material_override = _mat
		_mesh.custom_aabb = AABB(Vector3.ONE * -1e4, Vector3.ONE * 2e4)
		_mesh.ignore_occlusion_culling = true
		_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_mesh)
	else:
		_layer = CanvasLayer.new()
		_layer.layer = 50
		_rect = ColorRect.new()
		_rect.color = Color.BLACK
		_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_layer.add_child(_rect)
		add_child(_layer)
	set_level(level)
	Events.fade.connect(to)


func to(black: float, seconds: float) -> void:
	goal = clampf(black, 0.0, 1.0)
	if seconds <= 0.01:
		set_level(goal)
		return
	_speed = maxf(absf(goal - level), 0.01) / seconds
	set_process(true)


func set_level(v: float) -> void:
	level = v
	goal = v
	_show()
	set_process(false)


func _show() -> void:
	var on := level > 0.002
	var a := level * level * (3.0 - 2.0 * level)
	if _mesh:
		_mesh.visible = on
		_mat.set_shader_parameter("level", a)
	elif _layer:
		_layer.visible = on
		_rect.color.a = a


func _process(delta: float) -> void:
	level = move_toward(level, goal, _speed * minf(delta, 0.1))
	_show()
	if is_equal_approx(level, goal):
		set_process(false)
