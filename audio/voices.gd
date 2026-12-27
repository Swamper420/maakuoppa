extends Node3D
## Pooled one-shot voices with priorities, distance delay, occlusion. When all are busy the least important and
## quietest voice is taken. Nothing is created or loaded while playing.

const Bank := preload("res://audio/bank.gd")
const POOL := 20               # with the loops (loops.gd), speech and paper this makes 48
const FLAT := 4
const SOUND_SPEED := 319.0     # at -20 degrees
const AIR_CUTOFF := 4200.0     # snow and needles swallow treble
const AIR_DB := -30.0
const RAYS := 2                # occlusion tests per frame

var owner_audio: Node          # audio.gd
var ear := Vector3.ZERO
var has_ear := false
var clock := 0.0               # seconds, stands still while the game is paused
var stats := {played = 0, culled = 0, stolen = 0, dropped = 0, delayed = 0, occluded = 0}

var _sounds := {}              # id -> {def, streams, bag, recent}
var _pool: Array[AudioStreamPlayer3D] = []
var _meta: Array = []          # [id, priority, start, loudness at the ear, end, velocity or null]
var _flat: Array[AudioStreamPlayer] = []
var _flat_meta: Array = []
var _queue: Array = []         # [due, id, pos, db, pitch, velocity, occlusion]
var _moving := 0
var _rays := 0
var _rng := RandomNumberGenerator.new()
var _loader := Thread.new()


func setup() -> void:
	for id: StringName in Bank.TABLE:
		_sounds[id] = {def = Bank.TABLE[id], streams = [], bag = [], recent = []}
	for i in POOL:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.max_db = 3.0
		add_child(p)
		_pool.append(p)
		_meta.append([&"", 0, 0.0, -80.0, 0.0, null])
	for i in FLAT:
		var p := AudioStreamPlayer.new()
		p.process_mode = Node.PROCESS_MODE_ALWAYS if i < 2 else Node.PROCESS_MODE_INHERIT      # paper keeps rustling in the pause menu
		add_child(p)
		_flat.append(p)
		_flat_meta.append([0, 0.0])
	_loader.start(_load_all, Thread.PRIORITY_LOW)


func _exit_tree() -> void:
	if _loader.is_started():
		_loader.wait_to_finish()
	stop_all()


func loaded() -> bool:
	return not _loader.is_alive()


func _load_all() -> void:
	for id: StringName in _sounds:
		_load_one(id)


func _load_one(id: StringName) -> Array:
	var a := []
	for f in Bank.files(id):
		a.append(load(f))
	_sounds[id].streams = a          # one assignment, so the main thread may race this
	return a


func has(id: StringName) -> bool:
	return _sounds.has(id)


func streams(id: StringName) -> Array:
	var a: Array = _sounds[id].streams
	return a if not a.is_empty() else _load_one(id)


## Every take once per round, in random order.
func _pick(s: Dictionary, list: Array) -> AudioStream:
	var bag: Array = s.bag
	if bag.is_empty():
		for i in list.size():
			bag.append(i)
		bag.shuffle()
	return list[mini(bag.pop_back(), list.size() - 1)]


func _admit(s: Dictionary, pos: Vector3) -> bool:
	var rec: Array = s.recent
	while not rec.is_empty() and rec[0][0] < clock:
		rec.pop_front()
	if rec.size() >= int(s.def[6]):
		return false
	for r: Array in rec:
		if clock - r[2] < 0.028 and pos.distance_squared_to(r[1]) < 1.0:
			return false                 # the same fact reported twice
	return true


## Plays now, or as late as sound needs to get here. occlusion < 0: find out.
func play(id: StringName, pos: Vector3, db := 0.0, pitch := 1.0, vel: Variant = null, occlusion := -1.0) -> int:
	var s: Dictionary = _sounds[id]
	var def: Array = s.def
	if def[2] <= 0.0:
		return play_flat(id, db, pitch)
	if not has_ear:
		return -1
	var dist := ear.distance_to(pos)
	if dist > def[3] or def[1] + db + 20.0 * log(def[2] / maxf(dist, def[2])) / log(10.0) < -44.0:
		stats.culled += 1
		return -1
	if dist > 14.0 and def[0] == Bank.W and _queue.size() < 64:
		_queue.append([clock + dist / SOUND_SPEED, id, pos, db, pitch, vel, occlusion])
		stats.delayed += 1
		return -1
	return _start(id, pos, db, pitch, vel, occlusion)


## In a moment, wherever it is heard from.
func later(seconds: float, id: StringName, pos: Vector3, db := 0.0, pitch := 1.0) -> void:
	if _queue.size() < 64:
		_queue.append([clock + seconds, id, pos, db, pitch, null, -1.0])


## Seconds since this sound last started.
func since(id: StringName) -> float:
	return clock - float(_sounds[id].get("last", -100.0))


func _start(id: StringName, pos: Vector3, db: float, pitch: float, vel: Variant, occlusion: float) -> int:
	var s: Dictionary = _sounds[id]
	var def: Array = s.def
	if not _admit(s, pos):
		stats.dropped += 1
		return -1
	var list := streams(id)
	if list.is_empty():
		return -1
	var dist := ear.distance_to(pos)
	db += def[1]
	var heard := db + 20.0 * log(def[2] / maxf(dist, def[2])) / log(10.0)
	var v := _free_voice(def[4], heard)
	if v < 0:
		stats.dropped += 1
		return -1
	if occlusion < 0.0:
		occlusion = 0.0
		if def[0] == Bank.W and dist > 6.0 and def[4] >= 2 and _rays < RAYS:
			occlusion = blocked(pos)
	if occlusion > 0.5:
		stats.occluded += 1
	pitch = clampf(pitch * (1.0 + _rng.randf_range(-def[5], def[5])), 0.25, 3.0)
	var p := _pool[v]
	var st := _pick(s, list)
	p.stream = st
	p.bus = owner_audio.bus_for(def[0], pos, dist)
	p.unit_size = def[2]
	p.max_distance = def[3]
	p.attenuation_filter_cutoff_hz = lerpf(AIR_CUTOFF, 1000.0, occlusion)
	p.attenuation_filter_db = AIR_DB - 16.0 * occlusion
	p.panning_strength = 0.55 if def[0] == Bank.B else 1.0
	p.volume_db = db - 5.0 * occlusion
	p.pitch_scale = pitch
	p.global_position = pos
	p.play()
	var end := clock + st.get_length() / pitch
	_meta[v] = [id, def[4], clock, heard, end, vel]
	if vel != null:
		_moving += 1
	s.recent.append([end, pos, clock])
	s.last = clock
	stats.played += 1
	owner_audio.sounded(id, def, pos, dist)
	return v


func play_flat(id: StringName, db := 0.0, pitch := 1.0) -> int:
	var s: Dictionary = _sounds[id]
	var def: Array = s.def
	var list := streams(id)
	if list.is_empty():
		return -1
	# two voices for paper, two for the body
	var from := 0 if def[0] == Bank.U else 2
	var v := from if not _flat[from].playing or _flat[from + 1].playing and _flat_meta[from][1] < _flat_meta[from + 1][1] else from + 1
	var p := _flat[v]
	p.stream = _pick(s, list)
	p.bus = &"UI" if def[0] == Bank.U else &"Body"
	p.volume_db = db + def[1]
	p.pitch_scale = clampf(pitch * (1.0 + _rng.randf_range(-def[5], def[5])), 0.25, 3.0)
	p.play()
	_flat_meta[v] = [def[4], Time.get_ticks_msec() * 0.001]
	stats.played += 1
	return v


func _free_voice(priority: int, loud: float) -> int:
	var worst := -1
	var score := INF
	for i in POOL:
		var m: Array = _meta[i]
		if m[4] <= clock or not _pool[i].playing:
			return i
		var sc: float = m[1] * 12.0 + m[3] - (clock - m[2]) * 12.0
		if sc < score:
			score = sc
			worst = i
	if priority * 12.0 + loud > score:
		stats.stolen += 1
		return worst
	return -1


## 0 open .. 1 behind terrain, rock or walls. Sound goes round a trunk, so a second look past the side counts too.
func blocked(pos: Vector3) -> float:
	if Game.world == null or not Game.world.has_method("sight"):
		return 0.0
	_rays += 1
	var to := pos + Vector3(0, 0.6, 0)
	var a := float(Game.world.sight(ear, to))
	if a < 0.6:
		var side := (to - ear).cross(Vector3.UP).normalized() * 1.4
		a = maxf(a, float(Game.world.sight(ear + side * 0.5, to + side + Vector3(0, 1.0, 0))))
	return clampf(1.0 - a, 0.0, 1.0)


func tick(delta: float) -> void:
	clock += delta
	_rays = 0
	var i := 0
	while i < _queue.size():
		var q: Array = _queue[i]
		if q[0] <= clock:
			_queue.remove_at(i)
			_start(q[1], q[2], q[3], q[4], q[5], q[6])
		else:
			i += 1
	if _moving > 0:
		_moving = 0
		for k in POOL:
			var m: Array = _meta[k]
			if m[5] != null and m[4] > clock:
				_moving += 1
				_pool[k].global_position += m[5] * delta


func stop_all() -> void:
	_queue.clear()
	for p in _pool:
		p.stop()
	_flat[2].stop()
	_flat[3].stop()


func active() -> int:
	var n := 0
	for p in _pool:
		n += int(p.playing)
	for p in _flat:
		n += int(p.playing)
	return n
