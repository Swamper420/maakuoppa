extends "res://player/test/base.gd"
## The height he types in, against headsets that measure well, badly or not at all.

const EYE := 0.935
var rig: Node
var settings: Node


func run() -> void:
	game.xr_active = true
	settings = root.get_node("Settings")
	await scene()
	rig = player.rig
	player.set_process(false)
	for cm: float in [150.0, 175.0, 200.0]:
		var eye := cm / 100.0 * EYE
		for off: float in [0.0, 0.1, -0.1]:
			fresh(eye + off, cm)
			near(up(), eye - 0.005, eye + 0.005, "%d cm, floor %+.2f: eyes" % [cm, off])
			ok(player.stance == 0, "  and he stands")
			head(eye + off - 0.30)
			near(up(), eye - 0.305, eye - 0.295, "  bent 0.30: eyes")
			head(eye * 0.60 + off)
			near(up(), eye * 0.60 - 0.005, eye * 0.60 + 0.005, "  crouched: eyes"); ok(player.stance == 1, "  and it is a crouch")
			head(eye + off)
			near(up(), eye - 0.005, eye + 0.005, "  up again: eyes"); ok(player.stance == 0, "  and stands")
		fresh(0.01, cm)
		near(up(), eye - 0.005, eye + 0.005, "%d cm, no floor: eyes" % cm)
		head(0.01 - 0.5)
		near(up(), eye - 0.505, eye - 0.495, "  down half a metre: eyes")
		fresh(eye - 0.42, cm, 1)
		near(up(), eye - 0.005, eye + 0.005, "%d cm, seated: eyes" % cm)
		ok(player.stance == 0, "  and he stands")
		fresh(eye - 0.45, cm)
		ok(not rig.calibrate_height() and not player.calibrate_height(), "%d cm, sitting though he said standing: refused" % cm)
		near(up(), eye - 0.455, eye - 0.445, "  and the headset believed: eyes")
	fresh(1.70, 139.0)
	near(up(), 1.695, 1.705, "nothing entered: the headset is believed")
	ok(not player.calibrate_height(), "  and there is nothing to compare")
	fresh(1.10, 139.0, 1); near(up(), 1.615, 1.625, "nothing entered, seated")
	# bent over the page when he pressed it
	fresh(1.64, 175.0); rig.cam.basis = Basis(Vector3.RIGHT, -1.0)
	ok(not player.calibrate_height(), "head hanging: refused"); rig.cam.basis = Basis.IDENTITY
	# laid down by the story, no stance button: his own legs get him up
	settings.put("vr/stance_button", false)
	for cm: float in [139.0, 150.0, 200.0]:
		var eye := 1.65 if cm < 140.0 else cm / 100.0 * EYE
		fresh(eye, cm); player.place(land.site(&"start"), 2); head(eye)
		ok(player.stance == 2, "%d cm, no button, standing in his room: Pekka stays down" % cm)
		head(eye * 0.6); ok(player.stance == 2, "  kneels: still down")
		head(eye); ok(player.stance == 0, "  rises: up"); near(up(), eye - 0.005, eye + 0.005, "  eyes")
		player.place(land.site(&"start"), 2); head(0.35); head(eye * 0.58); ok(player.stance == 1, "  from the real floor to his knees: a crouch")
		head(eye); ok(player.stance == 0, "  and up")
	settings.put("vr/stance_button", true)
	# with the button, bending down and up again does not give him away
	fresh(1.65, 139.0); player.place(land.site(&"start"), 1); head(1.2); head(1.65); ok(player.stance == 1, "with the button, only the button raises him")
	# never by itself in the snow
	fresh(1.20, 175.0); head(1.45, 200)
	near(up(), 1.445, 1.455, "standing half bent in the field for a while calibrates nothing")
	# the button after a refusal
	head(1.55); ok(player.calibrate_height(), "straight, and the button"); head(1.55); near(up(), 1.63, 1.642, "  eyes")
	# while paused, with the page open
	fresh(1.70, 139.0); game.paused = true
	settings.put("vr/player_height", 175.0); rig._process(0.02)
	near(rig.head.origin.y - player.global_position.y, 1.63, 1.642, "changed while paused: eyes")
	settings.put("vr/player_height", 139.0); rig._process(0.02)
	near(rig.head.origin.y - player.global_position.y, 1.695, 1.705, "and taken back")
	game.paused = false
	# the runtime finds its floor late
	fresh(0.0, 175.0); head(1.60); near(up(), 1.63, 1.642, "first pose zero, then a floor: eyes")
	# rejected while sitting in the menu, accepted when he gets up and stands still
	game.set_state(game.State.MENU); fresh(1.15, 175.0)
	for k in 40: head(1.15 + 0.4 * k / 39.0, 1)
	near(up(), 1.545, 1.555, "getting up is not standing"); head(1.55, 60); near(up(), 1.63, 1.642, "standing still in the menu is: eyes")
	game.set_state(game.State.PLAYING)


func fresh(y: float, cm: float, mode := 0) -> void:
	settings.put("vr/posture", mode); settings.put("vr/player_height", cm)
	rig._posture = -1; rig._known = false; rig._lower = 0.0; rig.cam.basis = Basis.IDENTITY
	rig.cam.position = Vector3(0, y, 0)
	player.place(land.site(&"start")); head(y)


func head(y: float, frames := 40) -> void:
	rig.cam.position.y = y
	for k in frames: player._process(0.03)


func up() -> float: return player.head_position().y - rig._floor
