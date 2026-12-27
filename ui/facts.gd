extends RefCounted
## Everything the pages ask of the campaign, with fallbacks, so that no page cares whether Camp is there.

const Look := preload("res://ui/look.gd")
const NAMES := ["", "Puolukka", "Kupari", "Mökki", "Latauspiha", "Kireä pakkanen", "Ketju", "Masto"]
const GLOSS := ["", "lingonberries", "copper", "the cabin", "the charging yard", "hard frost", "the line", "the uplink"]
const PARTS := {&"toes_l": "left toes", &"toes_r": "right toes", &"fingers_l": "left fingers", &"fingers_r": "right fingers", &"nose": "nose"}
const STAGES := ["", "white", "blistered", "lost"]

static var fake: Node            # ui/test/fake_camp.gd while developing


static func camp() -> Node:
	return fake if is_instance_valid(fake) else Game.camp


static func has_save() -> bool: return Game.ask(camp(), &"has_save", [], false)
static func night() -> int: return int(Game.ask(camp(), &"night", [], 1))
static func clock() -> float: return float(Game.ask(camp(), &"clock", [], 20.0))
static func objective() -> Dictionary: return _dict(Game.ask(camp(), &"objective", [], {}))
static func stash() -> Dictionary: return _dict(Game.ask(camp(), &"stash", [], {}))
static func tally() -> Dictionary: return _dict(Game.ask(camp(), &"tally", [], {}))
static func tasks() -> Array: return _list(Game.ask(camp(), &"task_list", [], []))
static func extras() -> Array: return _list(Game.ask(camp(), &"extra_list", [], []))
static func supper() -> Dictionary: return _dict(Game.ask(camp(), &"supper", [], {}))
static func journal() -> Array: return _list(Game.ask(camp(), &"journal", [], []))
static func knowledge() -> Array: return _list(Game.ask(camp(), &"knowledge", [], []))


static func _dict(v: Variant) -> Dictionary: return v if v is Dictionary else {}
static func _list(v: Variant) -> Array: return v if v is Array else []


static func info(n: int) -> Dictionary:
	var d := _dict(Game.ask(camp(), &"night_info", [n], {}))
	if not d.has("name"):
		d = d.duplicate()
		d.name = NAMES[n] if n < NAMES.size() else "Talvi"
		d.gloss = GLOSS[n] if n < GLOSS.size() else "winter"
	return d


static func temperature(n: int) -> float:
	var w: Variant = info(n).get("weather", {})
	return float(w.get("temperature", -14.0)) if w is Dictionary else -14.0


static func sky(n: int) -> String:
	var w: Variant = info(n).get("weather", {})
	if not w is Dictionary or w.is_empty():
		return "still"
	if w.get("snowfall", 0.0) > 0.6: return "heavy snow"
	if w.get("wind", 0.0) > 0.55: return "wind"
	if w.get("snowfall", 0.0) > 0.1: return "light snow"
	return "clear, still" if w.get("cloud", 1.0) < 0.3 else "overcast, still"


## "Night 3   Mökki"
static func night_line(n: int) -> String:
	return "Night %d   %s" % [n, info(n).name]


## Night 1 is the seventh of November.
static func date(n: int) -> String:
	var t := Time.get_datetime_dict_from_unix_time(int(Time.get_unix_time_from_datetime_string("2031-11-06")) + n * 86400)
	return "%d %s" % [t.day, ["", "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"][t.month]]
