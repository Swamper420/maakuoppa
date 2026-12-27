extends "res://ui/widgets/widget.gd"
## A controller button binding. Choosing it waits for the next press.

const Bindings := preload("res://ui/bindings.gd")

var binding := ""
var title := ""
var conflict := false:
	set(v):
		conflict = v
		queue_redraw()
var menu: Control


func set_value(v: Variant) -> void:
	binding = str(v)
	queue_redraw()


func accept() -> bool:
	if menu:
		Look.sound(&"click")
		menu.capture_binding(title, binding, func(b: String) -> void: value_changed.emit(b))
	return true


func _draw() -> void:
	var lit := hovered and not disabled
	var down := lit and _pressed
	var col := Look.RED if conflict else Look.INK
	var s := Bindings.name_of(binding)
	var w := minf(maxf(Look.width(s, "strong", Look.fs(20)) + 28.0, 44.0), size.x - 4)
	var r := Rect2(2, 4, w, size.y - 8)
	if lit:
		draw_rect(r, Color(col, 0.16 if down else 0.09))
	draw_rect(r, col, false, 2.6 if lit else 1.5)
	put(s, r.grow_individual(-6, 0, -6, 0), col, 20, "strong", 0)
	if conflict:
		put("used twice", Rect2(w + 14, 0, size.x - w - 14, size.y), Look.RED, 18)
