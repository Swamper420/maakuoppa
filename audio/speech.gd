extends Node3D
## The Directorate. Lines are baked per language from machines/lines.gd by tools/bake_voices.py into
## voice/<en|fi>/<ID>.ogg. A line without a recording is still shown and still takes its time.
##
## A line that has begun is finished. What comes meanwhile waits its turn if that is soon enough to still be true, or is
## never said at all; one line waits at most. Ranks (Lines.RANK) decide:
##   0 routine   waits a moment   1 observations   wait a little   2 contact and the pin   wait for contact and the pin, but
##   end anything lesser at its next full stop   3 damage to the unit itself   at once, in the middle of a word
## A destroyed unit loses its voice. All times come from the length of the recording in the language that is spoken.

const DIR := "res://audio/voice/"
const LINES := "res://machines/lines.gd"
const MARKS := "res://audio/voice_marks.gd"
const LANG := ["en", "fi"]
const CHANNELS := 2
const PATIENCE := [1.5, 4.5, 6.0, 6.0]        # seconds a line of this rank may wait and still be worth saying
const FULL_STOP := 2.5         # contact waits this long for the end of a lesser sentence, no longer
const GAP := 0.35              # between two lines
const DYING := 0.45

var a: Node3D
var v: Node3D
var language := "en"

var _table := {}
var _rank := {}
var _marks := {}
var _streams := {}             # "en/ID" -> AudioStream
var _mutex := Mutex.new()
var _said: Array[Dictionary] = []   # per channel {source, line, rank, key, start, end, block, dying}
var _next := {}                # {line, source, rank, until}
var _players: Array[AudioStreamPlayer3D] = []
var _loader: Thread
var _look := 0


func setup() -> void:
	if ResourceLoader.exists(LINES):
		var s: GDScript = load(LINES)
		if s:
			_table = s.get_script_constant_map().get("LINES", {})
			_rank = s.get_script_constant_map().get("RANK", {})
	if ResourceLoader.exists(MARKS):
		_marks = (load(MARKS) as GDScript).get_script_constant_map().get("ENDS", {})
	for i in CHANNELS:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = 7.0
		p.max_distance = 170.0
		p.max_db = 3.0
		p.attenuation_filter_cutoff_hz = 3600.0
		p.attenuation_filter_db = -24.0
		p.bus = &"Speech"
		add_child(p)
		_players.append(p)
		_said.append({source = null, line = &"", rank = 0, key = "", start = 0.0, end = -1.0, block = 0.0, dying = -1.0})
	Events.machine_destroyed.connect(silence)


func _exit_tree() -> void:
	if _loader:
		_loader.wait_to_finish()
		_loader = null
	_mutex.lock()
	_streams.clear()
	_mutex.unlock()
	stop()


## Live. A line under way is finished in the language it began in, the next one is spoken in the new one.
func set_language(i: int) -> void:
	language = LANG[clampi(i, 0, 1)]
	if _loader:
		_loader.wait_to_finish()
		_loader = null
	_loader = Thread.new()
	_loader.start(_load_language.bind(language), Thread.PRIORITY_LOW)


func _load_language(lang: String) -> void:
	for id: StringName in _table:
		if lang != language:
			return                    # changed his mind; what is missing is loaded when it is said
		_fetch(lang, id)


func _fetch(lang: String, id: StringName) -> AudioStream:
	var k := lang + "/" + String(id)
	_mutex.lock()
	if _streams.has(k):
		var cached: AudioStream = _streams[k]
		_mutex.unlock()
		return cached
	_mutex.unlock()
	var path := DIR + k + ".ogg"
	var stream: AudioStream = load(path) if ResourceLoader.exists(path) else null
	if stream == null:
		push_warning("audio: no recording of %s" % k)
		return null
	_mutex.lock()
	if not _streams.has(k):
		_streams[k] = stream
	var out: AudioStream = _streams[k]
	_mutex.unlock()
	return out


## Captions and notebook speak English like the rest of the interface, whatever the machines speak.
func text(line: StringName) -> String:
	var l: Variant = _table.get(line)
	return String(l.get("en", "")) if l is Dictionary else String(line).capitalize()


func length(line: StringName) -> float:
	var s := _fetch(language, line)
	return s.get_length() if s else 1.0 + text(line).length() * 0.065


## Seconds until the line is over, a wait before it included; 0 when it will not be said.
func speak(line: StringName, source: Node3D) -> float:
	if source == null or not is_instance_valid(source) or not source.is_inside_tree():
		return 0.0
	var rank := int(_rank.get(line, 1))
	var own := {}
	var free_at: float = v.clock           # when nobody speaks any more
	for s in _said:
		if s.end > v.clock:
			free_at = maxf(free_at, s.end + GAP)
			if is_same(s.source, source):
				own = s
	if not own.is_empty() and own.line == line and own.dying < 0.0:
		return own.end - v.clock             # it is saying just that
	if rank >= 3 and (own.is_empty() or own.rank < 3):
		if not _next.is_empty() and is_same(_next.source, source):
			_next = {}                         # overtaken by events
		return _begin(line, source, rank)
	if free_at <= v.clock and _next.is_empty():
		return _begin(line, source, rank)
	# somebody is speaking
	if not _next.is_empty() and not (rank > _next.rank or rank == _next.rank and is_same(_next.source, source)):
		return 0.0
	if rank == 2:
		free_at = v.clock
		for s in _said:
			if s.end > v.clock:
				free_at = maxf(free_at, (_full_stop(s) if s.rank < 2 else s.end) + GAP)
	if free_at - v.clock > PATIENCE[rank]:
		return 0.0
	if rank == 2:
		for s in _said:
			if s.end > v.clock and s.rank < 2:
				s.end = _full_stop(s)
	_next = {line = line, source = source, rank = rank, until = v.clock + PATIENCE[rank] + 0.5}
	return free_at - v.clock + length(line)


## Where this one can be stopped without breaking a sentence, or now if that is too far off.
func _full_stop(s: Dictionary) -> float:
	for t: float in _marks.get(StringName(s.key), []):
		var at: float = s.start + t + 0.05
		if at >= v.clock:          # the end of the sentence it is in
			return minf(at, s.end) if at - v.clock <= FULL_STOP else v.clock
	return s.end


func _begin(line: StringName, source: Node3D, rank: int) -> float:
	var c := 0
	for i in CHANNELS:
		if is_same(_said[i].source, source) and _said[i].end > v.clock:
			c = i
			break
		if _said[i].end < _said[c].end:
			c = i
	var seconds := length(line)
	_said[c] = {source = source, line = line, rank = rank, key = language + "/" + String(line), start = v.clock, end = v.clock + seconds, block = 0.0, dying = -1.0}
	var p := _players[c]
	var s := _fetch(language, line)
	if s:
		p.stream = s
		p.pitch_scale = 1.0
		_place(c, 1.0)
		p.play()
	else:
		p.stop()
	Events.caption.emit(text(line), &"directorate", seconds + 0.6)
	return seconds


func _place(c: int, ease: float) -> void:
	var s := _said[c]
	if is_instance_valid(s.source) and (s.source as Node3D).is_inside_tree() and s.source.get("active") != false:      # one that has left ends its line where it was
		_players[c].global_position = s.source.global_position + Vector3(0, 0.0 if s.source.get("kind") == &"drone" else 1.55, 0)
	s.block = lerpf(s.block, v.blocked(_players[c].global_position), ease)
	_players[c].attenuation_filter_cutoff_hz = lerpf(3600.0, 1100.0, s.block)
	_players[c].volume_db = -4.0 * s.block


func tick(_delta: float) -> void:
	_look += 1
	var busy := false
	for c in CHANNELS:
		var s := _said[c]
		if s.dying >= 0.0:
			var k := clampf((v.clock - s.dying) / DYING, 0.0, 1.0)
			_players[c].pitch_scale = lerpf(1.0, 0.45, k)
			_players[c].volume_db = -4.0 * s.block - 30.0 * k * k
		elif _players[c].playing and _look % 6 == c:
			_place(c, 0.3)
		if s.end > v.clock:
			busy = true
		elif s.source != null:
			if v.clock - s.start < _whole(s) - 0.1:
				_players[c].stop()             # ended early, on purpose
			s.source = null
	if _next.is_empty():
		return
	var who: Variant = _next.source
	if v.clock > _next.until or not is_instance_valid(who) or not (who as Node3D).is_inside_tree() or who.get("alive") == false or who.get("active") == false:
		_next = {}
	elif not busy:
		var last := -100.0
		for s in _said:
			last = maxf(last, s.end)
		if v.clock >= last + GAP:
			var n := _next
			_next = {}
			_begin(n.line, n.source, n.rank)


func _whole(s: Dictionary) -> float:
	var r: AudioStream = _streams.get(s.key)
	return r.get_length() if r else s.end - s.start


## Seconds left of what this one is saying now, 0 when it is silent. Without a source: anyone.
func speaking(source: Node3D = null) -> float:
	var left := 0.0
	for s in _said:
		if source == null or is_same(s.source, source):
			left = maxf(left, s.end - v.clock)
	return left


## Its voice runs down with the rest of it.
func silence(source: Node3D) -> void:
	if not _next.is_empty() and is_same(_next.source, source):
		_next = {}
	for s in _said:
		if is_same(s.source, source) and s.end > v.clock and s.dying < 0.0:
			s.dying = v.clock
			s.end = minf(s.end, v.clock + DYING)


func stop() -> void:
	_next = {}
	for i in _players.size():
		_players[i].stop()
		_said[i].end = -1.0
		_said[i].source = null


func running() -> int:
	return int(_players[0].playing) + int(_players[1].playing)
