extends Node3D
## Drones and Hunter-Killers. Rotors with Doppler, a hunter's hum, its lidar and its oil run as loops on the nearest
## units; steps, joints, falls and repairs come from Events. All of it even and exact, which is what is wrong with it.

const Bank := preload("res://audio/bank.gd")
const Loop := preload("res://audio/loop_voice.gd")
const DRONES := 3
const WHINES := 2
const ROTOR := {&"patrol": 1.0, &"scan": 0.94, &"suspicious": 0.97, &"track": 1.13, &"falling": 0.8}


## Loops that follow one unit.
class Slot:
	var unit: Node3D
	var id := 0
	var loops: Array[Loop] = []
	var block := 0.0
	var was := Vector3.INF
	var closing := 0.0          # m/s towards the listener


var a: Node3D
var v: Node3D

var _rotors: Array[Slot] = []
var _idles: Array[Slot] = []
var _lidar: Slot
var _oils: Array[Slot] = []
var _state := {}               # id -> state
var _sweeping := {}            # id -> true
var _down := {}                # id -> clock when it was cut
var _wrecks: Array = []        # [node, clock of death, seconds to the next tick, position]
var _primed: Array = []        # [clock, node]
var _round := 0
var _report := 2.0


func setup() -> void:
	for i in DRONES:
		var s := Slot.new()
		s.loops.append(Loop.new(self, Bank.loop("drone_rotor"), &"World", true, 14.0, 430.0))
		if i < WHINES:
			s.loops.append(Loop.new(self, Bank.loop("drone_whine"), &"World", true, 7.0, 170.0))
		_rotors.append(s)
	for i in 2:
		_idles.append(_slot("hunter_idle", 2.2, 45.0))
		_oils.append(_slot("oil", 3.5, 70.0))
	_lidar = _slot("lidar", 3.2, 55.0)


func _slot(loop: String, size: float, reach: float) -> Slot:
	var s := Slot.new()
	s.loops.append(Loop.new(self, Bank.loop(loop), &"World", true, size, reach))
	return s


func connect_events() -> void:
	Events.machine_step.connect(_on_step)
	Events.machine_state.connect(_on_state)
	Events.machine_hit.connect(_on_hit)
	Events.machine_down.connect(_on_down)
	Events.machine_rebooted.connect(_on_reboot)
	Events.machine_destroyed.connect(_on_destroyed)
	Events.machine_salvaged.connect(func(m: Node3D, _k: StringName) -> void:
		if v.since(&"machine/salvage") > 0.2:
			v.play(&"machine/salvage", _at(m, 0.5)))
	Events.lidar_sweep.connect(func(m: Node3D, on: bool) -> void:
		if on: _sweeping[m.get_instance_id()] = true
		else: _sweeping.erase(m.get_instance_id()))
	Events.spotlight.connect(func(m: Node3D, on: bool) -> void: v.play(&"machine/lamp", _at(m, 0.0), 0.0 if on else -7.0, 1.0 if on else 0.86))


func _at(m: Node3D, up: float) -> Vector3:
	return m.global_position + Vector3(0, up, 0)


func clear() -> void:
	for s: Slot in _rotors + _idles + _oils + [_lidar]:
		s.unit = null
		s.id = 0
		for l in s.loops:
			l.cut()
	_state.clear()
	_sweeping.clear()
	_down.clear()
	_wrecks.clear()
	_primed.clear()


# ---------------------------------------------------------------- facts

func _on_step(m: Node3D, pos: Vector3, weight: float) -> void:
	var d := pos.distance_to(v.ear)
	var db := lerpf(-5.0, 1.0, clampf(weight, 0.0, 1.0))
	if a.inside and _over_roof(pos):
		v.play(&"machine/step_roof", Vector3(pos.x, maxf(pos.y, v.ear.y + 0.8), pos.z), db + 1.0)
		v.later(randf_range(0.05, 0.2), &"dugout/groan", Vector3(pos.x, v.ear.y + 0.5, pos.z), randf_range(-6.0, 0.0))
		if randf() < 0.75:
			v.later(randf_range(0.15, 0.7), &"dugout/soil", Vector3(lerpf(v.ear.x, pos.x, 0.5), v.ear.y + 0.4, lerpf(v.ear.z, pos.z, 0.5)), randf_range(-7.0, 0.0))
		return
	var ice := StringName(Game.ask(Game.world, &"surface_at", [pos], &"snow")) == &"ice" if d < 260.0 else false
	v.play(&"machine/step_ice" if ice else &"machine/step", pos, db)
	if d < 45.0:
		v.later(d / 319.0 + 0.14, &"machine/servo", pos + Vector3(0, 0.9, 0), db - 2.0)
	# with an ear in the snow, or under it, the ground tells more than the air
	if d < 70.0 and (a.buried > 0.4 or a.inside):
		v.play(&"machine/step_ground", pos, db + 3.0 * a.buried)


func _over_roof(pos: Vector3) -> bool:
	return bool(Game.ask(Game.camp, &"inside", [Vector3(pos.x, v.ear.y, pos.z)], false))


func _on_state(m: Node3D, state: StringName, _previous: StringName) -> void:
	_state[m.get_instance_id()] = state
	if m.get("kind") == &"drone":
		if state in [&"suspicious", &"track", &"scan"]:
			v.play(&"machine/servo_small", _at(m, -0.2), 2.0, 1.15)
	elif state in [&"suspicious", &"search", &"attack"]:
		v.play(&"machine/servo_small", _at(m, 1.7))
	elif state == &"pin":
		v.play(&"machine/step", _at(m, 0.2), 0.0, 1.1)
		v.later(0.08, &"machine/servo", _at(m, 1.0), 3.0, 0.8)


func _on_hit(m: Node3D, i: Dictionary) -> void:
	var pos: Vector3 = i.get("pos", _at(m, 1.0))
	if i.get("zone", &"") in [&"battery", &"umbilical", &"optics", &"antenna", &"dome"] or i.get("crippling", false):
		v.later(0.03, &"machine/arc", pos, 0.0 if i.get("crippling", false) else -5.0)
	if m.get("kind") != &"drone" and m.get("alive"):
		v.later(0.06, &"machine/servo_small", _at(m, 1.4), 0.0)


func _on_down(m: Node3D, seconds: float) -> void:
	if seconds <= 0.0:
		return                    # a drone: it is falling, see _on_state and the crash
	_down[m.get_instance_id()] = v.clock
	if v.since(&"machine/burst") > 0.3:
		v.play(&"machine/burst", _at(m, 0.6))
	if seconds > 6.0:
		_primed.append([v.clock + seconds - 4.1, m])
	# Machines reports the moment the body lands with play("machine_crash"); if it did not, it still has to fall
	_primed.append([v.clock + 1.7, m, true])


func _on_reboot(m: Node3D) -> void:
	_down.erase(m.get_instance_id())
	a.body.forgive(m)
	if v.since(&"machine/reboot") > 5.0:
		v.play(&"machine/reboot", _at(m, 0.6))
	v.play(&"machine/servo_small", _at(m, 1.7))


func _on_destroyed(m: Node3D) -> void:
	var id := m.get_instance_id()
	_state[id] = &"dead"
	_down.erase(id)
	_sweeping.erase(id)
	_wrecks.append([m, v.clock, 4.0, m.global_position])
	if _wrecks.size() > 6:
		_wrecks.pop_front()
	if m.get("kind") == &"drone":
		v.play(&"machine/crash", m.global_position)
	else:
		v.play(&"machine/power_down", _at(m, 0.6))


## Camp only makes a noise when a lock or a cable gives; the sound of it is ours.
func site_broke(pos: Vector3) -> void:
	var depot: Transform3D = Game.world.site(&"depot") if Game.world and Game.world.has_method("site") else Transform3D(Basis.IDENTITY, Vector3.INF)
	if depot.origin.distance_to(pos) < 60.0:
		v.play(&"site/power", pos)
		a.forest.power_off()
	else:
		v.play(&"site/cable", pos)


# ---------------------------------------------------------------- loops

func slow(dt: float) -> void:
	var drones: Array[Node3D] = []
	var hunters: Array[Node3D] = []
	var oily: Array[Node3D] = []
	var swept: Array[Node3D] = []
	var on := Game.state != Game.State.BOOT and Game.state != Game.State.LOADING
	if on:
		for m: Node3D in Game.ask(Game.machines, &"all", [], []):
			var id := m.get_instance_id()
			if _down.has(id):
				oily.append(m)
			if not m.get("alive") or m.get("asleep"):
				continue
			if m.get("kind") == &"drone":
				drones.append(m)
			elif not _down.has(id):
				hunters.append(m)
				if _sweeping.has(id):
					swept.append(m)
	_assign(_rotors, drones)
	_assign(_idles, hunters)
	_assign(_oils, oily)
	_assign([_lidar], swept)
	_wreck_ticks(dt)
	for i in range(_primed.size() - 1, -1, -1):
		var p: Array = _primed[i]
		if v.clock < p[0]:
			continue
		_primed.remove_at(i)
		if not is_instance_valid(p[1]) or not p[1].is_inside_tree():
			continue
		if p.size() > 2:
			if v.since(&"machine/fall") > 2.0:
				v.play(&"machine/fall", _at(p[1], 0.2))
		elif _down.has(p[1].get_instance_id()):
			v.play(&"machine/prime", _at(p[1], 0.6))
	_reports(dt, drones, hunters)


## The nearest ones get the loops. A slot keeps its unit as long as that stays among them, so nothing jumps.
func _assign(slots: Array, list: Array[Node3D]) -> void:
	var ear: Vector3 = v.ear
	list.sort_custom(func(x: Node3D, y: Node3D) -> bool: return x.global_position.distance_squared_to(ear) < y.global_position.distance_squared_to(ear))
	list.resize(mini(list.size(), slots.size()))
	for s: Slot in slots:
		if s.unit != null and (not is_instance_valid(s.unit) or not s.unit in list):
			s.unit = null
			s.id = 0
		else:
			list.erase(s.unit)
	for s: Slot in slots:
		if s.unit == null and not list.is_empty() and s.loops[0].level() < -30.0:
			s.unit = list.pop_front()
			s.id = s.unit.get_instance_id()
			s.was = Vector3.INF
			s.block = 0.0


func tick(delta: float) -> void:
	_round += 1
	var k := 0
	for s in _rotors:
		_follow(s, delta, 0.0, k)
		k += 1
		if s.unit:
			var state: StringName = _state.get(s.id, s.unit.get("state") if s.unit.get("state") != null else &"patrol")
			var vel: Variant = s.unit.get("velocity")
			var work: float = float(ROTOR.get(state, 1.0)) + (clampf((vel as Vector3).length() * 0.006 + (vel as Vector3).y * 0.02, -0.06, 0.12) if vel is Vector3 else 0.0)
			var gust := 0.008 * sin(v.clock * 1.7 + s.id % 7)
			if state == &"falling":
				work = 0.85 + 0.25 * sin(v.clock * 21.0)      # five rotors arguing about which way is up
			var doppler := 319.0 / maxf(319.0 - s.closing, 160.0)
			s.loops[0].pitch = (work + gust) * doppler
			s.loops[0].want = (2.0 if state == &"track" else 0.0) - 5.0 * s.block - 3.0 * a.canopy
			if s.loops.size() > 1:
				s.loops[1].pitch = s.loops[0].pitch * (1.0 if state != &"track" else 1.04)
				s.loops[1].want = (3.0 if state == &"track" else -2.0) - 7.0 * s.block - 4.0 * a.canopy
			if s.loops[0].level() > -20.0 and _heard(s, 14.0) > -22.0:
				a.name_sound("Rotors", s.unit.global_position, 14.0)
		for l in s.loops:
			if s.unit == null:
				l.want = -80.0
			l.tick(delta)
	for s in _idles:
		_follow(s, delta, 1.1, k)
		k += 1
		_run(s, delta, 0.0, 1.0)
	for s in _oils:
		_follow(s, delta, 0.5, k)
		k += 1
		var age: float = v.clock - float(_down.get(s.id, v.clock))
		_run(s, delta, -0.45 * age, lerpf(1.06, 0.8, clampf(age / 20.0, 0.0, 1.0)))
	_follow(_lidar, delta, 1.8, k)
	_run(_lidar, delta, 0.0, 1.0)


func _run(s: Slot, delta: float, db: float, pitch: float) -> void:
	s.loops[0].want = db - 5.0 * s.block if s.unit else -80.0
	s.loops[0].pitch = pitch
	s.loops[0].tick(delta)


func _heard(s: Slot, size: float) -> float:
	return s.loops[0].level() + 20.0 * log(size / maxf(s.unit.global_position.distance_to(v.ear), size)) / log(10.0)


func _follow(s: Slot, delta: float, up: float, k: int) -> void:
	if s.unit == null:
		return
	if not is_instance_valid(s.unit) or not s.unit.is_inside_tree():
		s.unit = null
		return
	var pos := s.unit.global_position + Vector3(0, up, 0)
	var d := pos.distance_to(v.ear)
	if s.was != Vector3.INF and delta > 0.0001:
		var c := clampf((s.was.distance_to(v.ear) - d) / delta, -60.0, 60.0)
		s.closing = lerpf(s.closing, c if absf(c) < 59.0 else 0.0, 1.0 - exp(-delta * 5.0))
	s.was = pos
	if _round % 12 == k:           # one look per frame at most, each about eight times a second
		s.block = lerpf(s.block, v.blocked(pos), 0.35)
	for l in s.loops:
		l.player.global_position = pos
		l.occlude(s.block)


func _wreck_ticks(dt: float) -> void:
	for i in range(_wrecks.size() - 1, -1, -1):
		var w: Array = _wrecks[i]
		var age: float = v.clock - w[1]
		if age > 110.0 or not is_instance_valid(w[0]):
			_wrecks.remove_at(i)
			continue
		w[2] -= dt
		if w[2] <= 0.0:
			w[2] = -log(maxf(randf(), 0.01)) * lerpf(0.5, 9.0, clampf(age / 90.0, 0.0, 1.0))
			v.play(&"machine/cool", w[0].global_position + Vector3(randf_range(-0.4, 0.4), 0.3, randf_range(-0.4, 0.4)), randf_range(-9.0, 0.0) - age * 0.05, randf_range(0.7, 1.3))


## Listening antenna: in the dugout the nearest walking unit's position reports come in from the side it is on,
## higher and closer together as it comes nearer.
func _reports(dt: float, drones: Array[Node3D], hunters: Array[Node3D]) -> void:
	_report -= dt
	if _report > 0.0:
		return
	_report = 2.0
	if not a.inside or not Game.playing() or not Game.ask(Game.arms, &"has_upgrade", [&"listening_antenna"], false):
		return
	var who: Node3D = _idles[0].unit if _idles[0].unit else null
	for m: Node3D in Game.ask(Game.machines, &"all", [], []):
		if m.get("alive") and not m.get("asleep") and m.get("kind") != &"drone" and (who == null or m.global_position.distance_squared_to(v.ear) < who.global_position.distance_squared_to(v.ear)):
			who = m
	if who == null:
		return
	var d: Vector3 = who.global_position - v.ear
	var near := clampf(1.0 - d.length() / 160.0, 0.0, 1.0)
	d.y = 0.0
	_report = lerpf(5.0, 1.4, near)
	v.play(&"machine/report", v.ear + d.normalized() * 1.2 + Vector3(0, 0.3, 0), lerpf(-9.0, 0.0, near), lerpf(0.84, 1.19, near))


func running() -> int:
	var n := 0
	for s: Slot in _rotors + _idles + _oils + [_lidar]:
		for l in s.loops:
			n += int(l.player.playing)
	return n
