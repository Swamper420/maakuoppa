extends RefCounted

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
