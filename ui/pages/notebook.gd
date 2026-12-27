extends "res://ui/page.gd"
## The notebook held up to the eye: two pages side by side, the index on the board beside it.

const Notebook := preload("res://ui/notebook/notebook_page.gd")
const TITLES := {"task": "Task", "map": "Map", "machines": "Machines", "tally": "Tally", "journal": "Journal"}
const SPREAD := {"task": ["task", "map"], "map": ["task", "map"], "machines": ["machines", "machines"], "tally": ["tally", "journal"], "journal": ["journal", "journal"]}
const PAGE_SIZE := Vector2(608, 760)

var _index := {}
var _shown: Array[Control] = []
var _earlier: Control
var _later: Control
var _turn := 0


func _init() -> void:
	board_rect = Rect2(50, 26, 1500, 848)


func hints() -> Array:
	return [["choose", "Choose"], ["turn", "Turn the page"], ["back", "Close"]]


func build() -> void:
	var list := Look.vbox(2)
	list.position = Vector2(74, 60)
	list.custom_minimum_size.x = 190
	for k: String in TITLES:
		var i := item(TITLES[k], show_page.bind(k), {on_board = true})
		i.name = "Index_" + k
		list.add_child(i)
		_index[k] = i
	list.add_child(Look.gap(24))
	_earlier = item("Earlier", func() -> void: _leaf(1), {on_board = true, px = 20.0})
	_later = item("Later", func() -> void: _leaf(-1), {on_board = true, px = 20.0})
	list.add_child(_earlier)
	list.add_child(_later)
	list.add_child(Look.gap(24))
	list.add_child(item("Close", func() -> void: menu.back(), {on_board = true}))
	add_child(list)
	show_page(args.get("page", "task") if args.get("page", "task") in TITLES else "task")


func show_page(p: String) -> void:
	args.page = p
	for k in _index:
		_index[k].current = k == p
	for c in _shown:
		remove_child(c)
		c.queue_free()
	_shown.clear()
	for s in 2:
		var n: Control = Notebook.make(SPREAD[p][s], Vector2i(PAGE_SIZE))
		n.position = Vector2(290 + s * (PAGE_SIZE.x + 2), 46)
		if p == "machines":
			n.part = s
		elif p == "journal":
			n.turn = _turn * 2 + (1 - s)
		add_child(n)
		_shown.append(n)
	_earlier.visible = p == "journal"
	_later.visible = p == "journal"
	menu.touch()
	if p == "journal":
		_ends.call_deferred()


func _ends() -> void:
	await RenderingServer.frame_post_draw if DisplayServer.get_name() != "headless" else get_tree().process_frame
	if not is_inside_tree() or args.page != "journal":
		return
	_earlier.disabled = not _shown[0].more_back
	_later.disabled = _turn == 0
	menu.touch()


func _leaf(d: int) -> void:
	_turn = maxi(0, _turn + d)
	Look.sound(&"page")
	show_page("journal")


func first_focus() -> Control:
	return _index[args.page]


func handle(e: InputEvent) -> bool:
	var d := 0
	if e is InputEventKey and e.pressed:
		d = 1 if e.keycode == KEY_PAGEDOWN else -1 if e.keycode == KEY_PAGEUP else 0
	elif e is InputEventJoypadButton and e.pressed:
		d = 1 if e.button_index == JOY_BUTTON_RIGHT_SHOULDER else -1 if e.button_index == JOY_BUTTON_LEFT_SHOULDER else 0
	if d == 0:
		return false
	var at := {"task": 0, "map": 0, "machines": 1, "tally": 2, "journal": 3}
	show_page(["task", "machines", "tally", "journal"][wrapi(at[args.page] + d, 0, 4)])
	_index[args.page].grab_focus()
	Look.sound(&"page")
	return true
