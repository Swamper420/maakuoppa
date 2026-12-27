extends Node3D
## The Directorate. Lines are baked per language from machines/lines.gd by tools/bake_voices.py into
## voice/<en|fi>/<ID>.ogg. A line without a recording is still shown and still takes its time.

const DIR := "res://audio/voice/"
const LINES := "res://machines/lines.gd"
const LANG := ["en", "fi"]
const CHANNELS := 2

var a: Node3D
var v: Node3D
var language := "en"

var _table := {}
var _streams := {}             # "en/ID" -> AudioStream
var _mutex := Mutex.new()
var _said: Array = []          # per channel [source, line, end]
var _players: Array[AudioStreamPlayer3D] = []
var _loader: Thread
var _look := 0


func setup() -> void:
	if ResourceLoader.exists(LINES):
		var s: GDScript = load(LINES)
		if s:
			_table = s.get_script_constant_map().get("LINES", {})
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
		_said.append([null, &"", 0.0, 0.0])


func _exit_tree() -> void:
	if _loader:
		_loader.wait_to_finish()
		_loader = null
	_mutex.lock()
	_streams.clear()
	_mutex.unlock()
	stop()


func set_language(i: int) -> void:
	language = LANG[clampi(i, 0, 1)]
	if _loader:
		_loader.wait_to_finish()
		_loader = null
	_loader = Thread.new()
	_loader.start(_load_language.bind(language), Thread.PRIORITY_LOW)


func _load_language(lang: String) -> void:
	for id: StringName in _table:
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


func speak(line: StringName, source: Node3D) -> float:
	if source == null or not is_instance_valid(source) or not source.is_inside_tree():
		return 0.0
	var words := text(line)
	var s := _fetch(language, line)
	var seconds := s.get_length() if s else 1.0 + words.length() * 0.065
	var c := 0
	for i in CHANNELS:
		if _said[i][0] == source or not _players[i].playing:
			c = i
			break
		if _said[i][2] < _said[c][2]:
			c = i
	_said[c] = [source, line, v.clock + seconds, 0.0]
	var p := _players[c]
	if s:
		p.stream = s
		_place(c, 1.0)
		p.play()
	Events.caption.emit(words, &"directorate", seconds + 0.6)
	return seconds


func _place(c: int, ease: float) -> void:
	var m: Variant = _said[c][0]
	if not is_instance_valid(m) or not (m as Node3D).is_inside_tree():
		return
	var pos: Vector3 = m.global_position + Vector3(0, 0.0 if m.get("kind") == &"drone" else 1.55, 0)
	_players[c].global_position = pos
	_said[c][3] = lerpf(_said[c][3], v.blocked(pos), ease)
	_players[c].attenuation_filter_cutoff_hz = lerpf(3600.0, 1100.0, _said[c][3])
	_players[c].volume_db = -4.0 * _said[c][3]


func tick(_delta: float) -> void:
	_look += 1
	for c in CHANNELS:
		if _players[c].playing and _look % 6 == c:
			_place(c, 0.3)


func stop() -> void:
	for p in _players:
		p.stop()


func running() -> int:
	return int(_players[0].playing) + int(_players[1].playing)
