extends RefCounted
## ctl/* binding strings into state: "key:W", "mouse:1", "pad:0", and for VR "by_button:turn".
## Physical key positions, so WASD works on AZERTY keyboards too.

static var _cache := {}


static func pressed(bind: String) -> bool:
	var c: Array = _parse(bind)
	match c[0]:
		0: return Input.is_physical_key_pressed(c[1])
		1: return Input.is_mouse_button_pressed(c[1])
		2: return Input.is_joy_button_pressed(0, c[1])
	return false


static func _parse(b: String) -> Array:
	if not _cache.has(b):
		var v := b.get_slice(":", 1); var r := [-1, 0]
		match b.get_slice(":", 0):
			"key": r = [0, OS.find_keycode_from_string(v)]
			"mouse": r = [1, int(v)]
			"pad": r = [2, int(v)]
		_cache[b] = r
	return _cache[b]


## [action, hand role]; role is "move", "turn", "left", "right" or "any".
static func vr(bind: String) -> PackedStringArray:
	return PackedStringArray([bind.get_slice(":", 0), bind.get_slice(":", 1) if bind.contains(":") else "any"])


static func hands(role: String) -> Array:
	var mv := int(Settings.value("ctl/move_hand"))
	match role:
		"move": return [mv]
		"turn": return [1 - mv]
		"left": return [0]
		"right": return [1]
	return [0, 1]
