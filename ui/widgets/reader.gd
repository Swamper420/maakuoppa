extends ScrollContainer
## Scrollable text area driven by the VR stick.


func _init() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	focus_mode = FOCUS_NONE
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL


func _ready() -> void:
	get_v_scroll_bar().focus_mode = FOCUS_NONE


func overflowing() -> bool:
	var b := get_v_scroll_bar()
	return b.max_value > b.page + 1.0


func nudge(px: float) -> void:
	scroll_vertical += roundi(px)
