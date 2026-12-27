extends "res://ui/page.gd"
## Index, text, figure.

const Text := preload("res://ui/manual/text.gd")
const Plate := preload("res://ui/manual/plate.gd")
const Bindings := preload("res://ui/bindings.gd")

var _pages: Array = Text.pages()
var _index: Array[Control] = []
var _body: Control
var _title: Label
var _number: Label
var _at := 0


func hints() -> Array:
	return [["choose", "Choose"], ["turn", "Page"], ["scroll", "Scroll"], ["back", "Back"]]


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
	for i in _pages.size():
		var it := item(_pages[i].title, _open.bind(i))
		it.name = "Page_%d" % i
		left.add_child(it)
		_index.append(it)
	left.add_child(Look.fill(Look.gap(10), false, true))
	left.add_child(item("Back", func() -> void: menu.back(), {px = 20.0}))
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
		var fig := Plate.make(p.fig, (470.0 if p.fig in ["hunter_back", "hiding"] else 500.0) * lerpf(1.0, 1.0 / Look.text_scale, 0.45))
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
	var cols := Look.hbox(44)
	v.add_child(cols)
	var desk := []
	var other := []
	for e in Settings.schema:
		if e.type == "binding" and e.key.begins_with("ctl/key_"):
			(desk if desk.size() < 11 else other).append([e.label, Bindings.setting(e.key)])
	other.append(["Look", "Mouse"])
	other.append(["Menu", "Esc"])
	var columns: Array = [["In the headset", Text.vr_table(), 0.7], ["At a desk", desk + other, 1.3]] if Game.xr_active else [["Mouse and keyboard", desk, 1.3], ["", other, 1.3]]
	for c: Array in columns:
		var a := Look.vbox(0)
		cols.add_child(Look.fill(a))
		a.add_child(Look.label(c[0], "Sub"))
		a.add_child(Look.gap(6))
		_table(a, c[1], c[2])
	v.add_child(Look.gap(14))
	v.add_child(Look.label("Bend down to crouch, lie down to lie down. Seated play puts both on the stance button." if Game.xr_active
		else "Gamepad: the sticks move and look, the left trigger aims, the right trigger shoots, Start opens the menu.", "Read", true))
	v.add_child(Look.gap(8))
	v.add_child(Look.label("These are the present bindings. They are changed under Settings, Controls; any button of a gamepad can be given there too.", "Small", true))


func first_focus() -> Control:
	return _index[_at]


func handle(e: InputEvent) -> bool:
	var d := 0
	if e is InputEventKey and e.pressed:
		d = 1 if e.keycode == KEY_PAGEDOWN else -1 if e.keycode == KEY_PAGEUP else 0
	elif e is InputEventJoypadButton and e.pressed:
		d = 1 if e.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 0
	if d == 0:
		return false
	_open(wrapi(_at + d, 0, _pages.size()))
	_index[_at].grab_focus()
	Look.sound(&"page")
	return true
