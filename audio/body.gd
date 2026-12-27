extends Node3D
## Pekka as he hears himself: breath, blood, teeth, food. Louder the less there is to hear outside.

const Bank := preload("res://audio/bank.gd")
const Loop := preload("res://audio/loop_voice.gd")

var a: Node3D
var v: Node3D
var alarm := 0.0               # eased Machines.threat()

var _blood: Loop
var _room: Loop
var _watch: Loop
var _beat := 1.0
var _teeth := 0.0
var _swallow := -1.0
var _chew_at := -10.0
var _roared := {}              # machine id -> true
var _core := 37.0
var _work := 0.0
var _still := 0.0


func setup() -> void:
	_blood = Loop.new(self, Bank.loop("blood"), &"Body")
	_blood.rise = 1.2
	_blood.fall = 0.8
	_room = Loop.new(self, Bank.loop("dugout_room"), &"Near")
	_room.rise = 3.0
	_watch = Loop.new(self, Bank.loop("watch"), &"Near")
	_watch.rise = 0.5


func connect_events() -> void:
	Events.breath.connect(_on_breath)
	Events.shivered.connect(func(amount: float) -> void: teeth(amount * 0.7))
	Events.ate.connect(_on_ate)
	Events.player_hurt.connect(_on_hurt)
	Events.player_down.connect(_on_down)
	Events.frostbite.connect(func(_part: StringName, stage: int) -> void:
		if stage >= 2:
			v.play(&"pekka/in_cold", _mouth(), 2.0))
	Events.buried_changed.connect(func(amount: float) -> void:
		if amount > 0.05:
			v.play(&"snow/pack", v.ear - Vector3(0, 0.3, 0), lerpf(-8.0, 0.0, amount)))


func _mouth() -> Vector3:
	return v.ear + a.look * 0.12 - Vector3(0, 0.09, 0)


func _on_breath(phase: StringName, effort: float, pos: Vector3, muffled: float) -> void:
	var way := "in" if phase == &"in" else "out"
	var kind := ""
	var pitch := 1.0
	var db := lerpf(-9.0, 1.0, clampf(effort, 0.0, 1.0))
	if muffled > 0.5:
		kind = "_twig"
		db = lerpf(-5.0, 1.0, effort)
	elif effort > 0.55:
		kind = "_hard"
		pitch = lerpf(0.95, 1.12, (effort - 0.55) / 0.45)
	elif _core < 35.4:
		kind = "_cold"
		db += 2.0
	# with snow over the ears one's own breath is all there is
	db += 4.0 * a.buried + (2.0 if a.inside else 0.0) - 4.0 * a.cold
	v.play(StringName("pekka/" + way + kind), pos, db, pitch)


func teeth(amount: float) -> void:
	if _teeth > 0.0:
		return
	_teeth = randf_range(1.1, 1.9)
	v.play(&"pekka/teeth", _mouth(), lerpf(-9.0, 1.0, clampf(amount, 0.0, 1.0)), randf_range(0.95, 1.05))


func chew(kind: StringName, pos := Vector3.INF) -> void:
	_chew_at = v.clock
	var at := _mouth() if pos == Vector3.INF else pos
	v.play(&"pekka/chew_moss" if kind in [&"sammal", &"ration"] else &"pekka/chew_berry", at)


func _on_ate(kind: StringName, _kcal: float) -> void:
	if v.clock - _chew_at > 2.5:
		v.play(&"pekka/chew_moss" if kind in [&"sammal", &"ration"] else &"pekka/chew_berry", _mouth())
		_swallow = randf_range(2.6, 3.0)
	else:
		_swallow = randf_range(0.55, 0.85)


func _on_hurt(amount: float, kind: StringName, from: Vector3) -> void:
	if kind == &"cold":
		return
	if kind == &"shock":
		v.play(&"machine/arc", v.ear + (from - v.ear).limit_length(0.6), 2.0)
	elif kind == &"blow":
		v.play(&"snow/body", v.ear - Vector3(0, 0.6, 0), -4.0)
	v.play(&"pekka/pain", _mouth(), lerpf(-7.0, 1.0, clampf(amount * 2.0, 0.0, 1.0)))


func _on_down(reason: StringName) -> void:
	v.play(&"snow/body", v.ear - Vector3(0, 0.9, 0), -3.0 if reason == &"cold" else 0.0)
	v.play(&"pekka/out_cold" if reason == &"cold" else &"pekka/pain", _mouth(), 0.0, 0.92)


## Ten times a second.
func slow(dt: float) -> void:
	var p := Game.player
	var b: Variant = p.get("body") if p else null
	if b is Object:
		_core = float(b.get("core")) if b.get("core") != null else 37.0
		_work = float(b.get("exertion")) if b.get("exertion") != null else 0.0
	_still = float(Game.ask(p, &"stillness", [], 0.0))
	var t := clampf(float(Game.ask(Game.machines, &"threat", [], 0.0)), 0.0, 1.0) if Game.playing() else 0.0
	alarm = lerpf(alarm, t, 0.12 if t > alarm else 0.02)
	_teeth -= dt
	if _swallow > 0.0:
		_swallow -= dt
		if _swallow <= 0.0:
			v.play(&"pekka/swallow", _mouth())
	_charge()


func _alive() -> bool:
	return Game.playing() and Game.player != null and Game.player.get("alive") != false and Game.player.has_method("stillness")


## How loud the blood is, 0..1: fear most, then snow in the ears, then cold and work.
func _pulse() -> float:
	return clampf(maxf(alarm * 1.1, 0.55 * a.buried + 0.3 * float(a.inside) * a.sealed) * (0.55 + 0.45 * _still) + 0.45 * smoothstep(0.55, 1.0, _work) + 0.35 * clampf((35.0 - _core) / 2.0, 0.0, 1.0), 0.0, 1.0)


func tick(delta: float) -> void:
	var on := _alive()
	_blood.want = -80.0 if not on else lerpf(-34.0, 2.0, sqrt(clampf(0.75 * a.buried + 0.3 * alarm + 0.4 * a.cold, 0.0, 1.0)))
	_room.want = lerpf(-14.0, 0.0, a.sealed) if a.inside and on else -80.0
	_watch.want = -6.0 if a.inside and on and _still > 0.8 and alarm < 0.5 else -80.0
	_blood.tick(delta)
	_room.tick(delta)
	_watch.tick(delta)
	if on:
		# 52 a minute at rest, 165 hunted at a run, slowing again when the body starts to give up
		var bpm: float = (52.0 + 75.0 * maxf(alarm, _work) + 38.0 * minf(alarm, _work)) * lerpf(1.0, 0.62, clampf((34.0 - _core) / 3.0, 0.0, 1.0))
		_beat -= delta * bpm / 60.0
		if _beat <= 0.0:
			_beat += 1.0
			var p := _pulse()
			if p > 0.06:
				v.play_flat(&"pekka/heart", lerpf(-22.0, 3.0, pow(p, 0.6)), lerpf(0.95, 1.12, clampf((bpm - 50.0) / 110.0, 0.0, 1.0)))


## The one time he raises his voice: running at a fallen machine with the skillet in his hand.
func _charge() -> void:
	if not _alive():
		return
	var p := Game.player
	var vel: Variant = p.get("velocity")
	if not vel is Vector3 or (vel as Vector3).length() < 2.2:
		return
	var armed := false
	for i in 2:
		var it: Variant = Game.ask(p, &"held", [i], null)
		armed = armed or it is Node and it.get("kind") == &"skillet"
	if not armed:
		return
	for m: Node3D in Game.ask(Game.machines, &"all", [], []):
		if m.get("kind") == &"drone" or not m.get("alive") or not m.get("downed"):
			continue
		var d: Vector3 = m.global_position - v.ear
		if d.length() < 9.0 and d.normalized().dot((vel as Vector3).normalized()) > 0.6 and not _roared.has(m.get_instance_id()):
			_roared[m.get_instance_id()] = true
			v.play(&"pekka/roar", _mouth())
			return


func forgive(m: Node3D) -> void:      # it stood up again: he may shout again
	_roared.erase(m.get_instance_id())


func running() -> int:
	return int(_blood.player.playing) + int(_room.player.playing) + int(_watch.player.playing)
