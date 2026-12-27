extends Node3D
## The Mattaaja-3000 under load. Events.bow_strain arrives at about 15 Hz; between the reports the creak, the
## string and single fibres of the ski run as a model of strain and of how fast it changes.

const Bank := preload("res://audio/bank.gd")
const Loop := preload("res://audio/loop_voice.gd")

var a: Node3D
var v: Node3D
var strain := 0.0
var rate := 0.0                # strain per second, smoothed
var pos := Vector3.ZERO

var _creak: Loop
var _string: Loop
var _quiet := 1.0              # seconds since the last report
var _tick := 0.0
var _effort := 0.0


func setup() -> void:
	_creak = Loop.new(self, Bank.loop("bow_creak"), &"Near", true, 1.2, 20.0)
	_string = Loop.new(self, Bank.loop("bow_string"), &"Near", true, 1.2, 12.0)
	for l: Loop in [_creak, _string]:
		l.rise = 22.0
		l.fall = 12.0


func connect_events() -> void:
	Events.bow_strain.connect(_on_strain)
	Events.bow_latched.connect(func(p: Vector3) -> void:
		v.play(&"bow/latch", p)
		stop())
	Events.bow_dry_fire.connect(func(p: Vector3) -> void:
		v.play(&"bow/dry", p)
		stop())
	Events.bow_snapped.connect(func(p: Vector3) -> void:
		v.play(&"bow/split", p)
		stop())
	Events.bolt_seated.connect(func(p: Vector3) -> void: v.play(&"bow/seat", p))


func _on_strain(amount: float, p: Vector3) -> void:
	var dt := clampf(_quiet, 0.02, 0.25)
	if _quiet > 0.4:
		strain = amount
		rate = 0.4
	rate = lerpf(rate, (amount - strain) / dt, 0.5)
	strain = amount
	pos = p
	_quiet = 0.0


func tick(delta: float) -> void:
	_quiet += delta
	if _quiet > 0.22 and strain > 0.0:
		strain = 0.0
		rate = 0.0
		_creak.want = -80.0
		_string.want = -80.0
	if strain > 0.0:
		_creak.player.global_position = pos
		_string.player.global_position = pos
		var moving := clampf(absf(rate) / 0.9, 0.0, 1.0)
		var bent := clampf(strain, 0.0, 1.1)
		# sliding laminations sing while they move; held still the wood only settles, unless it is near its end
		var over := clampf((bent - 0.88) / 0.22, 0.0, 1.0)
		var level := pow(bent, 1.4) * (0.22 + 0.78 * moving) + over * 0.6
		_creak.want = linear_to_db(maxf(level, 0.0005)) + 2.0
		_creak.pitch = lerpf(0.78, 1.32, bent) * (0.9 + 0.2 * moving) + over * 0.12
		_string.want = linear_to_db(maxf(bent * bent * (0.12 + 0.88 * moving), 0.0005))
		_string.pitch = lerpf(0.8, 1.3, bent)
		_tick -= delta * (0.4 + 5.0 * bent * bent * moving + 13.0 * over)
		if _tick <= 0.0:
			_tick = randf_range(0.5, 1.6)
			v.play(&"bow/tick", pos, lerpf(-14.0, 1.0, clampf(bent * 0.7 + over * 0.5, 0.0, 1.0)), lerpf(1.15, 0.85, bent))
		_effort -= delta
		if _effort <= 0.0 and bent > 0.55 and moving > 0.3:
			_effort = 2.6
			v.play(&"pekka/effort", v.ear - Vector3(0, 0.1, 0), lerpf(-8.0, 0.0, bent))
	_creak.tick(delta)
	_string.tick(delta)


func stop() -> void:
	strain = 0.0
	rate = 0.0
	_quiet = 1.0
	_creak.want = -80.0
	_string.want = -80.0


func running() -> int:
	return int(_creak.player.playing) + int(_string.player.playing)
