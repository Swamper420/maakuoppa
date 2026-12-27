extends RefCounted
## The sector. Knows only what units report over the radio, sends help from the edge of the map, and lets long quiet hours
## be quiet.

const QUIET := 150.0                 # seconds without news for the alert to sink one step
const NOT_REPORTING := 45.0          # a unit misses its check-in
const BETWEEN := 75.0                # at least this long between two dispatches
const HELP := [0, 1, 2, 3]           # walkers here because of the alert
const NOTICE := [80.0, 170.0]
const EYES := [0, 1, 1, 2]           # and drones

var m: Node3D
var on := true                       # sends reinforcements by itself
var last_report := Vector3.INF
var _t := 0.0
var _news := 0.0                     # time since anything happened
var _raised := -100.0
var _sent := -100.0
var _missing: Array = []             # [unit, position, due]
var _wrecks: Array = []              # units that lie somewhere, not yet found
var _own: Array = []                 # units it sent
var _look := 0.0
var _calm := 0.0
var _assisted := -100.0
var _notice := 70.0                  # until a unit on patrol says something to nobody in particular


func reset() -> void:
	last_report = Vector3.INF
	_news = 0.0
	_raised = -100.0
	_sent = _t - BETWEEN * 0.5
	_missing.clear()
	_wrecks.clear()
	_own.clear()
	_notice = randf_range(NOTICE[0], NOTICE[1])
	_assisted = _t - 100.0


func changed(up: bool, why: StringName) -> void:
	_news = 0.0
	if why == &"dusk":
		return
	var u := _nearest()
	if u:
		m.say(u, &"ALERT_RAISED" if up else &"ALERT_LOWERED")


func raise(why: StringName) -> void:
	_news = 0.0
	if _t - _raised > 40.0:
		_raised = _t
		m.set_alert(m.level + 1, why)


## A unit has him and can say so.
func contact(u: Node3D, at: Vector3) -> void:
	last_report = at
	raise(&"seen")
	var called := 0
	for o: Node3D in m.hunters:
		if o == u or not o.active or not o.can_talk() or o.script_mode or o.asleep or o.state in [&"attack", &"pin", &"down"]:
			continue
		if o.kind == &"sentry" and o.pos.distance_to(at) > 45.0:
			continue
		if o.pos.distance_to(at) < 60.0 + 30.0 * m.level and called < 1 + m.level:
			called += 1
			# they are told a place, not a person
			if o.state != &"search" or o.last_known.distance_to(at) > 10.0:
				o.order_to(&"search", {pos = at + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)), radius = 14.0})
	for d: Node3D in m.drones:
		if d != u and d.active and d.can_talk() and not d.script_mode and not d.asleep and d.state == &"patrol" and d.pos.distance_to(at) < 140.0 and d.order.is_empty():
			d.order_to(&"search", {pos = at})
			break
	if called > 0 and _t - _assisted > 40.0 and m.say(u, &"ASSISTANCE") > 0.0:
		_assisted = _t


func lost(u: Node3D) -> void:
	_news = 0.0
	_wrecks.append(u)
	_missing.append([u, u.pos, _t + (NOT_REPORTING if not u.mute else NOT_REPORTING * 3.0)])


func step(dt: float) -> void:
	_t += dt
	_look += dt
	if _look < 0.5:
		return
	var d := _look
	_look = 0.0
	_news += d
	var busy := false
	for u: Node3D in m.units:
		if u.active and u.alive and u.state in [&"attack", &"pin", &"track", &"search", &"suspicious", &"follow"]:
			busy = true
			break
	_calm = 0.0 if busy else _calm + d
	if busy:
		_news = minf(_news, QUIET * 0.5)
	if _news > QUIET and m.level > 0:
		_news = 0.0
		m.set_alert(m.level - 1, &"quiet")
	for i in range(_missing.size() - 1, -1, -1):
		var x: Array = _missing[i]
		if _t < x[2]:
			continue
		_missing.remove_at(i)
		if x[0].found or x[0].alive:
			continue
		last_report = x[1]
		raise(&"missing")
		var u := _nearest()
		if u: m.say(u, &"NOT_REPORTING")
		_send_to(x[1])
	_find_wrecks()
	_notices(d, busy)
	if on and Game.playing():
		_reinforce()


## The voice in the empty forest. Seldom, only into long quiet, and only from a unit that has nothing better to say.
func _notices(d: float, busy: bool) -> void:
	_notice -= d
	if _notice > 0.0 or busy or _calm < 20.0:
		return
	var u := _nearest()
	if u == null or u.state != &"patrol" or u._distance > (90.0 if u.kind == &"drone" else 50.0):
		return
	var line := &"PATROL"
	if u.kind == &"drone":
		line = [&"NOTICE", &"NOTICE_REGISTER", &"NOTICE_COLD"].pick_random()
	if m.say(u, line) > 0.0:
		_notice = randf_range(NOTICE[0], NOTICE[1])


## Whoever comes past a wreck reports it.
func _find_wrecks() -> void:
	for i in range(_wrecks.size() - 1, -1, -1):
		var w: Node3D = _wrecks[i]
		if not is_instance_valid(w) or not w.active or w.alive:
			_wrecks.remove_at(i)
			continue
		for u: Node3D in m.units:
			if not u.active or not u.can_talk() or u.script_mode or u.asleep or u.state in [&"attack", &"pin", &"track", &"falling"]:
				continue
			var seen := false
			if u.kind == &"drone":
				# still warm: it shows for a few minutes
				seen = m.time - w.died_at < 150.0 and u.pos.distance_to(w.pos) < 45.0 and u._in_view(w.pos) and m.canopy(w.pos) < 0.75
			else:
				seen = not u.blind and u.pos.distance_to(w.pos) < 13.0 and m.senses.sight(u.rig.dome(), w.pos + Vector3(0, 0.4, 0)) > 0.2
			if seen:
				w.found = true
				_wrecks.remove_at(i)
				m.say(u, &"WRECK_FOUND")
				last_report = w.pos
				raise(&"wreck")
				u.order_to(&"search", {pos = w.pos, radius = 18.0})
				break


func _nearest() -> Node3D:
	var best: Node3D = null
	for u: Node3D in m.units:
		if u.active and u.can_talk() and not u.script_mode and not u.asleep and (best == null or u._distance < best._distance):
			best = u
	return best


## The nearest free unit goes to look. If there is none, one comes from outside.
func _send_to(at: Vector3) -> void:
	var best: Node3D = null
	for u: Node3D in m.units:
		if u.active and u.can_talk() and not u.script_mode and not u.asleep and u.kind != &"sentry" and u.state in [&"patrol", &"scan"] and u.order.is_empty() \
				and (best == null or u.pos.distance_to(at) < best.pos.distance_to(at)):
			best = u
	if best and best.pos.distance_to(at) < 160.0:
		best.order_to(&"search", {pos = at, radius = 16.0})
	elif on and Game.playing():
		dispatch(&"hunter", at)


func _reinforce() -> void:
	var walkers := 0
	var fliers := 0
	for i in range(_own.size() - 1, -1, -1):
		var u: Node3D = _own[i]
		if not is_instance_valid(u) or not u.active or not u.alive:
			_own.remove_at(i)
		elif u.kind == &"drone": fliers += 1
		else: walkers += 1
	if walkers > HELP[m.level] or fliers > EYES[m.level]:
		# the alert has sunk: the last to come leaves first
		for i in range(_own.size() - 1, -1, -1):
			var u: Node3D = _own[i]
			if u.state in [&"patrol", &"scan"] and u.order.is_empty() and (walkers > HELP[m.level] if u.kind != &"drone" else fliers > EYES[m.level]):
				u.order_to(&"leave", {})
				_own.remove_at(i)
				return
	# after a fright, a long silence. The next one comes when the last has been digested
	if _t - _sent < BETWEEN * (1.6 - 0.3 * m.level) or _calm < 12.0 or last_report == Vector3.INF:
		return
	if fliers < EYES[m.level] and (walkers > fliers or walkers >= HELP[m.level]):
		dispatch(&"drone", last_report)
	elif walkers < HELP[m.level]:
		dispatch(&"hunter", last_report)


## From the edge of the map, out of sight, never nearer than 90 m.
func dispatch(kind: StringName, to: Vector3) -> Node3D:
	if m.full(kind):
		return null
	var k: RefCounted = m.senses
	k.refresh()
	var me: Vector3 = k.head if k.here else to
	var look: Vector3 = Game.ask(Game.player, &"look_dir", [], Vector3.FORWARD)
	var best := Vector3.INF
	var best_s := INF
	for i in 14:
		var a := TAU * (i + randf()) / 14.0
		var p := Vector3(cos(a), 0, sin(a))
		p *= (Defs.MAP_HALF - 10.0) / maxf(absf(p.x), absf(p.z))
		if kind != &"drone":
			p = m.random_point(p, 12.0)
		p.y = m.height(p)
		var d := Vector2(p.x - me.x, p.z - me.z).length()
		if d < 95.0:
			continue
		if (p - me).normalized().dot(look) > 0.4 and d < 180.0 and k.sight(me, p + Vector3(0, 1.6, 0)) > 0.02:
			continue
		var s := p.distance_to(to) + randf() * 60.0
		if s < best_s:
			best_s = s
			best = p
	if best == Vector3.INF:
		return null
	if kind == &"drone":
		best.y += 26.0
	var u: Node3D = m.spawn(kind, best, {})
	if u:
		_sent = _t
		_own.append(u)
		var goal: Vector3 = to + Vector3(randf_range(-14, 14), 0, randf_range(-14, 14))
		goal.y = m.height(goal)
		u.duty = {what = &"wander", args = {pos = goal, radius = 40.0}}
		u.order_to(&"search", {pos = goal, radius = 16.0})
	return u
