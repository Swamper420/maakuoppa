extends Node3D
## The forest at night in deep frost: almost nothing, with depth. Wind that follows Atmosphere, trunks splitting,
## lake ice from where the lake is, snow leaving a branch, and an animal only while no machine is about.

const Bank := preload("res://audio/bank.gd")
const Loop := preload("res://audio/loop_voice.gd")
const TREES := 3               # treetops that sigh one after the other

var a: Node3D
var v: Node3D
var wind := 0.0                # m/s at the listener
var snowfall := 0.0

var _bed: Loop
var _roar: Loop
var _flakes: Loop
var _hum: Loop
var _sigh: Array[Loop] = []
var _t := 0.0
var _dir := Vector3(1, 0, 0)
var _lake := Vector3(0, 0, -150)
var _depot := Vector3.INF
var _depot_live := true
var _next := {crack = 20.0, slide = 40.0, boom = 25.0, sing = 60.0, animal = 90.0}
var _rng := RandomNumberGenerator.new()


func setup() -> void:
	_rng.randomize()
	_bed = Loop.new(self, Bank.loop("wind_bed"), &"Wind")
	_roar = Loop.new(self, Bank.loop("wind_roar"), &"Wind")
	_flakes = Loop.new(self, Bank.loop("snowfall"), &"Wind")
	var s := Bank.loop("wind_sigh")
	for i in TREES:
		_sigh.append(Loop.new(self, s, &"Wind", true, 18.0, 200.0))
	_hum = Loop.new(self, Bank.loop("power_hum"), &"World", true, 6.0, 130.0)
	for l: Loop in [_bed, _roar, _flakes, _hum] + _sigh:
		l.rise = 0.9
		l.fall = 0.6
	Events.night_started.connect(func(_n: int) -> void: _depot_live = true)
	Events.objective_changed.connect(func(o: Dictionary) -> void:
		if o.get("done", false) and String(o.get("site", "")) == "depot":
			power_off())


func power_off() -> void:
	_depot_live = false
	_hum.fall = 4.0


func slow(dt: float) -> void:
	var on := Game.state != Game.State.BOOT and Game.state != Game.State.LOADING
	var w: Vector3 = Game.ask(Game.atmosphere, &"wind_at", [v.ear], Vector3(1.0, 0, 0.4))
	wind = lerpf(wind, w.length(), 0.15)
	if w.length() > 0.05:
		_dir = _dir.lerp(w.normalized(), 0.1).normalized()
	snowfall = float(Game.ask(Game.atmosphere, &"snowfall", [], 0.0))
	if Game.world and Game.world.has_method("site"):
		_lake = Game.world.site(&"lake").origin
		_depot = Game.world.site(&"depot").origin
	var s := clampf(wind / 11.0, 0.0, 1.2)
	_bed.want = lerpf(-13.0, 3.0, pow(minf(s, 1.0), 0.7)) if on else -80.0
	_roar.want = lerpf(-30.0, 2.0, clampf((s - 0.35) / 0.6, 0.0, 1.0)) if on and s > 0.35 else -80.0
	_flakes.want = lerpf(-12.0, 6.0, snowfall) - 5.0 * a.canopy if on and snowfall > 0.03 and not a.inside else -80.0
	_hum.want = -2.0 if on and _depot_live and _depot != Vector3.INF and _depot.distance_squared_to(v.ear) < 130.0 * 130.0 else -80.0
	if _depot != Vector3.INF:
		_hum.player.global_position = _depot + Vector3(0, 1.5, 0)
	var needles: float = 0.15 if a.on_lake else 0.45 + 0.55 * a.canopy
	for i in TREES:
		# one gust front crossing the forest reaches the three crowns in turn
		var at := _t * (0.10 + 0.012 * wind) - i * 0.9
		var gust := 0.5 + 0.5 * sin(at) * sin(at * 0.37 + 1.3) + 0.25 * sin(at * 2.3 + i)
		_sigh[i].want = (lerpf(-24.0, 4.0, pow(minf(s, 1.0), 0.6)) + lerpf(-13.0, 3.0, clampf(gust, 0.0, 1.0)) + linear_to_db(needles)) if on else -80.0
		_sigh[i].pitch = 0.88 + 0.10 * i + 0.16 * s
	if Game.playing():
		_events(dt)


func tick(delta: float) -> void:
	_t += delta
	var side := _dir.cross(Vector3.UP).normalized()
	for i in TREES:
		_sigh[i].player.global_position = v.ear + (-_dir * 16.0 + side * 6.0 if i == 0 else (side * -17.0 if i == 1 else _dir * 15.0 + side * 9.0)) + Vector3(0, 11, 0)
		_sigh[i].tick(delta)
	_bed.tick(delta)
	_roar.tick(delta)
	_flakes.tick(delta)
	_hum.tick(delta)


func _wait(per_minute: float) -> float:       # Poisson: nothing here keeps time
	return clampf(-log(maxf(_rng.randf(), 0.001)) * 60.0 / maxf(per_minute, 0.01), 4.0, 600.0)


func _around(near: float, far: float, high := 1.0) -> Vector3:
	var ang := _rng.randf() * TAU
	return v.ear + Vector3(cos(ang), 0, sin(ang)) * sqrt(lerpf(near * near, far * far, _rng.randf())) + Vector3(0, high, 0)


func _events(dt: float) -> void:
	for k: String in _next:
		_next[k] -= dt
	var t: float = a.temperature()
	var frost := clampf((-14.0 - t) / 20.0, 0.0, 1.0)
	if _next.crack <= 0.0:
		_next.crack = _wait(lerpf(0.12, 1.5, frost * frost + (0.12 if t < -25.0 else 0.0)))
		if t < -8.0:
			var near := _rng.randf() < 0.10
			v.play(&"forest/crack", _around(7.0, 16.0, 2.0) if near else _around(30.0, 190.0, 3.0), _rng.randf_range(-7.0, 1.0), _rng.randf_range(0.85, 1.15))
	if _next.slide <= 0.0:
		_next.slide = _wait(0.25 + 1.1 * clampf(wind / 8.0, 0.0, 1.0) + 0.4 * snowfall)
		var trees: PackedVector3Array = Game.ask(Game.world, &"trees_near", [v.ear, 30.0], PackedVector3Array())
		if not trees.is_empty():
			var tree := trees[_rng.randi() % trees.size()]
			if tree.distance_to(v.ear) > 4.0:
				v.play(&"snow/slide", tree + Vector3(0, 1.5, 0), _rng.randf_range(-6.0, 0.0), _rng.randf_range(0.85, 1.15))
	if _next.boom <= 0.0:
		_next.boom = _wait(lerpf(0.25, 1.1, frost) * (1.8 if a.on_lake else 1.0))
		if t < -12.0:
			v.play(&"forest/ice_boom", _on_ice(), _rng.randf_range(-8.0, 1.0))
	if _next.sing <= 0.0:
		_next.sing = _wait(lerpf(0.12, 0.45, frost))
		if t < -15.0 and wind < 5.0:
			v.play(&"forest/ice_sing", _on_ice(), _rng.randf_range(-6.0, 0.0))
	if _next.animal <= 0.0:
		_next.animal = _wait(0.22)
		if _peace():
			v.play(&"forest/owl" if _rng.randf() < 0.72 else &"forest/fox", _around(60.0, 170.0, 5.0), _rng.randf_range(-6.0, 0.0))
		else:
			_next.animal = 45.0


func _on_ice() -> Vector3:
	return _lake + Vector3(_rng.randf_range(-40, 40), 0, _rng.randf_range(-40, 40))


## Animals fall silent long before a man notices anything. When none is heard for a while, something is near.
func _peace() -> bool:
	if int(Game.ask(Game.machines, &"alert", [], 0)) > 1 or wind > 7.0 or v.since(&"bow/shot") < 180.0 or v.since(&"skillet/armor") < 180.0:
		return false
	for m: Node3D in Game.ask(Game.machines, &"all", [], []):
		if m.get("alive") and not m.get("asleep") and m.global_position.distance_to(v.ear) < 125.0:
			return false
	return true


func running() -> int:
	var n := 0
	for l: Loop in [_bed, _roar, _flakes, _hum] + _sigh:
		n += int(l.player.playing)
	return n
