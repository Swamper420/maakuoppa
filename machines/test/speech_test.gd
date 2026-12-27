extends "res://machines/test/base.gd"
## What the units say in the situations where they say most, through the real voice: nothing is cut that should not be, and the
## pin gets its words, in both languages.

const Lines := preload("res://machines/lines.gd")

var voice: Node3D
var log: Array = []            # [line, at, whole length]


func heard() -> Array:
	return log.map(func(x: Array) -> StringName: return x[0])


func pass_(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		m.step(DT)
		air.clock += DT
		voice.voices.clock += DT
		voice.speech.tick(DT)
		t += DT


func cuts() -> Array[String]:
	var out: Array[String] = []
	for i in range(1, log.size()):
		var a: Array = log[i - 1]
		var gone: float = log[i][1] - a[1]
		var urgent := int(Lines.RANK.get(log[i][0], 1))
		if gone < a[2] and urgent < 3 and not (urgent == 2 and int(Lines.RANK.get(a[0], 1)) < 2):
			out.append("%s after %.1f of %.1f s by %s" % [a[0], gone, a[2], log[i][0]])
	return out


func run() -> void:
	voice = load("res://audio/audio.tscn").instantiate()
	game.audio = voice
	root.add_child(voice)
	voice.set_process(false)
	var ids := {}
	for id: StringName in Lines.LINES:
		ids[Lines.LINES[id].en] = id
	events.caption.connect(func(t: String, who: StringName, _s: float) -> void:
		if who == &"directorate": log.append([ids[t], m.time, voice.speech.length(ids[t])]))
	for lang in 2:
		var name_: String = ["en", "fi"][lang]
		voice.speech.set_language(lang)
		# seen, chased, held down
		begin()
		me.still = 0.0
		me.noise = 25.0
		var h: Node3D = m.spawn(&"hunter", Vector3(0, 0, 16), {face = Vector3.ZERO})
		h.last_known = Vector3.ZERO
		h.last_sure = m.time
		h.suspicion = 1.0
		h._go_state(&"attack")
		pass_(26.0)
		var all := heard()
		check(all.has(&"CONTACT") and all.has(&"PIN_1") and all.has(&"PIN_2") and cuts().is_empty(), "%s: attack and pin: %s %s" % [name_, all, cuts()])
		# held down a second time: it is over in three seconds
		begin()
		m.pin_count = 1
		h = m.spawn(&"hunter", Vector3(0, 0, 1.5), {face = Vector3.ZERO})
		h._seize()
		pass_(3.0)
		check(heard() == [&"PIN_3"], "%s: the second time: %s" % [name_, heard()])
		# a drone finds him, others come
		begin()
		me.heat = 0.9
		m.spawn(&"drone", Vector3(0, 24, 20), {route = PackedVector3Array([Vector3(0, 24, 0), Vector3(20, 24, 0)])})
		m.spawn(&"hunter", Vector3(0, 0, 50), {})
		pass_(45.0)
		all = heard()
		check(all.has(&"HEAT_CONFIRMED") and all.count(&"ASSISTANCE") <= 1 and cuts().is_empty(), "%s: drone: %s %s" % [name_, all, cuts()])
		# the opening of night 1: Camp has the words
		begin()
		me.heat = 0.02
		var d: Node3D = m.spawn(&"drone", Vector3(0, 24, 0), {script = true})
		pass_(1.0)
		for i in 5:
			m.order(d, &"scan", {pos = Vector3.ZERO})
			voice.speak(&"SCAN_COMPLETE", d)
			pass_(20.0)
		all = heard()
		check(all.size() == 5 and all.count(&"SCAN_COMPLETE") == 5, "%s: a scripted drone says what Camp tells it and no more: %s" % [name_, all])
		# on the roof, by itself
		begin()
		me.in_dugout = true
		me.at = Vector3(0, -2, 0)
		me.cover = 1.0
		h = m.spawn(&"hunter", Vector3(0, 0, 6), {})
		m.order(h, &"stand_on_roof", {pos = Vector3.ZERO, seconds = 30.0})
		pass_(50.0)
		all = heard()
		check([&"PROXIMITY", &"SURRENDER", &"LISTENING"].all(func(x: StringName) -> bool: return x in all) and cuts().is_empty(), "%s: roof: %s %s" % [name_, all, cuts()])
		# nothing happens for a long time
		begin()
		me.at = Vector3(400, 0, 400)
		me.heat = 0.0
		me.cover = 1.0
		h = m.spawn(&"hunter", Vector3(400, 0, 430), {route = PackedVector3Array([Vector3(400, 0, 430), Vector3(425, 0, 420)])})
		m.director._notice = 25.0
		pass_(60.0)
		check(heard().has(&"PATROL"), "%s: a word on patrol: %s" % [name_, heard()])
	voice.queue_free()
	game.audio = null
	await process_frame


func begin() -> void:
	seed(3)
	fresh()
	m.director.reset()
	m._quiet_until = 0.0
	voice.speech.stop()
	voice.voices.clock += 100.0
	log.clear()
	pass_(1.0)
