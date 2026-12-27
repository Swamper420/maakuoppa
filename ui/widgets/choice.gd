extends "res://ui/widgets/widget.gd"
## One of a few: the printed value between two small wedges. Left and right change it, a click on either half too.

var options: Array = []
var value := 0
var _hover_x := -1.0


func _ready() -> void:
	mouse_exited.connect(func() -> void:
		_hover_x = -1.0
		queue_redraw())


func setup(o: Array) -> Control:
	options = o
	return self


func set_value(v: Variant) -> void:
	value = int(v)
	queue_redraw()


func _choose(v: int) -> void:
	v = clampi(v, 0, options.size() - 1)
	if v == value:
		return
	value = v
	Look.sound(&"click")
	queue_redraw()
	value_changed.emit(value)


func step(dir: int) -> bool:
	_choose(value + dir)
	return true


func accept() -> bool:
	_choose((value + 1) % options.size())
	return true


func click(p: Vector2) -> void:
	if p.x < size.x * 0.35: step(-1)
	elif p.x > size.x * 0.65: step(1)
	else: accept()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var old_zone := _zone(_hover_x)
		_hover_x = e.position.x
		if _zone(_hover_x) != old_zone:
			queue_redraw()
	super(e)


func _zone(x: float) -> int:
	if x < 0.0: return 99
	if x < size.x * 0.35: return -1
	if x > size.x * 0.65: return 1
	return 0


func _wedge(x: float, dir: float, on: bool, hot: bool) -> void:
	var y := size.y * 0.5
	var col := Look.RED if (hot and on) else (Look.INK if on else Color(Look.FAINT, 0.5))
	draw_colored_polygon(PackedVector2Array([Vector2(x + 7 * dir, y), Vector2(x - 4 * dir, y - 7), Vector2(x - 4 * dir, y + 7)]), col)


func _draw() -> void:
	var lit := hovered and not disabled
	var down := lit and _pressed
	var z := _zone(_hover_x) if lit else 99
	if z == -1 and value > 0:
		draw_rect(Rect2(0, 4, 30, size.y - 8), Color(Look.INK, 0.16 if down else 0.08))
	elif z == 1 and value < options.size() - 1:
		draw_rect(Rect2(size.x - 30, 4, 30, size.y - 8), Color(Look.INK, 0.16 if down else 0.08))
	elif z == 0:
		draw_rect(Rect2(34, 4, size.x - 68, size.y - 8), Color(Look.INK, 0.14 if down else 0.07))
	_wedge(12, -1, value > 0, z == -1)
	_wedge(size.x - 12, 1, value < options.size() - 1, z == 1)
	put(str(options[value]) if value >= 0 and value < options.size() else "", Rect2(40, 0, size.x - 66, size.y), Look.INK, 22, "strong")
