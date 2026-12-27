extends Control
## A page of Pekka's notebook: "task", "map", "machines", "tally", "journal". Drawn for exactly the size it is given, in pencil,
## on squared paper. Keeps itself up to date. Camp shows it on the real notebook, the menu shows it on a panel.
## Everything is laid out for a page 640 wide and scaled; if the text does not fit it is written smaller, never cut off.

const Look := preload("res://ui/look.gd")
const Facts := preload("res://ui/facts.gd")
const Plate := preload("res://ui/manual/plate.gd")
const NAMES: Array[String] = ["task", "map", "machines", "tally", "journal"]
const W := 640.0
const M := 44.0                  # margin
const HAND := 1.14               # this hand writes small letters for its size
## how he calls the places, and what that means. from: the first night he would draw it
const PLACES := {
	&"dugout": ["maakuoppa", "dugout", 1], &"ridge": ["harju", "ridge", 1], &"lake": ["järvi", "lake", 1], &"bog": ["suo", "bog", 1], &"stand": ["kuusikko", "spruces", 1],
	&"mast": ["linkkimasto", "relay mast", 1], &"cabin": ["Einon mökki", "cabin", 1], &"depot": ["latauspiha", "charging yard", 3], &"uplink": ["masto", "uplink", 5],
}

var page := "task"
var part := -1                   # machines/journal: -1 standalone, 0 left page of spread, 1 right page of spread
var turn := 0                    # journal: how many pages back
var more_back := false
var blank := false               # journal: true when this sheet is left clean blank paper
var drawn_entries := 0           # journal: number of entries drawn on this sheet
var overflow := false            # for the tests: even the smallest writing did not fit
var _u := 1.0                    # pixels per page unit
var _k := 1.0                    # writing size
var _pen := false                # false: only measuring
var _sheet: ColorRect
var _map: TextureRect
var _rng := RandomNumberGenerator.new()
static var _map_tex: Texture2D


static func make(name_: String, px: Vector2i) -> Control:
	var p: Control = (load("res://ui/notebook/notebook_page.gd") as GDScript).new()
	p.page = name_ if name_ in NAMES else "task"
	p.name = "Notebook_" + p.page
	p.custom_minimum_size = px
	p.size = px
	return p


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


func _ready() -> void:
	theme = Look.theme()
	_sheet = Look.sheet()
	_sheet.show_behind_parent = true
	add_child(_sheet)
	if page == "map":
		_map = TextureRect.new()
		_map.show_behind_parent = true
		_map.mouse_filter = MOUSE_FILTER_IGNORE
		_map.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		_map.stretch_mode = TextureRect.STRETCH_SCALE
		var m := ShaderMaterial.new()
		m.shader = preload("res://ui/notebook/pencil_map.gdshader")
		m.set_shader_parameter("grain", Look.GRAIN)
		m.set_shader_parameter("pencil", Look.PENCIL)
		_map.material = m
		add_child(_map)
	resized.connect(_fit)
	_fit()
	Settings.watch("access/text_scale", self, func(_v: Variant) -> void: queue_redraw())
	Events.objective_changed.connect(_again)
	Events.night_started.connect(_again)
	Events.machine_destroyed.connect(_again)
	Events.night_over.connect(_on_night_over)
	Game.state_changed.connect(_on_state_changed)
	visibility_changed.connect(_again)


func _exit_tree() -> void:
	if Events.objective_changed.is_connected(_again):
		Events.objective_changed.disconnect(_again)
	if Events.night_started.is_connected(_again):
		Events.night_started.disconnect(_again)
	if Events.machine_destroyed.is_connected(_again):
		Events.machine_destroyed.disconnect(_again)
	if Events.night_over.is_connected(_on_night_over):
		Events.night_over.disconnect(_on_night_over)
	if Game.state_changed.is_connected(_on_state_changed):
		Game.state_changed.disconnect(_on_state_changed)


func _on_night_over(_n: int, _r: Dictionary) -> void:
	queue_redraw()


func _on_state_changed(_s: int, _p: int) -> void:
	_again()


static func clear_cache() -> void:
	_map_tex = null


func _again(_x: Variant = null) -> void:
	if is_visible_in_tree():
		_fit()


func _fit() -> void:
	_u = size.x / W
	_sheet.size = size
	(_sheet.material as ShaderMaterial).set_shader_parameter("pitch", 20.0 * _u)
	(_sheet.material as ShaderMaterial).set_shader_parameter("line", maxf(0.9 * _u, 0.75))
	if _map:
		var r := _map_rect()
		_map.position = r.position
		_map.size = r.size
		_map.texture = _map_texture()
		_map.visible = _map.texture != null
		(_map.material as ShaderMaterial).set_shader_parameter("px", r.size.x)
		(_map.material as ShaderMaterial).set_shader_parameter("unit", _u)
	queue_redraw()


static func _map_texture() -> Texture2D:
	if _map_tex == null and Game.world and Game.ask(Game.world, &"is_built", [], false):
		var i: Variant = Game.ask(Game.world, &"map_image")
		if i is Image and not i.is_empty():
			_map_tex = ImageTexture.create_from_image(i)
	return _map_tex


func _draw() -> void:
	_k = Look.text_scale
	_pen = false
	overflow = false
	var room := size.y / _u - M
	while true:
		_rng.seed = hash(page)
		var h: float = call("_" + page + "_page")
		if h <= room:
			break
		if _k < 0.55:
			overflow = true
			break
		_k *= 0.94
	_pen = true
	_rng.seed = hash(page)
	call("_" + page + "_page")


# ---------------------------------------------------------------- pencil

## Writes text and returns the y under it. x, y, w in page units; y is the top.
func _write(s: String, y: float, px := 25.0, x := M, w := W - 2.0 * M, style := "hand", col := Look.PENCIL) -> float:
	if s == "":
		return y
	var f := Look.font(style)
	var fs_ := maxi(6, roundi(px * HAND * _k * _u))
	var para := TextParagraph.new()
	para.width = w * _u
	para.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	para.line_spacing = -0.30 * fs_ if style == "hand" else 0.0     # this hand has long loops; the squares of the paper keep the lines apart
	para.add_string(s, f, fs_)
	var h := para.get_size().y
	if _pen:
		para.draw(get_canvas_item(), Vector2(x * _u, y * _u).round(), col)
	return y + h / _u


func _w(s: String, px := 25.0, style := "hand") -> float:
	return Look.width(s, style, maxi(6, roundi(px * HAND * _k * _u))) / _u


## A line drawn by hand: never quite straight.
func _stroke(a: Vector2, b: Vector2, w := 1.8, col := Look.PENCIL) -> void:
	if not _pen:
		return
	var pts := PackedVector2Array()
	var n := maxi(2, int(a.distance_to(b) / 28.0))
	var side := (b - a).orthogonal().normalized()
	for i in n + 1:
		pts.append((a.lerp(b, float(i) / n) + side * _rng.randf_range(-0.7, 0.7)) * _u)
	draw_polyline(pts, col, w * _u, true)


func _title(s: String, right := "") -> float:
	var y := _write(s, 30.0, 32.0)
	if right != "":
		_write(right, 41.0, 21.0, W - M - _w(right, 21.0), W)
	_stroke(Vector2(M, y + 4), Vector2(W - M, y + 5), 2.0)
	return y + 22.0


## A square to tick, ticked or not. Returns its width.
func _box(y: float, done: bool) -> float:
	var s := 17.0 * _k
	var o := Vector2(M + 1, y + 8.0 * _k)
	for c: Array in [[Vector2(0, 0), Vector2(s, 0)], [Vector2(s, 0), Vector2(s, s)], [Vector2(s, s), Vector2(0, s)], [Vector2(0, s), Vector2(0, 0)]]:
		_stroke(o + c[0], o + c[1], 1.6)
	if done:
		_stroke(o + Vector2(2, s * 0.5), o + Vector2(s * 0.42, s - 2), 2.6)
		_stroke(o + Vector2(s * 0.42, s - 2), o + Vector2(s + 5, -5), 2.6)
	return s + 16.0


## Bundles of five. Returns the y under them.
func _marks(n: int, y: float, x: float) -> float:
	var h := 24.0 * _k
	var step := 9.0 * _k
	var cx := x
	var cy := y
	for i in mini(n, 250):
		var k := i % 5
		if k == 0 and i > 0:
			cx += step * 5.4
			if cx + step * 5.0 > W - M:
				cx = x
				cy += h + 10.0 * _k
		if k < 4:
			_stroke(Vector2(cx + k * step + _rng.randf_range(-1, 1), cy), Vector2(cx + k * step + _rng.randf_range(-1.5, 1.5), cy + h), 2.2)
		else:
			_stroke(Vector2(cx - 5, cy + h * 0.72), Vector2(cx + 3 * step + 6, cy + h * 0.3), 2.2)
	return cy + h


# ---------------------------------------------------------------- the pages

func _task_page() -> float:
	var n := Facts.night()
	var i := Facts.info(n)
	var y := _title(str(i.name), Facts.date(n))
	if str(i.get("gloss", "")) != "":
		y = _write("(%s)   %s, %s" % [i.gloss, Look.temp(Facts.temperature(n)), Facts.sky(n)], y - 8.0, 21.0) + 18.0
	y = _write(str(i.get("brief", "")), y, 25.0) + 26.0
	var o := Facts.objective()
	# As the night stands, when Camp knows it; else as it was planned.
	var all: Array = Facts.tasks()
	var live := all.size() > 0
	if not live:
		all = i.get("tasks", []) if i.get("tasks", []) is Array else []
	var past := true
	for t: Variant in all:
		if not t is Dictionary:
			continue
		var now: bool = str(t.get("id", "")) == str(o.get("id", ""))
		if now: past = false
		var done: bool = t.get("done", false) if live else past and o.has("id") or (now and o.get("done", false))
		var x := _box(y, done and not t.get("skipped", false))
		y = _write(str(t.get("text", "")), y, 25.0, M + x, W - 2.0 * M - x) + 6.0
		if t.get("skipped", false):
			y = _write("No longer possible.", y, 21.0, M + x) + 4.0
		elif now and not done:
			for more: String in [str(o.get("state", "")), str(o.get("where", ""))]:
				if more != "":
					y = _write(more.left(1).to_upper() + more.substr(1), y - 2.0, 21.0, M + x) + 4.0
		y += 6.0
	if all.is_empty() and o.has("text"):
		y = _write(str(o.text), y + 0.0, 25.0, M + _box(y, o.get("done", false))) + 10.0
	var extras := Facts.extras()
	if extras.size():
		y = _write("If there is time:", y + 8.0, 22.0) + 4.0
		for t: Dictionary in extras:
			var x := _box(y, t.done)
			y = _write(str(t.text), y, 23.0, M + x, W - 2.0 * M - x) + 8.0
	y += 14.0
	_stroke(Vector2(M, y), Vector2(M + 120, y + 1), 1.4)
	y += 12.0
	y = _write("And food. Always food.", y, 25.0)
	var fed := Facts.supper()
	if fed.size() and Game.playing():
		y = _write("Eaten %d kcal. A night like this takes %d." % [roundi(fed.eaten), roundi(fed.needed)], y + 2.0, 22.0)
	var s := Facts.stash()
	var tin := []
	for k: StringName in [&"puolukka", &"sammal", &"mushroom", &"ration"]:
		var c := int(s.get(k, 0))
		if c > 0:
			tin.append("%s %d" % [Defs.item(k).name.to_lower(), c])
	y = _write("In the tin: " + (", ".join(tin) if tin.size() else "nothing") + ".", y + 4.0, 22.0)
	return y


func _map_rect() -> Rect2:       # in pixels
	var u := size.x / W
	var side := minf(W - 2.0 * 26.0, size.y / u - 172.0)
	return Rect2(Vector2((W - side) * 0.5, 118.0) * u, Vector2(side, side) * u)


func _map_page() -> float:
	var n := Facts.night()
	var y0 := _title("Kartta", "map")
	var r := _map_rect()
	r = Rect2(r.position / _u, r.size / _u)
	if y0 > r.position.y + 4.0:
		return 1e6               # the heading would run into the map: write smaller
	for e: Array in [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end], [r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]:
		_stroke(e[0], e[1], 2.0)
	if not (Game.world and Game.world.has_method("site")):
		_write("Not drawn yet.", r.get_center().y, 25.0, r.position.x + 40.0)
		return r.end.y + 40.0
	var o := Facts.objective()
	var target := StringName(str(o.get("site", "")))
	var taken: Array[Rect2] = []
	var where := {}
	for s: StringName in PLACES:
		if n < PLACES[s][2] and s != target:
			continue
		var p: Vector3 = Game.world.site(s).origin
		where[s] = r.position + (Vector2(p.x, p.z) / (2.0 * Defs.MAP_HALF) + Vector2(0.5, 0.5)) * r.size
		taken.append(Rect2(where[s] - Vector2(9, 9), Vector2(18, 18)))
	for s: StringName in where:
		var at: Vector2 = where[s]
		if s == &"dugout":       # home is the one thing drawn as a thing
			_stroke(at + Vector2(-8, 5), at + Vector2(0, -7), 2.4)
			_stroke(at + Vector2(0, -7), at + Vector2(8, 5), 2.4)
			_stroke(at + Vector2(-8, 5), at + Vector2(8, 5), 2.4)
		elif s in [&"mast", &"cabin", &"depot", &"uplink"]:
			_stroke(at + Vector2(-5, -5), at + Vector2(5, 5), 2.2)
			_stroke(at + Vector2(-5, 5), at + Vector2(5, -5), 2.2)
		var px := 25.0
		var word: String = PLACES[s][0]
		var gloss: String = PLACES[s][1]
		var bw := maxf(_w(word, px), _w(gloss, 18.0))
		var bh := (px * 1.2 + (18.0 * 1.0 if gloss != "" else 0.0)) * _k
		var spot := Rect2()
		for d: Vector2 in [Vector2(12, -bh * 0.5), Vector2(-bw - 12, -bh * 0.5), Vector2(-bw * 0.5, 10), Vector2(-bw * 0.5, -bh - 10), Vector2(12, 8), Vector2(-bw - 12, 8), Vector2(12, -bh - 8), Vector2(-bw - 12, -bh - 8)]:
			spot = Rect2(at + d, Vector2(bw, bh))
			if r.grow(-6).encloses(spot) and not taken.any(func(q: Rect2) -> bool: return q.intersects(spot)):
				break
		spot.position = spot.position.clamp(r.position + Vector2(6, 6), r.end - spot.size - Vector2(6, 6))
		taken.append(spot)
		if _pen:                 # rubbed out behind the word
			draw_rect(Rect2(spot.position * _u, spot.size * _u).grow(3.0 * _u), Color(Look.PAPER, 0.82))
		_write(word, spot.position.y, px, spot.position.x, W)
		if gloss != "":
			_write(gloss, spot.position.y + px * 1.0 * _k, 18.0, spot.position.x, W)
	if where.has(target) and not o.get("done", false):
		_ring(where[target], 19.0)
	# north, and a scale of a hundred metres
	var nx := r.end.x - 26.0
	_stroke(Vector2(nx, r.position.y + 58), Vector2(nx, r.position.y + 16), 2.0)
	_stroke(Vector2(nx, r.position.y + 16), Vector2(nx - 6, r.position.y + 28), 2.0)
	_stroke(Vector2(nx, r.position.y + 16), Vector2(nx + 6, r.position.y + 28), 2.0)
	_write("P", r.position.y + 58, 18.0, nx - 7)
	var bar := r.size.x * 100.0 / (2.0 * Defs.MAP_HALF)
	var y := r.end.y + 20.0
	_stroke(Vector2(r.position.x, y), Vector2(r.position.x + bar, y), 2.0)
	_stroke(Vector2(r.position.x, y - 5), Vector2(r.position.x, y + 5), 2.0)
	_stroke(Vector2(r.position.x + bar, y - 5), Vector2(r.position.x + bar, y + 5), 2.0)
	return _write("100 m", y - 15.0 * _k, 20.0, r.position.x + bar + 12.0)


func _ring(c: Vector2, rad: float) -> void:
	if not _pen:
		return
	var pts := PackedVector2Array()
	for i in 34:
		var a := -1.2 + TAU * 1.08 * i / 33.0
		pts.append((c + Vector2(cos(a) * rad * 1.12, sin(a) * rad) * (1.0 + 0.10 * i / 33.0)) * _u)
	draw_polyline(pts, Look.RED, 2.6 * _u, true)


func _machines_page() -> float:
	var y := _title("Koneet", "machines") if part < 1 else 44.0
	var kinds := [["drone", "Lämpökopteri", "heat drone"], ["hunter", "Metsästäjä", "walker"], ["sentry", "Vartija", "sentry"], ["line", "Ketju", "the line"], ["directorate", "Direktoraatti", "the Directorate"]]
	var know := Facts.knowledge()
	var any := false
	for k: Array in kinds:
		var notes := know.filter(func(e: Variant) -> bool: return e is Dictionary and str(e.get("machine", "")) == k[0])
		if notes.is_empty() or (part >= 0 and (k[0] == "hunter") != (part == 1)):
			continue
		any = true
		var w := W - 2.0 * M
		var top := y
		if k[0] in ["drone", "hunter"]:
			w -= 150.0
			if _pen:
				Plate.sketch(self, k[0], Rect2(Vector2(W - M - 136.0, y + 4.0) * _u, Vector2(136, 110 if k[0] == "drone" else 200) * _u))
		var h := _write(k[1], y, 27.0)
		_write(k[2], y + 7.0 * _k, 19.0, M + _w(k[1], 27.0) + 14.0)
		y = h + 2.0
		for e: Dictionary in notes:
			var t := str(e.text).trim_prefix(k[1] + ". ")
			_stroke(Vector2(M + 2, y + 19.0 * _k), Vector2(M + 12, y + 19.0 * _k), 2.0)
			y = _write(t, y, 21.5, M + 22.0, w - 22.0) + 3.0
		y = maxf(y + 16.0, top + (120.0 if k[0] == "drone" else 210.0 if k[0] == "hunter" else 0.0))
	if not any and part < 1:
		y = _write("Nothing yet that I have seen with my own eyes.", y, 25.0)
	return y


func _tally_page() -> float:
	var y := _title("Tukkimiehen kirjanpito", "tally")
	var t := Facts.tally()
	for r: Array in [["Nights", "nights"], ["Walkers", "hunters"], ["Drones", "drones"], ["Held by one, and let go", "captures"]]:
		var n := int(t.get(r[1], 0))
		if n == 0 and r[1] == "captures":
			continue
		y = _write(r[0], y, 24.0)
		y = _marks(n, y + 2.0, M + 14.0) + 14.0 if n > 0 else _write("none", y, 21.0, M + 14.0) + 12.0
	y += 4.0
	_stroke(Vector2(M, y), Vector2(W - M, y + 1), 1.4)
	y += 14.0
	var body: Variant = Game.player.get("body") if Game.player else null
	var frost: Variant = body.get("frost") if body else null
	var hurt := []
	for p: Variant in (frost if frost is Dictionary else {}):
		if int(frost[p]) > 0 and Facts.PARTS.has(StringName(p)):
			hurt.append("%s %s" % [Facts.PARTS[StringName(p)], Facts.STAGES[clampi(int(frost[p]), 0, 3)]])
	for r: Array in [["Walked", "%s km" % Look.num(float(t.get("metres", 0.0)) / 1000.0)], ["Eaten", "%d kcal" % roundi(float(t.get("kcal", 0.0)))],
			["Holes dug", str(int(t.get("digs", 0)))], ["Nights begun again", str(int(t.get("lost", 0)))], ["Frost", ", ".join(hurt) if hurt.size() else "nothing new"]]:
		_write(r[0], y, 23.0)
		y = _write(r[1], y, 23.0, M + 250.0, W - 2.0 * M - 250.0) + 5.0
	return y


func _journal_page() -> float:
	var j := Facts.journal()
	blank = false
	drawn_entries = 0
	if j.is_empty():
		more_back = false
		if part == 1:
			blank = true
			return 0.0
		var y_empty := _title("Päiväkirja", "journal")
		return _write("No entries. The first is written after the first night.", y_empty, 24.0)
	# newest page first: walk back from the last entry, filling pages
	var room := size.y / _u - M
	var was := _pen
	_pen = false
	var y0 := _title("Päiväkirja", "journal")
	var pages: Array = [[]]
	var h := y0
	for i in range(j.size() - 1, -1, -1):
		var need := _entry(j[i], 0.0) + 18.0
		if h + need > room and pages[-1].size() > 0:
			pages.append([])
			h = y0
		pages[-1].push_front(j[i])
		h += need
	_pen = was
	# Single-page journal in a two-page spread: draw it on the left sheet and leave the right sheet blank.
	var idx := part if (pages.size() == 1 and part >= 0 and turn <= 1) else turn
	if idx >= pages.size():
		more_back = false
		blank = true
		return 0.0
	more_back = idx < pages.size() - 1
	drawn_entries = pages[idx].size()
	var y := _title("Päiväkirja", "journal")
	for e: Dictionary in pages[idx]:
		y = _entry(e, y) + 18.0
	return y - 18.0


func _entry(e: Dictionary, y: float) -> float:
	var n := int(e.get("night", 0))
	var h := _write(Facts.date(n) + (", " + str(e.name) if str(e.get("name", "")) != "" else ""), y, 21.0, M, W - 2.0 * M, "hand", Color(Look.PENCIL, 0.8))
	return _write(str(e.get("text", "")), h, 23.0)
