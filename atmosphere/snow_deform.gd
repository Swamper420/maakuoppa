extends Node
## Relief of the snow on the GPU. Three maps share one compute shader: two windows that travel with the player, addressed
## toroidally in world space (moving only clears and replays the strip that came into view), and one coarse map of the whole
## land so that a trail stays readable from afar. Nothing is dispatched while nothing changes. Every mark is also kept in a
## history on the CPU, so holes are still there when you walk back.

const SHADER := preload("res://atmosphere/shaders/deform.glsl")
# per gfx/snow_deform: [size, metres] of the near and the far window, size of the whole-map texture
const QUALITY := [[], [512, 8.0, 512, 24.0, 1024], [1024, 12.0, 1024, 24.0, 2048], [2048, 16.0, 1024, 24.0, 2048]]
const WHOLE := 512.0                        # m, centred on the origin
const HISTORY := 16000
const STRIDE := 9                           # x z radius depth dx dz kind fill snow
const CELL := 4.0
const PER_FRAME := 48                       # marks per frame and window
const TEXELS := 220000                      # and texels to work out again per frame and window, about 0.5 ms on a headset
const BANDS := 16                           # new snow settles on one strip of a window per frame
const SETTLE := 0.0012                      # m of new snow between two rounds
const PRESS := 0
const DIG := 1
const PILE := 2
const CLEAR := 3
const FILL := 4
const DERIVE := 5
const SLUMP := 6

var material: Array[ShaderMaterial] = []
var grid: RefCounted                        # snow_grid.gd
var camera: Callable                        # -> Vector3
var moon := Vector4(1, 0, 0.6, 0.1)         # horizontal direction to the moon, tan elevation, penumbra
var jobs := 0                               # dispatches so far, for tests
var ready_gpu := false

var _q := 0
var _rd: RenderingDevice
var _shader: RID
var _pipe: RID
var _w: Array[Dictionary] = []              # {size, ext, texel, whole, center, a, b, set, res_a, res_b, queue, dirty}
var _hist := PackedFloat32Array()
var _n := 0
var _cells := {}
var _any := false


func _ready() -> void:
	_hist.resize(HISTORY * STRIDE)


func _exit_tree() -> void:
	for m in material:
		for k in ["near_a", "near_b", "far_a", "far_b", "whole_a"]:
			m.set_shader_parameter(k, null)
	var owned := _owned.duplicate()
	var shader := _shader
	var rd := _rd
	_owned.clear()
	_shader = RID()
	_pipe = RID()
	RenderingServer.call_on_render_thread(_free_rd.bind(rd, owned, shader))


static func available() -> bool:
	return RenderingServer.get_rendering_device() != null


func quality() -> int:
	return _q


func set_quality(q: int) -> void:
	if not available():
		q = 0
	if q == _q:
		return
	_q = q
	RenderingServer.call_on_render_thread(_free_all)
	_w.clear()
	ready_gpu = false
	if q > 0:
		var c: Array = QUALITY[q]
		for i in 3:
			var size: int = c[i * 2]
			var ext: float = WHOLE if i == 2 else c[i * 2 + 1]
			_w.append({size = size, ext = ext, texel = ext / size, whole = i == 2, center = Vector2.ZERO if i == 2 else Vector2(1e6, 1e6),
				a = RID(), b = RID(), set = RID(), res_a = Texture2DRD.new(), res_b = Texture2DRD.new() if i < 2 else null, queue = PackedInt32Array(), derive = [], band = BANDS, bands = PackedFloat32Array(), relight = false})
			_w[-1].bands.resize(BANDS)
			_w[-1].bands.fill(grid.fill)
		RenderingServer.call_on_render_thread(_create.bind(_w))
		for i in mini(_n, HISTORY):
			_w[2].queue.append(i)
	bind_all()


func bind_all() -> void:
	for m in material:
		m.set_shader_parameter("near_a", _w[0].res_a if _q else null)
		m.set_shader_parameter("near_b", _w[0].res_b if _q else null)
		m.set_shader_parameter("far_a", _w[1].res_a if _q else null)
		m.set_shader_parameter("far_b", _w[1].res_b if _q else null)
		m.set_shader_parameter("whole_a", _w[2].res_a if _q else null)
		m.set_shader_parameter("whole_inv", 1.0 / WHOLE)
		_push_windows(m)


func _push_windows(m: ShaderMaterial) -> void:
	for i in 2:
		var on := _q > 0
		m.set_shader_parameter(["near_win", "far_win"][i], Vector4(_w[i].center.x, _w[i].center.y, 2.0 / _w[i].ext, _w[i].texel) if on else Vector4(1e6, 1e6, 1, 1))


func clear() -> void:
	_n = 0
	_cells.clear()
	_any = false
	for w in _w:
		w.queue.clear()
		w.derive.clear()
		w.bands.fill(grid.fill)
		w.band = BANDS
		_render([[w, CLEAR, Vector2i.ZERO, Vector2i(w.size, w.size), PackedFloat32Array(), 0]])


func mark(kind: int, pos: Vector3, radius: float, depth: float, dir: Vector2, snow: float) -> void:
	var i := _n % HISTORY
	var o := i * STRIDE
	if _n >= HISTORY:
		var old := Vector2i(floori(_hist[o] / CELL), floori(_hist[o + 1] / CELL))
		var arr: PackedInt32Array = _cells.get(old, PackedInt32Array())
		var at := arr.find(i)
		if at >= 0:
			arr.remove_at(at)
			_cells[old] = arr
	_n += 1
	_hist[o] = pos.x
	_hist[o + 1] = pos.z
	_hist[o + 2] = radius
	_hist[o + 3] = depth
	_hist[o + 4] = dir.x
	_hist[o + 5] = dir.y
	_hist[o + 6] = kind
	_hist[o + 7] = grid.fill
	_hist[o + 8] = snow
	var c := Vector2i(floori(pos.x / CELL), floori(pos.z / CELL))
	var list: PackedInt32Array = _cells.get(c, PackedInt32Array())
	list.append(i)
	_cells[c] = list
	_any = true
	for w in _w:
		if w.whole or _covers(w, pos.x, pos.z, radius):
			w.queue.append(i)


func _covers(w: Dictionary, x: float, z: float, r: float) -> bool:
	var half: float = w.ext * 0.5 - r * 1.9 - 0.1
	return absf(x - w.center.x) < half and absf(z - w.center.y) < half


## Is there any mark within r (in steps of 4 m) of here?
func any_near(p: Vector3, r: float) -> bool:
	if not _any:
		return false
	for cz in range(floori((p.z - r) / CELL), floori((p.z + r) / CELL) + 1):
		for cx in range(floori((p.x - r) / CELL), floori((p.x + r) / CELL) + 1):
			if _cells.has(Vector2i(cx, cz)):
				return true
	return false


## The moonlight inside holes is baked into the maps; call this when the moon has moved or gone behind cloud.
func set_moon(m: Vector4) -> void:
	if (m - moon).length() < 0.03:
		return
	moon = m
	if _any:
		for i in mini(2, _w.size()):
			_w[i].relight = true
			_w[i].band = 0


func _first(w: Dictionary) -> Vector2i:
	return Vector2i(roundi((w.center.x - w.ext * 0.5) / w.texel), roundi((w.center.y - w.ext * 0.5) / w.texel))


func _process(_delta: float) -> void:
	if _q == 0 or not ready_gpu:
		return
	var at: Vector3 = camera.call()
	var list := []
	for i in 2:
		_follow(_w[i], Vector2(at.x, at.z), list)
	for w in _w:
		_settle(w, list)
	for w in _w:
		if not w.queue.is_empty():
			_marks(w, list)
	for i in 2:
		var todo: Array = _w[i].derive
		var area := 0
		while not todo.is_empty() and area < TEXELS:
			var r: Rect2i = todo.pop_front()
			area += r.get_area()
			list.append([_w[i], DERIVE, r.position, r.size, PackedFloat32Array(), 0])
	if not list.is_empty():
		_render(list)


## New snow, strip by strip, so that no single frame pays for a whole window.
func _settle(w: Dictionary, list: Array) -> void:
	var step := SETTLE * (6.0 if w.whole else 1.0)          # the coarse map has little relief to lose
	if w.band >= BANDS:
		if not _any or grid.fill - w.bands[BANDS - 1] < step:
			return
		w.band = 0
	while w.band < BANDS:
		var b: int = w.band
		w.band += 1
		var first := _first(w)
		var r := Rect2i(first + Vector2i(0, b * w.size / BANDS), Vector2i(w.size, w.size / BANDS))
		var f: float = grid.fill - w.bands[b]
		if not w.whole and not _marked(Rect2(Vector2(r.position) * w.texel, Vector2(r.size) * w.texel).grow(0.5)):
			w.bands[b] = grid.fill
			continue                                            # nothing here to fill
		w.bands[b] = grid.fill
		if f > 0.0:
			list.append([w, FILL, r.position, r.size, PackedFloat32Array(), f])
		if not w.whole and (f > 0.0 or w.relight):
			w.derive.append(r)
		if b == BANDS - 1:
			w.relight = false
		return
	w.relight = false


func _marked(r: Rect2) -> bool:
	for cz in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
		for cx in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			if _cells.has(Vector2i(cx, cz)):
				return true
	return false


func _marks(w: Dictionary, list: Array) -> void:
	var q: PackedInt32Array = w.queue
	var n := mini(q.size(), PER_FRAME)
	var now: float = grid.fill
	var area := 0
	for k in n:
		if area > TEXELS:
			n = k
			break
		var i := q[k]
		var o := i * STRIDE
		var x := _hist[o]
		var z := _hist[o + 1]
		var r := _hist[o + 2]
		if not w.whole and not _covers(w, x, z, r):
			continue
		var kind := int(_hist[o + 6])
		var depth := _hist[o + 3]
		var limit := _hist[o + 8]
		var age := now - _hist[o + 7]
		if age > 0.002:                               # a replay: as deep as it is today
			if kind != PILE:
				var today: float = grid.deepest(x, z, r)
				if today < 0.004:
					continue
				limit = minf(limit, today)
				depth = minf(depth, today + 0.01) if kind == PRESS else depth
			else:
				depth = maxf(depth - age * 0.7, 0.0)
		var reach := r * (1.5 if _hist[o + 4] != 0.0 or _hist[o + 5] != 0.0 else 1.15) + 0.05 + (r * 0.75 if kind == DIG else depth * 0.4)
		if w.whole:
			reach = maxf(r, w.texel * 0.55) + w.texel
		var first := Vector2i(floori((x - reach) / w.texel), floori((z - reach) / w.texel))
		var size := Vector2i.ONE * (ceili(reach * 2.0 / w.texel) + 1)
		var p := PackedFloat32Array([x, z, r, depth, _hist[o + 4], _hist[o + 5], fmod(i * 1.37, 41.0), limit])
		list.append([w, kind, first, size, p, 0])
		if w.whole:
			continue
		if kind == DIG:
			for s: int in [4, 2, 1]:
				list.append([w, SLUMP, first, size, PackedFloat32Array(), s])
		var r2 := Rect2i(first, size).grow(ceili(0.45 / w.texel))
		area += r2.get_area()
		_dirty(w, r2)
	w.queue = q.slice(n)


## Merge rectangles whose union costs about as much as doing them apart.
func _dirty(w: Dictionary, r: Rect2i) -> void:
	r = r.intersection(Rect2i(_first(w), Vector2i(w.size, w.size)))
	if r.size.x <= 0 or r.size.y <= 0:
		return
	for i in w.derive.size():
		var u: Rect2i = w.derive[i].merge(r)
		if u.get_area() < (w.derive[i].get_area() + r.get_area()) * 1.15:
			w.derive[i] = u
			return
	w.derive.append(r)


func _follow(w: Dictionary, at: Vector2, list: Array) -> void:
	var step: float = w.ext / 16.0
	var c: Vector2 = w.center
	if absf(at.x - c.x) < step and absf(at.y - c.y) < step:
		return
	var n := (at / step).round() * step
	var b := _first(w)
	w.center = n
	var a := _first(w)
	for m in material:
		_push_windows(m)
	var size: int = w.size
	var d := a - b
	var strips: Array[Rect2i] = []
	if absi(d.x) >= size or absi(d.y) >= size:
		strips.append(Rect2i(a, Vector2i(size, size)))
		w.queue.clear()
		w.derive.clear()
	else:
		if d.x != 0:
			strips.append(Rect2i(Vector2i(b.x + size if d.x > 0 else a.x, a.y), Vector2i(absi(d.x), size)))
		if d.y != 0:
			strips.append(Rect2i(Vector2i(a.x, b.y + size if d.y > 0 else a.y), Vector2i(size, absi(d.y))))
	var todo := PackedInt32Array()
	for s in strips:
		list.append([w, CLEAR, s.position, s.size, PackedFloat32Array(), 0])
		if not _any:
			continue
		var r := Rect2(Vector2(s.position) * w.texel, Vector2(s.size) * w.texel).grow(0.6)
		for cx in range(floori(r.position.x / CELL), floori(r.end.x / CELL) + 1):
			for cz in range(floori(r.position.y / CELL), floori(r.end.y / CELL) + 1):
				for i: int in _cells.get(Vector2i(cx, cz), PackedInt32Array()):
					if r.has_point(Vector2(_hist[i * STRIDE], _hist[i * STRIDE + 1])):
						todo.append(i)
	if todo.is_empty():
		return
	var newest := _n % HISTORY if _n > HISTORY else 0
	var order := Array(todo)
	order.sort_custom(func(p: int, q: int) -> bool: return posmod(p - newest, HISTORY) < posmod(q - newest, HISTORY))
	var last := -1
	for i: int in order:
		if i != last:
			w.queue.append(i)
		last = i


func pending() -> int:
	var n := 0
	for w in _w:
		n += w.queue.size()
	return n


# ---- render thread -------------------------------------------------------------------------------

func _render(list: Array) -> void:
	RenderingServer.call_on_render_thread(_run.bind(list, moon))


func _run(list: Array, m: Vector4) -> void:
	if _rd == null or not _pipe.is_valid():
		return
	var cl := _rd.compute_list_begin()
	_rd.compute_list_bind_compute_pipeline(cl, _pipe)
	var bound := RID()
	for j: Array in list:
		var w: Dictionary = j[0]
		if not w.a.is_valid():
			continue
		if w.set != bound:
			bound = w.set
			_rd.compute_list_bind_uniform_set(cl, bound, 0)
		var f: PackedFloat32Array = j[4]
		f.resize(8)
		var size: Vector2i = j[3]
		var pc := f.to_byte_array()
		pc.append_array(PackedInt32Array([j[2].x, j[2].y, size.x, size.y, j[1], int(j[5]) if j[1] == SLUMP else 0, w.size, int(w.whole)]).to_byte_array())
		pc.append_array(PackedFloat32Array([w.texel, float(j[5]), m.z, m.w, m.x, m.y, 0, 0]).to_byte_array())
		_rd.compute_list_set_push_constant(cl, pc, pc.size())
		_rd.compute_list_dispatch(cl, (size.x + 7) >> 3, (size.y + 7) >> 3, 1)
		_rd.compute_list_add_barrier(cl)          # marks overlap and read each other
		jobs += 1
	_rd.compute_list_end()


func _create(list: Array[Dictionary]) -> void:
	_rd = RenderingServer.get_rendering_device()
	_shader = _rd.shader_create_from_spirv(SHADER.get_spirv())
	_pipe = _rd.compute_pipeline_create(_shader)
	for w in list:
		var ids := []
		for fmt: int in [RenderingDevice.DATA_FORMAT_R16G16_SFLOAT, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM]:
			var f := RDTextureFormat.new()
			f.format = fmt
			f.width = w.size if not (w.whole and ids.size()) else 1    # the whole map keeps no slopes, but the layout wants an image
			f.height = f.width
			f.usage_bits = RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT \
					| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT
			ids.append(_rd.texture_create(f, RDTextureView.new()))
			_rd.texture_clear(ids[-1], Color(0, 0, 0, 0) if ids.size() == 1 else Color(0.5, 0.5, 1, 1), 0, 1, 0, 1)
		w.a = ids[0]
		w.b = ids[1]
		w.res_a.texture_rd_rid = ids[0]
		if w.res_b:
			w.res_b.texture_rd_rid = ids[1]
		var us: Array[RDUniform] = []
		for i in 2:
			var u := RDUniform.new()
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			u.binding = i
			u.add_id(ids[i])
			us.append(u)
		w.set = _rd.uniform_set_create(us, _shader, 0)
	_owned = list
	set_deferred("ready_gpu", true)


var _owned: Array[Dictionary] = []


static func _free_rd(rd: RenderingDevice, owned: Array, shader: RID) -> void:
	if rd == null:
		return
	for w: Dictionary in owned:
		if w.res_a:
			w.res_a.texture_rd_rid = RID()
		if w.res_b:
			w.res_b.texture_rd_rid = RID()
		for id: RID in [w.a, w.b]:
			if id.is_valid():
				rd.free_rid(id)                       # takes the uniform set along
		w.a = RID()
		w.b = RID()
	if shader.is_valid():
		rd.free_rid(shader)                       # and the pipeline


func _free_all() -> void:
	_free_rd(_rd, _owned, _shader)
	_owned.clear()
	_shader = RID()
	_pipe = RID()
