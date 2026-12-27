extends RefCounted
## Every word Camp writes. Pekka is a moose hunter who keeps a notebook because the days would otherwise run together.
## Short, exact, dry. He reports. He does not joke, complain or explain. Finnish words are his own and glossed once.

## What the hand has to do next. {weapon} {stance} {grip} {wrist} {move} and the rest are filled in by guide.gd from the bindings
## as they are set, so that left-handed players and odd controllers read the right name. One place, one verb, one control.
const PROMPTS := {
	# the first drift
	&"still": "Lie still. It looks for heat. Leave the twig in your mouth: it hides your breath.",
	&"still_more": "It stays as long as you move. Rest both hands and lie still.",
	&"glow": "It sees your heat. Hold {stance} to lie down. Then hold both triggers, hands empty, to pull snow over you.",
	&"stand": "It has gone. Tap {stance} to stand up.",
	&"ridge": "Heavy steps on the ridge. Go home now: a low mound {way}. The hatch is on its south side.",
	&"roof": "It is on the roof. Do not move.",
	# the way
	&"watch": "Turn your {wrist} wrist and look at the watch. It shows the task, the way and the distance.",
	&"go": "{where}. The watch on your {wrist} wrist shows the way.",
	&"forage": "{where}. The {move} stick walks, the {turn} stick turns.",
	# food
	&"dig": "{where}. Point an empty hand at the snow there and hold the trigger. Dig down to the soil.",
	&"pick": "There they are. Point at them and {grip} to pick them up.",
	&"eat": "Hold it at your mouth until it is eaten, or let go of it at your lips.",
	&"coat": "There is food in the coat. Reach to your chest and {grip} to take it out. Then hold it at your mouth.",
	&"tin": "There is food in the tin on the shelf. Point at the tin and pull the trigger.",
	&"no_food": "Nothing is left here. Look under pines and beside old stumps, closer to home.",
	# the dugout
	&"hatch": "This mound is home. The hatch lies under spruce boughs on the south side. Point at its rope and pull the trigger.",
	&"down": "The hatch is open. Walk down the ramp.",
	&"shut": "Turn round. Point at the cord by the opening and pull the trigger to shut the hatch.",
	&"shut_slit": "The slit is open. Point at the shutter and pull the trigger to close it.",
	&"out": "To go out, point at the cord under the hatch and pull the trigger. Then walk up the ramp.",
	&"up": "The hatch is open. Walk up the ramp.",
	&"bunk": "Shut the hatch, point at the bunk and pull the trigger to sleep.",
	&"bench": "The bench is on the right-hand wall. Point at it and pull the trigger for repairs, bolts and new parts.",
	&"afford": "The shelf holds enough for a new part: {what}. Point at the bench and pull the trigger to fit it.",
	&"shelf": "What you carried is on the shelf now. It is spent at the bench.",
	# the first walker
	&"slit": "The slit is in the front wall, above the step. Point at its shutter and pull the trigger.",
	&"bow": "Tap {weapon} until the bow is in your hand.",
	&"load": "Hold {weapon} until the bow is spanned and a bolt lies in the groove. Keep the other hand empty.",
	&"shot": "Its back is to the slit. Aim at the cable behind its right knee and pull the trigger.",
	&"no_bolts": "The quiver is empty. Point at the bench and pull the trigger. One stake and shards make three bolts.",
	&"mend": "The ski is split. Point at the bench and pull the trigger to mend it. It takes copper wire.",
	&"wreck": "The unit is down, {where}. It gets up again within a minute. Go round to the front of the mound.",
	&"skillet": "Tap {weapon} until the skillet is in your hand.",
	&"strike": "Stand at its head. Point the skillet between the optics and pull the trigger, or swing it. Three times.",
	&"loose": "It is on its feet. Shoot the cable behind its right knee from cover, or sit in the dugout, hatch shut, until it has gone.",
	&"harvest": "Point at the copper behind its knee and pull the trigger. Take the cell pack from its back too.",
	# errands
	&"strip": "Point at a spool and pull the trigger. It goes into the coat.",
	&"map": "Point at the lid of the box and pull the trigger.",
	&"take": "Point at it and {grip}. {stow} at your chest to put it in the coat.",
	&"power": "Point at the cabinet and pull the trigger three times, or strike it with the skillet. It is loud. Know your way out first.",
	&"anchor": "Point at the anchor and pull the trigger three times, or strike it with the skillet. To do: {left}.",
	# waiting
	&"survive_in": "Nothing to do but wait. With the hatch shut the dugout gives heat back. At four the bunk ends the night.",
	&"survive_out": "Do not stay out. When your hands shake, go in and shut the hatch. {where}.",
	&"sweep_home": "Be under the roof by 22:00, with hatch and slit shut. {where}.",
	&"sweep_in": "Keep still until the steps have gone past. Do not open the hatch or the slit.",
	&"sweep_out": "The line is walking. Let two of them see you, well away from the dugout, and they will follow. Then lose them.",
	# staying alive
	&"drone": "Rotors. Get under thick spruce, or hold {stance} to lie down. Then hold both triggers, hands empty, to pull snow over you.",
	&"hunter": "A walker is near. It sees shapes and hears steps. Get behind a trunk, tap {stance} to crouch, and keep still.",
	&"cold": "Your hands shake. Walk, dig or eat to get warm, or {shiver}. {where}.",
	&"dawn": "It gets light at six. {where}. Be inside with the hatch shut before then.",
}

## How he calls the places, as the wrist gives them.
const PLACES := {&"dugout": "The dugout", &"mast": "The relay mast", &"cabin": "Eino's cabin", &"depot": "The charging yard", &"uplink": "The uplink mast",
	&"lake": "The lake", &"ridge": "The ridge", &"stand": "The moose stand", &"bog": "The bog", &"start": "The first drift"}
const THINGS := {&"strip": "The spools", &"map": "The box", &"power": "The cabinet", &"anchor": "The next anchor"}
const ITEMS := {&"wire": "Copper", &"wool": "The mittens", &"battery": "A cell pack", &"wood": "A pine stake", &"shard": "Shards", &"ration": "A ration",
	&"puolukka": "Berries", &"sammal": "Moss", &"mushroom": "Chanterelles"}
const FORAGE := {&"puolukka": "Berries under the snow", &"sammal": "Moss under the snow", &"mushroom": "Chanterelles under the snow"}

## The first time he comes to a place this winter: what he says, and what the notebook keeps of it.
const SITES := {
	&"ridge": ["The ridge. From here the lake is white between the trees. So is a man.", "Stood on the ridge for a moment. The lake is white from there, and so is a man."],
	&"stand": ["The moose stand. Father drove these nails.", "Went by the moose stand. Father's nails still hold."],
	&"bog": ["The bog. We cut hay here once.", "Crossed the bog where we used to cut hay."],
	&"lake": ["The lake. Ice takes no tracks. It gives no cover either.", "Walked on the lake. Ice takes no tracks and gives no cover."],
	&"mast": ["The relay mast. It carried telephone calls until October.", "The relay mast carried telephone calls until October. My sister's was the last."],
	&"cabin": ["Eino's cabin. No tracks at the door.", "There were no tracks at Eino's door. His skis are gone."],
	&"depot": ["The charging yard. The gravel is from our road.", "They took the gravel for the yard from our road."],
	&"uplink": ["The uplink. Everything they say to each other goes through this.", "Stood under the uplink. It hums in the teeth."],
}

## What a lost night teaches. {weapon} as above.
const LESSONS := {
	&"cold": "Walking, digging and food give heat. Lying in snow takes it. Go home and shut the hatch when the hands begin to shake.",
	&"captured": "When one takes hold, tap {weapon} until the skillet is in the hand, and strike between its optics. It lets go once a night. Before that: trunks, darkness, no movement.",
	&"blow": "Do not let one come within reach. Shoot the cable behind the right knee from cover, or lie still until it has gone.",
	&"dawn": "Start for home by four. The watch gives the hour and the distance. The night counts only from the bunk, with the hatch shut.",
	&"hunger": "Eat first, then do the work. Berries grow near home.",
}

## Thoughts and remarks, shown as captions.
const LINES := {
	&"warmer_on": "The cells are warming the bunk.",
	&"warmer_off": "The cells are off.",
	&"wake": "The toe is the colour of a plum. That means it is still there.",
	&"drone_goes": "It goes to the lake. Count to twenty.",
	&"first_food": "Sour. Good.",
	&"not_shut": "The hatch is open. Shut it first.",
	&"slit_open": "The slit is open.",
	&"not_now": "Not while one stands at the door.",
	&"undone": "Not done yet: {what}. Lie down again to sleep all the same.",
	&"early": "It is not four yet. Lie down again to sleep all the same.",
	&"cannot_pay": "Not enough for that.",
	&"no_wood": "No wood for bolts.",
	&"installed": "It holds.",
	&"dawn": "It gets light at six.",
	&"feeder": "Braided copper. Fifteen metres to a spool.",
	&"map": "The map. A file. A hand drill.",
	&"power": "The hum has stopped.",
	&"anchor": "One less.",
	&"uplink": "It is down.",
	&"sweep_near": "They are coming in a line. Listen for the gaps between them.",
	&"sweep_gone": "The line has gone past. They found nothing.",
	&"sweep_led": "They have turned after me. Good. Now lose them.",
	&"walker_gives_up": "It has gone. I did not shoot.",
	&"loose_gone": "It has gone back to its rounds.",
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
	[&"hunter", &"downed", 1, "Hydraulics and cable behind the right knee. Cut them and it falls. Some get up in twenty-five seconds."],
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


static func _temp_text(t: int) -> String:
	return "\u2212%d" % absi(t) if t < 0 else "%d" % t


static func prompt(id: StringName, vars := {}) -> String:
	if not PROMPTS.has(id):
		return ""
	var t: String = PROMPTS[id]
	for k: String in vars:
		t = t.replace("{%s}" % k, str(vars[k]))
	return _capital(t)


static func line(id: StringName, vars := {}) -> String:
	var t: String = LINES.get(id, "")
	for k: String in vars:
		t = t.replace("{%s}" % k, str(vars[k]))
	return t


static func _capital(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)


## Time to notice a line and read it, in the dark, with something else going on.
static func seconds(t: String) -> float:
	return clampf(3.0 + t.length() / 11.0, 5.0, 16.0)


static func place(site: StringName) -> String:
	return PLACES.get(site, "The place")


## Paced, not measured.
static func metres(d: float) -> String:
	var unit := 5.0 if d < 50.0 else 10.0
	return "%d m" % int(maxf(roundf(d / unit), 1.0) * unit)


## A few steps away: by his own left and right.
static func near(to: Vector3, ahead: Vector3, d: float) -> String:
	if d < 0.7:
		return "at your feet"
	var a := rad_to_deg(Vector2(ahead.x, ahead.z).angle_to(Vector2(to.x, to.z)))
	var side: String = ["ahead", "ahead, to the right", "to the right", "behind you, to the right", "behind you", "behind you, to the left", "to the left", "ahead, to the left"][posmod(roundi(a / 45.0), 8)]
	return ("a step " if d < 1.6 else "%d steps " % roundi(d / 0.75)) + side


## The figures of a task, for the wrist and the notebook: "55 of 110 kcal", "1 of 3". "" where there is nothing to count.
static func progress(t: Dictionary, carrying := 0) -> String:
	var goal := int(roundf(float(t.get("goal", 1.0))))
	var n := int(roundf(float(t.get("progress", 0.0))))
	match t.get("type", &""):
		&"eat": return "%d of %d kcal" % [n, goal]
		&"bring":
			if carrying > 0:
				return "%d of %d, in the coat" % [mini(n + carrying, goal), goal]
			return "%d of %d" % [n, goal] if goal > 1 else ""
		&"take", &"break": return "%d of %d" % [n, goal] if goal > 1 else ""
		&"survive": return "until " + hour_text(float(t.get("until", 28.0)))
		&"sweep": return "from 22:00"
	return ""


## What a lost night teaches.
static func lesson(reason: StringName, vars := {}) -> String:
	var t: String = LESSONS.get(reason, "")
	for k: String in vars:
		t = t.replace("{%s}" % k, str(vars[k]))
	return t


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
	s.append("%s degrees%s." % [_temp_text(int(n.weather.temperature)), _sky(n.weather)])
	s.append_array(_event(r, n))
	for id: Variant in r.get("places", []):
		if SITES.has(id):
			s.append(SITES[id][1])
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
