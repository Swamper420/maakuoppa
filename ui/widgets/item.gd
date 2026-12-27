extends "res://ui/widgets/widget.gd"
## A line that can be chosen: menu entries, the index of a page, answers on a form.

var text := "":
	set(v):
		text = v
		tooltip_text = ""
		update_minimum_size()
		queue_redraw()
var note := "":                   # small second text to the right of or under the first
	set(v):
		note = v
		update_minimum_size()
		queue_redraw()
var px := 24.0
var style := "text"
var framed := false               # an answer on a form: ruled box, centred
var danger := false
var current := false:             # the page one is on
	set(v):
		current = v
		queue_redraw()
var min_w := 0.0


static func make(t: String, cb: Callable, opts := {}) -> Control:
	var i := (load("res://ui/widgets/item.gd") as GDScript).new() as Control
	for k in opts:
		i.set(k, opts[k])
	i.text = t
	i.accessibility_name = t
	i.activated.connect(func() -> void:
		Look.sound(&"click")
		cb.call())
	return i


func _get_minimum_size() -> Vector2:
	var w := Look.width(text, style, Look.fs(px)) + (56.0 if framed else 24.0)
	if note != "":
		w += 20.0 + Look.width(note, "text", Look.fs(px * 0.75))
	return Vector2(maxf(w, min_w), maxf(48.0, ceilf(px * 1.7 * Look.text_scale)))


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var lit := hovered and not disabled
	var down := lit and _pressed
	var col := ink()
	var red := Look.RED_ON_DARK if on_board else Look.RED
	if framed:
		draw_rect(r, Color(col, 0.16 if down else (0.10 if lit else 0.0)))
		draw_rect(r.grow(-1.0), col if not danger else red, false, 3.0 if lit else 1.5)
		put(text, r.grow_individual(-8, 0, -8, 0), red if danger else col, px, "strong", 0)
		return
	if lit:
		draw_rect(r, Color(Look.CHALK, 0.28 if down else 0.19) if on_board else Color(Look.INK, 0.21 if down else 0.13))
	if lit or current:                 # the marker in the margin
		draw_rect(Rect2(0, 6, 5 if lit else 3, size.y - 12), red)
	var note_w := Look.width(note, "text", Look.fs(px * 0.75)) + 20.0 if note != "" else 0.0
	var room := maxf(40.0, size.x - 22.0 - minf(note_w, size.x * 0.45))
	var w := put(text, Rect2(18, 0, room, size.y), red if danger else col, px, "strong" if current else style)
	if note != "":
		put(note, Rect2(18 + w + 20, 0, maxf(20.0, size.x - w - 42), size.y), Look.CHALK_DIM if on_board else Look.GREY, px * 0.75)
