extends RefCounted
## Physical grabs and alternate seated interactions all go through Hands.
const REACH := 2.4
const HOLD := 0.30

var player: CharacterBody3D
var input: Array
var dots: Array[MeshInstance3D] = []
var _working: Item
var _hold := 0.0
var _progress := 0.0
var _work_tick := 0.0
var _used := [false, false]
var _zones := [&"", &""]
var _dig := 0.0
var _dig_at := Vector3.INF


func setup(p: CharacterBody3D, controllers: Array) -> void:
	player = p
	input = controllers
	var mesh := SphereMesh.new()
	mesh.radius = 0.009
	mesh.height = 0.018
	mesh.radial_segments = 8
	mesh.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.no_depth_test = true
	mat.albedo_color = Color(1.0, 0.84, 0.46)
	mesh.material = mat
	for i in 2:
		var dot := MeshInstance3D.new()
		dot.mesh = mesh
		dot.layers = Defs.R_VIEW
		dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		dot.visible = false
		player.add_child(dot)
		dot.top_level = true
		dots.append(dot)


func reset() -> void:
	if is_instance_valid(_working): _working.desk_work_cancel()
	_working = null
	_hold = 0.0
	_work_tick = 0.0
	_dig = 0.0
	_zones = [&"", &""]
	player.shaking = 0.0
	for dot in dots: dot.visible = false
	player.view.mark(null)


func update(dt: float, t: float, basis: Basis) -> void:
	var main := int(Settings.value("vr/dominant_hand"))
	_shortcuts(main, dt)
	var marked: Node3D
	var digging := -1
	var hs = player.hands
	for i in 2:
		var c = input[i]
		var h = hs.h[i]
		dots[i].visible = false
		if not c.tracked:
			_zones[i] = &""
			continue
		var target := _target(i) if not hs.held(i) else null
		if target: marked = target
		var toggle := int(Settings.value("ctl/grab_mode")) == 1
		if hs.held(i):
			var z := _zone(h.palm.origin)
			var was_in_stow: bool = _zones[i] in [&"back", &"hip", &"pocket"]
			_zones[i] = z
			var it: Item = hs.item(i)
			if it and not was_in_stow and _in_stow_zone(h.palm) and player.carry.room_for(it):
				player.haptic(i, 0.12, 0.03)
			if c.press and toggle or c.release and not toggle: _release(i, t, basis)
			elif hs.at_mouth(i, _lips()):
				if it and it.kind == &"twig":
					if hs.twig_in(i):
						player.haptic(i, 0.15, 0.03)
						Game.ask(Game.audio, &"play", [&"handle/wood", h.palm.origin, -12.0])
				else: hs.chew(i, dt)
			else: h.fed = false
			continue
		var z := _zone(h.palm.origin)
		if z != _zones[i]:
			_zones[i] = z
			if z in [&"back", &"hip", &"pocket"] and _zone_has_item(i, z):
				player.rig.haptic(i, 0.12, 0.03)
		if not c.trigger: _used[i] = false
		if c.press:
			_grab(i, target)
		elif c.click and target is Handle and not target.get_parent() is Item:
			# One press, not a simultaneous grab. Several handles also act on grab.
			_used[i] = true
			target.trigger_pressed(i)
			player.haptic(i, 0.35, 0.05)
		elif c.trigger and not _used[i]:
			digging = i
		if not player.active() or Game.paused: return
	player.view.mark(marked if Settings.value("aid/outline") else null)
	var warm: bool = input[0].tracked and input[1].tracked and input[0].grip and input[1].grip and not hs.held(0) and not hs.held(1)
	if warm and not Settings.value("access/no_shake"):
		warm = (hs.h[0].vel - hs.h[1].vel).length() > 0.7
	player.shaking = move_toward(player.shaking, float(warm), dt * (3.0 if warm else 1.0))
	_snow(digging, dt, warm or player.shaking > 0.05)


func _mouth(at: Vector3) -> bool:
	return at.distance_to(_lips()) < 0.135


func _lips() -> Vector3: return player.head() * Vector3(0, -0.12, -0.10)


func _zone(at: Vector3) -> StringName:
	if _mouth(at): return &"mouth"
	var local: Vector3 = Basis(Vector3.UP, player.yaw).inverse() * (at - player.head_position())
	if local.z > -0.08 and local.y > -0.32 and absf(local.x) > 0.10: return &"back"
	if local.y < -0.45 and local.z > -0.14 and absf(local.x) > 0.14: return &"hip"
	if absf(local.x) < 0.22 and local.z > -0.28 and local.z < 0.06 and local.y < -0.18 and local.y > -0.58: return &"pocket"
	return &""


func _in_stow_zone(palm: Transform3D) -> bool:
	return _zone(palm.origin) in [&"back", &"hip", &"pocket"]


func _zone_has_item(i: int, z: StringName) -> bool:
	var hs = player.hands
	var bag = player.carry
	match z:
		&"back":
			if hs.find(&"crossbow") == 1 - i:
				if Game.arms and Game.arms.has_method(&"bolt_count"):
					return int(Game.arms.call(&"bolt_count")) > 0
				var b: Dictionary = Game.ask(Game.arms, &"bolts", [], {})
				for k in b:
					if int(b[k]) > 0: return true
				return false
			return bag.back != null
		&"hip":
			return bag.hip != null
		&"pocket":
			return bag.front() != null
	return false


func _target(i: int) -> Node3D:
	var h = player.hands.h[i]
	var at: Vector3 = h.palm.origin
	if _mouth(at) and (player.twig() or player.carry.find(&"twig")): return null
	var near: Node3D = player.hands.reachable(i, 0.17)
	if near: return near
	if 1 - i < input.size() and input[1 - i].tracked and at.distance_to(player.view.wrist_position(1 - i)) < 0.11: return null
	var f: Vector3 = -h.palm.basis.z
	var best: Node3D
	var score := 1.0
	var point := Vector3.ZERO
	for n in Grab.all:
		if not is_instance_valid(n) or not n.is_visible_in_tree() or n.get_parent() is Item: continue
		var p: Vector3 = n.grab_point() if n is Item else n.global_position
		var to: Vector3 = p - at
		var d := f.dot(to)
		if d > REACH or to.length_squared() > REACH * REACH: continue
		# In a button-induced prone stance the real hand can be below snow level.
		# Let it find loose berries in the same hole without a precise ray angle.
		var food: bool = n is Item and player.carry.use_of(n) == "food"
		var scoop: bool = food and to.length_squared() < 0.62 * 0.62
		if d < 0.05 and not scoop: continue
		var off := (to - f * d).length()
		var cost := off / (0.10 + d * 0.085) + d * 0.07
		if scoop: cost = minf(cost, 0.32 + to.length() * 0.9)
		if cost >= score or n.grab_distance(p, i) == INF: continue
		var ray := PhysicsRayQueryParameters3D.create(at, p - to.normalized() * 0.10, Defs.L_SOLID)
		var hit := player.get_world_3d().direct_space_state.intersect_ray(ray)
		# Terrain physics stays solid even after digging away the snow mesh.
		# Recheck against the real obstacles, including the snow-covered roof.
		if hit and not player.land.indoors(hit.position) and hit.collider.get_meta(&"surface", &"") == &"snow":
			ray.exclude = [hit.rid]
			hit = player.get_world_3d().direct_space_state.intersect_ray(ray)
		if hit and (not n.has_meta(&"target_body") or hit.collider != n.get_meta(&"target_body")): continue
		score = cost
		best = n
		point = hit.position if hit else p
	if best:
		dots[i].visible = true
		dots[i].global_position = point + (player.head_position() - point).normalized() * 0.065
	return best


func _grab(i: int, target: Node3D) -> void:
	var hs = player.hands
	var at: Vector3 = hs.h[i].palm.origin
	if target:
		if target is Handle and target.global_position.distance_to(at) > target.break_distance and not target.get_parent() is Item:
			target.trigger_pressed(i)
			player.haptic(i, 0.35, 0.05)
		else: hs.grab(i, target)
		return
	if 1 - i < input.size() and input[1 - i].tracked and at.distance_to(player.view.wrist_position(1 - i)) < 0.11:
		player.view.toggle_mittens()
		player.haptic(i, 0.2, 0.06)
		Game.ask(Game.audio, &"play", [&"handle/cloth", at, -6.0])
		Events.prompt.emit("Mittens on." if player.body.mittens else "Mittens off.", 1.6)
		return
	var bag = player.carry
	match _zone(at):
		&"mouth":
			var was_twig: bool = player.twig()
			if player.set_twig(not was_twig) and player.twig() != was_twig:
				player.haptic(i, 0.15, 0.03)
				Game.ask(Game.audio, &"play", [&"handle/wood", at, -12.0])
		&"back":
			if hs.find(&"crossbow") == 1 - i:
				hs.grab(i, Game.ask(Game.arms, &"quiver_take", [i]))
			else: hs.draw(i, bag.back)
		&"hip":
			hs.draw(i, bag.hip)
		&"pocket":
			hs.draw(i, bag.front())


func _release(i: int, t: float, basis: Basis) -> void:
	var hs = player.hands
	var it: Item = hs.item(i)
	if it and (it.kind == &"bolt" or it.is_in_group(&"bolt")):
		var other_it: Item = hs.item(1 - i)
		if other_it and other_it.kind == &"crossbow" and other_it.has_method(&"try_seat_bolt") and other_it.call(&"try_seat_bolt", it):
			if hs.held(i) == it:
				if it.get(&"seated"): hs.let_go(i, Vector3.ZERO, Vector3.ZERO)
				elif it.hand != i: hs.h[i].obj = null; hs.h[i].free_t = 0.0
			return
	var est = input[i].est
	var v: Vector3 = basis * est.estimate(Vector3.ZERO, 5, t)
	if v.length() < 1.85 and hs.at_mouth(i, _lips()) and hs.pop_in(i): return
	if v.length() < 1.85 and _in_stow_zone(hs.h[i].palm) and hs.stow(i): return
	hs.let_go(i, v.limit_length(14.0) + player.velocity, basis * est.angular)


func _shortcuts(main: int, dt: float) -> void:
	var other := 1 - main
	var hs = player.hands
	var bag = player.carry
	var it: Item = hs.item(main)
	var bow := it and it.kind == &"crossbow"
	if input[other].tap:
		if bow and not _working:
			var kind = Game.ask(Game.arms, &"cycle_head")
			if kind: Events.prompt.emit(Defs.HEADS.get(StringName(kind), {}).get("name", str(kind).capitalize()), 1.8)
		elif hs.item(other): hs.stow(other)
		elif not hs.held(other):
			if not hs.draw(other, bag.front("food")): Events.prompt.emit("No food in the coat.", 1.8)
	if _working and (it != _working or not input[main].action or hs.held(other)):
		_working.desk_work_cancel()
		_working = null
		_work_tick = 0.0
	if input[main].action:
		var previous := _hold
		_hold += dt
		if previous < HOLD and _hold >= HOLD and bow:
			if hs.held(other): Events.prompt.emit("Free the other hand to load.", 2.0)
			elif it.desk_work_time() > 0.0:
				_working = it
				_progress = 0.0
				_work_tick = 0.0
			else: Events.prompt.emit("Check the string and quiver.", 2.0)
		if _working:
			_progress += dt / maxf(0.05, it.desk_work_time() * (1.0 + 0.8 * player.body.clumsy(main)))
			it.desk_work(minf(_progress, 1.0))
			player.effort_pulse(0.45, 0.4)
			var loading: bool = it.has_method(&"spanned") and bool(it.call(&"spanned")) and not (it.has_method(&"ready_to_fire") and bool(it.call(&"ready_to_fire")))
			if loading:
				_work_tick += dt
				if _work_tick >= 0.22:
					_work_tick = 0.0
					player.haptic(main, 0.14, 0.02)
			else:
				_work_tick = 0.0
			if _progress >= 1.0:
				it.desk_work_done()
				_working = null
				_work_tick = 0.0
				player.haptic(main, 0.65, 0.07)
	elif _hold > 0.0:
		var cycle: bool = _hold < HOLD and input[main].tracked
		_hold = 0.0
		if not cycle: return
		if player.is_pinned():
			if it and it.kind == &"skillet": return
			if hs.held(main):
				if not hs.stow(main): hs.let_go(main)
			var pan: Item = bag.hip if bag.hip and bag.hip.kind == &"skillet" else Game.ask(Game.arms, &"skillet")
			if pan and pan.stowed: hs.draw(main, pan)
			elif pan and pan.hand == other:
				hs.let_go(other)
				hs.grab(main, pan)
			return
		if hs.held(main) and not hs.stow(main): return
		if bow: hs.draw(main, bag.hip)
		elif not it: hs.draw(main, bag.back if bag.back else bag.hip)


func _snow(i: int, dt: float, shivering := false) -> void:
	var p := player.global_position
	if not player.able() or player.land.indoors(p):
		_dig = 0.0
		return
	var hs = player.hands
	var both: bool = input[0].trigger and input[1].trigger and not hs.held(0) and not hs.held(1)
	var bury: bool = both and player.stance == Defs.Stance.PRONE
	if i < 0:
		_dig = 0.0
		_dig_at = Vector3.INF
		if shivering: return
		for j in 2:
			if not input[j].tracked or hs.held(j): continue
			if player.stance == Defs.Stance.PRONE and not input[j].grip: continue
			var h = hs.h[j]
			if not player.digger.drag(j, h.palm.origin, h.vel, dt):
				player.digger.claw(j, h.palm, h.vel, dt)
		return
	_dig += dt
	if _dig < 0.48: return
	_dig = 0.0
	if bury:
		if player.digger.bury():
			player.haptic(0, 0.35, 0.09)
			player.haptic(1, 0.35, 0.09)
		else: Events.prompt.emit("Find deeper snow.", 1.5)
		return
	# Keep working one hole through small tremors. Reach the snow without kneeling.
	var palm: Transform3D = hs.h[i].palm
	var snow_y: float = player.land.top(p.x, p.z)
	var offset: Vector3
	if palm.origin.y < snow_y:
		var gaze: Vector3 = -(player.head() as Transform3D).basis.z
		var fwd := Vector3(gaze.x, 0.0, gaze.z)
		fwd = fwd.normalized() if fwd.length() > 0.15 else (player.flat_dir() as Vector3)
		var dist := 0.55
		if gaze.y < -0.15:
			dist = clampf(((player.head_position() as Vector3).y - snow_y) / maxf(0.15, -gaze.y), 0.42, 0.85)
		offset = fwd * dist
	else:
		var ray := -palm.basis.z
		var along := clampf((palm.origin.y - snow_y) / maxf(0.1, -ray.y), 0.1, 1.4)
		offset = (palm.origin + ray * along - p) * Vector3(1, 0, 1)
		if offset.length() < 0.3: offset = player.flat_dir() * 0.52
	var at := p + offset.limit_length(1.25)
	if _dig_at.distance_to(at) > 0.26:
		_dig_at = at
		var radius := 0.42
		for patch: Dictionary in Game.ask(Game.world, &"forage_near", [at, radius], []):
			var spot := Vector3(patch.pos.x, at.y, patch.pos.z)
			if spot.distance_to(at) <= radius:
				_dig_at = spot
				radius = spot.distance_to(at)
	if not player.land.indoors(_dig_at):
		player.digger.stroke(i, _dig_at, -player.flat_dir())
		player.haptic(i, 0.45, 0.07)
