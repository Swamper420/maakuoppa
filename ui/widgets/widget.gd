extends Control
## Base of everything that can be chosen: hover, focus mark, left/right stepping, accept. Drawn flat, no boxes unless a form would have one.

signal value_changed(v: Variant)
signal activated

const Look := preload("res://ui/look.gd")

var hovered := false
var _pressed := false
var on_board := false            # lies on the dark board instead of on paper
var disabled := false:
	set(v):
		disabled = v
		if v: _pressed = false
		focus_mode = FOCUS_NONE if v else FOCUS_ALL
		queue_redraw()


func _init() -> void:
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	mouse_entered.connect(func() -> void:
		hovered = true
		if not disabled: Look.sound(&"hover")
		queue_redraw())
	mouse_exited.connect(func() -> void:
		hovered = false
		queue_redraw())
	focus_entered.connect(func() -> void:
		if not hovered: Look.sound(&"hover")
		queue_redraw())
	focus_exited.connect(queue_redraw)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		update_minimum_size()
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_pressed = false


func ink() -> Color:
	if disabled:
		return Look.CHALK_DIM if on_board else Look.FAINT
	return Look.CHALK if on_board else Look.INK


func set_value(_v: Variant) -> void: pass
func step(_dir: int) -> bool: return false
func accept() -> bool:
	activated.emit()
	return true
func click(_p: Vector2) -> void: accept()


func _gui_input(e: InputEvent) -> void:
	if disabled:
		return
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_pressed = true
			queue_redraw()
			accept_event()
		elif _pressed:
			_pressed = false
			queue_redraw()
			accept_event()
			if Rect2(Vector2.ZERO, size).has_point(e.position):
				click(e.position)
		return
	var used := false
	if e.is_action_pressed("ui_left", true): used = step(-1)
	elif e.is_action_pressed("ui_right", true): used = step(1)
	elif e.is_action_pressed("ui_accept"): used = accept()
	if used:
		accept_event()


## Text on one line inside a rect, centred vertically. align -1 left, 0 centre, 1 right.
func put(s: String, r: Rect2, col: Color, px := 22.0, style := "text", align := -1) -> float:
	var f := Look.font(style)
	var size_ := Look.fs(px)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	while w > r.size.x and size_ > 9:
		size_ -= 1
		w = f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_).x
	var x := r.position.x + (r.size.x - w) * (align + 1) * 0.5
	var y := r.position.y + (r.size.y + f.get_ascent(size_) - f.get_descent(size_)) * 0.5
	draw_string(f, Vector2(x, y).round(), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size_, col)
	return w
