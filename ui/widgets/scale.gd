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
var _drag := false


func set_value(v: Variant) -> void:
	if not _drag:
		value = float(v)
		queue_redraw()


func _val_w() -> float:
	return 88.0 * maxf(1.0, Look.text_scale)


func _span() -> Vector2:
	return Vector2(10, size.x - _val_w() - 18)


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
	_put(value + dir * inc)
	return true


func accept() -> bool: return true


func _slide(x: float) -> void:
	var s := _span()
	_put(lerpf(lo, hi, clampf((x - s.x) / (s.y - s.x), 0.0, 1.0)))


func click(p: Vector2) -> void:
	_drag = true
	_slide(p.x)


func _gui_input(e: InputEvent) -> void:
	if disabled:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag = true
			_slide(e.position.x)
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
