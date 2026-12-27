extends ScrollContainer
## Scrolls with the wheel, the VR stick, and, when it has the focus, with up and down.

const STEP := 60
var can_focus := true


func _init() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	follow_focus = true
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL


func _ready() -> void:
	get_v_scroll_bar().changed.connect(_update_focus)
	get_v_scroll_bar().focus_mode = FOCUS_NONE
	focus_entered.connect(queue_redraw)
	focus_exited.connect(queue_redraw)
	_update_focus()


func overflowing() -> bool:
	var b := get_v_scroll_bar()
	return b.max_value > b.page + 1.0


func _update_focus() -> void:
	focus_mode = FOCUS_ALL if can_focus and overflowing() else FOCUS_NONE


func nudge(px: float) -> void:
	scroll_vertical += roundi(px)


func _gui_input(e: InputEvent) -> void:
	if not has_focus():
		return
	var b := get_v_scroll_bar()
	if e.is_action_pressed("ui_down", true) and scroll_vertical < b.max_value - b.page - 1:
		nudge(STEP); accept_event()
	elif e.is_action_pressed("ui_up", true) and scroll_vertical > 0:
		nudge(-STEP); accept_event()


func _draw() -> void:
	if has_focus():
		draw_rect(Rect2(0, 0, 5, size.y), Color("8c281f"))
