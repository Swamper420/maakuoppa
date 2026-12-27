extends Control
## The panel hosts a 1600 × 900 canvas, its page stack and confirmation slips.

const Look := preload("res://ui/look.gd")
const Page := preload("res://ui/page.gd")
const Item := preload("res://ui/widgets/item.gd")
const Bindings := preload("res://ui/bindings.gd")
const PAGES := {
	"bench": "res://ui/pages/bench.gd",
	"main": "res://ui/pages/title.gd", "pause": "res://ui/pages/pause.gd", "settings": "res://ui/pages/settings.gd", "manual": "res://ui/pages/manual.gd",
	"credits": "res://ui/pages/credits.gd", "report": "res://ui/pages/report.gd", "notebook": "res://ui/pages/notebook.gd", "loading": "res://ui/pages/loading.gd",
}
const HINTS := {choose = "Point", accept = "Trigger", back = "B / Y", step = "Trigger", scroll = "Stick"}

signal closed
signal dirtied

var board: ColorRect
var host: Control
var footer: Control
var overlays: Control
var stack: Array = []            # [{name, args}]
var page: Page
var capture: Callable            # next VR button press
var _overlay_stack: Array = []   # [{node, focus, cancel}]
var _tick := 0.0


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
			if again: again.grab_focus(true)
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
		want.grab_focus(true)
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
	elif page and page.page_name in ["pause", "notebook", "bench"]:
		Look.sound(&"back")
		closed.emit()


func current() -> String:
	return stack[-1].name if stack.size() else ""


func _process(delta: float) -> void:
	_tick += delta
	if _tick > 0.5:
		_tick = 0.0
		if page: page.tick()


func _draw_footer() -> void:
	if page == null:
		return
	var hints := page.hints()
	if hints.is_empty():
		return
	var f := Look.font("text")
	var fs_ := Look.fs(20)
	var on_board := page.board_rect.has_area()
	var y := (page.board_rect.end.y - 21.0) if on_board else 868.0
	var parts := []
	var total := 0.0
	for h: Array in hints:
		var k: String = HINTS.get(h[0], "")
		if k == "":
			continue
		var kw := f.get_string_size(k, HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x
		var tw := f.get_string_size(h[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_).x
		parts.append([k, h[1], kw, tw])
		total += kw + 9.0 + tw + 42.0
	if parts.is_empty():
		return
	total -= 42.0
	var x := page.board_rect.position.x + 26.0 if on_board else (1600.0 - total) * 0.5
	if not on_board:
		footer.draw_rect(Rect2(x - 22.0, y - f.get_ascent(fs_) - 8.0, total + 44.0, f.get_height(fs_) + 14.0), Color(Look.BOARD, 0.82))
	for p: Array in parts:
		footer.draw_string(f, Vector2(x, y), p[0], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK)
		footer.draw_string(f, Vector2(x + p[2] + 9.0, y), p[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs_, Look.CHALK_DIM)
		x += p[2] + p[3] + 42.0


# ---------------------------------------------------------------- input, in design units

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
	overlays.remove_child(o.root)
	o.root.queue_free()
	if _overlay_stack.is_empty() and page:
		page.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(o.focus) and o.focus.is_inside_tree():
		o.focus.grab_focus(true)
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
		last.grab_focus(true)


## Keep the existing binding if no button is pressed within five seconds.
func capture_binding(title: String, old: String, cb: Callable) -> void:
	ask(title, "Click a stick, or press B, Y or Menu on either controller. Wait five seconds to keep %s." % Bindings.name_of(old), [])
	var id: int = _overlay_stack[-1].root.get_instance_id()
	capture = func(b: String) -> void:
		_pop()
		Look.sound(&"write")
		cb.call(b)
	await get_tree().create_timer(5.0, true, false, true).timeout
	if _overlay_stack.size() and _overlay_stack[-1].root.get_instance_id() == id:
		_pop(true)


## The VR host reports button presses while one is being chosen.
func vr_captured(hand: int, button: String) -> void:
	if capture.is_valid():
		capture.call(button + ":" + ("move" if hand == int(Settings.value("ctl/move_hand")) else "turn"))
