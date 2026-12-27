extends RefCounted
## One sound that runs on: eases towards a wanted level and pitch, starts by itself when audible and stops when not.

const SILENT := -52.0

var player: Node                      # AudioStreamPlayer or AudioStreamPlayer3D
var want := -80.0                     # dB
var pitch := 1.0
var rise := 6.0                       # per second, how quickly it follows
var fall := 3.0
var _db := -80.0
var _pitch := 1.0
var _offset := -1.0


func _init(parent: Node, stream: AudioStream, bus: StringName, spatial := false, size := 1.0, reach := 40.0) -> void:
	if spatial:
		var p := AudioStreamPlayer3D.new()
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.unit_size = size
		p.max_distance = reach
		p.max_db = 3.0
		p.attenuation_filter_cutoff_hz = 4200.0
		p.attenuation_filter_db = -30.0
		player = p
	else:
		player = AudioStreamPlayer.new()
	player.stream = stream
	player.bus = bus
	player.volume_db = -80.0
	parent.add_child(player)


func tick(delta: float) -> void:
	if want <= SILENT and _db <= SILENT:
		if player.playing:
			player.stop()
		_db = -80.0
		return
	if not player.playing:
		_db = maxf(_db, SILENT)
		_pitch = pitch
		player.pitch_scale = clampf(_pitch, 0.1, 4.0)
		player.play(randf() * player.stream.get_length() if _offset < 0.0 and player.stream else 0.0)
	var k := 1.0 - exp(-delta * (rise if want > _db else fall))
	_db = lerpf(_db, maxf(want, -80.0), k)
	_pitch = lerpf(_pitch, pitch, 1.0 - exp(-delta * 7.0))
	player.volume_db = _db
	player.pitch_scale = clampf(_pitch, 0.1, 4.0)


func level() -> float:
	return _db


func cut() -> void:
	want = -80.0
	_db = -80.0
	player.stop()


## Occlusion for a positional loop, 0..1.
func occlude(o: float) -> void:
	player.attenuation_filter_cutoff_hz = lerpf(4200.0, 900.0, o)
	player.attenuation_filter_db = -30.0 - 18.0 * o
