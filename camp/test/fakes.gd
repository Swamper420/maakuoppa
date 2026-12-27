extends RefCounted
## Stand-ins for the other modules, as simple as the contract allows.

class Thing extends Node3D:
	var kind: StringName
	var hand := -1


class Man extends Node3D:
	var body := {core = 36.9, energy = 1800.0}
	var in_dugout := false
	var stance := 0
	var goal := Vector3.INF
	var pace := 3.0
	var things: Array = []
	var held_items: Array = [null, null]
	var still := 1.0
	var warmed := 0.0
	func place(x: Transform3D, s := 0) -> void:
		global_transform = x
		goal = Vector3.INF
		stance = s
	func feet_position() -> Vector3: return global_position
	func chest_position() -> Vector3: return global_position + Vector3(0, 1.2, 0)
	func head_position() -> Vector3: return global_position + Vector3(0, 1.62, 0)
	func stillness() -> float: return still
	func heat_signature() -> float: return 0.1 if still > 0.5 else 0.6
	func carried() -> Array: return things
	func give(t: Node3D, hand := -1) -> bool:
		if hand >= 0:
			if held_items[hand] != null:
				return false
			held_items[hand] = t
			if t not in things:
				things.append(t)
			return true
		return stow(t)
	func held(hand: int) -> Node3D: return held_items[hand]
	func look_dir() -> Vector3: return -global_basis.z
	func drop(hand: int) -> void:
		if hand >= 0 and hand < 2:
			held_items[hand] = null
	func stow(t: Node3D) -> bool:
		things.append(t)
		return true
	func strip() -> Array:
		var o := things
		things = []
		held_items = [null, null]
		return o
	func save_state() -> Dictionary: return {body = body.duplicate()}
	func load_state(d: Dictionary) -> void: body.merge(d.get("body", {}), true)
	func warm(w: float, _s: float) -> void: warmed += w
	func _process(delta: float) -> void:
		if goal != Vector3.INF:
			global_position = global_position.move_toward(goal, pace * delta)


class Unit extends Node3D:
	var kind: StringName
	var state: StringName = &"patrol"
	var alive := true
	var downed := false
	var suspicion := 0.0
	var scripted := false
	var goal := Vector3.INF
	var route := PackedVector3Array()
	var leg := 0
	var last: StringName
	var told: Array[StringName] = []
	func _process(delta: float) -> void:
		if not alive or downed or goal == Vector3.INF:
			return
		global_position = global_position.move_toward(goal, (9.0 if kind == &"drone" else 1.4) * delta)
		if global_position.distance_to(goal) < 0.05 and route.size() > 0:
			leg = (leg + 1) % route.size()
			goal = route[leg]
	func down() -> void:
		downed = true
		(Engine.get_main_loop() as SceneTree).root.get_node("Events").machine_down.emit(self, 25.0)
	func kill() -> void:
		alive = false
		(Engine.get_main_loop() as SceneTree).root.get_node("Events").machine_destroyed.emit(self)


class Machines extends Node3D:
	var made: Array[Unit] = []
	var level := 0
	func spawn(kind: StringName, pos: Vector3, opts := {}) -> Node3D:
		var u := Unit.new()
		u.kind = kind
		u.scripted = opts.get("script", false)
		add_child(u)
		u.global_position = pos
		made.append(u)
		return u
	func all() -> Array[Node3D]:
		var o: Array[Node3D] = []
		o.assign(made.filter(func(u: Unit) -> bool: return is_instance_valid(u) and u.alive))
		return o
	func clear() -> void:
		for u in made:
			if is_instance_valid(u):
				u.queue_free()
		made.clear()
	func set_alert(l: int, _why := &"") -> void: level = l
	func order(u: Node3D, what: StringName, args := {}) -> void:
		u.last = what
		u.told.append(what)
		match what:
			&"goto", &"stand_on_roof": 
				u.route.clear()
				u.goal = args.pos
			&"patrol":
				u.route = args.route
				u.goal = args.route[0]
			&"line": u.goal = args.to
			&"leave": u.goal = u.global_position + Vector3(200, 0, 0)


class Arms extends Node3D:
	var real: Array = (load("res://arms/upgrades.gd") as GDScript).LIST if ResourceLoader.exists("res://arms/upgrades.gd") else []
	var have := {}
	var loose: Array = []
	var quiver := {&"mug": 4}
	func upgrades() -> Array[Dictionary]:
		var o: Array[Dictionary] = []
		for u: Dictionary in real:
			var d := u.duplicate(true)
			d.installed = have.has(u.id)
			o.append(d)
		return o
	func install(id: StringName) -> bool:
		have[id] = true
		return true
	func has_upgrade(id: StringName) -> bool: return have.has(id)
	func bolts() -> Dictionary: return quiver
	func quiver_size() -> int: return 6
	func add_bolts(h: StringName, n: int) -> int:
		quiver[h] = int(quiver.get(h, 0)) + n
		return n
	func craft_bolts(_h: StringName) -> Dictionary: return {cost = {&"wood": 1, &"shard": 1}, n = 3, known = true}
	func spawn_item(kind: StringName, x: Transform3D, _o := {}) -> Node3D:
		var t := Thing.new()
		t.kind = kind
		add_child(t)
		t.global_transform = x
		loose.append(t)
		return t
	func remove_item(t: Node3D) -> void:
		loose.erase(t)
		var man: Node = Engine.get_main_loop().root.get_node("Game").player
		man.things.erase(t)
		t.queue_free()
	func clear_loose() -> void: pass
	func save_state() -> Dictionary: return {upgrades = have.keys()}
	func load_state(d: Dictionary) -> void:
		have.clear()
		for k: StringName in d.get("upgrades", []):
			have[k] = true


class Land extends Node3D:
	const AT := {&"start": Vector3(0, 0, 60), &"dugout": Vector3(10, 0, 27), &"ridge": Vector3(-20, 0, 105), &"mast": Vector3(150, 0, 20), &"cabin": Vector3(-140, 0, -60),
		&"lake": Vector3(-90, 0, -90), &"depot": Vector3(60, 0, 170), &"uplink": Vector3(-60, 0, -160), &"stand": Vector3(60, 0, -60), &"bog": Vector3(90, 0, 90), &"menu": Vector3(0, 0, 0)}
	func site(n: StringName) -> Transform3D: return Transform3D(Basis.IDENTITY, AT[n])
	func ground_height(_x: float, _z: float) -> float: return 0.0


class Voice extends Node3D:
	const LONG := 7.5                # longer than any line in either language
	var said: Array[StringName] = []
	var overlaps := 0
	var _clock := 0.0
	var _until := {}
	func _process(delta: float) -> void: _clock += delta
	func speak(id: StringName, who: Node3D) -> float:
		said.append(id)
		if _clock < float(_until.get(who, 0.0)):
			overlaps += 1
		_until[who] = _clock + LONG
		return LONG
