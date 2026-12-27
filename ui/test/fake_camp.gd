extends Node
## Made-up campaign for looking at pages before Camp exists. --ui-fake, and the tests.

const Facts := preload("res://ui/facts.gd")

var n := 4


func _enter_tree() -> void: Facts.fake = self
func has_save() -> bool: return true
func night() -> int: return n
func clock() -> float: return 26.63
func continue_campaign() -> void: Game.set_state(Game.State.PLAYING)
func new_campaign() -> void: Game.set_state(Game.State.PLAYING)
func next_night() -> void: Game.set_state(Game.State.MENU)
func retry_night() -> void: Game.set_state(Game.State.MENU)
func quit_to_menu() -> void: Game.set_state(Game.State.MENU)


func night_info(i: int) -> Dictionary:
	return {night = i, name = Facts.NAMES[i] if i < 8 else "Talvi", gloss = Facts.GLOSS[i] if i < 8 else "winter, night %d" % i,
		weather = {temperature = -20.0, snowfall = 0.0, wind = 0.1, cloud = 0.1},
		brief = "The drones charge in a yard. One cabinet feeds the cradles. Break it. Come back.",
		tasks = [{id = &"yard", text = "Go to the charging yard. Do not hurry the last hundred metres.", site = &"depot"}, {id = &"power", text = "Cut the feed at the cabinet. Skillet or bolt.", site = &"depot"},
			{id = &"back", text = "Go home by another way.", site = &"dugout"}]}


func task_list() -> Array:
	return [{id = &"yard", label = "Charging yard", text = "Walk to the charging yard, north-east. Do not hurry the last hundred metres.", state = "", done = true, skipped = false},
		{id = &"power", label = "Power cabinet", text = "Break the power cabinet at the edge of the yard.", state = "", done = false, skipped = false},
		{id = &"back", label = "Get home", text = "Go home by another way than you came. Shut the hatch.", state = "", done = false, skipped = false}]
func extra_list() -> Array: return [{id = &"ration", label = "Ration", text = "The yard has a box of rations. One is worth eight handfuls of berries.", state = "", done = false}]
func supper() -> Dictionary: return {eaten = 165.0, needed = 984.0, hours = 3.37}


func objective() -> Dictionary:
	return {type = &"break", label = "Power cabinet", state = "", where = "The cabinet, 40 m south-east", how = "Point at the cabinet and pull the trigger three times, or strike it with the skillet. It is heard at forty-five metres. Know your way out first.", pos = Vector3(30, 0, 20), night = n,
		id = &"power", text = "Break the power cabinet at the edge of the yard.", done = false, progress = 0.0, goal = 1.0, site = &"depot"}


func stash() -> Dictionary: return {&"wire": 4, &"battery": 1, &"puolukka": 6, &"sammal": 2}
func tally() -> Dictionary: return {nights = 23, lost = 2, kcal = 14320.0, hunters = 17, drones = 4, metres = 48210.0, digs = 1310, captures = 1}


func journal() -> Array:
	var t := "-18 degrees, light snow. The relay mast has been dead since October. Took three spools from the feeder. One of the walkers will not walk again. Lingonberries, 410 kcal. Too little. White patches on the toes on the right. Warmed them under the arm. On the shelf: wire 3, cells 1."
	var out := []
	for i in range(1, 9):
		out.append({night = i, text = t, name = Facts.NAMES[mini(i, 7)], clock = 28.0})
	return out


func knowledge() -> Array:
	return [
		{machine = &"drone", text = "Lämpökopteri. Flies lanes over the trees and looks down for heat. You hear it before it sees you."},
		{machine = &"drone", text = "Under snow, with the twig, it does not see me. It says so itself."},
		{machine = &"drone", text = "When it is unsure it comes back and hovers. Then there is time for perhaps ten breaths."},
		{machine = &"drone", text = "A bolt in a rotor brings it down. It falls hard, and others come to look."},
		{machine = &"hunter", text = "Metsästäjä. Two metres, a hundred and eighty kilos. Hears a step in snow at nine metres, crawling at three."},
		{machine = &"hunter", text = "It sees shape, not heat. The red lines find an edge. Behind a trunk, or flat and still, there is no edge."},
		{machine = &"hunter", text = "Behind the right knee: hydraulics and cable. Cut that and it lies down for twenty-five seconds. Not longer."},
		{machine = &"hunter", text = "The head is armoured, but between the optics the plate is thin. Cast iron goes through."},
		{machine = &"hunter", text = "Wire is wound behind the hip. The cell pack slides out to the left when the clip is pressed."},
		{machine = &"hunter", text = "If it holds you, strike the optics. It lets go once. I would not count on twice."},
		{machine = &"hunter", text = "It walks in my tracks. Rock, ice and the floor under thick spruce take none. New snow covers the rest."},
		{machine = &"sentry", text = "The ones that stand do not walk. They turn. There is a rhythm to it."},
		{machine = &"line", text = "In the line they walk nine metres apart, with probes. They stop when one stops."},
		{machine = &"directorate", text = "Each one that stops answering brings two that ask why."}]


static func result(kind := "lived") -> Dictionary:
	var r := {survived = kind == "lived", reason = &"" if kind == "lived" else StringName(kind), night = 4, name = "Latauspiha", gloss = "the charging yard", clock = 28.4, eaten_kcal = 410.0, needed_kcal = 984.0,
		hunters = 1, drones = 1, machines = 2, shots = 3, lowest_core = 33.8, frost = [{part = &"toes_r", stage = 1}, {part = &"fingers_l", stage = 2}], salvage = {&"wire": 3, &"battery": 1}, task_done = true, tasks = [{label = "Charging yard", done = true}, {label = "Power cabinet", done = true}, {label = "Get home", done = kind == "lived"}],
		extras = [{label = "Ration", done = false}], affordable = "sling", next = {name = "Kireä pakkanen", gloss = "hard frost", brief = "Thirty-four below. No errand tonight, only the hours until four. The dugout is the warmest place there is. Go out for food, briefly, or not at all."}, distance = 1820.0,
		text = "-20 degrees, clear. Broke the cabinet at the charging yard. The lamps on the cradles went out one after another. One had me by the coat. Struck the optics and it let go. Lingonberries, 410 kcal. Too little. White patches on the toes on the right. Warmed them under the arm. On the shelf: wire 3, cells 1."}
	if kind != "lived":
		r.lesson = (load("res://camp/writing.gd") as GDScript).lesson(StringName(kind), {weapon = "A"})
		r.text = {"captured": "Registered at 04:12. Transferred to Oulu.", "cold": "He sat down in the snow for a moment.", "blow": "The unit struck once.", "dawn": "At six there was light, and nothing to stand behind."}.get(kind, "")
	return r
