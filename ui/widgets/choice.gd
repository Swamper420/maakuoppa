extends "res://ui/widgets/widget.gd"
## One of a few: the printed value between two small wedges. Left and right change it, a click on either half too.

var options: Array = []
var value := 0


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


func _wedge(x: float, dir: float, on: bool) -> void:
	var y := size.y * 0.5
	draw_colored_polygon(PackedVector2Array([Vector2(x + 7 * dir, y), Vector2(x - 4 * dir, y - 7), Vector2(x - 4 * dir, y + 7)]), Look.INK if on else Color(Look.FAINT, 0.5))


func _draw() -> void:
	_wedge(12, -1, value > 0)
	_wedge(size.x - 12, 1, value < options.size() - 1)
	put(str(options[value]) if value >= 0 and value < options.size() else "", Rect2(40, 0, size.x - 66, size.y), Look.INK, 22, "strong")
