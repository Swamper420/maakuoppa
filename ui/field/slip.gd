extends Control
## A small dark slip with a few printed lines, sized to its text. Shared by captions, prompts and the readout.
## Drawn in pixels of its canvas; `unit` is how many of them make one design unit.

const Look := preload("res://ui/look.gd")
const PAD := Vector2(18, 10)

var lines: Array = []            # [{text, style, color, px}]
var columns: Array = []          # instead of lines: [[left, right], …]
var unit := 1.0
var max_width := 1000.0          # design units
var _laid: Array = []            # [{text, font, size, color, width, height}]


func _init() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


## Lays the text out and takes the size it needs. Returns that size in canvas pixels.
func layout() -> Vector2:
	_laid.clear()
	var w := 0.0
	var h := 0.0
	var k := unit * Look.text_scale
	for l: Dictionary in lines:
		var f := Look.font(l.style)
		var fs_ := maxi(8, roundi(l.px * k))
		var room := max_width * unit - PAD.x * 2.0 * unit
		var s := f.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, room, fs_, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
		_laid.append({text = l.text, font = f, size = fs_, color = l.color, width = room, height = s.y, y = h})
		w = maxf(w, s.x)
		h += s.y + 5.0 * k
	if columns.size():
		var f := Look.font("text")
		var b := Look.font("strong")
		var fs_ := maxi(8, roundi(19.0 * k))
		var left := 0.0
		var right := 0.0
		for c: Array in columns:
			left = maxf(left, f.get_string_size(c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x)
			right = maxf(right, b.get_string_size(c[2] if c.size() > 2 else c[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x)
		w = left + right + 26.0 * k
		h = columns.size() * fs_ * 1.42
	size = (Vector2(w, h) + PAD * 2.0 * unit).ceil()
	queue_redraw()
	return size


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.BOARD, 0.86))
	var p := PAD * unit
	for l: Dictionary in _laid:
		var x: float = (size.x - l.width) * 0.5
		draw_multiline_string(l.font, Vector2(x, p.y + l.y + l.font.get_ascent(l.size)).round(), l.text, HORIZONTAL_ALIGNMENT_CENTER, l.width, l.size, -1, l.color,
			TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
	if columns.size():
		var f := Look.font("text")
		var b := Look.font("strong")
		var fs_ := maxi(8, roundi(19.0 * unit * Look.text_scale))
		var y := p.y + fs_ * 1.08
		for c: Array in columns:
			draw_string(f, Vector2(p.x, y).round(), c[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK_DIM)
			var vw := b.get_string_size(c[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x
			draw_string(b, Vector2(size.x - p.x - vw, y).round(), c[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK)
			y += fs_ * 1.42
