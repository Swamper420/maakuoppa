extends Node3D
## Module Arms: the bow, its bolts, the skillet, everything loose, and what the bench can fit.
## See docs/ARCHITECTURE.md for the contract. Additions: reset(), stat(), bite(), cycle_head(), head(), craft_bolts(),
## repair_cost(), needs_repair(), repair(), quiver_node(), wear().

const Upgrades := preload("res://arms/upgrades.gd")
const Models := preload("res://arms/models.gd")
const Loose := preload("res://arms/loose.gd")
const Bolt := preload("res://arms/bolt.gd")
const Bow := preload("res://arms/crossbow.gd")
const Pan := preload("res://arms/skillet.gd")
const Geo := preload("res://arms/geo.gd")
const Flight := preload("res://arms/flight.gd")

const HEAD_ORDER: Array[StringName] = [&"mug", &"carbon", &"shock"]
const QUIVER := 6
const START_BOLTS := 6
const SNAP_HURT := 0.18
const MAX_BOLTS := 30                 # lying about; the oldest go first
const MAX_LOOSE := 60
const BROKEN_STAYS := 90.0            # seconds
const PRELOAD := {&"puolukka": 6, &"sammal": 3, &"wire": 2, &"battery": 1, &"optic": 1, &"carbon": 1, &"hydraulic": 1, &"antenna": 1,
	&"twig": 1, &"mushroom": 1, &"ration": 1, &"lighter": 1, &"wood": 1, &"shard": 1, &"wool": 1}
const DASHES := 28

var bow: Bow
var pan: Pan
var shots := 0
var clock := 0.0

var _have := {}                       # upgrade id -> true
var _stat := {}
var _bolts := {&"mug": START_BOLTS, &"carbon": 0, &"shock": 0}
var _head: StringName = &"mug"
var _free := {}                       # kind -> Array of pooled items
var _live: Array[Item] = []
var _quiver: Node3D
var _shafts: MultiMeshInstance3D
var _spark: Node3D
var _spark_t := 1.0
var _path: MultiMeshInstance3D
var _path_on := false
var _tidy := 0.0
var _yaw := 0.0


func _ready() -> void:
	bow = Bow.new()
	bow.build(self)
	pan = Pan.new()
	pan.build(self)
	for it: Item in [bow, pan]:
		add_child(it)
		it.stow(it.slot)
	for kind: StringName in PRELOAD:
		_free[kind] = []
		for i in int(PRELOAD[kind]):
			_free[kind].append(_new(kind))
	_free[&"bolt"] = []
	for i in 10:
		_free[&"bolt"].append(_new(&"bolt"))
	_make_quiver()
	_make_effects()
	Settings.watch("aid/aim", self, func(v: bool) -> void: _path_on = v)
	Events.night_started.connect(func(_n: int) -> void: bow.sight_charge = 1.0)
	Game.state_changed.connect(func(s: int, _prev: int) -> void:
		if s == Game.State.MENU:
			hide_weapons())


func _exit_tree() -> void:
	Models.clear_cache()


# ================================================================== contract
func crossbow() -> Item: return bow
func skillet() -> Item: return pan


## opts: {head (bolts), broken, bites, velocity: Vector3, frozen: bool (stays exactly there until touched), amount}
func spawn_item(kind: StringName, xf: Transform3D, opts := {}) -> Item:
	if kind == &"crossbow" or kind == &"skillet":
		var w: Item = bow if kind == &"crossbow" else pan
		if w.hand < 0:
			w.rest(xf)
			if not opts.get("frozen", false):
				w.release(opts.get("velocity", Vector3.ZERO))
		return w
	if kind != &"bolt" and not Loose.KINDS.has(kind):
		push_warning("Arms: unknown item " + kind)
		return null
	var pool: Array = _free.get_or_add(kind, [])
	var it: Item = pool.pop_back() if not pool.is_empty() else null
	if it == null and _live.size() > MAX_LOOSE + MAX_BOLTS:
		it = _oldest(kind)
	if it == null:
		it = _new(kind)
	_live.append(it)
	it.fresh(opts)
	if opts.get("frozen", false):
		it.rest(xf.orthonormalized())
	else:
		it.global_transform = xf.orthonormalized()
		it.release(opts.get("velocity", Vector3.ZERO))
		it.angular_velocity = opts.get("spin", Vector3.ZERO)
	return it


func remove_item(item: Node3D) -> void:
	if not is_instance_valid(item) or not (item is Item) or item == bow or item == pan:
		return
	if bow.loaded == item:
		bow.unload()
	var it := item as Item
	if it.hand >= 0:
		var h := it.hand
		it.hand = -1
		it.dropped.emit(h)
	it.stowed = true
	it.visible = false
	it.freeze = true
	it.collision_layer = 0
	it.set_physics_process(false)
	if it is Bolt:
		it.flying = false
		it.host = null
		it.seated = false
		it.set_process(false)
	it.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, -500, 0))
	_live.erase(it)
	var pool: Array = _free.get_or_add(it.kind, [])
	if it not in pool:
		pool.append(it)


## Everything that lies around. What is carried, in a hand or in the groove stays.
func clear_loose() -> void:
	if bow.loaded and bow.hand < 0 and not bow.stowed:
		remove_item(bow.unload())
	for k in range(_live.size() - 1, -1, -1):
		var it := _live[k]
		if it.hand < 0 and not it.stowed and it != bow.loaded:
			remove_item(it)


func hide_weapons() -> void:
	for it: Item in [bow, pan]:
		if it and it.hand < 0 and not it.stowed:
			it.stow(it.slot)


func bolts() -> Dictionary: return _bolts.duplicate()


func bolt_count() -> int:
	var n := 0
	for h: StringName in _bolts:
		n += int(_bolts[h])
	return n


## Returns how many found room.
func add_bolts(which: StringName, n: int) -> int:
	if not _bolts.has(which):
		return 0
	n = clampi(n, -int(_bolts[which]), maxi(quiver_size() - bolt_count(), 0))
	_bolts[which] += n
	_show_quiver()
	return n


func quiver_size() -> int: return QUIVER + int(stat(&"quiver"))


func upgrades() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for u: Dictionary in Upgrades.LIST:
		out.append({id = u.id, name = u.name, text = u.text, cost = u.cost.duplicate(), tier = u.tier, needs = u.needs,
			installed = has_upgrade(u.id), where = u.where})
	return out


func install(id: StringName) -> bool:
	var u := Upgrades.find(id)
	if u.is_empty() or has_upgrade(id) or (u.needs != &"" and not has_upgrade(u.needs)):
		return false
	_have[id] = true
	_sum()
	return true


func has_upgrade(id: StringName) -> bool: return _have.has(id)


func save_state() -> Dictionary:
	var b := {}
	for h: StringName in _bolts:
		b[String(h)] = _bolts[h]
	var ids := []
	for id: StringName in _have:
		ids.append(String(id))
	return {bolts = b, head = String(_head), upgrades = ids, bow = bow.save_state()}


func load_state(d: Dictionary) -> void:
	_have.clear()
	for id: Variant in d.get("upgrades", []):
		if not Upgrades.find(StringName(id)).is_empty():
			_have[StringName(id)] = true
	_sum()
	var b: Dictionary = d.get("bolts", {"mug": START_BOLTS})
	for h: StringName in _bolts:
		_bolts[h] = int(b.get(String(h), b.get(h, 0)))
	_head = StringName(d.get("head", "mug"))
	bow.load_state(d.get("bow", {}))
	_show_quiver()


## A new campaign.
func reset() -> void:
	clear_loose()
	load_state({})


# ================================================================== additions
## Sum of a number over everything installed (see upgrades.gd).
func stat(which: StringName) -> float:
	return float(_stat.get(which, 0.0))


func _sum() -> void:
	_stat.clear()
	for u: Dictionary in Upgrades.LIST:
		if _have.has(u.id):
			for k: Variant in u.stat:
				_stat[StringName(k)] = float(_stat.get(StringName(k), 0.0)) + float(u.stat[k])
	bow.refresh()
	_show_quiver()


## One mouthful of a held food item. True when nothing is left; the item is then gone.
func bite(item: Node3D) -> bool:
	if not (item is Loose):
		return true
	if item.bite():
		remove_item(item)
		return true
	return false


func head() -> StringName: return _head


## Next head there are bolts of.
func cycle_head() -> StringName:
	var k := HEAD_ORDER.find(_head)
	for i in range(1, HEAD_ORDER.size() + 1):
		var h: StringName = HEAD_ORDER[(k + i) % HEAD_ORDER.size()]
		if int(_bolts[h]) > 0 or h == _head:
			_head = h
			break
	_show_quiver()
	return _head


## What a bundle of bolts costs at the bench: {cost, n, known}. Camp pays and calls add_bolts(head, n).
func craft_bolts(which: StringName) -> Dictionary:
	var r: Dictionary = Upgrades.BOLTS.get(which, {})
	if r.is_empty():
		return {cost = {}, n = 0, known = false}
	return {cost = r.cost.duplicate(), n = r.n, known = r.needs == &"" or has_upgrade(r.needs)}


## Takes a bolt out of the quiver, at that hand, not yet grabbed. The chosen head first, then whatever there is.
func quiver_take(hand: int) -> Item:
	var h := _head
	if int(_bolts[h]) <= 0:
		h = &""
		for o in HEAD_ORDER:
			if int(_bolts[o]) > 0:
				h = o
				break
	if h == &"":
		return null
	_bolts[h] -= 1
	var at: Variant = Game.ask(Game.player, &"hand_transform", [hand])
	var it := spawn_item(&"bolt", at if at is Transform3D else global_transform, {head = h, frozen = true})
	_show_quiver()
	return it


func quiver_put(item: Node3D) -> bool:
	if not (item is Bolt) or item.broken or bolt_count() >= quiver_size():
		return false
	_bolts[item.head] += 1
	remove_item(item)
	_show_quiver()
	return true


func repair_cost() -> Dictionary: return bow.repair_cost()
func needs_repair() -> bool: return bow.broken() or bow.wear >= 0.15
func repair() -> bool: return bow.repair()
func wear() -> float: return bow.wear


## 0 fit .. 1 hardly able to pull: cold and hunger.
func weakness() -> float:
	var b: Variant = Game.player.get("body") if Game.player else null
	if b == null:
		return 0.0
	var core: float = b.get("core") if b.get("core") != null else 37.0
	var energy: float = b.get("energy") if b.get("energy") != null else 1500.0
	return clampf(maxf(smoothstep(35.6, 32.0, core), 0.7 * smoothstep(500.0, 0.0, energy)), 0.0, 1.0)


## Frostbitten and frozen fingers on the trigger, 0..1.
func clumsy() -> float:
	var b: Variant = Game.player.get("body") if Game.player else null
	if b is Object and b.has_method("clumsy"):
		return clampf(b.clumsy(maxi(bow.hand, 0)), 0.0, 1.0)
	return 0.0


func quiver_node() -> Node3D: return _quiver


# ================================================================== inside
func _new(kind: StringName) -> Item:
	var it: Item
	if kind == &"bolt":
		var b := Bolt.new()
		b.build(self)
		it = b
	else:
		var l := Loose.new()
		l.build(kind)
		it = l
	it.stowed = true
	it.visible = false
	it.freeze = true
	it.collision_layer = 0
	it.set_physics_process(false)
	add_child(it)
	it.global_position = Vector3(0, -500, 0)
	return it


func _oldest(kind: StringName) -> Item:
	for it in _live:
		if it.kind == kind and it.hand < 0 and not it.stowed and it != bow.loaded and not (it is Bolt and it.flying):
			_live.erase(it)
			return it
	return null


func _process(delta: float) -> void:
	clock += delta
	_place_quiver()
	if _spark.visible:
		_spark_t += delta
		_spark.material_override.set_shader_parameter("t", _spark_t)
		if _spark_t > 0.45:
			_spark.visible = false
	_draw_path()
	_tidy += delta
	if _tidy > 2.0:
		_tidy = 0.0
		var lying := 0
		for k in range(_live.size() - 1, -1, -1):
			var it := _live[k]
			if it is Bolt and it.hand < 0 and not it.stowed and not it.flying and it != bow.loaded:
				lying += 1
				if (it.broken and clock - it.born > BROKEN_STAYS) or lying > MAX_BOLTS:
					remove_item(it)


func _make_quiver() -> void:
	_quiver = Node3D.new()
	_quiver.name = "Quiver"
	var m := MeshInstance3D.new()
	m.name = "Case"
	m.mesh = Models.mesh(&"quiver")
	m.material_override = Models.material()
	m.layers = Defs.R_VIEW
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_quiver.add_child(m)
	_shafts = MultiMeshInstance3D.new()
	_shafts.name = "Bolts"
	_shafts.multimesh = MultiMesh.new()
	_shafts.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	_shafts.multimesh.mesh = Models.mesh(&"bolt_mug")
	_shafts.multimesh.instance_count = 10
	_shafts.material_override = Models.material()
	_shafts.layers = Defs.R_VIEW
	_shafts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for i in 10:
		# heads down, vanes up; two loose rings
		var a := TAU * (i / 3.0 if i < 3 else (i - 3) / 7.0) + 0.4
		var r := 0.012 if i < 3 else 0.030
		var lean := Vector3(cos(a), 0, sin(a)) * r
		var dir := (Vector3(0, -1, 0) - lean * 1.2).normalized()
		_shafts.multimesh.set_instance_transform(i, Transform3D(Basis.looking_at(dir, Vector3(sin(a * 3.0), 0.1, cos(a * 3.0))), Vector3(lean.x * 1.25, 0.10 + 0.012 * sin(i * 2.4), lean.z * 1.25)))
	_quiver.add_child(_shafts)
	add_child(_quiver)
	_quiver.visible = false
	_show_quiver()


func _show_quiver() -> void:
	if _shafts:
		_shafts.multimesh.visible_instance_count = mini(bolt_count(), 10)


## On his back, behind the right shoulder: it turns with the body, not with the eyes.
func _place_quiver() -> void:
	var on: bool = Game.playing() and Game.player != null and Game.player.has_method("chest_position")
	_quiver.visible = on
	if not on:
		return
	var chest: Vector3 = Game.player.chest_position()
	var look: Vector3 = Game.ask(Game.player, &"look_dir", [], Vector3.FORWARD)
	var yaw := atan2(-look.x, -look.z)
	if Game.player is Node3D and absf(look.y) > 0.9:
		yaw = Game.player.global_rotation.y
	yaw = lerp_angle(_yaw, yaw, 1.0 - exp(-get_process_delta_time() * 7.0)) if absf(angle_difference(_yaw, yaw)) < 1.4 else yaw
	_yaw = yaw
	_quiver.global_transform = Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, -0.30) * Basis(Vector3.RIGHT, 0.12),
		chest + Basis(Vector3.UP, yaw) * Vector3(0.12, -0.02, 0.24))


func _make_effects() -> void:
	var s := MeshInstance3D.new()
	s.name = "Spark"
	s.mesh = Models.mesh(&"spark")
	s.material_override = ShaderMaterial.new()
	s.material_override.shader = load("res://arms/shaders/spark.gdshader")
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.custom_aabb = AABB(Vector3.ONE * -0.8, Vector3.ONE * 1.6)
	s.visible = false
	add_child(s)
	_spark = s
	_path = MultiMeshInstance3D.new()
	_path.name = "Path"
	_path.multimesh = MultiMesh.new()
	_path.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	var dash := BoxMesh.new()
	dash.size = Vector3(0.012, 0.012, 0.35)
	_path.multimesh.mesh = dash
	_path.multimesh.instance_count = DASHES
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.75, 0.8, 0.85, 0.22)
	_path.material_override = m
	_path.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_path.visible = false
	add_child(_path)


func spark(at: Vector3, normal: Vector3, strength: float) -> void:
	if Settings.value("access/reduce_flashes"):
		strength *= 0.35
	_spark.global_transform = Transform3D(Basis.looking_at(normal, Vector3.UP if absf(normal.y) < 0.95 else Vector3.RIGHT), at)
	_spark.material_override.set_shader_parameter("strength", strength)
	_spark.material_override.set_shader_parameter("t", 0.0)
	_spark_t = 0.0
	_spark.visible = true


## aid/aim: the same integrator as the flight, drawn as faint dashes from the tip to the ground.
func _draw_path() -> void:
	var on := _path_on and bow.hand >= 0 and bow.ready_to_fire()
	_path.visible = on
	if not on:
		return
	var xf := bow.muzzle()
	var p := xf.origin
	var v := -xf.basis.z * bow.muzzle_speed()
	var wind: Vector3 = Game.ask(Game.atmosphere, &"wind_at", [p], Vector3.ZERO)
	var mm := _path.multimesh
	var n := 0
	while n < DASHES:
		# Keep several marks between the slit and the first hunter.
		for k in (1 if n < 7 else 3):
			var w := Flight.advance(v, wind, 0.016)
			p += (v + w) * 0.008
			v = w
		if p.y < _snow(p):
			break
		var d := v.normalized()
		mm.set_instance_transform(n, Transform3D(Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.98 else Vector3.RIGHT), p))
		n += 1
	mm.visible_instance_count = n


static func _snow(p: Vector3) -> float:
	return Bolt.snow_height(p)
