extends RefCounted
## The field manual. Blocks: ["p", text]  ["h", heading]  ["n", [keyed numbers of the figure]]  ["t", [[left, right], …]] (a table)
## {key_x} and {vr_x} are replaced by the present bindings. A pair [vr, desktop] in place of a text gives each its own.
## Figures given here are the ones the simulation uses; change them together.

static func pages() -> Array:
	return [
		{id = "cold", title = "Cold", fig = "cold", blocks = [
			["p", "The machines look for heat. A warm man is visible from the air. A man who has lain in a drift for a few minutes is part of the forest, and he is dying. Every movement chooses between the two."],
			["t", [["Buried in a drift at −14 °C", "loses 0.7 °C a minute"], ["The same at −34 °C", "loses 1.7 °C a minute"], ["Standing still at −14 °C", "loses 0.2 °C a minute"], ["Walking, digging", "holds steady"], ["Running", "gains, then sweat takes it back twice over"], ["In the dugout, hatch and shutter shut", "gains 0.3 °C a minute"]]],
			["h", "To gain heat"],
			["p", "Eat. A meal warms for more than a minute after it is swallowed. Move. Or shiver on purpose:"],
			["p", ["shake both arms hard. It can be heard at five metres.", "hold {key_warm}. It can be heard at five metres."]],
			["h", "Food"],
			["p", "A night costs about 900 kcal, more when it is colder. A hungry man makes less heat, spans the bow more slowly and cannot run far."],
			["h", "Frost"],
			["p", "Toes, fingers and nose freeze one by one, wet ones first. Digging wets the mittens; in hard cold they stiffen. Dry them in the dugout. What freezes stays frozen for the rest of the winter."],
		]},
		{id = "snow", title = "Snow and food", fig = "snow", blocks = [
			["p", "Nothing edible lies on top. Dig to the soil, about ten centimetres to a stroke."],
			["p", ["Put your hands into the snow and claw. The snow you move is the snow that goes.", "Look at the place and hold {key_dig}."]],
			["n", ["Open drift: up to 1.4 m deep. Cover, but slow to dig.", "Under a dense spruce: a few centimetres. Takes no tracks.", "Puolukka, lingonberry: on the heath under pines and beside old stumps.", "Sammal, reindeer moss: near boulders and under spruce. Little food, but close to hand."]],
			["p", ["Bring food to your mouth to eat it. What is put in the coat can be carried home for the day.", "Take food with {key_use}, eat with {key_eat}. What is put in the coat can be carried home for the day."]],
			["h", "Tracks"],
			["p", "Every step in snow leaves a track, and Hunter-Killers walk along them. Rock, lake ice and the floor under dense spruce take none. Falling snow fills them."],
		]},
		{id = "hiding", title = "Hiding", fig = "hiding", blocks = [
			["h", "From the air: be cold"],
			["p", "Lie down where the snow is at least half a metre deep and cover yourself. Eight strokes are enough. Do not move afterwards; movement throws the snow off."],
			["p", ["Lie on your belly. Drag the snow towards your chest with your hands.", "Lie down with {key_prone}. Hold {key_bury}."]],
			["p", ["Breath is hot and shows above the snow. Take the birch twig and hold it to your mouth.", "Breath is hot and shows above the snow. Breathe through the twig: {key_twig}."]],
			["h", "From the ground: have no shape"],
			["p", "Lidar does not see heat. It sees a standing man at 60 m, a crouching one at 37 m, a lying one at 18 m. Trunks, rocks and ridges stop it. A man who does not move is harder to make out."],
			["h", "From both: be quiet"],
			["p", "The figure gives the distance at which each sound is heard on a still night. Wind shortens it. At thirty below, snow cries out underfoot and it grows by a third."],
		]},
		{id = "drone", title = "Thermal drone", fig = "drone", blocks = [
			["p", "Lämpökopteri. It flies lanes above the trees and looks straight down with a thermal camera and a searchlight. It is heard long before it is overhead. Use that time."],
			["n", ["Rotor. One bolt in it brings the drone down.", "Gimbal with camera and searchlight. The other place worth a bolt."]],
			["t", [["Buried, with the twig", "not seen"], ["Lying in the open, cold", "unsure after some seconds"], ["Walking", "sure in about three seconds"], ["Under dense spruce", "a quarter of the heat gets through"]]],
			["h", "What it does"],
			["p", "Unsure, it comes back and hovers. Lie still; it leaves. Sure, it keeps the light on you and calls units to the place. Get under thick trees, change direction, then lie down."],
			["p", "A drone that falls is heard and looked for. Do not stay to watch."],
		]},
		{id = "hunter", title = "Hunter-Killer", fig = "hunter_back", blocks = [
			["p", "Metsästäjä. Two metres, armoured in front and on the head. It walks 1.3 m/s on patrol and runs 3.4, which is as fast as you. It follows tracks and sound."],
			["n", ["Cable bundle behind the right knee. Cut it and the unit is down for about 25 seconds.", "Between the optics. Only when it is down: strike with the skillet, hard, until it stops.", "Antenna. Without it the unit cannot call others.", "Lidar dome. Without it the unit is blind and goes by sound.", "Battery door. Small. A carbon head goes through and stops it at once."]],
			["p", "Shoot from behind, from cover, at less than twenty metres. The front turns every bolt. After 25 seconds it has found another way for the current and stands up."],
			["h", "If it takes hold of you"],
			["p", ["Strike its optics with the skillet. This works once in a night. The second time it does not let go.", "Strike its optics with the skillet: {key_skillet}, then {key_fire}. This works once in a night. The second time it does not let go."]],
			["h", "Alert"],
			["p", "A unit that stops reporting is missed. More come, and they come hotter. Quiet hours lower the alert again. Not being found is as good as winning."],
		]},
		{id = "bow", title = "Mättääjä-3000", fig = "bow", blocks = [
			["p", "Crossbow. One bolt, slow to load, and enough. It is heard at 35 m."],
			["n", [["Span. Hold the stock in one hand, take the string with the other and pull it back until the latch takes it.", "Span and load. Hold {key_work} until it is done. Letting go early lets the string forward."],
				["Load. Take a bolt from the quiver over your shoulder and lay it in the groove.", "Aim with {key_aim}. Look along the bolt, over its tip."],
				["Aim over the tip of the bolt. The trigger lets go at a certain point; learn where.", "Shoot with {key_fire}. Change heads with {key_head}."]]],
			["h", "Never past full draw"],
			["p", "The latch sits at full draw. Pulled further, or let go without a bolt, the ski tears. It creaks before it splits, and it splits in your face. A split ski is mended with wire and wood."],
			["h", "The bolt"],
			["t", [["At 10 m", "drops 0.2 m"], ["At 20 m", "drops 0.9 m"], ["At 30 m", "drops 2.1 m"]]],
			["p", "It stops in 0.6 m of snow. Pull it out and use it again, if the head is whole. Mug shards break one time in three."],
		]},
		{id = "dugout", title = "The dugout", fig = "dugout", blocks = [
			["n", ["Hatch, under spruce boughs. Shut it behind you, slowly.", "Bunk. Lie down with the hatch shut to end the night. A bed-warmer goes here.", "Bench. Copper and parts become upgrades and bolts.", "Shutter and firing slit under a dead juniper. Opening it lets out heat, light and sound."]],
			["p", "Shut, the dugout shows nothing to the air and lets out little sound. There is no fire: they would see the plume."],
			["h", "When one stands on the roof"],
			["p", "Snow falls from between the logs. Do not move, do not dig in the shelf, do not breathe hard. It listens. If it hears nothing it goes."],
			["h", "The night"],
			["p", "20:00 to 06:00. One task is written in the notebook. The other is always food. By six you are under the ground, because the day belongs to satellites. Shut the hatch and lie down. If the night is lost, you wake at its dusk with what you had."],
		]},
		{id = "controls", title = "Controls", fig = "", blocks = []},
	]


static func fill(t: Variant) -> String:
	var s: String = (t[0] if Game.xr_active else t[1]) if t is Array else str(t)
	var at := s.find("{")
	while at >= 0:
		var end := s.find("}", at)
		var key := "ctl/" + s.substr(at + 1, end - at - 1)
		s = s.left(at) + (load("res://ui/bindings.gd").setting(key) if Settings.by_key.has(key) else "?") + s.substr(end + 1)
		at = s.find("{")
	return s.left(1).to_upper() + s.substr(1)


## VR hands: [what, how]. The desktop table comes straight from the bindings.
static func vr_table() -> Array:
	var main := "right" if int(Settings.value("vr/dominant_hand")) == 1 else "left"
	var move := "left" if int(Settings.value("ctl/move_hand")) == 0 else "right"
	var turn := "right" if move == "left" else "left"
	var toggle: bool = int(Settings.value("ctl/grab_mode")) == 1
	return [["Walk", "Stick, " + move], ["Turn", "Stick, " + turn if int(Settings.value("vr/turn_mode")) != 2 else "Off. Turn yourself"], ["Run", "{vr_run}"], ["Lower or raise stance", "{vr_stance}, or bend down"],
		["Take, hold", "Grip" + (", press again to let go" if toggle else ", let go to drop")], ["Shoot, use what is held", "Trigger, " + main + " hand"], ["Dig", "Claw the snow with your hands"],
		["Eat, twig", "Bring it to your mouth"], ["Bow", "Over the shoulder"], ["Skillet", "At the back of the belt"], ["Bolts", "Quiver on the back"], ["Menu", "{vr_menu}"]]
