extends Control
## A small dark slip with a few printed lines, sized to its text. Shared by captions, prompts and the readout.
## Drawn in pixels of its canvas; `unit` is how many of them make one design unit.

const Look := preload("res://ui/look.gd")
const PAD := Vector2(18, 10)
const DIAL := 104.0              # its diameter

var lines: Array = []            # [{text, style, color, px}]
var columns: Array = []          # instead of lines: [[left, right], …]
var align := HORIZONTAL_ALIGNMENT_CENTER
var dial := {}                   # a compass to the left of the lines: {north, target} in radians clockwise from ahead; target may be NAN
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
		var room := max_width * unit - PAD.x * 2.0 * unit - _side()
		var s := f.get_multiline_string_size(l.text, align, room, fs_, -1, TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE)
		_laid.append({text = l.text, font = f, size = fs_, color = l.color, width = room, height = s.y, y = h})
		w = maxf(w, s.x)
		if l.get("gap", 0.0) > 0.0 and _laid.size() > 1:      # a new speaker, or a new matter
			_laid[-1].y += l.gap * k
			h += l.gap * k
		h += s.y + 5.0 * k
	if dial.size():
		w += _side()
		h = maxf(h, DIAL * k)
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


func _side() -> float:
	return (DIAL + 20.0) * unit * Look.text_scale if dial.size() else 0.0


## A plain compass: north on the rose, and the needle on the place. The top of the card is the way he is facing.
func _draw_dial() -> void:
	var k := unit * Look.text_scale
	var r := DIAL * 0.5 * k
	var c := PAD * unit + Vector2(r, r)
	draw_arc(c, r - 1.5 * k, 0.0, TAU, 48, Look.CHALK_DIM, 2.0 * k, true)
	var at := func(a: float, d: float) -> Vector2: return c + Vector2(sin(a), -cos(a)) * d
	for i in 8:
		var a: float = float(dial.north) + i * TAU / 8.0
		draw_line(at.call(a, r - 3.0 * k), at.call(a, r - (11.0 if i % 2 == 0 else 7.0) * k), Look.CHALK_DIM, 2.0 * k, true)
	var f := Look.font("strong")
	var px := maxi(8, roundi(19.0 * k))
	var n: Vector2 = at.call(float(dial.north), r - 22.0 * k)
	draw_string(f, n + Vector2(-f.get_string_size("N", HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5, px * 0.36), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, px, Look.CHALK_DIM)
	var t := float(dial.target)
	if is_nan(t):
		return
	var tip: Vector2 = at.call(t, r - 5.0 * k)
	var tail: Vector2 = at.call(t + PI, r * 0.42)
	var side := (tip - tail).orthogonal().normalized() * 6.5 * k
	draw_colored_polygon(PackedVector2Array([tip, c + side, tail, c - side]), Look.CHALK)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(Look.BOARD, 0.86))
	var p := PAD * unit
	if dial.size():
		_draw_dial()
	for l: Dictionary in _laid:
		var x: float = (size.x - l.width) * 0.5 if align == HORIZONTAL_ALIGNMENT_CENTER else p.x + _side()
		draw_multiline_string(l.font, Vector2(x, p.y + l.y + l.font.get_ascent(l.size)).round(), l.text, align, l.width, l.size, -1, l.color,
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
