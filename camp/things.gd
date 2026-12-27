extends Node3D
## What a night puts on the map: cable to strip, a cabinet to break, anchors, a box with a map, and loose loot.
## A thing is broken by bolt or skillet (on_hit), or worked loose by hand, which takes longer and makes no noise.

const FULL_PULL := 1.5            # metres of hauling, or five presses

class Thing extends StaticBody3D:
	var owner_: Node
	var id: StringName
	var what: StringName
	var site: StringName
	var done := false
	var work := 0.0               # 0..1
	var handle: Handle
	var body_mesh: MeshInstance3D
	var broken_mesh: MeshInstance3D
	var _last := Vector3.INF

	func on_hit(info: Dictionary) -> Dictionary:
		var metal := what in [&"power", &"anchor"]
		if not done:
			var need := {&"power": 45.0, &"anchor": 60.0, &"strip": 90.0, &"map": 50.0}.get(what, 50.0) as float
			var j := float(info.get("energy", 30.0)) * (1.0 + float(info.get("pierce", 0.0)))
			owner_._advance(self, clampf(j / need, 0.08, 1.0) + 0.02, -1)
		return {stop = true, stick = info.get("by", "") == "bolt" and not metal, broke = metal and info.get("by", "") == "bolt", surface = &"metal" if metal else &"cable"}

	func moved(hand: int, palm: Transform3D, _d: float) -> void:
		if done:
			return
		if _last != Vector3.INF:
			var d := palm.origin.distance_to(_last)
			if d < 0.03:
				return
			owner_._advance(self, minf(d, 0.2) / FULL_PULL, hand)
		_last = palm.origin

var camp: Node
var _all: Array[Thing] = []


func clear() -> void:
	for t in _all:
		t.queue_free()
	_all.clear()


func place(data: Dictionary) -> void:
	clear()
	Game.ask(Game.world, &"repair_sites")
	for d: Dictionary in data.get("things", []):
		if not _built(d):
			_all.append(_make(d))
	for l: Dictionary in data.get("loot", []):
		var s: Transform3D = camp._site(l.site)
		for i in int(l.get("n", 1)):
			var p: Vector3 = s * (l.off + Vector3(0.22 * i, 0, 0.13 * (i % 2)))
			p.y = maxf(p.y, float(Game.ask(Game.world, &"ground_height", [p.x, p.z], p.y)) + 0.12)
			Game.ask(Game.arms, &"spawn_item", [l.kind, Transform3D(Basis(Vector3.UP, i * 1.3 + l.off.x), p)])


## World builds the anchors and the cabinet itself; then only their breaking matters here.
func _built(d: Dictionary) -> bool:
	var node: Variant = null
	match d.what:
		&"power": node = Game.ask(Game.world, &"depot_cabinet", [], null)
		&"anchor": node = Game.ask(Game.world, &"uplink_anchor", [int(str(d.id).right(1)) - 1], null)
	if node is Node3D and node.has_signal(&"broke"):
		for c in node.get_signal_connection_list(&"broke"):
			if c.callable.get_object() == self:
				node.disconnect(&"broke", c.callable)
		node.connect(&"broke", _site_broke.bind(node, d.what), CONNECT_ONE_SHOT)
		return true
	return false


func _site_broke(node: Node3D, what: StringName) -> void:
	if not Game.playing():
		return
	if what == &"power":
		_power_off(node.global_position)
	else:
		_anchor_off(node.global_position, int(Game.ask(Game.world, &"uplink_anchors_left", [], 0)))


func _power_off(at: Vector3) -> void:
	camp.say(&"power")
	camp.director.power_cut(&"yard")
	Events.noise.emit(at, 45.0, &"clang")
	camp.tasks.add(&"break", 1.0, {what = &"power"})


func _anchor_off(at: Vector3, left: int) -> void:
	Events.noise.emit(at, 40.0, &"clang")
	camp.tasks.add(&"break", 1.0, {what = &"anchor"})
	camp.say(&"anchor" if left > 0 else &"uplink")
	if left == 0:
		camp.campaign.flags[&"uplink"] = true


func near(pos: Vector3, radius: float) -> Thing:
	for t in _all:
		if not t.done and t.global_position.distance_to(pos) < radius:
			return t
	return null


func _make(d: Dictionary) -> Thing:
	var t := Thing.new()
	t.name = str(d.id)
	t.owner_ = self
	t.id = d.id
	t.what = d.what
	t.site = d.site
	t.collision_layer = Defs.L_WORLD
	t.collision_mask = 0
	t.set_meta(&"hit_owner", t)
	t.set_meta(&"zone", d.what)
	t.set_meta(&"surface", &"cable" if d.what == &"strip" else &"metal")
	var size: Vector3 = {&"strip": Vector3(0.5, 0.9, 0.5), &"power": Vector3(0.7, 1.4, 0.4), &"anchor": Vector3(0.6, 0.9, 0.6), &"map": Vector3(0.8, 0.5, 0.45)}[d.what]
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	cs.position.y = size.y * 0.5
	t.add_child(cs)
	add_child(t)
	var s: Transform3D = camp._site(d.site)
	var p: Vector3 = s * d.off
	if d.what == &"strip":
		var at: Array = Game.ask(Game.world, &"mast_cabinet_points", [], [])
		var k := int(str(d.id).right(1)) - 1
		if k < at.size():
			p = at[k].origin
			s.basis = at[k].basis
			d.turn = 0.0
	p.y = Game.ask(Game.world, &"ground_height", [p.x, p.z], p.y)
	t.global_transform = Transform3D(s.basis * Basis(Vector3.UP, d.get("turn", 0.0)), p)
	t.body_mesh = _mesh(t, str(d.what), size)
	t.broken_mesh = _mesh(t, str(d.what) + "_broken", size * Vector3(1, 0.5, 1))
	t.broken_mesh.visible = false
	var h := Handle.new()
	h.position = {&"strip": Vector3(0, 0.75, 0.2), &"power": Vector3(0.1, 0.9, 0.24), &"anchor": Vector3(0, 0.75, 0), &"map": Vector3(0, 0.5, 0.2)}[d.what]
	h.reach = 0.2
	h.break_distance = 1.2
	h.label = {&"strip": "Pull the cable", &"power": "Pull the feed", &"anchor": "Turn the shackle", &"map": "Open the box"}[d.what]
	h.moved.connect(t.moved)
	h.taken.connect(func(_i: int) -> void: t._last = Vector3.INF)
	h.pressed.connect(func(i: int) -> void: _advance(t, 0.21, i))
	t.add_child(h)
	t.handle = h
	return t


func _mesh(t: Thing, id: String, size: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var path := "res://camp/bake/thing_%s.res" % id
	if ResourceLoader.exists(path):
		mi.mesh = load(path)
		mi.material_override = (camp.dugout as Node3D).outside_material()
	else:
		var b := BoxMesh.new()
		b.size = size
		mi.mesh = b
		mi.position.y = size.y * 0.5
	mi.layers = Defs.R_WORLD
	t.add_child(mi)
	return mi


func _advance(t: Thing, amount: float, hand: int) -> void:
	if t.done or not Game.playing():
		return
	t.work += amount
	if hand >= 0:
		Game.ask(Game.player, &"haptic", [hand, 0.25, 0.04])
		if int((t.work - amount) * 5.0) != int(t.work * 5.0):
			Events.noise.emit(t.global_position, 5.0, &"clang")
	if t.work < 1.0:
		return
	t.done = true
	t.handle.enabled = false
	t.body_mesh.visible = false
	t.broken_mesh.visible = true
	var tasks: RefCounted = camp.tasks
	match t.what:
		&"strip":
			_give(&"wire", t)
			camp.say(&"feeder")
			tasks.add(&"take", 1.0, {what = t.what})
		&"map":
			camp.campaign.flags[&"map"] = true
			camp.say(&"map")
			_give(&"wood", t)
			tasks.add(&"take", 1.0, {what = t.what})
		&"power":
			_give(&"battery", t)
			_power_off(t.global_position)
		&"anchor":
			_anchor_off(t.global_position, _all.filter(func(o: Thing) -> bool: return o.what == &"anchor" and not o.done).size())


func _give(kind: StringName, t: Thing) -> void:
	var at := Transform3D(Basis.IDENTITY, t.global_transform * Vector3(0, 0.9, 0.35))
	Game.ask(Game.arms, &"spawn_item", [kind, at])
