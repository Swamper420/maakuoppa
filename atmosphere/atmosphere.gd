extends Node3D
## Sky, moon, haze, wind, falling snow, the snow surface with everything done to it, light in the air, and all gfx/* and
## perf/* render settings except the forest's own. API in docs/ARCHITECTURE.md; additions:
##   set_hour(h)                                      Camp's clock, 20..30; dawn comes after 29
##   pile(pos, radius, height)                        puts snow back: pulled over a body, fallen off a roof
##   powder(pos, dir, amount)                         dust and crumbs. dir also carries the speed, m/s; amount 0..1
##   sift(pos, seconds)                               snow trickling down through a roof or from a branch
##   steam(pos_or_node, dir, seconds, dark := false)  boiling oil, or black smoke
##   add_searchlight(node, half_angle, range) / remove_searchlight(node)   the visible beam along the node's -Z, and light_at()
##   lidar_fan(node, on, half_angle, range)           sweeping sheets along -Z; surfaces show them through lidar.gdshaderinc
##   weather() -> Dictionary                          what it is like now, same keys as set_weather
##   hour() -> float ;  moon_direction() -> Vector3 ;  settle() finishes a weather change at once

const Look := preload("res://atmosphere/look.gd")
const Grid := preload("res://atmosphere/snow_grid.gd")
const Tracks := preload("res://atmosphere/tracks.gd")
const Deform := preload("res://atmosphere/snow_deform.gd")
const Patch := preload("res://atmosphere/snow_patch.gd")
const Snowfall := preload("res://atmosphere/snowfall.gd")
const Powder := preload("res://atmosphere/powder.gd")
const Beams := preload("res://atmosphere/beams.gd")
const RenderSettings := preload("res://atmosphere/render_settings.gd")
const Overlay := preload("res://atmosphere/overlay.gd")
const SNOW_SHADER := preload("res://atmosphere/shaders/snow.gdshader")
const TEX := "res://atmosphere/textures/"
const WIND_ANGLE := 0.75                     # prevailing wind, radians from +X toward +Z
const WIND_MAX := 9.0                        # m/s in the open at wind 1
const NEAR_EDGE := 13.0                      # marks closer than this need the fine ground

var env: Environment
var moon: DirectionalLight3D
var render: Node
var grid := Grid.new()
var tracks := Tracks.new()
var deform: Node
var patch: MeshInstance3D
var snow: Node3D
var puffs: MultiMeshInstance3D
var beams: Node3D

var _w := Look.CALM.duplicate()
var _from := {}
var _to := {}
var _change := 0.0                           # seconds the running change takes
var _changed := 0.0
var _apply_t := 0.0
var _hour := 22.0
var _t := 0.0
var _look := {}
var _sky := ShaderMaterial.new()
var _land_mat: ShaderMaterial
var _patch_mat: ShaderMaterial
var _pit_mat: ShaderMaterial              # the patch where it meets the dugout
var _pit_rect := Rect2()
var _codes := {}
var _land_bound := false
var _bind_t := 0.0
var _eye := Vector3(0, 1.65, 0)
var _drift := Vector3.ZERO
var _scroll := 0.0
var _spin := 0.0
var _sky_drift := 0.0
var _sky_t := 0.0
var _shelter_t := 0.0
var _pit := Transform3D.IDENTITY
var _has_pit := false


func _enter_tree() -> void:
	if _land_mat:
		return
	_land_mat = _ground_material("snow_land")
	_patch_mat = _ground_material("snow_patch")
	_pit_mat = _ground_material("snow_patch_pit")
	_set_codes(0)


func _ready() -> void:
	process_priority = 50                    # after the player and the machines have moved
	render = RenderSettings.new()
	render.name = "Render"
	add_child(render)
	_build_environment()
	patch = Patch.new()
	patch.material_override = _patch_mat
	add_child(patch)
	deform = Deform.new()
	deform.name = "Deform"
	deform.grid = grid
	deform.camera = func() -> Vector3: return _eye
	deform.material = [_land_mat, _patch_mat, _pit_mat] as Array[ShaderMaterial]
	add_child(deform)
	snow = Snowfall.new()
	snow.name = "Snowfall"
	add_child(snow)
	puffs = Powder.new()
	add_child(puffs)
	beams = Beams.new()
	beams.name = "Beams"
	beams.lit = [snow.mat, snow.gust_mat, puffs.mat] as Array[ShaderMaterial]
	add_child(beams)
	var overlay := Overlay.new()
	overlay.name = "Overlay"
	overlay.stats = render.stats
	add_child(overlay)
	Settings.watch("perf/overlay", self, overlay.set_mode)
	Settings.watch("gfx/snow_deform", self, func(q: int) -> void:
		deform.set_quality(q)
		_set_codes(deform.quality()))
	Settings.watch("gfx/snowfall_density", self, func(v: float) -> void:
		snow.density = v
		snow.refresh())
	Settings.watch("gfx/particles", self, func(v: float) -> void:
		puffs.amount = v
		snow.particles = v
		snow.refresh())
	Settings.watch("gfx/beams", self, func(v: bool) -> void: beams.enabled = v)
	Settings.watch("access/reduce_flashes", self, func(v: bool) -> void: beams.gentle = v)
	Settings.watch("gfx/shadows", self, func(_v: int) -> void: _apply_shadows())
	Settings.watch("gfx/brightness", self, func(_v: float) -> void: _apply_image())
	Settings.watch("gfx/glow", self, func(_v: bool) -> void: _apply_image())
	_apply()


# ---- weather -------------------------------------------------------------------------------------

func set_weather(cfg: Dictionary, seconds := 0.0) -> void:
	_from = _w.duplicate()
	_to = _w.duplicate()
	for k: String in Look.CALM:
		var v: Variant = cfg.get(k, cfg.get(StringName(k)))
		if v != null:
			_to[k] = float(v) if k == "temperature" else clampf(float(v), 0.0, 1.0)
	_change = maxf(seconds, 0.0)
	_changed = 0.0
	if _change == 0.0:
		_w = _to.duplicate()
		_apply()


func settle() -> void:
	if _change > 0.0:
		_change = 0.0
		_w = _to.duplicate()
		_apply()


func weather() -> Dictionary:
	return _w.duplicate()


func temperature() -> float:
	return _w.temperature


func snowfall() -> float:
	return _w.snowfall


func set_hour(h: float) -> void:
	var was := _hour
	_hour = h
	if (absf(h - was) > 0.01 and (h > 28.8 or was > 28.8)) or absf(h - was) > 1.0:
		if not _look.is_empty():
			_apply()
	elif h > 28.8:
		_hour = was                          # wait until the step is worth a new sky


func hour() -> float:
	return _hour


func moon_direction() -> Vector3:
	return Look.moon_dir()


## Gusts travel down the wind over the map, so what you hear in the trees reaches you a moment later. Metres per second.
func wind_at(pos: Vector3) -> Vector3:
	var ang := WIND_ANGLE + 0.30 * sin(_t * 0.043) + 0.16 * sin(_t * 0.171 + pos.x * 0.012)
	var ph := pos.x * 0.047 + pos.z * 0.031
	var g := 0.60 * sin(_t * 0.61 - ph) + 0.28 * sin(_t * 1.47 - ph * 2.3 + 1.3) + 0.12 * sin(_t * 3.1 - ph * 4.1)
	var v: float = _w.wind * WIND_MAX * maxf(1.0 + 0.55 * g, 0.05)
	return Vector3(cos(ang) * v, 0.05 * v * sin(_t * 1.9 + ph), sin(ang) * v)


# ---- the snow ------------------------------------------------------------------------------------

func snow_material() -> ShaderMaterial:
	return _land_mat


func _snow_here(pos: Vector3) -> float:
	if _pit_rect.has_point(Vector2(pos.x, pos.z)):
		return 0.12 if pos.y > _pit.origin.y - 0.6 else 0.0      # Camp's roof: marks show, nobody sinks in
	if Game.world and Game.world.has_method("snow_depth"):
		return Game.world.snow_depth(pos.x, pos.z)
	return 0.8


func stamp(pos: Vector3, radius: float, depth: float, dir := Vector3.ZERO) -> void:
	var limit := _snow_here(pos)
	if limit < 0.01 or depth <= 0.0:
		return
	radius = clampf(radius, 0.02, 1.5)
	depth = clampf(depth, 0.004, limit)
	var d := Vector2(dir.x, dir.z)
	d = d.normalized() if d.length() > 0.05 else Vector2.ZERO
	grid.carve(pos.x, pos.z, radius, depth, limit, false, d)
	deform.mark(Deform.PRESS, pos, radius, depth, d, limit)


func dig(pos: Vector3, radius: float, depth: float) -> float:
	var limit := _snow_here(pos)
	if limit < 0.01 or depth <= 0.0:
		return minf(hole_depth(pos), limit)
	radius = clampf(radius, 0.03, 1.5)
	grid.carve(pos.x, pos.z, radius, minf(depth, limit), limit, true)
	deform.mark(Deform.DIG, pos, radius, minf(depth, limit), Vector2.ZERO, limit)
	return grid.depth_at(pos.x, pos.z)


func pile(pos: Vector3, radius: float, height: float) -> void:
	if height <= 0.0:
		return
	radius = clampf(radius, 0.03, 1.5)
	grid.carve(pos.x, pos.z, radius, -height, INF, true)
	deform.mark(Deform.PILE, pos, radius, height, Vector2.ZERO, 0.25)


func hole_depth(pos: Vector3) -> float:
	return grid.depth_at(pos.x, pos.z)


func add_track(pos: Vector3, dir: Vector3, weight: float, who: StringName) -> void:
	var s := _snow_here(pos)
	if s < 0.02:
		return                               # ice, rock and bare floor take none
	tracks.add(pos, dir, weight * lerpf(0.35, 1.0, smoothstep(0.02, 0.15, s)), who, _t, grid.fill)


func tracks_near(pos: Vector3, radius: float, who := &"pekka") -> Array[Dictionary]:
	return tracks.near(pos, radius, who, _t, grid.fill)


## A new night: every hole and track is gone, and World puts the old trails of the forest back.
func clear_tracks() -> void:
	tracks.clear()
	grid.clear()
	deform.clear()
	Game.ask(Game.world, &"lay_trails")


# ---- in the air ----------------------------------------------------------------------------------

func powder(pos: Vector3, dir := Vector3.UP, amount := 0.4) -> void:
	puffs.burst(pos, dir, amount, _surface(pos))


func sift(pos: Vector3, seconds := 1.0) -> void:
	puffs.emitter(Powder.Kind.TRICKLE, pos, Vector3.DOWN, seconds, 22.0)


func steam(pos: Variant, dir := Vector3.UP, seconds := 3.0, dark := false) -> void:
	puffs.emitter(Powder.Kind.SMOKE if dark else Powder.Kind.STEAM, pos, dir, seconds, 11.0 if dark else 14.0)


func light_at(pos: Vector3) -> float:
	return beams.light_at(pos)


func add_searchlight(node: Node3D, half_angle: float, reach: float) -> void:
	beams.add_searchlight(node, half_angle, reach)


func remove_searchlight(node: Node3D) -> void:
	beams.remove_searchlight(node)


func lidar_fan(node: Node3D, on: bool, half_angle := 0.7, reach := 14.0) -> void:
	beams.lidar_fan(node, on, half_angle, reach)


func _ground(p: Vector3) -> float:
	return Game.world.ground_height(p.x, p.z) if Game.world and Game.world.has_method("ground_height") else 0.0


func _surface(p: Vector3) -> float:
	return _ground(p) - grid.depth_at(p.x, p.z)


# ---- construction --------------------------------------------------------------------------------

func _build_environment() -> void:
	_sky.shader = load("res://atmosphere/shaders/sky.gdshader")
	_sky.set_shader_parameter("clouds", load(TEX + "clouds.png"))
	_sky.set_shader_parameter("noise_tex", load(TEX + "macro.png"))
	_sky.set_shader_parameter("moon_dir", Look.moon_dir())
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL      # one face at a time while the weather changes, nothing otherwise
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.0                             # the sky has its own haze
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_agx_white = 6.0
	env.tonemap_agx_contrast = 1.4
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.glow_intensity = 0.55
	env.glow_bloom = 0.0
	env.glow_hdr_threshold = 0.9
	env.glow_hdr_scale = 1.4
	env.glow_hdr_luminance_cap = 4.0
	for i in 7:
		env.set_glow_level(i, [0.0, 0.5, 0.8, 0.8, 0.4, 0.0, 0.0][i])
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.basis = Basis.looking_at(-Look.moon_dir())
	moon.light_bake_mode = Light3D.BAKE_DISABLED
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	moon.light_cull_mask = 0xFFFFFFFF
	moon.shadow_normal_bias = 1.4
	moon.shadow_bias = 0.06
	moon.shadow_caster_mask = 0xFFFFFFFF & ~Defs.R_VIEW
	add_child(moon)


func _ground_material(n: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.resource_name = n
	m.shader = Shader.new()
	m.set_shader_parameter("detail", load(TEX + "detail.png"))
	m.set_shader_parameter("floor_tex", load(TEX + "floor.png"))
	m.set_shader_parameter("macro_tex", load(TEX + "macro.png"))
	m.set_shader_parameter("crystal_tex", load(TEX + "snow_crystals.png"))
	m.set_shader_parameter("moon_dir", Look.moon_dir())
	return m


## Half the screen is snow: what is not needed is compiled out.
func _set_codes(q: int) -> void:
	for m: ShaderMaterial in [_land_mat, _patch_mat, _pit_mat]:
		var d := "#define DEFORM\n" if q > 0 else ""
		if m != _land_mat:
			d = "#define DEFORM\n#define PATCH\n" + ("#define PIT\n" if m == _pit_mat else "")
		if _codes.get(m) != d:
			_codes[m] = d
			m.shader.code = SNOW_SHADER.code.replace("shader_type spatial;", "shader_type spatial;\n" + d)


func _set_ground(k: StringName, v: Variant) -> void:
	_land_mat.set_shader_parameter(k, v)
	_patch_mat.set_shader_parameter(k, v)
	_pit_mat.set_shader_parameter(k, v)


func _bind_land() -> void:
	var w: Node = Game.world
	if w == null:
		return
	if w.has_method("is_built") and not w.is_built():
		return
	if w.has_method("site"):
		_pit = w.site(&"dugout")
		_has_pit = _pit != Transform3D.IDENTITY
		var c := _pit * Vector3(0, -Defs.PIT_HALF.y * 0.5, Defs.PIT_RAMP * 0.5)
		snow.mat.set_shader_parameter("shelter", Vector4(c.x, c.y + Defs.PIT_HALF.y * 0.5, c.z, 1.0 if _has_pit else 0.0))
		snow.mat.set_shader_parameter("shelter_axis", Vector4(_pit.basis.x.x, _pit.basis.x.z, Defs.PIT_HALF.x + 0.1, Defs.PIT_HALF.z + Defs.PIT_RAMP * 0.5))
	if w.has_method("pit_rect"):
		_pit_rect = w.pit_rect()
		_set_ground("pit", Vector4(_pit_rect.position.x, _pit_rect.position.y, _pit_rect.end.x, _pit_rect.end.y))
	if w.has_method("ground_maps"):
		var g: Dictionary = w.ground_maps()
		if g.get("height") == null:
			return
		var land := Vector4(g.origin.x, g.origin.y, g.cell, 1.0)
		_set_ground("land_height", g.height)
		_set_ground("land_color", g.color)
		_set_ground("land", land)
		snow.gust_mat.set_shader_parameter("land_height", g.height)
		snow.gust_mat.set_shader_parameter("land", land)
		_land_bound = true


# ---- applying ------------------------------------------------------------------------------------

func _apply() -> void:
	if env == null:
		return
	_look = Look.build(_w, _hour)
	var l := _look
	for k in ["zenith", "horizon", "cloud_color", "ground", "dawn"]:
		_sky.set_shader_parameter(k, l[k])
	_sky.set_shader_parameter("moon", l.moon)
	_sky.set_shader_parameter("moon_color", Vector3(l.moon_color.r, l.moon_color.g, l.moon_color.b) * 1.6)
	_sky.set_shader_parameter("cloud", _w.cloud)
	_sky.set_shader_parameter("haze", l.haze)
	_sky.set_shader_parameter("stars", l.stars)
	_sky.set_shader_parameter("aurora", l.aurora)
	moon.light_color = l.moon_color.linear_to_srgb()
	moon.light_energy = l.moon_e
	moon.shadow_blur = l.blur
	_sky.set_shader_parameter("seen", l.seen)
	var far: Vector3 = l.horizon * l.seen
	env.fog_light_color = Color(far.x, far.y, far.z).linear_to_srgb()
	env.fog_density = l.fog
	var tan_el := tan(deg_to_rad(Look.MOON_EL))
	var md := Look.moon_dir()
	var flat := Vector2(md.x, md.z).normalized()
	deform.set_moon(Vector4(flat.x, flat.y, tan_el, l.penumbra))
	_set_ground("sparkle", l.sparkle)
	for k in ["amb_up", "amb_low", "amb_moon"]:
		_set_ground(k, l[k])
	_set_ground("sky_low", far)
	snow.snowfall = _w.snowfall
	snow.wind = _w.wind * smoothstep(0.0, 0.4, 0.3 + _w.snowfall)
	snow.ice = smoothstep(-15.0, -30.0, _w.temperature) * (1.0 - _w.snowfall)
	snow.fall = lerpf(0.7, 1.25, _w.snowfall)
	snow.refresh()
	for m: ShaderMaterial in [snow.mat, snow.gust_mat, puffs.mat]:
		m.set_shader_parameter("color", l.flake)
	snow.mat.set_shader_parameter("haze", l.fog)
	beams.cone_mat.set_shader_parameter("haze", l.fog)
	beams.cone_mat.set_shader_parameter("air", 0.10 + 0.22 * _w.fog + 0.30 * _w.snowfall + 0.05 * snow.ice)
	beams.fan_mat.set_shader_parameter("air", 0.12 + 0.12 * _w.fog + 0.12 * _w.snowfall)
	_apply_image()
	_apply_shadows()


func _apply_image() -> void:
	if env == null or _look.is_empty():
		return
	env.tonemap_exposure = _look.exposure * Settings.value("gfx/brightness")
	env.glow_enabled = Settings.value("gfx/glow")


func _apply_shadows() -> void:
	if moon == null or _look.is_empty():
		return
	var q: int = Settings.value("gfx/shadows")
	moon.shadow_enabled = q > 0 and moon.light_energy > 0.02
	moon.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if q == 3 else DirectionalLight3D.SHADOW_ORTHOGONAL
	# a veiled moon only grounds what is near; casters are draw calls
	moon.directional_shadow_max_distance = lerpf([0.0, 14.0, 20.0, 30.0][q], [0.0, 26.0, 42.0, 70.0][q], smoothstep(0.14, 0.40, moon.light_energy))
	moon.directional_shadow_split_1 = 0.25
	moon.directional_shadow_fade_start = 0.7
	RenderingServer.directional_shadow_atlas_set_size([256, 1024, 2048, 4096][q], true)
	RenderingServer.directional_soft_shadow_filter_set_quality([RenderingServer.SHADOW_QUALITY_HARD, RenderingServer.SHADOW_QUALITY_SOFT_VERY_LOW,
		RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM, RenderingServer.SHADOW_QUALITY_SOFT_HIGH][q])


# ---- every frame -----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	_t += delta
	if _change > 0.0:
		_changed += delta
		_apply_t -= delta
		if _apply_t <= 0.0 or _changed >= _change:
			_apply_t = 0.12
			var k := smoothstep(0.0, 1.0, _changed / _change)
			for key: String in _to:
				_w[key] = lerpf(_from[key], _to[key], k)
			if _changed >= _change:
				_change = 0.0
			_apply()
	var cam := get_viewport().get_camera_3d()
	if cam:
		_eye = cam.global_position
	# a night of heavy snow lays down about 30 cm in holes, wind helps
	grid.fill += delta * (_w.snowfall * 0.00036 + maxf(_w.wind - 0.45, 0.0) * 0.00012 * minf(_w.snowfall * 4.0 + 0.4, 1.0))

	if not _land_bound:
		_bind_t -= delta
		if _bind_t <= 0.0:
			_bind_t = 0.5
			_bind_land()
	_step_patch()
	var ground := _ground(_eye)
	var wind := wind_at(_eye)
	snow.step(delta, wind, _eye, fmod(_t, 3600.0), ground)
	puffs.step(delta, wind, _surface)
	_drift -= (wind * 0.75 + Vector3(0, -0.4 - _w.snowfall * 0.6, 0)) * delta
	if _drift.length_squared() > 1e6:
		_drift = Vector3.ZERO
	beams.step(delta, _eye, _drift, _t, _ground)
	var speed := Vector2(wind.x, wind.z).length()
	_scroll = fmod(_scroll + speed * delta, 10000.0)
	RenderingServer.global_shader_parameter_set("atmo_wind", Vector4(cos(WIND_ANGLE), sin(WIND_ANGLE), speed, _scroll))
	var snakes: float = smoothstep(0.35, 0.95, _w.wind) * 0.8 * clampf(float(Settings.value("gfx/particles")) * 1.25, 0.0, 1.0)
	if snakes > 0.0 or _spin > 0.0:
		_spin = fposmod(_spin + (1.0 + speed * 0.8) * delta, 7560.0) if snakes > 0.0 else 0.0
		_set_ground("spin", Vector4(cos(WIND_ANGLE), sin(WIND_ANGLE), _spin, snakes))
	# clouds and aurora move too slowly to need a new sky every frame
	_sky_t -= delta
	if _sky_t <= 0.0 and (_w.wind > 0.02 or _look.get("aurora", 0.0) > 0.0):
		_sky_t = 0.1 if _w.cloud < 0.95 or _look.aurora > 0.0 else 1.0
		_sky_drift = _t * (0.00004 + 0.00022 * _w.wind)
		_sky.set_shader_parameter("drift", _sky_drift)


func _step_patch() -> void:
	var want: bool = _land_bound and deform.ready_gpu and deform.quality() > 0 and deform.any_near(_eye, NEAR_EDGE)
	if want:
		_patch_mat.set_shader_parameter("eye", _eye)
		_pit_mat.set_shader_parameter("eye", _eye)
		if patch.follow(_eye) or not patch.visible:
			var by_pit := _pit_rect.has_area() and _pit_rect.intersects(Rect2(patch.center - Vector2.ONE * Patch.HALF, Vector2.ONE * Patch.HALF * 2.0))
			patch.material_override = _pit_mat if by_pit else _patch_mat
			_set_ground("gap", patch.gap())
			patch.visible = true
	elif patch.visible:
		patch.visible = false
		_set_ground("gap", Vector4(1, 1, 0, 0))
