extends RefCounted
## Every word Camp writes. Pekka is a moose hunter who keeps a notebook because the days would otherwise run together.
## Short, exact, dry. He reports. He does not joke, complain or explain. Finnish words are his own and glossed once.

const KEY_NAMES := {"mouse:1": "Left mouse", "mouse:2": "Right mouse", "mouse:3": "Middle mouse"}

## First instructions in the field: [VR, desktop]. {key} is replaced by the binding of ctl/key_<key>.
const PROMPTS := {
	&"still": ["Lie still. Keep the twig in your mouth. It looks for heat.", "Lie still. Keep the twig in your mouth. It looks for heat."],
	&"glow": ["You are warm and it can see that. Down. Pull the snow over you.", "You are warm and it can see that. Down with [{prone}]. Cover yourself: hold [{bury}]."],
	&"dig": ["There are berries under the snow here. Claw it away with your hands, down to the ground.", "There are berries under the snow here. Look down and hold [{dig}] to dig."],
	&"eat": ["Pick them up. Bring them to your mouth.", "Take them with [{use}]. Eat with [{eat}]."],
	&"up": ["Get up when you are ready. Every step warms you and leaves a track.", "Crouch [{crouch}], lie down [{prone}]. Every step warms you and leaves a track."],
	&"ridge": ["Something heavy is walking on the ridge. Home is a low mound {metres} m to the {way}. Go low, from trunk to trunk.", "Something heavy is walking on the ridge. Home is a low mound {metres} m to the {way}. Go low, from trunk to trunk."],
	&"hatch": ["The hatch is under the spruce boughs. Take the rope and lift.", "The hatch is under the spruce boughs. Lift it: [{use}]."],
	&"shut": ["Pull the hatch down over you. Slowly.", "Shut the hatch behind you: [{use}]."],
	&"roof": ["Do not move.", "Do not move."],
	&"slit": ["Slide the shutter aside. Slowly is silent. Then span the bow: hold the stock, draw the string back until it latches.", "Slide the shutter aside: [{use}]. Take the bow [{bow}]. Hold [{work}] to span and load."],
	&"shot": ["Behind its right knee there is a bundle of cable. That is the only soft thing on it.", "Behind its right knee there is a bundle of cable. Aim [{aim}], shoot [{fire}]."],
	&"wreck": ["It will get up again in half a minute. The skillet, between the optics.", "It will get up again in half a minute. Skillet [{skillet}], between the optics [{fire}]."],
	&"harvest": ["Copper wire, and a cell pack that is still warm. Take them with your hands and carry them in.", "Copper wire, and a cell pack that is still warm. Take them [{use}] and carry them in."],
	&"bunk": ["Hatch shut. Then the bunk: draw the blanket over you.", "Hatch shut. Then the bunk: [{use}]."],
	&"bench": ["The papers on the wall are what the copper is for. Take one and press it to the bench.", "The papers on the wall are what the copper is for. Choose one: [{use}]."],
	&"shelf": ["Put what you carried on the shelf.", "Put what you carried on the shelf: [{use}]."],
}

## Thoughts and remarks, shown as captions.
const LINES := {
	&"wake": "The toe is the colour of a plum. That means it is still there.",
	&"drone_goes": "It goes to the lake. Count to twenty.",
	&"first_food": "Sour. Good.",
	&"not_shut": "Hatch first.",
	&"slit_open": "The slit is open.",
	&"not_now": "Not while it stands there.",
	&"undone": "There is still the work. Lie down again if you mean it.",
	&"early": "It is a long time until six. Lie down again if you mean it.",
	&"cannot_pay": "Not enough for that.",
	&"no_wood": "No wood for bolts.",
	&"installed": "It holds.",
	&"dawn": "It gets light at six. Be under the ground.",
	&"feeder": "Braided copper. Fifteen metres to a spool.",
	&"map": "The map. A file. A hand drill.",
	&"power": "The hum has stopped.",
	&"anchor": "One less.",
	&"uplink": "It is down.",
	&"sweep_near": "They are coming in a line. Listen for the gaps between them.",
	&"sweep_gone": "The line has gone past.",
	&"sweep_led": "They have turned after me. Good. Now lose them.",
	&"walker_gives_up": "It has gone. Forty minutes of standing.",
	&"stands_still": "It has not moved. The wood does not creak.",
}

## What Pekka knows about each machine. Learned when `after` has happened that often: [machine, after, count, text].
const KNOWLEDGE: Array[Array] = [
	[&"drone", &"seen_drone", 1, "Lämpökopteri. Flies lanes over the trees and looks down for heat. You hear it before it sees you."],
	[&"drone", &"scanned", 1, "Under snow, with the twig, it does not see me. It says so itself."],
	[&"drone", &"spotted_drone", 1, "When it is unsure it comes back and hovers. Then there is time for perhaps ten breaths."],
	[&"drone", &"dead_drone", 1, "A bolt in a rotor brings it down. It falls hard, and others come to look."],
	[&"hunter", &"seen_hunter", 1, "Metsästäjä. Two metres, a hundred and eighty kilos. Hears a step in snow at nine metres, crawling at three."],
	[&"hunter", &"spotted_hunter", 1, "It sees shape, not heat. The red lines find an edge. Behind a trunk, or flat and still, there is no edge."],
	[&"hunter", &"downed", 1, "Behind the right knee: hydraulics and cable. Cut that and it lies down for twenty-five seconds. Not longer."],
	[&"hunter", &"dead_hunter", 1, "The head is armoured, but between the optics the plate is thin. Cast iron goes through."],
	[&"hunter", &"dead_hunter", 3, "Wire is wound behind the hip. The cell pack slides out to the left when the clip is pressed."],
	[&"hunter", &"captured", 1, "If it holds you, strike the optics. It lets go once. I would not count on twice."],
	[&"hunter", &"tracked", 1, "It walks in my tracks. Rock, ice and the floor under thick spruce take none. New snow covers the rest."],
	[&"sentry", &"seen_sentry", 1, "The ones that stand do not walk. They turn. There is a rhythm to it."],
	[&"line", &"swept", 1, "In the line they walk nine metres apart, with probes. They stop when one stops."],
	[&"directorate", &"alert", 2, "Each one that stops answering brings two that ask why."],
]

const COUNT := ["none", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve"]
const NAMES := {&"toes_l": "the toes on the left", &"toes_r": "the toes on the right", &"fingers_l": "two fingers on the left hand", &"fingers_r": "two fingers on the right hand", &"nose": "the nose"}


static func key(name: String) -> String:
	var b := str(Settings.value("ctl/key_" + name))
	if KEY_NAMES.has(b):
		return KEY_NAMES[b]
	return b.get_slice(":", 1) if ":" in b else b


static func prompt(id: StringName, vars := {}) -> String:
	if not PROMPTS.has(id):
		return ""
	var t: String = PROMPTS[id][0 if Game.xr_active else 1]
	for k: String in vars:
		t = t.replace("{%s}" % k, str(vars[k]))
	var at := t.find("{")
	while at >= 0:
		var end := t.find("}", at)
		t = t.substr(0, at) + key(t.substr(at + 1, end - at - 1)) + t.substr(end + 1)
		at = t.find("{")
	return t


static func line(id: StringName) -> String:
	return LINES.get(id, "")


static func count(n: int) -> String:
	return COUNT[n] if n >= 0 and n < COUNT.size() else str(n)


static func compass(dir: Vector3) -> String:
	var a := wrapf(atan2(dir.x, -dir.z), 0.0, TAU)      # north is -Z, east is +X
	return ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"][int(round(a / (TAU / 8.0))) % 8]


static func hour_text(h: float) -> String:
	var m := int(roundf(fposmod(h, 24.0) * 60.0))
	return "%02d:%02d" % [(m / 60) % 24, m % 60]


static func knowledge(known: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for k in KNOWLEDGE:
		if int(known.get(k[1], 0)) >= int(k[2]):
			out.append({machine = k[0], text = k[3]})
	return out


## The entry written after a night. r is the result of the night, n the night's data.
static func entry(r: Dictionary, n: Dictionary) -> String:
	var s: PackedStringArray = []
	s.append("%d degrees%s." % [int(n.weather.temperature), _sky(n.weather)])
	s.append_array(_event(r, n))
	_machines(s, r)
	_food(s, r)
	_body(s, r)
	_home(s, r, n)
	return " ".join(s)


static func _sky(w: Dictionary) -> String:
	if w.snowfall > 0.6: return ", heavy snow"
	if w.wind > 0.55: return ", wind"
	if w.snowfall > 0.1: return ", light snow"
	return ", clear" if w.cloud < 0.3 else ", still"


static func _event(r: Dictionary, n: Dictionary) -> PackedStringArray:
	var done: bool = r.get("task_done", false)
	var s: PackedStringArray = []
	match str(n.name):
		"Puolukka":
			s.append("Lay in the drift under a lämpökopteri, heat drone, until it lost interest.")
			if r.get("roof_kill", false):
				s.append("A metsästäjä, walker, came down off the ridge and stood on the roof. Then it stood in front of the slit with its back to me. Cut the cable behind the knee. Used the pan.")
			elif int(r.get("hunters", 0)) > 0:
				s.append("A metsästäjä, walker, came down off the ridge. Met it outside. That was not the plan.")
			elif r.get("roof_stood", false):
				s.append("A metsästäjä, walker, stood on the roof and talked. I did not answer. It went.")
			else:
				s.append("There was a metsästäjä, walker, on the ridge. Did not go near.")
		"Kupari":
			s.append("The relay mast has been dead since October. Took three spools from the feeder." if done else "Did not get the copper home.")
		"Mökki":
			s.append("Eino's cabin. Nobody has been. Took the mittens, the map and the drill. Closed the door after me." if done
				else "Did not get what I went to the cabin for.")
		"Latauspiha":
			s.append("Broke the cabinet at the charging yard. The lamps on the cradles went out one after another." if done else "The yard still hums.")
		"Kireä pakkanen":
			s.append("The trees cracked all night. Sound carries to the lake and back.")
		"Ketju":
			s.append(["Lay under the roof while they walked over it.", "Led them west along my own tracks and came home on the ice."][1 if r.get("led", false) else 0]
				if done else "The line did not finish. They will walk it again.")
		"Masto":
			s.append("The mast on the ice is down. It took a long time to fall. After that no voices for an hour." if done else "The mast on the ice still stands.")
		_:
			s.append("Did what I went out for." if done else "Did not do what I went out for.")
	return s


static func _machines(s: PackedStringArray, r: Dictionary) -> void:
	var h: int = r.get("hunters", 0)
	var d: int = r.get("drones", 0)
	if h > 1 or (h == 1 and int(r.get("night", 0)) != 1):
		s.append("%s of the walkers will not walk again." % count(h).capitalize())
	if d > 0:
		s.append("Shot down %s drone%s." % [count(d), "" if d == 1 else "s"])
	if int(r.get("captures", 0)) > 0:
		s.append("One had me by the coat. Struck the optics and it let go.")
	elif h + d == 0 and int(r.get("night", 0)) > 1:
		s.append("Seen by none." if float(r.get("seen", 0.0)) < 0.5 else "They looked for me for a while.")
	if int(r.get("shots", 0)) >= 4 and h + d == 0:
		s.append("Wasted %s bolts." % count(int(r.shots)))


static func _food(s: PackedStringArray, r: Dictionary) -> void:
	var kcal := int(roundf(float(r.get("eaten_kcal", 0.0)) / 5.0) * 5.0)
	var need := float(r.get("needed_kcal", 900.0))
	if kcal <= 0:
		s.append("Ate nothing.")
		return
	var what: Dictionary = r.get("ate", {})
	var best: StringName = &""
	for k: StringName in what:
		if best == &"" or what[k] > what[best]:
			best = k
	var names := {&"puolukka": "Lingonberries", &"sammal": "Moss", &"mushroom": "Chanterelles", &"ration": "Their ration, which tastes of nothing"}
	s.append("%s, %d kcal." % [names.get(best, "Ate"), kcal])
	if kcal < need * 0.45:
		s.append("Too little.")
	elif kcal >= need:
		s.append("Enough.")


static func _body(s: PackedStringArray, r: Dictionary) -> void:
	for f: Dictionary in r.get("frost", []):
		var part: String = NAMES.get(StringName(f.part), "skin")
		s.append(["White patches on %s. Warmed them under the arm.", "%s have blistered.", "Lost %s."][clampi(int(f.stage), 1, 3) - 1] % part)
		s[-1] = s[-1][0].to_upper() + s[-1].substr(1)
	if float(r.get("lowest_core", 37.0)) < 34.0:
		s.append("At one point I sat down and it felt warm. That is the dangerous part.")


static func _home(s: PackedStringArray, r: Dictionary, n: Dictionary) -> void:
	var gained: Dictionary = r.get("salvage", {})
	var parts: PackedStringArray = []
	var names := {&"wire": "wire", &"battery": "cells", &"carbon": "plate", &"hydraulic": "hydraulics", &"optic": "optics", &"antenna": "antenna", &"wood": "wood", &"shard": "shards"}
	for k: StringName in names:
		if int(gained.get(k, 0)) > 0:
			parts.append("%s %d" % [names[k], gained[k]])
	if parts.size() > 0:
		s.append("On the shelf: %s." % ", ".join(parts))
	if r.has("home_at") and float(r.home_at) > 29.0:
		s.append("Home at %s. Too late." % hour_text(r.home_at))
	if n.has("last"):
		s.append(str(n.last))


## Why a night was lost, for the report.
static func lost(reason: StringName, at := 28.2) -> String:
	match reason:
		&"cold": return "He sat down in the snow for a moment."
		&"captured": return "Registered at %s. Transferred to Oulu." % hour_text(at)
		&"blow": return "The unit struck once."
		&"dawn": return "At six there was light, and nothing to stand behind."
		&"hunger": return "There was nothing left to burn."
	return "The night was lost."
