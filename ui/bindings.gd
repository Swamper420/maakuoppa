extends RefCounted
## Controller button names follow the selected movement hand.
const VR_BUTTONS := {"ax_button": "A / X", "by_button": "B / Y", "menu_button": "Menu", "select_button": "Select", "primary_click": "Stick press",
	"trigger_click": "Trigger", "grip_click": "Grip", "secondary_click": "Trackpad press"}
const VR_CAPTURE: Array[String] = ["by_button", "menu_button", "select_button", "primary_click"]


## 0 left, 1 right, -1 any
static func hand_of(role: String) -> int:
	var move := int(Settings.value("ctl/move_hand"))
	match role:
		"left": return 0
		"right": return 1
		"move": return move
		"turn": return 1 - move
	return -1


static func name_of(b: String) -> String:
	var kind := b.get_slice(":", 0)
	var v := b.get_slice(":", 1) if b.contains(":") else ""
	var h := hand_of(v)
	var n: String = VR_BUTTONS.get(kind, kind)
	if kind == "ax_button" and h >= 0: n = "X" if h == 0 else "A"
	if kind == "by_button" and h >= 0: n = "Y" if h == 0 else "B"
	return n + (", left" if h == 0 else ", right" if h == 1 else "")


static func setting(key: String) -> String:
	return name_of(str(Settings.value(key)))


## Other binding settings of the same device that share the button.
static func conflicts(key: String, candidate := "") -> bool:
	var mine := candidate if candidate != "" else str(Settings.value(key))
	for e in Settings.schema:
		if e.type != "binding" or e.key == key:
			continue
		var o := str(Settings.value(e.key))
		if o == mine:
			return true
		if o.get_slice(":", 0) == mine.get_slice(":", 0):
			var a := hand_of(o.get_slice(":", 1))
			var b := hand_of(mine.get_slice(":", 1))
			if a == b or a < 0 or b < 0:
				return true
	return false
