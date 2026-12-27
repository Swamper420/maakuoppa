extends PanelContainer
## One option, made from its schema entry alone: name, a way back to the default when it was changed, and the means to change it.

signal attended(row: Control)

const Look := preload("res://ui/look.gd")
const Bindings := preload("res://ui/bindings.gd")
const Item := preload("res://ui/widgets/item.gd")

var entry: Dictionary
var label: Label
var widget: Control
var undo: Control
var _lit := false
var _row_hover := false
var _widget_hover := false
var _undo_hover := false


static func needs_met(e: Dictionary) -> bool:
	var need: String = e.get("needs", "")
	if need == "":
		return true
	var want := not need.begins_with("!")
	need = need.trim_prefix("!")
	var v: Variant = Settings.value(need)
	return (bool(v) if v is bool else float(v) != 0.0) == want and needs_met(Settings.by_key[need])


## A value with an "unset" lowest step that has not been given.
static func unentered(key: String) -> bool:
	var e: Dictionary = Settings.by_key[key]
	return e.has("unset") and is_equal_approx(float(Settings.value(key)), e.min)


static func text_of(e: Dictionary, v: Variant) -> String:
	match e.type:
		"bool": return "On" if v else "Off"
		"enum": return str(e.options[int(v)])
		"binding": return Bindings.name_of(str(v))
	if e.has("unset") and is_equal_approx(float(v), e.min):
		return e.unset
	if e.get("pct", false):
		return "%d %%" % roundi(float(v) * 100.0)
	var st: float = e.get("step", 1.0)
	var n := Look.num(float(v), 0 if st >= 1.0 else 2 if fmod(st * 10.0, 1.0) > 0.001 else 1)
	var u: String = e.get("unit", "")
	return n + ("" if u in ["", "°"] else " ") + ("×" if u == "x" else u)


func setup(e: Dictionary, menu: Control, widget_w: float) -> Control:
	entry = e
	name = "Row_" + e.key.replace("/", "_")
	mouse_filter = MOUSE_FILTER_PASS
	add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	label = Look.label(e.label, "", true)
	label.size_flags_vertical = SIZE_SHRINK_CENTER
	undo = Item.make("Default", reset, {px = 17.0})
	undo.focus_mode = FOCUS_NONE
	undo.size_flags_vertical = SIZE_SHRINK_CENTER
	match e.type:
		"bool": widget = preload("res://ui/widgets/check.gd").new()
		"enum": widget = preload("res://ui/widgets/choice.gd").new().setup(e.options)
		"binding":
			widget = preload("res://ui/widgets/bind.gd").new()
			widget.title = e.label
			widget.menu = menu
		_:
			var s: Control = preload("res://ui/widgets/scale.gd").new()
			s.lo = e.min; s.hi = e.max; s.inc = e.step
			s.whole = e.type == "int"
			s.default_value = float(e.default)
			if e.has("unset"):       # a measure that is entered once and has to be right
				s.unset = true
				s.start = e.start
				s.steps = true
				s.value_w = 158.0
				widget_w *= 1.5 / pow(maxf(1.0, Look.text_scale), 0.45)
			s.on_release = e.key in ["access/text_scale", "ui/menu_distance"]
			s.format = func(v: float) -> String: return text_of(e, v)
			widget = s
	widget.name = "Widget"
	widget.custom_minimum_size = Vector2(widget_w, 48.0 * maxf(1.0, Look.text_scale))
	widget.size_flags_vertical = SIZE_SHRINK_CENTER
	widget.accessibility_name = e.label
	widget.accessibility_description = e.tip
	widget.value_changed.connect(func(v: Variant) -> void:
		if e.type == "binding" and Bindings.conflicts(e.key, v):
			menu.ask(e.label, "That button is in use. Choose a different button.", [["Back", Callable()]])
			return
		Settings.put(e.key, v))
	add_child(Look.pad(Look.hbox(10, [label, undo, widget]), 16, 1, 6, 1))
	var update_lit := func(emit: bool) -> void:
		var v: bool = _row_hover or _widget_hover or _undo_hover or widget.has_focus()
		if v != _lit:
			_lit = v
			queue_redraw()
		if emit:
			attended.emit(self)
	widget.focus_entered.connect(update_lit.bind(true))
	widget.focus_exited.connect(update_lit.bind(false))
	mouse_entered.connect(func() -> void: _row_hover = true; update_lit.call(true))
	mouse_exited.connect(func() -> void: _row_hover = false; update_lit.call(false))
	widget.mouse_entered.connect(func() -> void: _widget_hover = true; update_lit.call(true))
	widget.mouse_exited.connect(func() -> void: _widget_hover = false; update_lit.call(false))
	undo.mouse_entered.connect(func() -> void: _undo_hover = true; update_lit.call(true))
	undo.mouse_exited.connect(func() -> void: _undo_hover = false; update_lit.call(false))
	refresh()
	return self


func reset() -> void:
	Settings.put(entry.key, entry.default)


func refresh() -> void:
	widget.set_value(Settings.value(entry.key))
	undo.modulate.a = 0.0 if Settings.is_default(entry.key) else 1.0
	undo.mouse_filter = MOUSE_FILTER_IGNORE if Settings.is_default(entry.key) else MOUSE_FILTER_STOP
	var a := 1.0 if needs_met(entry) else 0.45
	label.modulate.a = a
	widget.modulate.a = a
	if entry.type == "binding":
		widget.conflict = Bindings.conflicts(entry.key)


func _draw() -> void:
	if _lit:
		draw_rect(Rect2(Vector2.ZERO, size), Color(Look.INK, 0.09))
		draw_rect(Rect2(0, 4, 5, size.y - 8), Look.RED)
