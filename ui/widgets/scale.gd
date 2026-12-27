extends "res://ui/widgets/widget.gd"
## A number on a ruled scale with a pencil mark; the short stroke under the line is the default.

var lo := 0.0
var hi := 1.0
var inc := 0.1
var value := 0.0
var default_value := 0.0
var whole := false
var on_release := false           # report only when let go (settings that move the menu itself)
var format := func(v: float) -> String: return str(v)
var unset := false               # the lowest value means "not entered"
var start := 0.0                 # and this is where it begins when it is
var steps := false               # a stroke of one step at either end, for values that must be exact
var value_w := 88.0
var _drag := false
var _slip := 0.0                 # a drag that began on "not entered" is measured from start, not from where the ray happened to land
var _hold := 0                   # the step button held down
var _held := 0.0


func set_value(v: Variant) -> void:
	if not _drag:
		value = float(v)
		queue_redraw()


func _val_w() -> float:
	return value_w * maxf(1.0, Look.text_scale)


func _span() -> Vector2:
	var b := _btn_w()
	return Vector2(10 + b, size.x - _val_w() - 18 - b)


func _btn_w() -> float:
	return 52.0 * maxf(1.0, Look.text_scale) if steps else 0.0


## -1, 1: on a step button; 0: on the scale.
func _side(x: float) -> int:
	if not steps:
		return 0
	var end := size.x - _val_w() - 8.0
	return -1 if x < _btn_w() else (1 if x > end - _btn_w() and x < end else 0)


func _put(v: float) -> void:
	v = clampf(snappedf(clampf(v, lo, hi) - lo, inc) + lo, lo, hi)
	v = snappedf(v, 0.0001)
	if is_equal_approx(v, value):
		return
	value = v
	Look.sound(&"slider")
	queue_redraw()
	if not (_drag and on_release):
		value_changed.emit(int(value) if whole else value)


func step(dir: int) -> bool:
	if unset and is_equal_approx(value, lo):
		if dir > 0: _put(start)
		return true
	_put(value + dir * inc)
	return true


func accept() -> bool: return true


func _slide(x: float) -> void:
	var s := _span()
	_put(lerpf(lo, hi, clampf((x + _slip - s.x) / (s.y - s.x), 0.0, 1.0)))


func _grab(x: float) -> void:
	_hold = _side(x)
	_held = 0.0
	if _hold != 0:
		step(_hold)
		return
	_drag = true
	_slip = 0.0
	if unset and is_equal_approx(value, lo):
		var s := _span()
		_slip = lerpf(s.x, s.y, inverse_lerp(lo, hi, start)) - x
	_slide(x)


## Held, a step button goes on: slowly at first.
func _process(delta: float) -> void:
	if _hold == 0:
		return
	if not is_visible_in_tree() or not hovered:
		_hold = 0
		queue_redraw()
		return
	_held += delta
	if _held > 0.5:
		_held -= 0.09
		step(_hold)


func click(p: Vector2) -> void:
	_grab(p.x)


func _gui_input(e: InputEvent) -> void:
	if disabled:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_grab(e.position.x)
			queue_redraw()
			accept_event()
			return
		if _hold != 0:
			_hold = 0
			queue_redraw()
			accept_event()
			return
		if _drag:
			_drag = false
			if on_release:
				value_changed.emit(int(value) if whole else value)
			queue_redraw()
			accept_event()
			return
	if _drag and e is InputEventMouseMotion:
		_slide(e.position.x)
		accept_event()
		return
	super(e)


func _draw() -> void:
	var s := _span()
	var y := roundf(size.y * 0.5)
	draw_line(Vector2(s.x, y), Vector2(s.y, y), Look.INK, 1.5)
	if steps:
		var b := _btn_w() - 6.0
		for d in [-1, 1]:
			var r := Rect2(0.0 if d < 0 else size.x - _val_w() - 8.0 - b, y - 21.0, b, 42.0)
			draw_rect(r, Color(Look.INK, 0.2 if _hold == d else 0.07))
			draw_rect(r, Look.INK, false, 1.5)
			var c := r.get_center()
			draw_line(c - Vector2(9, 0), c + Vector2(9, 0), Look.INK, 2.5)
			if d > 0: draw_line(c - Vector2(0, 9), c + Vector2(0, 9), Look.INK, 2.5)
	var n := roundi((hi - lo) / inc)
	var every := 1
	while n / float(every) > 20.0:
		every += 1 if every < 2 else (3 if every == 2 else every)
	for i in range(0, n + 1, every):
		var x := roundf(lerpf(s.x, s.y, float(i) / n))
		draw_line(Vector2(x, y - 5), Vector2(x, y), Color(Look.INK, 0.6), 1.0)
	var end := roundf(s.y)
	draw_line(Vector2(end, y - 5), Vector2(end, y), Color(Look.INK, 0.6), 1.0)
	var dx := roundf(lerpf(s.x, s.y, inverse_lerp(lo, hi, default_value)))
	draw_line(Vector2(dx, y + 3), Vector2(dx, y + 10), Look.INK, 1.5)
	var vx := roundf(lerpf(s.x, s.y, inverse_lerp(lo, hi, value)))
	draw_line(Vector2(vx, y - 13), Vector2(vx, y + 13), Look.RED if hovered or _drag else Look.PENCIL, 5.0)
	put(format.call(value), Rect2(size.x - _val_w(), 0, _val_w() - 4, size.y), Look.INK, 22, "strong", 1)
