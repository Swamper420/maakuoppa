extends Node
## Screenshot / benchmark harness, active only with user args:
##   --cam=x,y,z,yaw_deg,pitch_deg[,fov]   force a free camera.
##   --cam=site:x,y,z,yaw,pitch[,fov]       the same, relative to a site of the map (see Defs.SITES)
##   --shot=/abs/file.png                  save screenshot after --shot-after seconds (default 3)
##   --shots=N --shot-every=s              take a sequence (file_0.png ...)
##   --bench=seconds                       print BENCH {json} after warmup of 4 s, then quit
##   --quit-after=seconds

var _cam: Camera3D
var _t := 0.0
var _site: StringName = &""
var _local := Transform3D.IDENTITY
var _cpu: PackedFloat32Array = []
var _gpu: PackedFloat32Array = []
var _frame: PackedFloat32Array = []
var _proc: PackedFloat32Array = []
var _shots_done := 0
var _next_shot := 0.0


func _ready() -> void:
	process_priority = 10000
	process_mode = Node.PROCESS_MODE_ALWAYS
	if Game.has_arg("cam"):
		var spec := Game.arg("cam")
		if ":" in spec:
			_site = StringName(spec.get_slice(":", 0))
			spec = spec.get_slice(":", 1)
		var p := spec.split_floats(",")
		_cam = Camera3D.new()
		add_child(_cam)
		_cam.position = Vector3(p[0], p[1], p[2])
		_cam.rotation_degrees = Vector3(p[4] if p.size() > 4 else 0.0, p[3] if p.size() > 3 else 0.0, 0)
		_cam.fov = p[5] if p.size() > 5 else 75.0
		_cam.far = 900.0
		_local = _cam.transform
		_cam.make_current()
	_next_shot = float(Game.arg("shot-after", "3"))
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	if Game.has_arg("bench"):
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0


func _process(delta: float) -> void:
	_t += delta
	if _site != &"" and Game.world and Game.world.has_method("site"):
		_cam.global_transform = Game.world.site(_site) * _local
	if _cam and not _cam.current:
		_cam.make_current()
	if Game.has_arg("shot") and _t >= _next_shot and _shots_done < int(Game.arg("shots", "1")):
		_shoot()
	if Game.has_arg("bench"):
		_bench(delta)
	if Game.has_arg("quit-after") and _t > float(Game.arg("quit-after")):
		get_tree().quit()


func _shoot() -> void:
	var n := int(Game.arg("shots", "1"))
	var path := Game.arg("shot")
	if n > 1:
		path = path.get_basename() + "_%d.png" % _shots_done
	_shots_done += 1
	_next_shot = _t + float(Game.arg("shot-every", "1"))
	# OpenXR owns its swapchain. The window texture is black on Monado.
	# Capture a single centre-eye preview with the same world and camera pose.
	var vp := get_viewport()
	var preview: SubViewport
	if vp.use_xr:
		var eye := vp.get_camera_3d()
		if eye != null:
			preview = SubViewport.new()
			preview.size = Vector2i(1280, 960)
			preview.msaa_3d = vp.msaa_3d
			preview.render_target_update_mode = SubViewport.UPDATE_ONCE
			add_child(preview)
			var cam := Camera3D.new()
			cam.near = eye.near
			cam.far = eye.far
			cam.fov = 85.0
			cam.cull_mask = eye.cull_mask
			preview.add_child(cam)
			cam.global_transform = eye.global_transform
			vp = preview
	await RenderingServer.frame_post_draw
	vp.get_texture().get_image().save_png(path)
	if preview: preview.queue_free()
	print("SHOT ", path)
	if _shots_done >= n and not Game.has_arg("bench") and not Game.has_arg("quit-after"):
		get_tree().quit()


func _bench(delta: float) -> void:
	if _t < 4.0:
		return
	var rid := get_viewport().get_viewport_rid()
	_frame.append(delta * 1000.0)
	_cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu())
	_gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(rid))
	_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	if _t > 4.0 + float(Game.arg("bench")):
		set_process(false)
		var out := {
			fps = snappedf(1000.0 / _avg(_frame), 0.1),
			frame_p50 = _pct(_frame, 0.5), frame_p99 = _pct(_frame, 0.99),
			render_cpu_ms = snappedf(_avg(_cpu), 0.01), gpu_ms = snappedf(_avg(_gpu), 0.01),
			gpu_p99 = _pct(_gpu, 0.99), script_ms = snappedf(_avg(_proc), 0.01),
			physics_ms = snappedf(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.01),
			draw_calls = Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
			prims = Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
			vram_mb = snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
			nodes = Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
			size = str(get_viewport().get_visible_rect().size),
		}
		print("BENCH ", JSON.stringify(out))
		get_tree().quit()


func _avg(a: PackedFloat32Array) -> float:
	var s := 0.0
	for v in a: s += v
	return s / maxf(a.size(), 1.0)


func _pct(a: PackedFloat32Array, p: float) -> float:
	var b := a.duplicate()
	b.sort()
	return snappedf(b[int((b.size() - 1) * p)], 0.01) if b.size() else 0.0
