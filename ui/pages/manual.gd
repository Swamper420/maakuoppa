extends "res://ui/page.gd"
## Index, text, figure.

const Text := preload("res://ui/manual/text.gd")
const Plate := preload("res://ui/manual/plate.gd")

var _pages: Array = Text.pages()
var _index: Array[Control] = []
var _body: Control
var _title: Label
var _number: Label
var _at := 0


func hints() -> Array:
	return [["choose", "Choose"], ["accept", "Page"], ["scroll", "Scroll"], ["back", "Back"]]


func build() -> void:
	var s := sheet(SHEET, 40)
	var cols := Look.hbox(44)
	Look.fill(cols, true, true)
	s.add_child(cols)
	var left := Look.vbox(0)
	left.custom_minimum_size.x = 226 * lerpf(1.0, Look.text_scale, 0.75)
	cols.add_child(left)
	left.add_child(Look.label("Field manual", "Head"))
	left.add_child(Look.gap(14))
	var item_px := minf(24.0, 34.0 / Look.text_scale)
	for i in _pages.size():
		var it := item(_pages[i].title, _open.bind(i), {px = item_px})
		it.name = "Page_%d" % i
		left.add_child(it)
		_index.append(it)
	left.add_child(Look.fill(Look.gap(10), false, true))
	left.add_child(item("Back", func() -> void: menu.back(), {px = minf(20.0, 30.0 / Look.text_scale)}))
	var right := Look.vbox(0)
	Look.fill(right, true, true)
	cols.add_child(right)
	var h := Look.hbox(20)
	_title = Look.label("", "Head")
	h.add_child(Look.fill(_title))
	_number = Look.label("", "Small")
	_number.size_flags_vertical = SIZE_SHRINK_END
	h.add_child(_number)
	right.add_child(h)
	right.add_child(Look.gap(8))
	right.add_child(Look.line(Look.INK, 3))
	right.add_child(Look.gap(14))
	_body = Look.hbox(36)
	Look.fill(_body, true, true)
	right.add_child(_body)
	_open(clampi(int(args.get("at", 0)), 0, _pages.size() - 1))


func _open(i: int) -> void:
	_at = i
	args.at = i
	for k in _index.size():
		_index[k].current = k == i
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var p: Dictionary = _pages[i]
	_title.text = p.title
	_number.text = "%d / %d" % [i + 1, _pages.size()]
	var rd: ScrollContainer = Reader.new()
	_body.add_child(rd)
	var v := Look.vbox(0)
	Look.fill(v)
	rd.add_child(Look.fill(Look.pad(v, 12, 0, 12, 0)))
	if p.id == "controls":
		_controls(v)
	else:
		for b: Array in p.blocks:
			_block(v, b)
		var avail_h := _body.size.y if _body.size.y > 100.0 else (SHEET.size.y - 80.0 - Look.fs(32) * 1.4 - 30.0)
		var base_w := 470.0 if p.fig in ["hunter_back", "hiding"] else 500.0
		var fig_w := base_w * clampf(lerpf(1.0, 1.0 / Look.text_scale, 0.45), 0.72, 1.0)
		var fig_ratio := float(Plate.HEIGHTS.get(p.fig, 500.0)) / Plate.W
		fig_w = minf(fig_w, avail_h / fig_ratio)
		var fig := Plate.make(p.fig, fig_w)
		fig.size_flags_vertical = SIZE_SHRINK_BEGIN
		_body.add_child(fig)
	menu.touch()


func _block(v: VBoxContainer, b: Array) -> void:
	match b[0]:
		"h":
			v.add_child(Look.gap(8))
			v.add_child(Look.label(b[1], "Sub", true))
			v.add_child(Look.gap(2))
		"p":
			v.add_child(Look.label(Text.fill(b[1]), "Read", true))
			v.add_child(Look.gap(10))
		"n":
			for i in b[1].size():
				var h := Look.hbox(12)
				var n := Look.label(str(i + 1), "Red")
				n.custom_minimum_size.x = 20 * Look.text_scale
				n.size_flags_vertical = SIZE_SHRINK_BEGIN
				h.add_child(n)
				h.add_child(Look.label(Text.fill(b[1][i]), "Read", true))
				v.add_child(h)
				v.add_child(Look.gap(5))
			v.add_child(Look.gap(5))
		"t":
			_table(v, b[1])
			v.add_child(Look.gap(10))


func _table(v: VBoxContainer, rows: Array, split := 0.95) -> void:
	v.add_child(Look.line(Color(Look.INK, 0.5), 1))
	for r: Array in rows:
		var h := Look.hbox(14)
		var a := Look.label(Text.fill(r[0]), "Read", true)
		a.size_flags_stretch_ratio = split
		h.add_child(a)
		h.add_child(Look.label(Text.fill(r[1]), "ReadStrong", true))
		v.add_child(Look.gap(2))
		v.add_child(h)
		v.add_child(Look.gap(2))
		v.add_child(Look.line(Color(Look.INK, 0.22), 1))


func _controls(v: VBoxContainer) -> void:
	var rows := Text.vr_table()
	var half := ceili(rows.size() / 2.0)
	var cols := Look.hbox(44)
	v.add_child(cols)
	for i in 2:
		var col := Look.vbox(0)
		cols.add_child(Look.fill(col))
		col.add_child(Look.label("Movement and hands" if i == 0 else "Tools and survival", "Sub"))
		col.add_child(Look.gap(12))
		_table(col, rows.slice(i * half, (i + 1) * half))
	v.add_child(Look.gap(22))
	v.add_child(Look.label("Choose Seated under Settings → VR to play without bending down. Change your trigger hand there too. Under Controls you can switch sticks or choose Toggle grip.", "Read", true))
	v.add_child(Look.gap(12))
	v.add_child(Look.label("On Windows Mixed Reality, press the trackpad for A or X and the turning stick to change stance. On Vive wands, click the centre of the pad for A or X and the bottom of the turning pad for stance.", "Read", true))


func first_focus() -> Control:
	return _index[_at]
