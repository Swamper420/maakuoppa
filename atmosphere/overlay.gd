extends Node
## perf/overlay. A small 3D readout low in the VR view that drifts lazily after the gaze—never head-locked, never rolling.

const FONT := preload("res://ui/fonts/IBMPlexMono-Medium.ttf")
const DIST := 1.4
const DROP := -0.27
const YAW_OFF := 0.12

var mode := 0
var stats: Callable       # -> Dictionary from render_settings.gd
var _label3d: Label3D
var _t := 0.0
var _frames := 0
var _worst := 0.0
var _yaw := 0.0
var _pitch := DROP
var _drifting := false
var _placed := false
var _last_eye := Vector3.ZERO


func set_mode(m: int) -> void:
	mode = m
	set_process(m > 0)
	if m > 0 and not is_instance_valid(_label3d):
		_label3d = Label3D.new()
		_label3d.name = "PerfOverlay"
		_label3d.top_level = true
		_label3d.pixel_size = 0.00095
		_label3d.font = FONT
		_label3d.font_size = 30
		_label3d.outline_size = 8
		_label3d.no_depth_test = true
		_label3d.render_priority = 80
		_label3d.outline_render_priority = 79
		_label3d.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_label3d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_label3d)
	if is_instance_valid(_label3d):
		_label3d.visible = m > 0 and not bool(Game.ask(Game.ui, &"is_open", [], false))
	if m == 0:
		_placed = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_process(mode > 0)


func _process(delta: float) -> void:
	if is_instance_valid(_label3d):
		var menu_open := bool(Game.ask(Game.ui, &"is_open", [], false))
		_label3d.visible = mode > 0 and not menu_open
		if not menu_open:
			_follow(delta)
	_t += delta
	_frames += 1
	_worst = maxf(_worst, delta)
	if _t < 0.25:
		return
	var fps := _frames / _t
	var text := "%.0f fps" % fps
	if mode == 2 and stats.is_valid():
		var s: Dictionary = stats.call()
		text += "   worst %.1f ms\nGPU %.1f / %.1f ms   CPU %.1f ms   script %.1f ms\n%d draws   %.0fk tris   %.0f MB\n%s" % [
			_worst * 1000.0, s.gpu, s.budget, s.cpu, Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000.0,
			Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, s.res]
	_t = 0.0
	_frames = 0
	_worst = 0.0
	if is_instance_valid(_label3d):
		_label3d.text = text


func _camera() -> Camera3D:
	var c: Camera3D = Game.ask(Game.player, &"camera")
	if c and c.is_inside_tree():
		return c
	return get_viewport().get_camera_3d()


func _follow(delta: float) -> void:
	var cam := _camera()
	if cam == null:
		return
	var eye := cam.global_position
	var f := -cam.global_basis.z
	var goal_y := atan2(-f.x, -f.z) + YAW_OFF
	var goal_p := clampf(asin(clampf(f.y, -1.0, 1.0)) + DROP, -0.9, 0.5)
	if not _placed or eye.distance_to(_last_eye) > 3.0:
		_yaw = goal_y
		_pitch = goal_p
		_drifting = false
		_placed = true
	else:
		var dy := wrapf(goal_y - _yaw, -PI, PI)
		var dp := goal_p - _pitch
		if absf(dy) > 0.42 or absf(dp) > 0.26:
			_drifting = true
		if _drifting:
			var k := 1.0 - exp(-3.0 * delta)
			_yaw += dy * k
			_pitch += dp * k
			if absf(dy) < 0.03 and absf(dp) < 0.03:
				_drifting = false
	_last_eye = eye
	var dir := Vector3(-sin(_yaw) * cos(_pitch), sin(_pitch), -cos(_yaw) * cos(_pitch))
	_label3d.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP), eye + dir * DIST)
