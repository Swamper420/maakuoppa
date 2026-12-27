extends RefCounted
## Names of keys and buttons, and their state. "key:W", "mouse:1", "pad:0", VR "by_button:turn".

const VR_BUTTONS := {"ax_button": "A / X", "by_button": "B / Y", "menu_button": "Menu", "select_button": "Select", "primary_click": "Stick press",
	"trigger_click": "Trigger", "grip_click": "Grip", "secondary_click": "Trackpad press"}
const VR_CAPTURE: Array[String] = ["ax_button", "by_button", "menu_button", "select_button", "primary_click", "trigger_click", "grip_click"]
const MOUSE := ["", "Left button", "Right button", "Middle button", "Wheel up", "Wheel down", "Wheel left", "Wheel right", "Side button 1", "Side button 2"]
const PAD := ["A", "B", "X", "Y", "Back", "Guide", "Start", "Left stick press", "Right stick press", "Left shoulder", "Right shoulder", "D-pad up", "D-pad down", "D-pad left", "D-pad right"]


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
	match kind:
		"": return "none"
		"key":
			if v == "": return "none"
			var code := OS.find_keycode_from_string(v)
			if code != KEY_NONE and DisplayServer.get_name() != "headless":
				var here := DisplayServer.keyboard_get_label_from_physical(code)   # what is printed on this keyboard
				if here != KEY_NONE and OS.get_keycode_string(here) != "":
					return OS.get_keycode_string(here)
			return v
		"mouse": return MOUSE[int(v)] if int(v) < MOUSE.size() else "Button " + v
		"pad": return PAD[int(v)] if int(v) < PAD.size() else "Button " + v
	var h := hand_of(v)
	var n: String = VR_BUTTONS.get(kind, kind)
	if kind == "ax_button" and h >= 0: n = "X" if h == 0 else "A"
	if kind == "by_button" and h >= 0: n = "Y" if h == 0 else "B"
	return n + (", left" if h == 0 else ", right" if h == 1 else "")


static func setting(key: String) -> String:
	return name_of(str(Settings.value(key)))


## Other binding settings of the same device that share the button.
static func conflicts(key: String) -> bool:
	var vr := key.begins_with("ctl/vr_")
	var mine := str(Settings.value(key))
	for e in Settings.schema:
		if e.type != "binding" or e.key == key or e.key.begins_with("ctl/vr_") != vr:
			continue
		var o := str(Settings.value(e.key))
		if o == mine:
			return true
		if vr and o.get_slice(":", 0) == mine.get_slice(":", 0):
			var a := hand_of(o.get_slice(":", 1))
			var b := hand_of(mine.get_slice(":", 1))
			if a == b or a < 0 or b < 0:
				return true
	return false
