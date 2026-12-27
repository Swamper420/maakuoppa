extends SceneTree
## The Directorate in both languages: every line recorded whole, nothing begun and not finished, languages changed at any moment,
## and every other sound anyone can ask for is there.
##   tools/run.sh --headless --script res://audio/test/speech_test.gd

const Lines := preload("res://machines/lines.gd")
const Bank := preload("res://audio/bank.gd")
const STEP := 1.0 / 60.0

class Unit extends Node3D:
	var kind := &"hunter"
	var alive := true
	var active := true

var game: Node
var events: Node
var audio: Node3D
var speech: Node3D
var fails := 0
var began: Array = []          # [text, clock]
var started := false


func _process(_d: float) -> bool:
	if not started:
		started = true
		game = root.get_node("Game")
		events = root.get_node("Events")
		_go()
	return false


func check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
	print("  %s %s" % ["ok  " if ok else "FAIL", what])


func _go() -> void:
	audio = load("res://audio/audio.tscn").instantiate()
	game.audio = audio
	root.add_child(audio)
	audio.set_process(false)       # time by hand
	speech = audio.speech
	events.caption.connect(func(t: String, who: StringName, _s: float) -> void:
		if who == &"directorate": began.append([t, audio.voices.clock]))
	for lang: String in ["en", "fi"]:
		speech.set_language(speech.LANG.find(lang))
		_recordings(lang)
		_in_turn(lang)
		_urgent(lang)
	await _switching()
	_bank()
	speech.set_language(0)
	print("speech_test: ", "OK" if fails == 0 else "%d FAILED" % fails)
	audio.queue_free()
	game.audio = null
	await process_frame
	quit(1 if fails > 0 else 0)


func pass_time(seconds: float) -> void:
	var to: float = audio.voices.clock + seconds
	while audio.voices.clock < to:
		audio.voices.clock += STEP
		speech.tick(STEP)


func hush() -> void:
	speech.stop()
	began.clear()
	audio.voices.clock += 20.0


## Loudest sample of every 20 ms.
func _envelope(s: AudioStream) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var p := s.instantiate_playback()
	p.start()
	var n := int(AudioServer.get_mix_rate() * 0.02)
	for i in ceili(s.get_length() / 0.02):
		var top := 0.0
		var f := p.mix_audio(1.0, n)
		for k in range(0, f.size(), 5):
			top = maxf(top, absf(f[k].x))
		out.append(top)
	return out


func _recordings(lang: String) -> void:
	var bad: Array[String] = []
	var loud: Array[float] = []
	for id: StringName in Lines.LINES:
		var path := "res://audio/voice/%s/%s.ogg" % [lang, id]
		if not ResourceLoader.exists(path):
			bad.append("%s is missing" % id)
			continue
		var words: String = Lines.LINES[id][lang]
		var s: AudioStream = load(path)
		var seconds := s.get_length()
		var per := (seconds - 0.4) / words.length()
		if per < 0.045 or per > 0.16:
			bad.append("%s: %.1f s for %d letters" % [id, seconds, words.length()])
		var ends: Array = speech._marks.get(StringName(lang + "/" + id), [])
		var sentences := words.count(". ") + words.count(": ") + 1
		if ends.size() != sentences:
			bad.append("%s: %d marks for %d sentences" % [id, ends.size(), sentences])
			continue
		var e := _envelope(s)
		var top := 0.0
		for x in e:
			top = maxf(top, x)
		loud.append(top)
		if top < 0.15:
			bad.append("%s is all but silent" % id)
		# speech before every mark back to the one before, quiet after it
		var from := 0.1
		for i in sentences:
			var sounding := 0
			for k in range(int(from / 0.02), mini(int(ends[i] / 0.02), e.size())):
				sounding += int(e[k] > top * 0.1)
			if sounding * 0.02 < 0.25 or e[mini(int((ends[i] - 0.10) / 0.02), e.size() - 1)] < top * 0.004:
				bad.append("%s: sentence %d is not there" % [id, i + 1])
			if i < sentences - 1:
				var hole := 0.0
				for k in range(int((ends[i] + 0.06) / 0.02), int((ends[i] + 0.20) / 0.02)):
					hole = maxf(hole, e[k])
				if hole > top * 0.12:
					bad.append("%s: no pause after sentence %d" % [id, i + 1])
			from = ends[i] + 0.1
		if absf(seconds - ends[-1]) > 0.5:
			bad.append("%s ends %.1f s after its last word" % [id, seconds - ends[-1]])
	check(bad.is_empty(), "%s: %d lines, each with all its sentences %s" % [lang, Lines.LINES.size(), "" if bad.is_empty() else bad])


## Every line right after every other, from the same machine and from another.
func _in_turn(lang: String) -> void:
	var u := Unit.new()
	var w := Unit.new()
	root.add_child(u)
	root.add_child(w)
	var cut: Array[String] = []
	var broken: Array[String] = []
	var said := 0
	for x: StringName in Lines.LINES:
		var rx := int(Lines.RANK.get(x, 1))
		var ends: Array = speech._marks[StringName(lang + "/" + x)]
		for y: StringName in Lines.LINES:
			var ry := int(Lines.RANK.get(y, 1))
			if x == y or ry == 3:
				continue
			hush()
			var t0: float = audio.voices.clock
			var whole: float = speech.speak(x, u)
			var promised: float = 0.0
			audio.voices.clock += 0.3
			promised = speech.speak(y, u if x.hash() % 2 else w)
			var at: float = audio.voices.clock
			var guard := 0
			while began.size() < 2 and promised > 0.0 and guard < 600:
				guard += 1
				audio.voices.clock += STEP
				speech.tick(STEP)
			if promised <= 0.0:
				continue
			said += 1
			if began.size() < 2:
				broken.append("%s after %s was promised and never said" % [y, x])
				continue
			var t: float = began[1][1] - t0
			if absf(began[1][1] + speech.length(y) - at - promised) > 0.1:
				broken.append("%s after %s took other than promised" % [y, x])
			if t < whole and not (ry == 2 and rx < 2):
				cut.append("%s by %s" % [x, y])
			elif t < whole:
				# contact: at a full stop, or after waiting as long as it can
				var full := false
				for e: float in ends:
					full = full or t >= e and t < e + 0.6
				if not full and t < 0.3:
					cut.append("%s by %s" % [x, y])
	check(cut.is_empty(), "%s: no line cuts another (%d pairs said) %s" % [lang, said, "" if cut.is_empty() else cut.slice(0, 8)])
	check(broken.is_empty(), "%s: what is promised is said, and takes as long as promised %s" % [lang, "" if broken.is_empty() else broken.slice(0, 8)])
	u.free()
	w.free()


func _urgent(lang: String) -> void:
	var u := Unit.new()
	root.add_child(u)
	hush()
	speech.speak(&"PIN_1", u)
	audio.voices.clock += 1.0
	speech.speak(&"PIN_2", u)
	speech.speak(&"CRITICAL", u)
	check(began.size() == 2 and began[1][0] == speech.text(&"CRITICAL"), "%s: damage is said at once" % lang)
	pass_time(12.0)
	check(began.size() == 2, "%s: and what waited behind it is forgotten" % lang)
	hush()
	var long: float = speech.speak(&"NOT_REPORTING", u)
	audio.voices.clock += 1.0
	speech.speak(&"SHAPE", u)
	u.alive = false
	events.machine_destroyed.emit(u)
	pass_time(1.0)
	check(speech.speaking() == 0.0 and speech.running() == 0 and long > 3.0, "%s: a destroyed unit falls silent" % lang)
	pass_time(8.0)
	check(began.size() == 1, "%s: and stays so" % lang)
	u.free()


## In real time, through the players: the language changed in the middle of a line, back and forth while files load.
func _switching() -> void:
	var u := Unit.new()
	root.add_child(u)
	audio.set_process(true)
	speech.stop()
	speech._streams.clear()
	speech.set_language(1)
	began.clear()
	var t0 := Time.get_ticks_msec()
	var first: float = speech.speak(&"ANOMALY", u)
	var second: float = speech.speak(&"SOUND", u)
	var player: AudioStreamPlayer3D = speech._players[0] if speech._said[0].end > 0.0 else speech._players[1]
	var stream := player.stream
	check(stream.resource_path.contains("/fi/"), "it speaks Finnish")
	await create_timer(0.6).timeout
	for i in 7:
		speech.set_language(i % 2)
	await create_timer(first - 1.1).timeout
	check(player.playing and player.stream == stream, "a change of language lets the line finish")
	check(began.size() == 1, "and the next one waits")
	var on := 0.0
	while began.size() < 2 and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	on = (Time.get_ticks_msec() - t0) * 0.001
	check(began.size() == 2 and on >= first and on < first + 1.0, "which begins %.1f s later (the first takes %.1f)" % [on, first])
	check(speech._players.any(func(p: AudioStreamPlayer3D) -> bool: return p.playing and p.stream.resource_path.contains("/en/SOUND")), "in the new language")
	check(second > first, "speak() counts the wait")
	speech.set_language(1)
	speech.stop()
	u.free()
	audio.set_process(false)


## Everything play() can be asked for exists.
func _bank() -> void:
	var bad: Array[String] = []
	for id: StringName in Bank.TABLE:
		if Bank.files(id).is_empty():
			bad.append("no file for %s" % id)
	for map: Dictionary in [Bank.ALIAS, Bank.STEP, Bank.BOLT, Bank.SKILLET, Bank.HAND, Bank.ITEM, Bank.UI]:
		for k: StringName in map:
			if not Bank.TABLE.has(map[k]):
				bad.append("%s leads to nothing" % k)
	# what the other modules ask for by name
	var re := RegEx.create_from_string("&\"play\", \\[&\"([\\w/]+)\"")
	for f in _scripts("res://"):
		for hit in re.search_all(FileAccess.get_file_as_string(f)):
			var n := StringName(hit.get_string(1))
			if not Bank.TABLE.has(Bank.ALIAS.get(n, n)):
				bad.append("%s asks for %s" % [f, n])
	check(bad.is_empty(), "every sound has its recording %s" % ["" if bad.is_empty() else bad])


func _scripts(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		if not d.begins_with("."):
			out.append_array(_scripts(dir.path_join(d)))
	return out
