extends Control
## The drawings of the manual. Machines and the bow are pen drawings made from the game's own models (ui/tools/plates.gd, ink.py);
## sections and scales are drawn here. Everything on a canvas 520 wide, scaled to the control.

const Look := preload("res://ui/look.gd")
const W := 520.0
const HEIGHTS := {"cold": 620.0, "snow": 520.0, "hiding": 640.0, "drone": 420.0, "hunter_back": 640.0, "bow": 420.0, "dugout": 430.0}

var figure := "cold"
var _s := 1.0
var _rng := RandomNumberGenerator.new()
static var _plates := {}


static func clear_cache() -> void:
	_plates.clear()


static func plate(name_: String) -> Array:          # [Texture2D, anchors] or []
	if not _plates.has(name_):
		var p := "res://ui/manual/plates/%s.png" % name_
		if not ResourceLoader.exists(p):
			return []
		var j: Variant = (preload("res://ui/manual/anchors.gd") as GDScript).get_script_constant_map().get("AT", {})
		_plates[name_] = [load(p), (j as Dictionary).get(name_, {})]
	return _plates[name_]


## The same drawing, small and in pencil, for the notebook. rect in pixels.
static func sketch(c: CanvasItem, kind: String, r: Rect2) -> void:
	var p := plate("drone" if kind == "drone" else "hunter_back")
	if p.is_empty():
		return
	var t: Texture2D = p[0]
	var s := t.get_size() * minf(r.size.x / t.get_width(), r.size.y / t.get_height())
	c.draw_texture_rect(t, Rect2(r.position + Vector2((r.size.x - s.x) * 0.5, 0), s), false, Color(Look.PENCIL, 0.85))


static func make(f: String, w: float) -> Control:
	var p: Control = (load("res://ui/manual/plate.gd") as GDScript).new()
	p.figure = f
	p.mouse_filter = MOUSE_FILTER_IGNORE
	p.texture_filter = TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	p.custom_minimum_size = Vector2(w, w * float(HEIGHTS.get(f, 500.0)) / W)
	return p


func _draw() -> void:
	_s = size.x / W
	_rng.seed = hash(figure)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_s, _s))
	call("_" + figure)


# ---------------------------------------------------------------- pen

func _l(pts: Array, w := 1.6, col := Look.INK) -> void:
	draw_polyline(PackedVector2Array(pts), col, w, true)


func _fill(pts: Array, col := Look.PAPER) -> void:
	draw_colored_polygon(PackedVector2Array(pts), col)


## Text at a baseline. align -1 0 1
func _t(s: String, at: Vector2, px := 16.0, style := "text", align := -1, col := Look.INK) -> void:
	var fs_ := roundi(px * clampf(Look.text_scale, 1.0, 1.2))
	var f := Look.font(style)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x
	draw_string(f, at - Vector2(w * (align + 1) * 0.5, 0), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, col)


## A numeral of the key with a leader to the thing.
func _num(n: int, at: Vector2, to: Vector2) -> void:
	var d := (to - at).normalized()
	_l([at + d * 15.0, to], 1.1, Look.RED)
	draw_circle(to, 2.4, Look.RED, true, -1.0, true)
	_t(str(n), at + Vector2(0, 7), 21.0, "head", 0, Look.RED)


func _hatch(poly: Array, pitch := 7.0, angle := 0.785, w := 0.8, col := Look.INK) -> void:
	var pv := PackedVector2Array(poly)
	var r := Rect2(pv[0], Vector2.ZERO)
	for p in pv: r = r.expand(p)
	var d := Vector2(cos(angle), -sin(angle))
	var n := d.orthogonal()
	var c := r.get_center()
	var half := r.size.length() * 0.5
	var i := -half
	while i < half:
		for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([c + n * i - d * half, c + n * i + d * half]), pv):
			draw_polyline(seg, col, w, true)
		i += pitch


func _dim(a: Vector2, b: Vector2, s: String) -> void:
	_l([a, b], 1.0)
	for e: Vector2 in [a, b]:
		_l([e - Vector2(6, 0), e + Vector2(6, 0)], 1.0)
	_t(s, (a + b) * 0.5 + Vector2(10, 5), 16.0, "strong")


func _texture(name_: String, r: Rect2) -> Dictionary:   # anchor name -> point on the canvas
	var p := plate(name_)
	if p.is_empty():
		draw_rect(r, Look.FAINT, false, 1.0)
		return {}
	var t: Texture2D = p[0]
	var s := t.get_size() * minf(r.size.x / t.get_width(), r.size.y / t.get_height())
	var o := r.position + (r.size - s) * 0.5
	draw_texture_rect(t, Rect2(o, s), false, Look.INK)
	var out := {}
	for a: String in p[1]:
		out[a] = o + (p[1][a] as Vector2) * s
	return out


# ---------------------------------------------------------------- the figures

func _cold() -> void:
	# core temperature of a man under the snow, by minutes. The rates of player/body.gd.
	var o := Rect2(58, 30, 440, 500)
	var at := func(minute: float, deg: float) -> Vector2: return Vector2(o.position.x + o.size.x * minute / 14.0, o.position.y + o.size.y * (37.5 - deg) / 8.0)
	for d in range(30, 38):
		var y: float = at.call(0, d).y
		_l([Vector2(o.position.x - 6, y), Vector2(o.position.x, y)], 1.2)
		_t(str(d), Vector2(o.position.x - 12, y + 6), 16, "strong", 1)
	for m in range(0, 15):
		var x: float = at.call(m, 30).x
		_l([Vector2(x, o.end.y), Vector2(x, o.end.y + 6)], 1.2)
		if m % 2 == 0: _t(str(m), Vector2(x, o.end.y + 24), 16, "strong", 0)
	_l([o.position, Vector2(o.position.x, o.end.y), o.end], 1.8)
	_t("minutes under the snow", Vector2(o.end.x, o.end.y + 48), 16, "text", 1)
	_t("Core, °C", Vector2(8, 16), 16)
	for e: Array in [[35.5, "Hands tremble"], [34.0, "Sight narrows, sound dulls"], [32.0, "Stumbling, then sleep"], [30.0, "Unconscious"]]:
		var y: float = at.call(0, e[0]).y
		var x := o.position.x
		while x < o.end.x:
			_l([Vector2(x, y), Vector2(minf(x + 7, o.end.x), y)], 0.9, Look.RED)
			x += 12.0
		_t(e[1], Vector2(o.end.x, y - 7), 16, "text", 1)
	for c: Array in [[-14.0, "−14 °C", 5.4], [-34.0, "−34 °C", 2.9]]:
		var severity := pow(maxf(33.0 - float(c[0]), 1.0) / 47.0, 1.75)
		var t := 0.0
		var deg := 36.9
		var pts := [at.call(0.0, deg)]
		while t < 840.0 and deg > 30.0:
			var own := smoothstep(35.6, 34.0, deg) * smoothstep(30.5, 32.5, deg) * 0.35
			var fed := lerpf(0.6, 1.0, smoothstep(30.0, 33.0, deg))
			var made := (0.0045 + 0.0088 * own) * fed
			var lost := 0.0082 * severity * (1.0 + 1.05 * minf(t / 45.0, 1.0))
			deg += (made - lost) * 5.0
			t += 5.0
			pts.append(at.call(t / 60.0, maxf(deg, 30.0)))
		_l(pts, 2.6)
		_t(c[1], pts[mini(int(float(c[2]) * 12.0), pts.size() - 1)] + Vector2(-14, 20), 17, "strong", 1)


func _snow() -> void:
	# a section through the forest floor
	var soil := []
	for i in 21:
		soil.append(Vector2(i * 26.0, 430.0 - i * 0.6 + (_rng.randf_range(-4, 4) if i % 20 else 0.0)))
	var top := []
	for i in 41:
		var x := i * 13.0
		var depth := 50.0 + 100.0 * smoothstep(210.0, 60.0, x)
		if x > 380: depth = lerpf(50.0, 9.0, smoothstep(385.0, 430.0, x))
		top.append(Vector2(x, 424.0 - depth + sin(x * 0.03) * 3.0))
	_pine(Vector2(226, 426), 330.0)
	_spruce(Vector2(468, 424), 340.0)
	_l([Vector2(296, 432), Vector2(302, 394), Vector2(334, 392), Vector2(341, 432)], 1.8)
	draw_set_transform(Vector2(318, 393) * _s, 0.0, Vector2(_s, _s * 0.28))
	draw_arc(Vector2.ZERO, 16.0, 0, TAU, 28, Look.INK, 2.0, true)
	draw_arc(Vector2.ZERO, 8.0, 0, TAU, 20, Look.INK, 1.6, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(_s, _s))
	_l([Vector2(384, 428), Vector2(390, 408), Vector2(404, 402), Vector2(418, 410), Vector2(424, 428)], 1.8)
	_l(top, 2.6)
	for i in 420:
		var x := _rng.randf_range(4, 516)
		var y0: float = top[int(x / 13.0)].y + 6.0
		if y0 > 416.0: continue
		var y := _rng.randf_range(y0, 418.0)
		if absf(x - 319) < 26 and y > 388 or absf(x - 404) < 22 and y > 400: continue
		draw_circle(Vector2(x, y), 0.8, Color(Look.INK, 0.55), true, -1.0, true)
	_l(soil, 2.2)
	var under := soil.duplicate()
	under.append_array([Vector2(520, 460), Vector2(0, 460)])
	_hatch(under, 8.0, 0.785, 0.9)
	for x: float in [186, 206, 258, 272, 288]:       # puolukka
		var b := Vector2(x, 424)
		_l([b, b + Vector2(-3, -12)], 1.2)
		_l([b, b + Vector2(5, -14)], 1.2)
		for q: Vector2 in [Vector2(-4, -14), Vector2(6, -16), Vector2(1, -9)]:
			draw_circle(b + q, 3.1, Look.RED, true, -1.0, true)
	for x: float in [372, 432, 442, 452]:            # moss
		for k in 5:
			_l([Vector2(x + k * 2.2 - 4, 422), Vector2(x + k * 3.4 - 7, 413 - (k % 2) * 3)], 1.1)
	_dim(Vector2(24, 278), Vector2(24, 428), "1.4 m")
	_num(1, Vector2(120, 220), Vector2(116, 296))
	_num(2, Vector2(504, 482), Vector2(490, 416))
	_num(3, Vector2(170, 482), Vector2(203, 414))
	_num(3, Vector2(300, 482), Vector2(287, 414))
	_num(4, Vector2(404, 482), Vector2(434, 418))


func _spruce(foot: Vector2, h: float) -> void:
	var tip := foot - Vector2(0, h)
	_l([foot, tip], 1.6)
	for i in 15:
		var k := i / 14.0
		var b := tip.lerp(foot - Vector2(0, 14), pow(k, 0.92))
		var reach := 6.0 + 62.0 * k
		for s: float in [-1.0, 1.0]:
			var e := b + Vector2(s * reach * _rng.randf_range(0.85, 1.08), reach * 0.36)
			e.y = minf(e.y, foot.y - 8.0)
			if e.x > 518: e = b + (e - b) * ((518 - b.x) / (e.x - b.x))
			_l([b, b.lerp(e, 0.5) + Vector2(0, 4), e], 1.5)
			var n := int(reach / 7.0)
			for q in n:
				var p := b.lerp(e, (q + 0.6) / n) + Vector2(0, 3)
				_l([p, p + Vector2(s * 3.0, 9.0 + 4.0 * k)], 0.9)


func _pine(foot: Vector2, h: float) -> void:
	var tip := foot - Vector2(6, h)
	_l([foot + Vector2(-9, 0), foot + Vector2(-6, -h * 0.5), tip], 1.7)
	_l([foot + Vector2(9, 0), foot + Vector2(3, -h * 0.5), tip], 1.7)
	for i in 14:
		var p := foot.lerp(foot + Vector2(-2, -h * 0.5), i / 14.0) + Vector2(_rng.randf_range(-5, 3), 0)
		_l([p, p + Vector2(_rng.randf_range(-1, 3), -9)], 0.8)
	for i in 9:
		var k := i / 8.0
		var b := tip.lerp(foot - Vector2(4, h * 0.56), k)
		for s: float in [-1.0, 1.0]:
			var e := b + Vector2(s * _rng.randf_range(26, 58) * (0.35 + 0.65 * k), -_rng.randf_range(2, 14))
			_l([b, e], 1.3)
			for q in 9:
				var a := q / 8.0 * PI + PI
				_l([e, e + Vector2(cos(a), sin(a) * 0.8) * _rng.randf_range(9, 14)], 0.8)


## A plain mark for a man, as on a range card.
func _man(foot: Vector2, stance: int, h := 44.0) -> void:
	var head := h * 0.10
	match stance:
		0:
			draw_circle(foot + Vector2(0, -h + head), head, Look.INK, true, -1.0, true)
			_l([foot + Vector2(0, -h + head * 2.2), foot + Vector2(0, -h * 0.45)], h * 0.17)
			_l([foot + Vector2(-1.5, -h * 0.47), foot + Vector2(-3.5, 0)], h * 0.08)
			_l([foot + Vector2(1.5, -h * 0.47), foot + Vector2(3.5, 0)], h * 0.08)
		1:
			draw_circle(foot + Vector2(5, -h * 0.62 + head), head, Look.INK, true, -1.0, true)
			_l([foot + Vector2(3, -h * 0.40), foot + Vector2(-3, -h * 0.16)], h * 0.17)
			_l([foot + Vector2(-3, -h * 0.18), foot + Vector2(6, -h * 0.17), foot + Vector2(4, 0)], h * 0.08)
		2:
			draw_circle(foot + Vector2(h * 0.42, -head * 1.3), head, Look.INK, true, -1.0, true)
			_l([foot + Vector2(h * 0.30, -h * 0.08), foot + Vector2(-h * 0.08, -h * 0.07)], h * 0.15)
			_l([foot + Vector2(-h * 0.08, -h * 0.05), foot + Vector2(-h * 0.5, -h * 0.04)], h * 0.08)


func _bar(y: float, metres: float, s: String) -> void:
	var k := 440.0 / 60.0
	draw_rect(Rect2(60, y, metres * k, 5.0), Look.INK)
	_t(s, Vector2(60, y - 7), 16)
	if metres < 50: _t("%d m" % roundi(metres), Vector2(68 + metres * k, y + 8), 16, "strong")
	else: _t("%d m" % roundi(metres), Vector2(60 + metres * k, y - 7), 16, "strong", 1)


func _hiding() -> void:
	_t("Seen by lidar", Vector2(60, 20), 17, "head")
	var y := 62.0
	for e: Array in [[0, 60.0, "Standing"], [1, 37.0, "Crouching"], [2, 18.0, "Lying"]]:
		_man(Vector2(26, y + 5), e[0], 40.0)
		_bar(y, e[1], e[2])
		y += 48.0
	y += 14.0
	_l([Vector2(0, y - 26), Vector2(520, y - 26)], 1.0)
	_t("Heard", Vector2(60, y), 17, "head")
	y += 38.0
	for e: Array in [[3.0, "Crawling"], [5.0, "Shivering"], [7.0, "Digging"], [9.0, "Walking"], [22.0, "Running"], [35.0, "The bow"], [60.0, "Skillet on metal"]]:
		_bar(y, e[0], e[1])
		y += 42.0
	var k := 440.0 / 60.0
	_l([Vector2(60, y), Vector2(500, y)], 1.2)
	for m in range(0, 61, 10):
		_l([Vector2(60 + m * k, y), Vector2(60 + m * k, y + 7)], 1.2)
		_t(str(m) if m < 60 else "60 m", Vector2(60 + m * k, y + 25), 15, "text", 0)


func _drone() -> void:
	var a := _texture("drone", Rect2(40, 50, 440, 320))
	_num(1, Vector2(60, 40), a.get("rotor", Vector2(120, 120)))
	_num(2, Vector2(70, 380), a.get("gimbal", Vector2(250, 300)))


func _hunter_back() -> void:
	var a := _texture("hunter_back", Rect2(60, 6, 400, 620))
	_num(1, Vector2(462, 470), a.get("umbilical", Vector2(280, 440)))
	_num(2, Vector2(462, 110), a.get("optics", Vector2(270, 100)))
	_num(3, Vector2(58, 60), a.get("antenna", Vector2(200, 80)))
	_num(4, Vector2(462, 36), a.get("dome", Vector2(260, 60)))
	_num(5, Vector2(58, 250), a.get("door", Vector2(250, 220)))


func _bow() -> void:
	var a := _texture("bow", Rect2(10, 40, 500, 320))
	if a.has("nock"):                                # the string is thinner than the pen
		_l([a.tip_l, a.nock, a.tip_r], 1.5)
	_num(1, Vector2(330, 24), a.get("string", Vector2(300, 150)))
	_num(2, Vector2(200, 395), a.get("groove", Vector2(260, 200)))
	_num(3, Vector2(430, 395), a.get("trigger", Vector2(380, 240)))


## Lengthwise section: the slit is to the left. Dimensions of camp/plan.gd, 62 units to the metre.
func _dugout() -> void:
	var p := func(z: float, y: float) -> Vector2: return Vector2(212 + z * 62.0, 190 - y * 62.0)
	var cut: Array = [p.call(-3.4, 0.0), p.call(-1.92, 0.0), p.call(-1.92, -2.10), p.call(1.8, -2.10), p.call(4.26, -0.12), p.call(4.95, 0.0)]
	_hatch(cut + [p.call(4.95, -2.7), p.call(-3.4, -2.7)], 9.0, 0.785, 0.9)
	_l(cut, 1.4)
	for i in 12:                                     # birch trunks of the front wall, seen from their ends
		draw_arc(p.call(-1.81, -1.83 + i * 0.145), 4.3, 0, TAU, 16, Look.INK, 1.3, true)
	_l([p.call(-1.7, -1.90), p.call(1.7, -1.90)], 2.4)
	var st := [p.call(1.7, -1.90)]
	for i in 6:
		var y := -1.90 + 1.88 * (i + 1) / 6.0
		st.append(p.call(1.7 + 2.4 * i / 6.0, y))
		st.append(p.call(1.7 + 2.4 * (i + 1) / 6.0, y))
	_l(st, 1.8)
	_l([p.call(-2.05, 0.54), p.call(1.95, 0.305)], 2.4)   # roof poles
	_l([p.call(-2.05, 0.66), p.call(1.95, 0.425)], 2.4)
	for i in 21:
		var z := -2.0 + i * 0.196
		_l([p.call(z, 0.54 - (z + 2.05) * 0.0588), p.call(z, 0.66 - (z + 2.05) * 0.0588)], 1.0)
	_l([p.call(-3.4, 0.35), p.call(-2.75, 0.30), p.call(-2.3, 0.55), p.call(-2.0, 0.95), p.call(-1.2, 1.18), p.call(0.2, 1.11), p.call(1.4, 0.99), p.call(1.95, 0.85)], 2.6)
	_l([p.call(4.2, 0.22), p.call(4.55, 0.36), p.call(4.95, 0.34)], 2.6)
	for i in 240:
		var z := _rng.randf_range(-3.35, 1.9)
		var top := 0.31 if z < -2.6 else (0.70 if z < -2.0 else 0.95)
		var low := 0.03 if z < -2.1 else 0.68 - (z + 2.05) * 0.0588
		if z > -2.9 and z < -2.0 and low < 0.3: continue
		draw_circle(p.call(z, _rng.randf_range(low + 0.03, top)), 0.8, Color(Look.INK, 0.5), true, -1.0, true)
	_l([p.call(1.93, 0.66), p.call(4.15, 0.08)], 4.0)    # hatch and its boughs
	for i in 9:
		var q: Vector2 = p.call(2.05 + i * 0.24, 0.63 - i * 0.063)
		_l([q, q + Vector2(9, -9)], 1.1)
		_l([q, q + Vector2(-5, -10)], 1.1)
	_fill([p.call(-1.95, -0.05), p.call(-1.95, 0.24), p.call(-1.66, 0.24), p.call(-1.66, -0.05)])
	_l([p.call(-2.1, -0.06), p.call(-1.66, -0.06)], 2.0)
	_l([p.call(-1.66, -0.08), p.call(-1.66, 0.26)], 3.4)
	for i in 13:                                     # juniper
		var a := lerpf(2.75, 1.0, i / 12.0)
		var b: Vector2 = p.call(-2.42, 0.06)
		var e := b + Vector2(cos(a), -sin(a)) * _rng.randf_range(22, 42)
		_l([b, e], 1.0)
		_l([b.lerp(e, 0.6), b.lerp(e, 0.6) + Vector2(-5, -6)], 0.8)
		_l([b.lerp(e, 0.75), b.lerp(e, 0.75) + Vector2(5, -6)], 0.8)
	_l([p.call(-1.7, -1.53), p.call(-1.18, -1.53), p.call(-0.68, -1.90)], 1.8)
	_l([p.call(-0.98, -1.06), p.call(0.64, -1.06)], 3.2)  # bench
	for z: float in [-0.9, 0.56]:
		_l([p.call(z, -1.06), p.call(z, -1.90)], 2.0)
	_fill([p.call(-0.72, -1.44), p.call(1.26, -1.44), p.call(1.26, -1.90), p.call(-0.72, -1.90)])
	_l([p.call(-0.72, -1.90), p.call(-0.72, -1.44), p.call(1.26, -1.44), p.call(1.26, -1.90)], 2.0)
	_l([p.call(-0.70, -1.37), p.call(-0.2, -1.33), p.call(0.6, -1.36), p.call(1.24, -1.35), p.call(1.26, -1.44)], 1.6)
	var h: Vector2 = p.call(-1.36, -1.53)            # a man at the slit
	draw_circle(h + Vector2(-2, -88), 8.0, Look.INK, false, 1.6, true)
	_l([h + Vector2(0, -79), h + Vector2(2, -42), h + Vector2(-4, -20), h], 1.6)
	_l([h + Vector2(2, -42), h + Vector2(8, -20), h + Vector2(6, 0)], 1.6)
	_l([h + Vector2(0, -74), h + Vector2(-6, -64), h + Vector2(-14, -84)], 1.6)
	_dim(p.call(1.42, -1.87), p.call(1.42, 0.33), "2.2 m")
	_num(1, Vector2(446, 96), p.call(3.1, 0.36))
	_num(2, Vector2(330, 408), p.call(0.9, -1.57))
	_num(3, Vector2(150, 408), p.call(-0.6, -1.08))
	_num(4, Vector2(30, 60), p.call(-1.68, 0.12))
