extends RefCounted
## Every one-shot: where it lives in the mix, how far it carries, how much it matters. Files are
## sfx/<id>_1 .. _n (.wav, long ones .ogg) and already share a loudness inside a family, so `db` is a mixing decision.
## SOUNDS.md says when each is used.

const DIR := "res://audio/sfx/"

## Where a sound is. W out in the world: reverb, burial, dugout and distance act on it. N close and one's own: hands,
## weapon, the room of the dugout. B inside one's own head. U paper. S through the roof and the ground, never sealed off.
enum { W, N, B, U, S }

## id: [place, dB, size (m within which it is at full level), reach (m), priority 0..5, pitch spread, most at once, sound caption]
const TABLE := {
	# ---- snow and feet
	&"step/snow": [W, 0.0, 1.6, 40.0, 2, .06, 5, ""],
	&"step/cold": [W, 0.0, 1.8, 45.0, 2, .05, 5, ""],
	&"step/crust": [W, 1.0, 1.8, 45.0, 2, .06, 4, ""],
	&"step/ice": [W, 0.0, 1.8, 45.0, 2, .06, 4, ""],
	&"step/wood": [W, 0.0, 1.8, 40.0, 2, .06, 4, ""],
	&"step/rock": [W, 0.0, 1.6, 36.0, 2, .07, 4, ""],
	&"step/moss": [W, 0.0, 1.5, 30.0, 2, .07, 4, ""],
	&"snow/squeak": [W, 0.0, 1.5, 30.0, 1, .05, 3, ""],
	&"snow/crawl": [W, 0.0, 1.2, 20.0, 2, .07, 4, ""],
	&"snow/dig": [W, 0.0, 1.2, 25.0, 3, .07, 5, ""],
	&"snow/crumble": [W, 0.0, 1.0, 15.0, 1, .10, 4, ""],
	&"snow/body": [W, 0.0, 2.0, 40.0, 4, .05, 2, ""],
	&"snow/settle": [W, 0.0, 1.2, 15.0, 1, .08, 2, ""],
	&"snow/pack": [W, 0.0, 1.2, 15.0, 2, .08, 4, ""],
	&"snow/slide": [W, 0.0, 5.0, 90.0, 2, .08, 2, "Snow slides from a branch"],
	# ---- handling
	&"handle/wood": [N, 0.0, 1.0, 14.0, 2, .08, 4, ""],
	&"handle/cloth": [N, 0.0, 1.0, 8.0, 1, .08, 3, ""],
	&"handle/small": [N, 0.0, 1.0, 8.0, 1, .10, 4, ""],
	&"handle/metal": [N, 0.0, 1.0, 14.0, 2, .10, 4, ""],
	# ---- the dugout
	&"camp/hatch_open": [W, 0.0, 2.5, 60.0, 4, .03, 1, ""],
	&"camp/hatch_close": [W, 0.0, 2.5, 60.0, 4, .03, 1, ""],
	&"camp/shutter_open": [W, 0.0, 1.5, 25.0, 3, .05, 1, ""],
	&"camp/shutter_close": [W, 0.0, 1.5, 25.0, 3, .05, 1, ""],
	&"camp/install": [N, 0.0, 1.5, 20.0, 3, .02, 1, ""],
	&"dugout/groan": [S, 0.0, 2.0, 12.0, 4, .06, 2, "The roof logs groan"],
	&"dugout/soil": [S, 0.0, 1.5, 10.0, 3, .08, 3, "Soil trickles down"],
	# ---- Pekka
	&"pekka/in": [B, 0.0, 1.0, 9.0, 3, .03, 1, ""],
	&"pekka/out": [B, 0.0, 1.0, 9.0, 3, .03, 1, ""],
	&"pekka/in_hard": [B, 0.0, 1.0, 12.0, 3, .03, 1, ""],
	&"pekka/out_hard": [B, 0.0, 1.0, 12.0, 3, .03, 1, ""],
	&"pekka/in_cold": [B, 0.0, 1.0, 9.0, 3, .03, 1, ""],
	&"pekka/out_cold": [B, 0.0, 1.0, 9.0, 3, .03, 1, ""],
	&"pekka/in_twig": [B, 0.0, 1.0, 5.0, 3, .02, 1, ""],
	&"pekka/out_twig": [B, 0.0, 1.0, 5.0, 3, .02, 1, ""],
	&"pekka/teeth": [B, 0.0, 1.0, 9.0, 3, .04, 1, ""],
	&"pekka/chew_berry": [B, 0.0, 1.0, 6.0, 3, .04, 1, ""],
	&"pekka/chew_moss": [B, 0.0, 1.0, 6.0, 3, .04, 1, ""],
	&"pekka/swallow": [B, 0.0, 1.0, 4.0, 2, .04, 1, ""],
	&"pekka/effort": [B, 0.0, 1.0, 10.0, 3, .03, 1, ""],
	&"pekka/pain": [B, 0.0, 1.0, 20.0, 5, .02, 1, ""],
	&"pekka/roar": [B, 0.0, 2.0, 60.0, 5, .02, 1, ""],
	&"pekka/heart": [B, 0.0, 0.0, 0.0, 4, .01, 2, ""],
	# ---- the Mattaaja-3000
	&"bow/shot": [N, 0.0, 2.5, 80.0, 5, .02, 2, ""],
	&"bow/dry": [N, 0.0, 2.5, 80.0, 5, .02, 1, ""],
	&"bow/split": [N, 0.0, 2.5, 80.0, 5, .02, 1, ""],
	&"bow/latch": [N, 0.0, 1.5, 25.0, 4, .02, 2, ""],
	&"bow/seat": [N, 0.0, 1.2, 15.0, 3, .04, 2, ""],
	&"bow/tick": [N, 0.0, 1.2, 15.0, 3, .12, 4, ""],
	&"bolt/fly": [W, 0.0, 3.0, 40.0, 3, .04, 2, ""],
	&"bolt/snow": [W, 0.0, 3.0, 50.0, 3, .06, 3, ""],
	&"bolt/wood": [W, 0.0, 4.0, 80.0, 4, .05, 3, ""],
	&"bolt/rock": [W, 0.0, 4.0, 80.0, 4, .06, 3, ""],
	&"bolt/ice": [W, 0.0, 4.5, 90.0, 4, .05, 3, ""],
	&"bolt/metal": [W, 0.0, 5.0, 100.0, 4, .05, 3, ""],
	&"bolt/armor": [W, 0.0, 4.5, 90.0, 4, .05, 3, ""],
	&"bolt/cable": [W, 1.0, 4.5, 90.0, 5, .04, 2, ""],
	&"bolt/glass": [W, 0.0, 4.0, 80.0, 4, .05, 2, ""],
	&"bolt/glance": [W, 0.0, 4.5, 90.0, 4, .06, 2, ""],
	&"bolt/break": [W, 0.0, 2.5, 30.0, 3, .06, 2, ""],
	# ---- the skillet
	&"skillet/armor": [W, 0.0, 4.0, 160.0, 5, .012, 3, ""],
	&"skillet/metal": [W, 0.0, 4.0, 160.0, 5, .012, 3, ""],
	&"skillet/glass": [W, 0.0, 4.0, 160.0, 5, .012, 3, ""],
	&"skillet/snow": [W, 0.0, 2.0, 40.0, 4, .02, 2, ""],
	&"skillet/wood": [W, 0.0, 3.5, 100.0, 4, .012, 3, ""],
	&"skillet/rock": [W, 0.0, 4.0, 140.0, 4, .012, 3, ""],
	&"skillet/grip": [N, 0.0, 1.0, 14.0, 3, .02, 2, ""],
	# ---- machines
	&"machine/servo": [W, 0.0, 3.0, 60.0, 1, .05, 5, ""],
	&"machine/servo_small": [W, 0.0, 2.5, 35.0, 2, .06, 3, "Servos"],
	&"machine/step": [W, 0.0, 6.0, 200.0, 4, .04, 7, "Heavy steps"],
	&"machine/step_ice": [W, 0.0, 8.0, 260.0, 4, .04, 6, "Heavy steps on the ice"],
	&"machine/step_roof": [S, 0.0, 3.0, 25.0, 5, .04, 4, "Steps on the roof"],
	&"machine/step_ground": [S, 0.0, 8.0, 70.0, 3, .04, 4, ""],
	&"machine/arc": [W, 0.0, 4.0, 90.0, 3, .08, 3, ""],
	&"machine/burst": [W, 0.0, 6.0, 150.0, 5, .03, 2, "Hydraulics burst"],
	&"machine/fall": [W, 0.0, 7.0, 220.0, 5, .03, 2, "A machine goes down"],
	&"machine/prime": [W, 0.0, 4.0, 90.0, 5, .01, 2, "Pumps spinning up"],
	&"machine/reboot": [W, 0.0, 6.0, 160.0, 5, .02, 2, "The machine stands up"],
	&"machine/power_down": [W, 0.0, 6.0, 160.0, 5, .03, 2, "The machine runs down"],
	&"machine/crash": [W, 0.0, 9.0, 300.0, 5, .03, 2, "A drone hits the ground"],
	&"machine/cool": [W, 0.0, 2.0, 30.0, 0, .08, 3, ""],
	&"machine/lamp": [W, 0.0, 6.0, 90.0, 3, .04, 2, "A searchlight strikes"],
	&"machine/salvage": [N, 0.0, 1.5, 25.0, 4, .05, 2, ""],
	&"machine/probe": [W, 0.0, 5.0, 90.0, 4, .06, 3, "A probe is driven into the snow"],
	&"machine/probe_hollow": [S, 0.0, 6.0, 60.0, 5, .04, 2, "A probe strikes the roof"],
	&"machine/rotor_break": [W, 0.0, 9.0, 260.0, 5, .03, 2, "A rotor breaks"],
	&"machine/report": [N, 0.0, 1.6, 6.0, 2, .0, 1, ""],
	&"site/power": [W, 0.0, 10.0, 260.0, 5, .02, 1, "The yard loses power"],
	&"site/cable": [W, 0.0, 14.0, 400.0, 5, .02, 2, "An anchor cable parts"],
	# ---- forest
	&"forest/crack": [W, 0.0, 22.0, 420.0, 2, .10, 2, "A trunk cracks in the frost"],
	&"forest/branch": [W, 0.0, 3.0, 60.0, 4, .06, 2, "A branch snaps"],
	&"forest/ice_boom": [W, 0.0, 60.0, 900.0, 2, .10, 2, "The lake ice booms"],
	&"forest/ice_sing": [W, 0.0, 50.0, 900.0, 1, .06, 1, "The lake ice sings"],
	&"forest/owl": [W, 0.0, 16.0, 400.0, 1, .02, 1, "An owl"],
	&"forest/fox": [W, 0.0, 16.0, 400.0, 1, .03, 1, "A fox"],
	# ---- paper and pencil
	&"ui/hover": [U, 0.0, 0.0, 0.0, 0, .05, 2, ""],
	&"ui/click": [U, 0.0, 0.0, 0.0, 2, .03, 2, ""],
	&"ui/back": [U, 0.0, 0.0, 0.0, 2, .03, 2, ""],
	&"ui/slider": [U, 0.0, 0.0, 0.0, 0, .06, 2, ""],
	&"ui/page": [U, 0.0, 0.0, 0.0, 2, .03, 2, ""],
	&"ui/write": [U, 0.0, 0.0, 0.0, 2, .03, 2, ""],
}

const STEP := {&"snow": &"step/snow", &"crust": &"step/crust", &"ice": &"step/ice", &"wood": &"step/wood", &"rock": &"step/rock", &"moss": &"step/moss"}
const BOLT := {&"snow": &"bolt/snow", &"crust": &"bolt/snow", &"moss": &"bolt/snow", &"wood": &"bolt/wood", &"rock": &"bolt/rock", &"ice": &"bolt/ice", &"metal": &"bolt/metal", &"iron": &"bolt/metal", &"armor": &"bolt/armor", &"cable": &"bolt/cable", &"glass": &"bolt/glass"}
const SKILLET := {&"snow": &"skillet/snow", &"crust": &"skillet/snow", &"moss": &"skillet/snow", &"wood": &"skillet/wood", &"rock": &"skillet/rock", &"ice": &"skillet/rock", &"metal": &"skillet/metal", &"iron": &"skillet/metal", &"armor": &"skillet/armor", &"cable": &"skillet/armor", &"glass": &"skillet/glass"}
const HAND := {&"snow": &"snow/pack", &"crust": &"snow/pack", &"moss": &"handle/cloth", &"wood": &"handle/wood", &"rock": &"handle/wood", &"ice": &"handle/wood", &"metal": &"handle/metal", &"iron": &"handle/metal", &"armor": &"handle/metal", &"cable": &"handle/cloth", &"glass": &"handle/small"}
const ITEM := {&"crossbow": &"handle/wood", &"skillet": &"skillet/grip", &"bolt": &"handle/small", &"twig": &"handle/small", &"puolukka": &"handle/small", &"sammal": &"handle/cloth", &"mushroom": &"handle/small", &"ration": &"handle/cloth",
	&"wire": &"handle/metal", &"battery": &"handle/metal", &"hydraulic": &"handle/metal", &"optic": &"handle/metal", &"carbon": &"handle/wood", &"antenna": &"handle/metal", &"wood": &"handle/wood", &"shard": &"handle/small", &"wool": &"handle/cloth", &"lighter": &"handle/small"}
const UI := {&"hover": &"ui/hover", &"click": &"ui/click", &"back": &"ui/back", &"slider": &"ui/slider", &"page": &"ui/page", &"write": &"ui/write"}

## Short names other modules may use with play().
const ALIAS := {&"skillet": &"skillet/metal", &"twang": &"bow/shot", &"branch": &"forest/branch", &"hatch": &"camp/hatch_close", &"install": &"camp/install", &"page": &"ui/page", &"write": &"ui/write",
	&"click": &"ui/click", &"back": &"ui/back", &"hover": &"ui/hover", &"slider": &"ui/slider", &"dig": &"snow/dig", &"arc": &"machine/arc", &"servo": &"machine/servo_small",
	&"salvage_pull": &"machine/salvage", &"machine_crash": &"machine/fall", &"servo_start": &"machine/reboot", &"probe": &"machine/probe", &"rotor_break": &"machine/rotor_break",
	&"branch_break": &"forest/branch", &"hydraulic_burst": &"machine/burst"}


static func files(id: StringName) -> PackedStringArray:
	var out: PackedStringArray = []
	for i in range(1, 32):
		var p := "%s%s_%d" % [DIR, id, i]
		if ResourceLoader.exists(p + ".wav"):
			out.append(p + ".wav")
		elif ResourceLoader.exists(p + ".ogg"):
			out.append(p + ".ogg")
		else:
			break
	return out


static func loop(name: String) -> AudioStream:
	for ext: String in [".wav", ".ogg"]:
		var p := "res://audio/loops/" + name + ext
		if ResourceLoader.exists(p):
			var s: AudioStream = load(p)
			if s is AudioStreamWAV:
				s.loop_mode = AudioStreamWAV.LOOP_FORWARD
				s.loop_begin = 0
				s.loop_end = roundi(s.get_length() * s.mix_rate)
			else:
				s.loop = true
			return s
	push_warning("audio: no loop called " + name)
	return null
