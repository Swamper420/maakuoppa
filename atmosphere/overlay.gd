extends Node
## perf/overlay. Desktop: a corner label. Headset: the same text as a small panel low in the view.

var mode := 0
var stats: Callable       # -> Dictionary from render_settings.gd
var _layer: CanvasLayer
var _label: Label
var _label3d: Label3D
var _t := 0.0
var _frames := 0
var _worst := 0.0
var _script := 0.0


func set_mode(m: int) -> void:
	mode = m
	set_process(m > 0)
	if m > 0 and _layer == null:
		_layer = CanvasLayer.new()
		_layer.layer = 120
		add_child(_layer)
		_label = Label.new()
		_label.position = Vector2(12, 8)
		_label.add_theme_font_size_override("font_size", 15)
		_label.add_theme_constant_override("outline_size", 5)
		_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
		_layer.add_child(_label)
	if _layer:
		_layer.visible = m > 0
	if _label3d and is_instance_valid(_label3d):
		_label3d.visible = m > 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(mode > 0)


func _process(delta: float) -> void:
	_t += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _t < 0.25:
		return
	var fps := _frames / _t
	var text := "%.0f fps" % fps
	if mode == 2:
		var s: Dictionary = stats.call()
		text += "   worst %.1f ms\nGPU %.1f / %.1f ms   CPU %.1f ms   script %.1f ms\n%d draws   %.0fk tris   %.0f MB\n%s" % [
			_worst * 1000.0, s.gpu, s.budget, s.cpu, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, s.res]
	_t = 0.0
	_frames = 0
	_worst = 0.0
	_label.text = text
	if Game.xr_active:
		if not is_instance_valid(_label3d):
			var cam := _xr_camera()
			if cam == null:
				return
			_label3d = Label3D.new()
			_label3d.name = "PerfOverlay"
			_label3d.pixel_size = 0.0007
			_label3d.font_size = 32
			_label3d.outline_size = 8
			_label3d.no_depth_test = true
			_label3d.render_priority = 100
			_label3d.outline_render_priority = 99
			_label3d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			_label3d.position = Vector3(-0.12, -0.30, -1.0)
			_label3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cam.add_child(_label3d)
		_label3d.text = text


func _xr_camera() -> Camera3D:
	for vp: Viewport in [get_viewport()]:
		if vp.use_xr:
			return vp.get_camera_3d()
	return null
