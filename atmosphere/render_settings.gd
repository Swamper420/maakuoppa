extends Node
## Applies gfx/* and perf/* engine settings to the viewport and runs the dynamic-resolution governor.

const HZ := [0.0, 72.0, 80.0, 90.0, 120.0, 144.0]
const STEP := 0.05
const LOWEST := 0.6                         # dynamic resolution never goes under this
const TARGET := 0.88                        # share of the frame the GPU may use

var dyn := 1.0                              # current dynamic-resolution factor
var gpu_ms := 0.0
var cpu_ms := 0.0
var budget_ms := 11.1
var _t := 0.0
var _busy := 0.0
var _idle := 0.0
var _cool := 3.0
var _xr: OpenXRInterface
var _multiplier := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_xr = XRServer.find_interface("OpenXR") as OpenXRInterface
	if _xr:
		_xr.session_begun.connect(_apply_xr)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for k in ["gfx/render_scale", "gfx/msaa", "gfx/anisotropy", "gfx/shadows"]:
		Settings.watch(k, self, func(_v: Variant) -> void: apply())
	for k in ["perf/refresh_rate", "perf/foveation"]:
		Settings.watch(k, self, func(_v: Variant) -> void: _apply_xr())
	Settings.watch("perf/dynamic_res", self, func(on: bool) -> void:
		if not on and dyn != 1.0:
			dyn = 1.0
			_scale())
	if DisplayServer.get_name() != "headless":
		Settings.watch("perf/vsync", self, func(v: bool) -> void:
			if not Game.xr_active and not Game.has_arg("bench"):
				DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if v else DisplayServer.VSYNC_DISABLED))
		Settings.watch("perf/window_mode", self, _window_mode)


func _window_mode(m: int) -> void:
	var modes := [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
	var now := DisplayServer.window_get_mode()
	if now == modes[m] or (m == 0 and now == DisplayServer.WINDOW_MODE_MAXIMIZED):
		return
	DisplayServer.window_set_mode(modes[m])


func apply() -> void:
	var vp := get_viewport()
	vp.msaa_3d = int(Settings.value("gfx/msaa")) as Viewport.MSAA
	vp.use_debanding = true                 # a night sky bands without it
	vp.anisotropic_filtering_level = int(Settings.value("gfx/anisotropy")) as Viewport.AnisotropicFiltering
	# one searchlight casts shadows, so its atlas quadrant can be most of the map
	vp.positional_shadow_atlas_size = [0, 1024, 2048, 2048][int(Settings.value("gfx/shadows"))]
	vp.positional_shadow_atlas_16_bits = true
	vp.set_positional_shadow_atlas_quadrant_subdiv(0, Viewport.SHADOW_ATLAS_QUADRANT_SUBDIV_1)
	RenderingServer.positional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_LOW, RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM][int(Settings.value("gfx/shadows"))])
	_scale()
	_apply_xr()


## In a headset gfx/render_scale resizes the swapchain and only the dynamic part scales here.
func _scale() -> void:
	var vp := get_viewport()
	var rs: float = Settings.value("gfx/render_scale")
	var s := dyn if vp.use_xr else rs * dyn
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = s
	vp.texture_mipmap_bias = log(s) / log(2.0) * 0.5 if s < 1.0 else 0.0      # sharper mips keep the grain through the upscale


func _apply_xr() -> void:
	var vp := get_viewport()
	var fov: int = Settings.value("perf/foveation")
	vp.vrs_mode = Viewport.VRS_XR if vp.use_xr and fov > 0 else Viewport.VRS_DISABLED
	if _xr == null or not _xr.is_initialized():
		return
	var rs: float = Settings.value("gfx/render_scale")
	if not is_equal_approx(rs, _multiplier):
		_multiplier = rs
		_xr.render_target_size_multiplier = rs
	_xr.foveation_level = fov
	_xr.foveation_dynamic = false                                              # it flickered on Steam Frame
	if fov > 0:                                                                # desktop GPUs foveate through variable rate shading
		_xr.vrs_min_radius = [40.0, 36.0, 28.0, 22.0][fov]
		_xr.vrs_strength = [0.1, 0.45, 0.75, 1.1][fov]
	var want: float = HZ[int(Settings.value("perf/refresh_rate"))]
	if want > 0.0:
		var best := 0.0
		for r in _xr.get_available_display_refresh_rates():
			if absf(r - want) < absf(best - want):
				best = r
		if best > 0.0:
			_xr.display_refresh_rate = best


func refresh_hz() -> float:
	if Game.xr_active and _xr:
		var r := _xr.display_refresh_rate
		return r if r > 10.0 else 90.0
	var hz := DisplayServer.screen_get_refresh_rate() if DisplayServer.get_name() != "headless" else 60.0
	return clampf(hz, 30.0, 144.0)            # -1 when unknown


func _process(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = 0.5
		budget_ms = 1000.0 / refresh_hz()
	var rid := get_viewport().get_viewport_rid()
	var k := 1.0 - exp(-delta * 8.0)
	gpu_ms = lerpf(gpu_ms, RenderingServer.viewport_get_measured_render_time_gpu(rid), k)
	cpu_ms = lerpf(cpu_ms, RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu(), k)
	if Settings.value("perf/dynamic_res") and not Game.has_arg("shot") and not Game.has_arg("bench"):
		govern(gpu_ms, delta)


## Quick to give up pixels, slow to take them back, never oscillating: raising needs enough headroom that the predicted
## cost after the step still fits.
func govern(gpu: float, delta: float) -> void:
	var target := budget_ms * TARGET
	_cool = maxf(_cool - delta, 0.0)
	_busy = _busy + delta if gpu > target else maxf(_busy - delta, 0.0)
	var up := dyn + STEP
	_idle = _idle + delta if gpu * (up * up) / (dyn * dyn) < target * 0.90 else 0.0
	if _cool > 0.0:
		return
	if _busy > 0.35 and dyn > LOWEST + 0.001:
		var ideal := dyn * sqrt(target / maxf(gpu, 0.01))
		dyn = maxf(snappedf(clampf(ideal, dyn - 0.15, dyn - STEP), STEP), LOWEST)
		_cool = 0.8
		_busy = 0.0
		_scale()
	elif _idle > 3.0 and dyn < 0.999:
		dyn = minf(snappedf(up, STEP), 1.0)
		_cool = 1.5
		_idle = 0.0
		_scale()


func stats() -> Dictionary:
	var vp := get_viewport()
	var size := Vector2(vp.get_visible_rect().size)
	if vp.use_xr and _xr:
		size = _xr.get_render_target_size()
	size *= vp.scaling_3d_scale
	return {gpu = gpu_ms, cpu = cpu_ms, budget = budget_ms,
		res = "%d x %d%s   scale %d%%   %.0f Hz" % [size.x, size.y, " per eye" if vp.use_xr else "", roundi(vp.scaling_3d_scale * 100.0), refresh_hz()]}
