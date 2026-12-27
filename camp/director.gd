extends Node
## Who walks where and when. Turns the patrol table of the night into Machines.spawn/order, runs the first night's story,
## the sweep line and the dawn. Waits for facts (Events, positions), with a clock only as the last resort.

const Nights := preload("res://camp/nights.gd")
const Writing := preload("res://camp/writing.gd")
const Plan := preload("res://camp/plan.gd")

## The first night, in order. Each phase ends on a fact.
enum Act { NONE, DRIFT, FORAGE, RIDGE, ROOF, STEP_DOWN, STAND, DOWN, HARVEST, FREE }
const PATIENCE := 210.0          # how long it stands before the slit

var camp: Node
var act := Act.NONE
var roof_kill := false           # finished it from home, as intended
var roof_stood := false
var led := false                 # the sweep line was drawn away

var walker: Node3D               # the hunter of the first night
var drone: Node3D
var units: Array[Dictionary] = []   # {node, spec, from, to, visited}

var _pending: Array[Dictionary] = []
var _t := 0.0                    # seconds in this act
var _beat := 0
var _tick := 0.0
var _found := false
var _ate := false
var _misses := 0
var _near := 40.0
var _dawn := 0
var _was_line := false
var _line_over := false
var _shot_at := -1.0
var _stood_there := 0.0
var _run := 0
var _clock := 0.0                # seconds of this module's own time
var _talk := {}                  # machine -> when it has finished speaking
var _loose_t := 0.0


func _ready() -> void:
	Events.forage_found.connect(func(_k: StringName, _p: Vector3) -> void: _found = true)
	Events.ate.connect(func(_k: StringName, _c: float) -> void: _ate = true)
	Events.machine_down.connect(_on_down)
	Events.machine_rebooted.connect(_on_reboot)
	Events.machine_destroyed.connect(_on_destroyed)
	Events.machine_hit.connect(_on_hit)
	Events.bolt_fired.connect(func(_b: Dictionary) -> void:
		if act == Act.STAND:
			_shot_at = _t)
	Events.machine_spoke.connect(func(m: Node3D, _l: StringName, _t: String, seconds: float) -> void: _talking(m, seconds))


func begin(data: Dictionary) -> void:
	stop()
	for p: Dictionary in data.get("patrols", []):
		_pending.append(p.duplicate())
	_dawn = 0
	roof_kill = false
	roof_stood = false
	led = false
	_line_over = false
	_was_line = false
	if data.get("script", &"") == &"first":
		_enter(Act.DRIFT)


func stop() -> void:
	_run += 1
	act = Act.NONE
	_pending.clear()
	units.clear()
	walker = null
	drone = null
	_misses = 0
	_near = 40.0
	_ate = false
	_found = false
	_talk.clear()
	_loose_t = 0.0


## The walker of the first night, or null.
func unit() -> Node3D:
	return walker if is_instance_valid(walker) else null


func walker_dead() -> bool:
	return unit() != null and walker.get("alive") == false


## It stands with its back to the slit, as it should for the shot.
func at_slit() -> bool:
	return act == Act.STAND and _alive(walker)


## Something hostile is at the door: no sleeping now.
func besieged() -> bool:
	if act in [Act.ROOF, Act.STEP_DOWN, Act.STAND, Act.DOWN] and _alive(walker):
		return true
	var home := _home().origin
	for m: Variant in Game.ask(Game.machines, &"all", [], []):
		if is_instance_valid(m) and m.get("kind") != &"drone" and m.get("alive") != false:
			var d: float = m.global_position.distance_to(home)
			if d < 9.0 or (d < 30.0 and m.get("state") in [&"attack", &"pin", &"search", &"follow"]):
				return true
	return false


func tick(delta: float, clock: float) -> void:
	_t += delta
	_clock += delta
	_tick += delta
	if _tick < 0.2:
		return
	var step := _tick
	_tick = 0.0
	for i in range(_pending.size() - 1, -1, -1):
		if clock >= float(_pending[i].at):
			_send(_pending[i])
			_pending.remove_at(i)
	for i in range(units.size() - 1, -1, -1):
		var u := units[i]
		if not _alive(u.node):
			units.remove_at(i)
		elif u.spec.has("until") and clock > float(u.spec.until):
			_order(u.node, &"leave")
			units.remove_at(i)
	if clock >= Nights.DAWN_WARNING and _dawn < 4 and clock >= Nights.DAWN_WARNING + _dawn * 0.1:
		_dawn_drone()
	if _was_line and not _line_over:
		_walk_line(step, clock)
	if act != Act.NONE:
		_play(step)
	elif walker != null:
		_loose(step)


# ------------------------------------------------------------------ patrols

func _send(p: Dictionary) -> void:
	var n: int = p.get("n", 1)
	var points := _points(p)
	if points.is_empty():
		return
	if p.get("line", false):
		_send_line(p, points, n)
		return
	for i in n:
		_spawn(p, points)


func _points(p: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	var sites: Array = p.route
	if p.has("ring"):
		var c: Transform3D = camp._site(sites[0])
		for i in 6:
			var a := TAU * i / 6.0
			out.append(_ground(c * (Vector3(sin(a), 0, cos(a)) * float(p.ring)), p))
		return out
	for s: StringName in sites:
		var x: Transform3D = camp._site(s)
		# beside the place, not on top of its middle
		out.append(_ground(x * p.get("off", Vector3(0, 0, -5.0 if sites.size() > 1 and p.kind != Nights.DRONE else 0.0)), p))
	return out


func _ground(v: Vector3, p: Dictionary) -> Vector3:
	v.y = Game.ask(Game.world, &"ground_height", [v.x, v.z], 0.0)
	if p.kind == Nights.DRONE:
		v.y += float(p.get("alt", 19.0))
	return v


func _spawn(p: Dictionary, points: PackedVector3Array) -> Node3D:
	# Come into being where he cannot see it: start the round at its farthest point from him.
	var me: Vector3 = camp.player_pos()
	var first := 0
	if points.size() > 1:
		for i in points.size():
			if points[i].distance_to(me) > points[first].distance_to(me):
				first = i
	var route := PackedVector3Array()
	for i in points.size():
		route.append(points[(first + i) % points.size()])
	var opts := {route = route}
	for k: String in ["alt", "asleep", "sentry", "tag"]:
		if p.has(k):
			opts[k] = p[k]
	if p.kind == Nights.SENTRY and p.route.size() > 0:
		opts.erase("route")
		opts.facing = -camp._site(p.route[0]).basis.z
	if p.get("asleep", false):
		opts.erase("route")
	var m: Variant = Game.ask(Game.machines, &"spawn", [p.kind, route[0], opts], null)
	if m is Node3D:
		if route.size() > 1 and opts.has("route"):
			_order(m, &"patrol", {route = route})
		units.append({node = m, spec = p})
		return m
	return null


## The yard has lost its power: its drones are not charged again.
func power_cut(tag: StringName) -> void:
	for u in units:
		if StringName(u.spec.get("tag", &"")) == tag and _alive(u.node):
			_order(u.node, &"leave")
	for i in range(_pending.size() - 1, -1, -1):
		if StringName(_pending[i].get("tag", &"")) == tag:
			_pending.remove_at(i)


func _dawn_drone() -> void:
	var a := TAU * _dawn / 4.0 + 0.6
	_dawn += 1
	var c: Vector3 = camp.player_pos()
	var p := {kind = Nights.DRONE, alt = 11.0, route = []}
	var pts := PackedVector3Array()
	for i in 5:
		var b := a + TAU * i / 5.0
		pts.append(_ground(c + Vector3(sin(b), 0, cos(b)) * (62.0 if i == 0 else 24.0 + 9.0 * (i % 2)), p))
	_spawn(p, pts)


# ------------------------------------------------------------------ the sweep line

func _send_line(p: Dictionary, points: PackedVector3Array, n: int) -> void:
	_was_line = true
	_line_over = false
	_stood_there = 0.0
	var from := points[0]
	var home := _home().origin
	var ahead := (home - from) * Vector3(1, 0, 1)
	# Start within a walk of home, whatever the distance on the map.
	from = home - ahead.normalized() * minf(ahead.length(), 95.0)
	ahead = ahead.normalized()
	var side := ahead.cross(Vector3.UP)
	var gap: float = p.get("spacing", 9.0)
	for i in n:
		var o := side * (i - (n - 1) * 0.5) * gap
		# One of them is always going to cross the roof.
		var a := _ground(from + o, p)
		var b := _ground(home + o + ahead * 80.0, p)
		var m: Variant = Game.ask(Game.machines, &"spawn", [Nights.HUNTER, a, {route = PackedVector3Array([a, b]), line = true}], null)
		if m is Node3D:
			_order(m, &"line", {from = a, to = b, index = i, count = n})
			units.append({node = m, spec = {line = true}, from = a, to = b, ahead = ahead, side = o, stood = false})
	camp.learn(&"swept")
	if units.is_empty():
		_finish_line(false)


func _walk_line(_delta: float, clock: float) -> void:
	var home := _home().origin
	var live := 0
	var passed := 0
	var after := 0
	var close := INF
	for u in units:
		if not u.spec.get("line", false):
			continue
		live += 1
		var at: Vector3 = u.node.global_position
		var along: float = (at - home).dot(u.ahead)
		close = minf(close, at.distance_to(home))
		if along > 34.0:
			passed += 1
		if u.node.get("state") in [&"follow", &"attack", &"suspicious", &"search"] and at.distance_to(home) > 38.0 and along < 30.0:
			after += 1
		# Whoever comes to the roof stops on it, and listens.
		if not u.stood and u.node.get("state") in [&"patrol", &"line", null] and Vector2(at.x - home.x, at.z - home.z).length() < 5.5:
			u.stood = true
			_order(u.node, &"stand_on_roof", {pos = _roof(), seconds = 24.0})
			u.left_at = _t + 30.0
		elif u.has("left_at") and _t > u.left_at:
			u.erase("left_at")
			roof_stood = true
			_order(u.node, &"line", {from = at, to = u.to})
	if close < 45.0:
		if camp._is_in():
			camp.say(&"sweep_near") if not camp._prompted.has(&"near") else null
		camp._prompted[&"near"] = true
	if live == 0:
		_finish_line(false)
	elif after >= maxi(2, live / 2):
		_stood_there += _delta
		if _stood_there > 12.0:              # they have been on his heels long enough
			_finish_line(true)
	elif passed >= live or clock > 26.8:
		_finish_line(false)


func _finish_line(away: bool) -> void:
	_line_over = true
	led = away
	camp.say(&"sweep_led" if away else &"sweep_gone")
	camp.tasks.finish(&"sweep")
	if not away:
		for u in units:
			if u.spec.get("line", false):
				_order(u.node, &"leave")


# ------------------------------------------------------------------ the first night

func _enter(a: Act) -> void:
	act = a
	_t = 0.0
	_beat = 0
	_shot_at = -1.0
	match a:
		Act.DRIFT:
			var at: Vector3 = camp.player_pos()
			var pts := _circle(at, 11.0, 13.0)
			var m: Variant = Game.ask(Game.machines, &"spawn", [Nights.DRONE, pts[0], {route = pts, script = true, light = true, alt = 13.0}], null)
			drone = m if m is Node3D else null
			_order(drone, &"patrol", {route = pts})
			camp.learn(&"seen_drone")
		Act.FORAGE:
			camp.guide.reset()
		Act.RIDGE:
			camp.tasks.postpone(&"eat")          # food can wait, this cannot
			_spawn_walker()
		Act.ROOF:
			_order(walker, &"stand_on_roof", {pos = _roof(), seconds = 60.0})
		Act.STEP_DOWN:
			roof_stood = true
			_stand_before_slit()
		Act.STAND:
			_stood_there = 0.0
			camp.tasks.finish(&"roof")
		Act.HARVEST:
			camp.tasks.finish(&"home")
			camp.tasks.finish(&"roof")
			camp.tasks.finish(&"shot")
			camp.tasks.finish(&"wreck")
		Act.FREE:
			pass


func _play(delta: float) -> void:
	var me: Vector3 = camp.player_pos()
	match act:
		Act.DRIFT:
			_play_drift(me)
		Act.FORAGE:
			if _found and _beat == 0:
				_beat = 1
			if _ate and _beat < 2:
				_beat = 2
				camp.say(&"first_food")
				_t = maxf(_t, 88.0)              # let him chew
			if _t > 100.0:
				_enter(Act.RIDGE)
		Act.RIDGE:
			_play_ridge(me)
		Act.ROOF:
			_play_roof()
		Act.STEP_DOWN:
			if _at(walker, _front(), 1.1) or _t > 40.0:
				_enter(Act.STAND)
		Act.STAND:
			_play_stand(delta)
		Act.FREE:
			_unscript(walker)
			act = Act.NONE


func _play_drift(me: Vector3) -> void:
	var quiet: float = Game.ask(Game.player, &"stillness", [], 1.0)
	var glow: float = Game.ask(Game.player, &"heat_signature", [], 0.0)
	if _beat == 0 and _t > 2.0:
		_beat = 1
		camp.hint(&"still")
	if _beat == 1 and _t > 11.0:
		camp.remark(&"wake", 5.0)
	if glow > 0.45 and _t > 4.0:
		camp.hint(&"glow")
	elif _beat == 1 and _t > 26.0 and _stood_there < 1.0:
		camp.hint(&"still_more")
	# It leaves when it has seen nothing for a while; moving about keeps it here.
	if quiet < 0.5 or glow > 0.3:
		_stood_there = 0.0
	else:
		_stood_there += 0.2
	if _beat == 1 and _t > 9.0 and (_stood_there > 6.0 or _t > 60.0):
		_beat = 2
		_order(drone, &"scan", {pos = me})
		_speech = _speak(&"SCAN_COMPLETE", drone)
		if _stood_there > 6.0:
			camp.learn(&"scanned")
		_t = 100.0
	if _beat == 2 and _t > 101.0 + _speech:
		_beat = 3
		var lake: Vector3 = camp._site(&"lake").origin
		_order(drone, &"goto", {pos = lake + Vector3.UP * 20.0})
		camp.say(&"drone_goes")
	if _beat == 3 and (_t > 118.0 or not _alive(drone) or drone.global_position.distance_to(me) > 55.0):
		_order(drone, &"leave")
		_enter(Act.FORAGE)
	if _t > 220.0:
		_enter(Act.FORAGE)


func _spawn_walker() -> void:
	var me: Vector3 = camp.player_pos()
	var ridge: Vector3 = camp._site(&"ridge").origin
	var away := (ridge - me) * Vector3(1, 0, 1)
	if away.length() < 1.0:
		away = Vector3(0, 0, 1)
	var at := ridge
	if away.length() < 42.0 or away.length() > 62.0:
		at = me + away.normalized() * 50.0
	at.y = Game.ask(Game.world, &"ground_height", [at.x, at.z], 0.0)
	var m: Variant = Game.ask(Game.machines, &"spawn", [Nights.HUNTER, at, {script = true, first = true}], null)
	walker = m if m is Node3D else null
	_near = 34.0
	camp.learn(&"seen_hunter")
	if walker == null:
		return
	var home := _home().origin
	camp.hint(&"ridge", 0.0, {way = "%s to the %s" % [Writing.metres(_flat(me, home)), Writing.compass(home - me)]})


func _play_ridge(me: Vector3) -> void:
	if not _alive(walker):
		if walker == null and _t > 5.0:           # no machines at all in this build
			_enter(Act.FREE)
		return
	if camp._is_in():
		if camp.sealed() > 0.9 and camp._inside_for > 2.0:
			camp.tasks.finish(&"home")
			_enter(Act.ROOF)
		return
	# It works its way toward him: a point nearer each time, never quite on him, until it really has him.
	if walker.get("state") in [&"attack", &"pin", &"follow"] or float(walker.get("suspicion") if walker.get("suspicion") != null else 0.0) > 0.75:
		_unscript(walker)
		return
	if _beat == 0 or _at(walker, _goal, 2.5) or _t > 38.0 + _beat * 34.0:
		_beat += 1
		var d := maxf(_near, 7.0)
		_near -= 7.0
		var back := (walker.global_position - me) * Vector3(1, 0, 1)
		back = back.normalized().rotated(Vector3.UP, 0.7 if _beat % 2 == 0 else -0.6)
		_goal = me + back * d
		_goal.y = Game.ask(Game.world, &"ground_height", [_goal.x, _goal.z], 0.0)
		_order(walker, &"goto", {pos = _goal, scan = 5.0})

var _goal := Vector3.ZERO
var _speech := 0.0               # how long the last scripted line takes


func _play_roof() -> void:
	if not _alive(walker):
		return
	var up: bool = camp.dugout.on_roof(walker.global_position)
	if _beat == 0 and (up or _t > 75.0):
		_beat = 1
		_t = 0.0
		camp.hint(&"roof")
	elif _beat == 1 and _t > 4.5 and not speaking(walker):
		_beat = 2
		_t = 0.0
		_speech = _speak(&"PROXIMITY", walker)
	elif _beat == 2 and _t > _speech + 4.0 and not speaking(walker):
		_beat = 3
		_t = 0.0
		_speech = _speak(&"SURRENDER", walker)
	elif _beat == 3 and _t > _speech + 3.5 and not speaking(walker):
		_beat = 4
		_t = 0.0
		camp.say(&"stands_still")
	elif _beat == 4 and _t > 6.0:
		_enter(Act.STEP_DOWN)


func _stand_before_slit() -> void:
	_order(walker, &"goto", {pos = _front(), facing = -_home().basis.z, face = -_home().basis.z, seconds = PATIENCE, hold = PATIENCE})


func _play_stand(delta: float) -> void:
	if not _alive(walker) or walker.get("downed") == true:
		return
	_stood_there += delta
	if _shot_at >= 0.0 and _t > _shot_at + 1.2:          # a bolt went past it
		_shot_at = -1.0
		_misses += 1
		if _misses >= 4 or not camp._is_in():
			_enter(Act.FREE)
			return
		var run := _run
		_order(walker, &"search", {pos = _front() - _home().basis.z * 5.0, radius = 5.0, seconds = 14.0})
		await get_tree().create_timer(18.0, false).timeout
		if run != _run:
			return
		if act == Act.STAND and _alive(walker) and walker.get("downed") != true:
			_stand_before_slit()
		return
	if not camp._is_in() and _stood_there > 3.0 and camp.dugout.hatch_open > 0.3:
		_enter(Act.FREE)                                  # he came up to meet it
	elif _stood_there > PATIENCE:
		# Nobody shot. It has other places to be.
		camp.say(&"walker_gives_up")
		_let_go()


## It has been let loose, or got up again. Once it has lost him for a while it goes, and the tasks about it go with it: the night
## must not hang on a machine that is somewhere else.
func _loose(delta: float) -> void:
	if not _alive(walker) or walker.get("downed") == true or walker.get("state") in [&"attack", &"pin", &"follow", &"search"] \
			or not (camp.tasks.current().get("type", &"") in [&"home", &"wait", &"shot", &"wreck"]):
		_loose_t = 0.0
		return
	_loose_t += delta
	if _loose_t > (45.0 if camp._is_in() and camp.sealed() > 0.9 else 150.0):
		camp.say(&"loose_gone")
		_let_go()


func _let_go() -> void:
	if camp._is_in():
		camp.tasks.finish(&"home")
	for id: StringName in [&"roof", &"shot", &"wreck", &"wire"]:
		camp.tasks.skip(id)
	_order(walker, &"leave")
	walker = null
	act = Act.NONE


func _on_down(m: Node3D, _seconds: float) -> void:
	if walker != null and m == walker and act != Act.HARVEST:
		roof_kill = act == Act.STAND and camp._is_in()
		for id: StringName in [&"home", &"roof", &"shot"]:
			camp.tasks.finish(id)
		_enter(Act.DOWN)


func _on_reboot(m: Node3D) -> void:
	if act == Act.DOWN and m == walker:
		roof_kill = false
		_enter(Act.FREE)


func _on_hit(m: Node3D, _info: Dictionary) -> void:
	if m == walker and act == Act.STAND:
		_shot_at = -1.0
		if walker.get("downed") != true and _info.get("crippling", false) == false:
			_shot_at = _t                                    # armour. It turns to look all the same


func _on_destroyed(m: Node3D) -> void:
	if m == drone:
		drone = null
		if act == Act.DRIFT:
			_enter(Act.FORAGE)
	if walker != null and m == walker:
		if act == Act.NONE:                                  # it had been let loose, and lost
			act = Act.FREE
		_enter(Act.HARVEST)


# ------------------------------------------------------------------ helpers

func _circle(c: Vector3, r: float, alt: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 8:
		var a := TAU * i / 8.0
		var v := c + Vector3(sin(a), 0, cos(a)) * r
		v.y = float(Game.ask(Game.world, &"ground_height", [v.x, v.z], 0.0)) + alt
		out.append(v)
	return out


func _order(m: Variant, what: StringName, args := {}) -> void:
	if m != null and is_instance_valid(m):
		Game.ask(Game.machines, &"order", [m, what, args])


## Let it think for itself again.
func _unscript(m: Variant) -> void:
	if m == null or not is_instance_valid(m):
		return
	if Game.machines and Game.machines.has_method(&"release"):
		Game.machines.release(m)
	elif m.has_method(&"set_script_mode"):
		m.set_script_mode(false)
	elif m.get("scripted") != null:
		m.set("scripted", false)


func _alive(m: Variant) -> bool:
	return m != null and is_instance_valid(m) and m.get("alive") != false


func _at(m: Variant, pos: Vector3, r: float) -> bool:
	return _alive(m) and _flat(m.global_position, pos) < r


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _home() -> Transform3D:
	return camp.dugout.global_transform


func _roof() -> Vector3:
	return _home() * Vector3(0.1, Plan.hump(0.1, -0.2), -0.2)


## Where it stands with its back to the slit: the right knee in the middle of the opening, three metres out.
func _front() -> Vector3:
	return _home() * Vector3(-0.16, 0.0, -Plan.HZ - 3.1)


## Says a scripted line and returns how long it takes. Never on top of one the same machine is still saying: the beats ask
## speaking() first, and the lines are not equally long in both languages.
func _speak(id: StringName, who: Node3D) -> float:
	if who == null or not is_instance_valid(who):
		return 0.0
	var seconds := float(Game.ask(Game.audio, &"speak", [id, who], 0.0))
	_talking(who, seconds)
	return seconds


func _talking(who: Node3D, seconds: float) -> void:
	if who != null and is_instance_valid(who):
		_talk[who.get_instance_id()] = _clock + seconds + 0.4


func speaking(who: Node3D) -> bool:
	return who != null and is_instance_valid(who) and _clock < float(_talk.get(who.get_instance_id(), -1.0))


# ------------------------------------------------------------------ tests

func skip_to(what: StringName) -> void:
	if act == Act.NONE:
		return
	var player := Game.player
	_order(drone, &"leave")
	var home: Transform3D = camp.dugout.global_transform
	if what == &"food":
		_enter(Act.FORAGE)
		return
	if what == &"ridge":
		_enter(Act.RIDGE)
		return
	camp.tasks.finish(&"eat")
	if walker == null:
		_spawn_walker()
	Game.ask(player, &"place", [Transform3D(home.basis, home * Vector3(0.0, Plan.FLOOR + Plan.STEP_H, -1.32)), Defs.Stance.STAND])
	camp._set_in(true)
	camp.dugout.set_hatch(false)
	camp.tasks.finish(&"home")
	if what != &"roof":
		camp.tasks.finish(&"roof")
	match what:
		&"roof":
			if walker:
				walker.global_position = home * Vector3(5, 0, 2)
			_enter(Act.ROOF)
		&"shot":
			if walker:
				walker.global_transform = Transform3D(home.basis, _front())
			camp.dugout.set_shutter(true)
			_enter(Act.STEP_DOWN)
		&"wreck":
			if walker:
				walker.global_transform = Transform3D(home.basis, _front())
				Game.ask(walker, &"on_hit", [{by = "bolt", zone = &"knee", pos = _front(), normal = Vector3.BACK, dir = -home.basis.z, speed = 45.0, energy = 60.0, head = &"mug", pierce = 0.35, stun = 0.0}])
			camp.dugout.set_shutter(true)
			_enter(Act.DOWN)
		&"bunk":
			if walker:
				_order(walker, &"leave")
			for id: StringName in [&"shot", &"wreck", &"wire"]:
				camp.tasks.finish(id)
			act = Act.NONE
