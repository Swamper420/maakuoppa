extends Control
## The menu as one Control tree in fixed design units (1600 x 900), hosted by a SubViewport that is shown full screen or on the
## VR panel. Owns the page stack, the questions on top of it and the line of key hints.

const Look := preload("res://ui/look.gd")
const Page := preload("res://ui/page.gd")
const Item := preload("res://ui/widgets/item.gd")
const Widget := preload("res://ui/widgets/widget.gd")
const Bindings := preload("res://ui/bindings.gd")
const PAGES := {
	"main": "res://ui/pages/title.gd", "pause": "res://ui/pages/pause.gd", "settings": "res://ui/pages/settings.gd", "manual": "res://ui/pages/manual.gd",
	"credits": "res://ui/pages/credits.gd", "report": "res://ui/pages/report.gd", "notebook": "res://ui/pages/notebook.gd", "loading": "res://ui/pages/loading.gd",
}
const HINTS := {
	choose = {keys = "Arrows", pad = "D-pad", vr = "Point"}, accept = {keys = "Enter", pad = "A", vr = "Trigger"}, back = {keys = "Esc", pad = "B", vr = "B / Y"},
	step = {keys = "Left, Right", pad = "Left, Right", vr = "Point and hold"}, reset = {keys = "Delete", pad = "Y", vr = ""},
	turn = {keys = "Page Up, Page Down", pad = "Shoulders", vr = ""}, scroll = {keys = "Wheel", pad = "Right stick", vr = "Stick"},
}

signal closed
signal dirtied

var vr := false
var device := "keys"             # "keys", "pad", "vr"
var board: ColorRect
var host: Control
var footer: Control
var overlays: Control
var stack: Array = []            # [{name, args}]
var page: Page
var capture: Callable            # raw input while a binding is being chosen
var _capture_done: Callable
var _overlay_stack: Array = []   # [{node, focus, cancel}]
var _tick := 0.0
var _axis := {}
var _nav := ""
var _nav_t := 0.0


func _init() -> void:
	name = "Menu"
	mouse_filter = MOUSE_FILTER_IGNORE


func _ready() -> void:
	theme = Look.theme()
	board = ColorRect.new()
	board.color = Look.BOARD
	host = Control.new()
	footer = Control.new()
	footer.draw.connect(_draw_footer)
	overlays = Control.new()
	for c: Control in [board, host, footer, overlays]:
		c.set_anchors_preset(PRESET_FULL_RECT)
		c.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(c)
	get_viewport().gui_focus_changed.connect(func(_c: Control) -> void: touch())


## Something changed: the host redraws for a moment.
func touch() -> void:
	dirtied.emit()


func restyle() -> void:
	theme = Look.theme()
	if page:
		var f := get_viewport().gui_get_focus_owner()
		var path := page.get_path_to(f) if f and page.is_ancestor_of(f) else NodePath()
		_show()
		if path != NodePath():
			var again := page.get_node_or_null(path) as Control
			if again: again.grab_focus(device == "vr")
	touch()


# ---------------------------------------------------------------- pages

func open(p: String, args := {}, replace := false) -> void:
	if not PAGES.has(p):
		push_warning("no such page: " + p)
		p = "main"
	if replace:
		stack.clear()
	if stack.is_empty() or stack[-1].name != p:
		stack.append({name = p, args = args})
	else:
		stack[-1].args = args
	_show()


func _show() -> void:
	close_overlays()
	if page:
		page.leave()
		host.remove_child(page)
		page.queue_free()
	var top: Dictionary = stack[-1]
	page = (load(PAGES[top.name]) as GDScript).new()
	page.name = "Page"
	page.menu = self
	page.page_name = top.name
	page.args = top.args
	page.set_anchors_preset(PRESET_FULL_RECT)
	page.mouse_filter = MOUSE_FILTER_IGNORE
	host.add_child(page)
	page.build()
	board.visible = page.board_rect.has_area()
	board.set_anchors_preset(PRESET_TOP_LEFT)
	board.position = page.board_rect.position + _shift()
	board.size = page.board_rect.size
	host.position = _shift()
	footer.position = _shift()
	footer.queue_redraw()
	var want: Control = null
	if top.has("focus"):
		want = page.get_node_or_null(top.focus) as Control
	if want == null or want.focus_mode == FOCUS_NONE:
		want = page.first_focus()
	if want:
		want.grab_focus(device == "vr")
	touch()


## Pages are laid out on 1600 x 900; a wider or higher window centres them.
func _shift() -> Vector2:
	return ((size - Vector2(1600, 900)) * 0.5).floor()


func refit() -> void:
	if page:
		board.position = page.board_rect.position + _shift()
		host.position = _shift()
		footer.position = _shift()
	touch()


## Opens a page over the present one and remembers where the focus was.
func go(p: String, args := {}) -> void:
	var f := get_viewport().gui_get_focus_owner()
	if stack.size() and page and f and page.is_ancestor_of(f):
		stack[-1].focus = page.get_path_to(f)
	Look.sound(&"page")
	open(p, args)


func back() -> void:
	if _overlay_stack.size():
		_pop(true)
		return
	if page and page.on_back():
		touch()
		return
	if stack.size() > 1:
		stack.pop_back()
		Look.sound(&"back")
		_show()
	elif page and page.page_name in ["pause", "notebook"]:
		Look.sound(&"back")
		closed.emit()


func current() -> String:
	return stack[-1].name if stack.size() else ""


func _process(delta: float) -> void:
	_tick += delta
	if _tick > 0.5:
		_tick = 0.0
		if page: page.tick()
	_navigate(delta)


func _draw_footer() -> void:
	if page == null:
		return
	var f := Look.font("text")
	var fs_ := Look.fs(17)
	var on_board := page.board_rect.has_area()
	var y := (page.board_rect.end.y - 21.0) if on_board else 868.0
	var x := page.board_rect.position.x + 26.0 if on_board else 104.0
	for h: Array in page.hints():
		var k: String = HINTS.get(h[0], {}).get(device, "")
		if k == "":
			continue
		var kw := f.get_string_size(k, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x
		footer.draw_string(f, Vector2(x, y), k, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK)
		footer.draw_string(f, Vector2(x + kw + 9, y), h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK_DIM)
		x += kw + f.get_string_size(h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x + 42


# ---------------------------------------------------------------- input, in design units

func set_device(d: String) -> void:
	if d != device:
		device = d
		footer.queue_redraw()
		if page and page.has_method("device_changed"):
			page.device_changed()
		touch()


## True when the event was used here instead of going to the controls.
func intercept(e: InputEvent) -> bool:
	if e is InputEventKey or (e is InputEventMouseButton and not vr):
		set_device("keys")
	elif e is InputEventJoypadButton or (e is InputEventJoypadMotion and absf(e.axis_value) > 0.5):
		set_device("pad")
	if capture.is_valid():
		capture.call(e)
		return true
	if e is InputEventJoypadMotion:
		_axis[e.axis] = e.axis_value
		return true
	if e is InputEventJoypadButton and e.button_index >= JOY_BUTTON_DPAD_UP and e.button_index <= JOY_BUTTON_DPAD_RIGHT:
		_axis["d%d" % (e.button_index - JOY_BUTTON_DPAD_UP)] = 1.0 if e.pressed else 0.0
		return true
	if e.is_action_pressed("ui_cancel"):
		back()
		return true
	if e is InputEventJoypadButton and e.button_index == JOY_BUTTON_START:
		if e.pressed and current() == "pause" and _overlay_stack.is_empty():
			closed.emit()
		return true
	return _overlay_stack.is_empty() and page != null and page.handle(e)


## Stick and d-pad become repeating steps of the focus; the right stick scrolls.
func _navigate(delta: float) -> void:
	if _axis.is_empty():
		return
	var x: float = _axis.get(JOY_AXIS_LEFT_X, 0.0) + _axis.get("d3", 0.0) - _axis.get("d2", 0.0)
	var y: float = _axis.get(JOY_AXIS_LEFT_Y, 0.0) + _axis.get("d1", 0.0) - _axis.get("d0", 0.0)
	var dir := ""
	if maxf(absf(x), absf(y)) > 0.55:
		dir = ("ui_right" if x > 0 else "ui_left") if absf(x) > absf(y) else ("ui_down" if y > 0 else "ui_up")
	if dir != _nav:
		_nav = dir
		_nav_t = 0.38
		if dir != "": send_action(dir)
	elif dir != "":
		_nav_t -= delta
		if _nav_t <= 0.0:
			_nav_t = 0.085
			send_action(dir)
	var ry: float = _axis.get(JOY_AXIS_RIGHT_Y, 0.0)
	if absf(ry) > 0.2:
		scroll_by(ry * absf(ry) * 1500.0 * delta)


func send_action(a: String) -> void:
	for p in [true, false]:
		var e := InputEventAction.new()
		e.action = a
		e.pressed = p
		get_viewport().push_input(e, true)
	touch()


func scroll_by(px: float, hovered := false) -> void:
	var c: Node = get_viewport().gui_get_hovered_control() if hovered else get_viewport().gui_get_focus_owner()
	while c and not c is ScrollContainer:
		c = c.get_parent()
	if c == null and page:           # nothing under the pointer scrolls: take the first text that does
		for r: Node in page.find_children("*", "ScrollContainer", true, false):
			if r.has_method("overflowing") and r.overflowing():
				c = r
				break
	if c:
		(c as ScrollContainer).scroll_vertical += roundi(px)
		touch()


# ---------------------------------------------------------------- questions

func has_overlay() -> bool:
	return _overlay_stack.size() > 0


func _push(node: Control, on_cancel := Callable()) -> void:
	page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var root := Control.new()
	root.set_anchors_preset(PRESET_FULL_RECT)
	root.mouse_filter = MOUSE_FILTER_STOP
	var veil := ColorRect.new()
	veil.color = Color(0.04, 0.04, 0.04, 0.6)
	veil.set_anchors_preset(PRESET_FULL_RECT)
	veil.mouse_filter = MOUSE_FILTER_IGNORE
	if not page.board_rect.has_area():
		veil.color.a = 0.0
	root.add_child(veil)
	root.add_child(node)
	var f := get_viewport().gui_get_focus_owner()
	overlays.add_child(root)
	_overlay_stack.append({root = root, focus = f, cancel = on_cancel})
	touch()


func _pop(cancelled := false) -> void:
	if _overlay_stack.is_empty():
		return
	var o: Dictionary = _overlay_stack.pop_back()
	capture = Callable()
	_capture_done = Callable()
	overlays.remove_child(o.root)
	o.root.queue_free()
	if _overlay_stack.is_empty() and page:
		page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(o.focus) and o.focus.is_inside_tree():
		o.focus.grab_focus(device == "vr")
	if cancelled:
		Look.sound(&"back")
		if o.cancel.is_valid(): o.cancel.call()
	touch()


func close_overlays() -> void:
	while _overlay_stack.size():
		_pop()


## A slip of paper with a question. answers: [[text, Callable or Callable()], …]; the last one has the focus.
func ask(title: String, text: String, answers: Array, extra: Control = null) -> void:
	var slip := Look.sheet()
	var v := Look.vbox(18)
	v.add_child(Look.label(title, "Head", true))
	v.add_child(Look.label(text, "", true))
	if extra:
		v.add_child(extra)
	var row := Look.hbox(20)
	row.alignment = BoxContainer.ALIGNMENT_END
	var last: Control
	for a: Array in answers:
		var cb: Callable = a[1]
		last = Item.make(a[0], func() -> void:
			_pop()
			if cb.is_valid(): cb.call(), {framed = true, min_w = 150.0, danger = a.size() > 2 and a[2]})
		row.add_child(last)
	if answers.size():
		v.add_child(Look.gap(6))
		v.add_child(row)
	var m := Look.pad(v, 40, 34, 40, 34)
	var w := minf(700.0 * lerpf(1.0, Look.text_scale, 0.6), 1100.0)
	m.custom_minimum_size.x = w
	m.size.x = w
	slip.add_child(m)
	_push(slip)
	var place := func() -> void:
		slip.size = Vector2(w, m.get_combined_minimum_size().y)
		slip.position = ((size - slip.size) * 0.5).floor()
		touch()
	m.minimum_size_changed.connect(place)
	place.call()
	place.call_deferred()
	if last:
		last.grab_focus(device == "vr")


## Waits for one press: keyboard, mouse and pad for ctl/key_*, controller buttons for ctl/vr_*.
func capture_binding(title: String, old: String, cb: Callable) -> void:
	var for_vr := not old.get_slice(":", 0) in ["key", "mouse", "pad"]
	var finish := func(b: String) -> void:
		_pop()
		Look.sound(&"write")
		cb.call(b)
	if for_vr and not vr:            # no controller at hand: choose from a list
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 8)
		for b in ["ax_button", "by_button", "menu_button", "primary_click", "grip_click"]:
			for role in ["left", "right"]:
				grid.add_child(Look.fill(Item.make(Bindings.name_of(b + ":" + role), finish.bind(b + ":" + role), {framed = true, px = 20.0})))
		ask(title, "Now: %s. Choose a button of the VR controllers." % Bindings.name_of(old), [["Keep", Callable()]], grid)
		return
	ask(title, ("Press a button on either controller. The old one stays if nothing is pressed for five seconds." if for_vr
			else "Press a key, a mouse button or a gamepad button. Escape keeps the old one.") + "\nNow: " + Bindings.name_of(old), [])
	_capture_done = finish if for_vr else Callable()
	var id: int = _overlay_stack[-1].root.get_instance_id()
	capture = func(e: InputEvent) -> void:
		if e is InputEventKey and e.pressed and not e.echo:
			if e.keycode == KEY_ESCAPE: _pop(true)
			elif not for_vr: finish.call("key:" + OS.get_keycode_string(e.physical_keycode if e.physical_keycode else e.keycode))
		elif for_vr: pass
		elif e is InputEventMouseButton and e.pressed: finish.call("mouse:%d" % e.button_index)
		elif e is InputEventJoypadButton and e.pressed: finish.call("pad:%d" % e.button_index)
	if for_vr:
		await get_tree().create_timer(5.0, true, false, true).timeout
		if _overlay_stack.size() and _overlay_stack[-1].root.get_instance_id() == id:
			_pop(true)


## The VR host reports button presses while one is being chosen.
func vr_captured(hand: int, button: String) -> void:
	if _capture_done.is_valid():
		_capture_done.call(button + ":" + ("move" if hand == int(Settings.value("ctl/move_hand")) else "turn"))
