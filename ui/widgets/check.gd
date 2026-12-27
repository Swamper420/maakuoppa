extends "res://ui/widgets/widget.gd"
## Yes or no: a square to be crossed, as on a form.

var value := false


func set_value(v: Variant) -> void:
	value = bool(v)
	queue_redraw()


func _flip() -> bool:
	value = not value
	Look.sound(&"write")
	queue_redraw()
	value_changed.emit(value)
	return true


func step(dir: int) -> bool:
	if value != (dir > 0): _flip()
	return true


func accept() -> bool: return _flip()


func _draw() -> void:
	var s := 22.0
	var r := Rect2(Vector2(4, (size.y - s) * 0.5).round(), Vector2(s, s))
	draw_rect(r, Look.INK, false, 1.8)
	if value:
		draw_line(r.position + Vector2(4, 5), r.end - Vector2(5, 3), Look.PENCIL, 3.4, true)
		draw_line(r.position + Vector2(s - 3, 3), r.position + Vector2(5, s - 5), Look.PENCIL, 3.0, true)
	put("On" if value else "Off", Rect2(s + 18, 0, size.x - s - 18, size.y), Look.INK if value else Look.GREY)
