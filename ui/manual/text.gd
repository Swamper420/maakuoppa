extends RefCounted
## The field manual. Blocks: ["p", text]  ["h", heading]  ["n", [keyed numbers of the figure]]  ["t", [[left, right], …]] (a table)
## Controller names follow the selected hands and bindings.
## Figures given here are the ones the simulation uses; change them together.

static func pages() -> Array:
	return [
		{id = "controls", title = "Controls", fig = "", blocks = []},
		{id = "cold", title = "Cold", fig = "cold", blocks = [
			["p", "The machines look for heat. A warm man is visible from the air. A man who has lain in a drift for a few minutes is part of the forest, and he is dying. Every movement chooses between the two."],
			["t", [["Buried in a drift at −14 °C", "loses 0.7 °C a minute"], ["The same at −34 °C", "loses 1.6 °C a minute"], ["Standing still at −14 °C", "loses 0.2 °C a minute"], ["Walking, digging", "holds steady"], ["Running", "gains, then sweat costs double"], ["In the dugout, shut", "gains ~0.16 °C a minute (faster with bed-warmer)"]]],
			["h", "To gain heat"],
			["p", "A meal warms you for more than a minute. Move or shiver to make heat."],
			["p", "With empty hands, hold both grips " + ("still" if Settings.value("access/no_shake") else "and shake your arms") + " to shiver. Machines hear it at five metres."],
			["h", "Food"],
			["p", "A night costs about 900 kcal, more when it is colder. A hungry man makes less heat, spans the bow more slowly and cannot run far."],
			["h", "Frost"],
			["p", "Toes, fingers and nose freeze one by one, wet ones first. Digging wets the mittens; in hard cold they stiffen. Dry them in the dugout. Reach across to your opposite wrist and press Grip to take mittens off or put them back on. What freezes stays frozen for the rest of the winter."],
		]},
		{id = "snow", title = "Snow and food", fig = "snow", blocks = [
			["p", "Nothing edible lies on top. Dig to the soil, about ten centimetres to a stroke."],
			["p", "Claw the snow with an empty hand, or point at the snow and hold the trigger to dig."],
			["n", ["Open drift: up to 1.4 m deep. Cover, but slow to dig.", "Under a dense spruce: a few centimetres. Takes no tracks.", "Puolukka, lingonberry: on the heath under pines and beside old stumps.", "Sammal, reindeer moss: near boulders and under spruce. Little food, but close to hand."]],
			["p", "Grab food directly, or point and grip to take it. Bring it to your mouth to eat it, or stow it in your coat. With the bow put away, tap {food} to take food out. Surplus food can be stored in the dugout food tin."],
			["h", "Tracks"],
			["p", "Every step in snow leaves a track, and Hunter-Killers walk along them. Rock, lake ice and the floor under dense spruce take none. Falling snow fills them."],
		]},
		{id = "hiding", title = "Hiding", fig = "hiding", blocks = [
			["h", "From the air: be cold"],
			["p", "Find a drift at least half a metre deep. Lie down—or hold {vr_stance} to go prone (tap to stand or crouch)—and hold both triggers with empty hands to pull snow over you. Keep still once covered."],
			["p", "Your breath shows above the snow. Grip near your mouth to put the birch twig in or take it out."],
			["h", "From the ground: have no shape"],
			["p", "Lidar does not see heat. It sees a standing man at 60 m, a crouching one at 37 m, a lying one at 18 m. Trunks, rocks and ridges stop it. A man who does not move is harder to make out."],
			["h", "From both: be quiet"],
			["p", "The figure gives the distance at which each sound is heard on a still night. Wind shortens it. At thirty below, snow cries out underfoot and it grows by a third."],
		]},
		{id = "drone", title = "Thermal drone", fig = "drone", blocks = [
			["p", "Lämpökopteri. It flies lanes above the trees and looks straight down with a thermal camera and a searchlight. It is heard long before it is overhead. Use that time."],
			["n", ["Rotor. One bolt in it brings the drone down.", "Gimbal with camera and searchlight. The other place worth a bolt."]],
			["t", [["Buried, with the twig", "not seen"], ["Lying in the open, cold", "unsure after some seconds"], ["Walking", "sure in about three seconds"], ["Under dense spruce", "sees a quarter of the heat"]]],
			["h", "What it does"],
			["p", "Unsure, it comes back and hovers. Lie still; it leaves. Sure, it keeps the light on you and calls units to the place. Get under thick trees, change direction, then lie down."],
			["p", "A drone that falls is heard and looked for. Do not stay to watch."],
		]},
		{id = "hunter", title = "Hunter-Killer", fig = "hunter_back", blocks = [
			["p", "Metsästäjä. Two metres, armoured in front and on the head. It walks 1.3 m/s on patrol and runs 3.4, which is as fast as you. It follows tracks and sound."],
			["n", ["Cable bundle behind the right knee. Cut it and the unit is down for about 25 seconds.", "Between the optics. Only when it is down: strike with the skillet, hard, until it stops.", "Antenna. Without it the unit cannot call others.", "Lidar dome. Without it the unit is blind and goes by sound.", "Battery door. Small. A carbon head goes through and stops it at once."]],
			["p", "Shoot from behind, from cover, at less than twenty metres. The front turns every bolt. After 25 seconds it has found another way for the current and stands up."],
			["h", "If it takes hold of you"],
			["p", "Reach to your hip or tap {weapon} to cycle to the skillet. Aim at the optics and squeeze the trigger, or swing. This works once a night."],
			["h", "Alert"],
			["p", "A unit that stops reporting is missed. More come, and they come hotter. Quiet hours lower the alert again. Not being found is as good as winning."],
		]},
		{id = "bow", title = "Mättääjä-3000", fig = "bow", blocks = [
			["p", "Crossbow. One bolt, slow to load, and enough. The shot is heard 35 metres away."],
			["n", ["Reach over your shoulder with Grip, or tap {weapon}, to take out the bow. Keep the other hand free: grip the string and pull it back to the latch, or hold {weapon} for assisted loading (Light bowstring in Accessibility halves the pull).",
				"Draw a bolt from over your shoulder and lay it in the groove, or let assisted loading seat one. Tap {food} with the bow out to change the bolt head before loading.",
				"Sight along the bolt. Squeeze the trigger of the hand holding the stock."]],
			["h", "Never past full draw"],
			["p", "The latch sits at full draw. Pulled further, or let go without a bolt, the ski tears. It creaks before it splits, and it splits in your face. A split ski is mended with wire and wood."],
			["h", "The bolt"],
			["t", [["At 10 m", "drops 0.2 m"], ["At 20 m", "drops 0.9 m"], ["At 30 m", "drops 2.1 m"]]],
			["p", "It stops in 0.6 m of snow. Pull it out and use it again, if the head is whole. Mug shards break one time in three."],
		]},
		{id = "dugout", title = "The dugout", fig = "dugout", blocks = [
			["n", ["Hatch, under spruce boughs. Shut it behind you, slowly.", "Bunk. Close the hatch and use the bunk to end the night. A bed-warmer goes here. The food tin beside it keeps extra berries, moss and rations.", "Bench. Point and squeeze the trigger to repair the bow, make bolts or fit upgrades.", "Shutter and firing slit under a dead juniper. Opening it lets out heat, light and sound."]],
			["p", "Shut, the dugout shows nothing to the air and lets out little sound. There is no fire: they would see the plume."],
			["h", "When one stands on the roof"],
			["p", "Snow falls from between the logs. Do not move, do not dig in the shelf, do not breathe hard. It listens. If it hears nothing it goes."],
			["h", "The night"],
			["p", "20:00 to 06:00. One task is written in the notebook. The other is always food. By six you are under the ground, because the day belongs to satellites. Shut the hatch and use the bunk. If the night is lost, you wake at its dusk with what you had."],
		]},
	]


static func fill(t: Variant) -> String:
	var right := int(Settings.value("vr/dominant_hand")) == 1
	var s := str(t).replace("{weapon}", "A" if right else "X").replace("{food}", "X" if right else "A")
	var at := s.find("{")
	while at >= 0:
		var end := s.find("}", at)
		var key := "ctl/" + s.substr(at + 1, end - at - 1)
		s = s.left(at) + (load("res://ui/bindings.gd").setting(key) if Settings.by_key.has(key) else "?") + s.substr(end + 1)
		at = s.find("{")
	return s.left(1).to_upper() + s.substr(1)


static func vr_table() -> Array:
	var move := "left" if int(Settings.value("ctl/move_hand")) == 0 else "right"
	var turn := "right" if move == "left" else "left"
	var toggle := int(Settings.value("ctl/grab_mode")) == 1
	var menu := "{vr_menu}"
	if Settings.value("ctl/vr_menu") == "menu_button:any" and not preload("res://ui/bindings.gd").conflicts("ctl/vr_menu", "by_button:move"):
		menu += " or " + ("Y" if move == "left" else "B")
	return [
		["Walk", move + " stick"],
		["Turn", turn + " stick" if int(Settings.value("vr/turn_mode")) != 2 else "Turn yourself"],
		["Run forward", "{vr_run}"],
		["Stand, crouch, prone", "Tap {vr_stance} (crouch), hold (prone)" if Settings.value("vr/stance_button") or Settings.value("vr/posture") == 1 else "Lower your body"],
		["Your height", "Settings, VR"],
		["Pause", menu],
		["Use a handle", "Grab, or point and trigger"],
		["Take an item", "Grab, or point and grip"],
		["Stow an item", "Grip again" if toggle else "Release grip"],
		["Task, way, distance", "Look at the watch"],
		["Mittens off / on", "Opposite wrist + grip"],
		["Bow, skillet, empty", "Shoulder / hip, or tap {weapon}"],
		["Span and load", "Pull string + bolt, or hold {weapon}"],
		["Change bolt head", "Tap {food} with bow out"],
		["Fire or strike", "Trigger on weapon hand"],
		["Dig", "Claw snow, or hold empty trigger"],
		["Bury yourself", "Go prone, hold both triggers"],
		["Breathe through twig", "Grip near mouth"],
		["Eat", "Lift food to mouth (tap {food})"],
		["Dugout food tin", "Store or take food at the tin"],
	]
