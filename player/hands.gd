extends Node
## Two hands. The rig (headset or test bot) says where the palms are and what they squeeze; this takes, holds, uses,
## stows, eats and lets go, always through the Grab / Item / Handle interface.

const REACH := 0.14
const BITES := 4
const FIRST_BITE := 0.22                # at the mouth, before the teeth close
const NEXT_BITE := 0.70
const MUNCH := [0.16, 0.34, 0.50]      # jaw after each bite, felt in the hand that fed him

class Hand:
	var i := 0
	var palm := Transform3D.IDENTITY       # where the rig wants the palm
	var shown := Transform3D.IDENTITY      # where the model is drawn: on the handle, on the grip
	var vel := Vector3.ZERO                # world, smoothed
	var spin := Vector3.ZERO
	var obj: Node3D                        # Item, Handle or a second grip
	var pose: StringName = &"open"
	var grip := 0.0
	var trig := 0.0
	var trig_down := false
	var snow := false                      # a fistful of snow: pulling himself along
	var snow_at := Vector3.ZERO
	var near: Node3D                       # what would be taken now
	var bite_t := 0.0
	var bites := 0
	var munch := 9.0                       # since the last bite
	var fed := false                       # food is at the mouth
	var free_t := 9.0

var player: CharacterBody3D
var carry: RefCounted
var h: Array[Hand] = []


func _init() -> void:
	for i in 2:
		var x := Hand.new(); x.i = i; h.append(x)


func other(i: int) -> Hand: return h[1 - i]
func held(i: int) -> Node3D: return h[i].obj if is_instance_valid(h[i].obj) else null
func item(i: int) -> Item: return held(i) as Item


func find(kind: StringName) -> int:
	for x in h:
		if is_instance_valid(x.obj) and x.obj is Item and (x.obj as Item).kind == kind: return x.i
	return -1


# ---------------------------------------------------------------- taking
## Closest thing this hand could take right now, within reach. Second grips on what the other hand holds win.
func reachable(i: int, reach := REACH) -> Node3D:
	var x := h[i]; var o := item(1 - i)
	if o:
		var g := o.second_grip(i, x.palm.origin)
		if g: return g
	return Grab.nearest(x.palm.origin, i, reach, o)


func grab(i: int, n: Node3D) -> bool:
	var x := h[i]
	if n == null or is_instance_valid(x.obj) or not is_instance_valid(n): return false
	x.obj = n; x.near = null; x.bites = 0; x.bite_t = FIRST_BITE; x.fed = false; x.snow = false
	n.grabbed(i)
	player.haptic(i, 0.35, 0.03)
	return true


func let_go(i: int, vel := Vector3.ZERO, spin := Vector3.ZERO) -> void:
	var x := h[i]
	if x.trig_down and is_instance_valid(x.obj) and x.obj.has_method("trigger_released"): x.obj.trigger_released(i)
	x.trig_down = false
	var n := x.obj
	var second := held(1 - i)
	if n is Item and second and n.is_ancestor_of(second): let_go(1 - i)
	x.obj = null; x.free_t = 0.0
	if is_instance_valid(n): n.let_go(i, vel, spin)


## Off the hand without a drop: into a pocket, onto the shoulder.
func stow(i: int) -> bool:
	var it := item(i)
	if it == null or not carry.room_for(it): return false
	var x := h[i]
	if x.trig_down: it.trigger_released(i); x.trig_down = false
	var o := held(1 - i)
	if o and not (o is Item) and it.is_ancestor_of(o): let_go(1 - i)
	x.obj = null; x.free_t = 0.0; it.hand = -1
	if not carry.put(it):
		x.obj = it; it.hand = i
		return false
	player.haptic(i, 0.4, 0.04)
	return true


## Item from the body into the hand.
func draw(i: int, it: Item) -> bool:
	if it == null or is_instance_valid(h[i].obj): return false
	carry.take(it)
	it.global_transform = h[i].palm * it.grip_for(i)
	return grab(i, it)


# ---------------------------------------------------------------- frame
func update(delta: float) -> void:
	carry.clean()
	for x in h:
		x.palm = x.palm * player.feel.tremor(x.i)
		_munch(x, delta)
	# the hand that holds the item first, then the one that works on it
	var first := 0 if h[0].obj is Item and not (h[1].obj is Item) else 1
	if h[first].obj == null: first = 1 - first
	for i: int in [first, 1 - first]: _hold(h[i], delta)
	if carry.mouth: _twig()


func _hold(x: Hand, delta: float) -> void:
	x.free_t += delta
	if x.obj and (not is_instance_valid(x.obj) or not x.obj.is_inside_tree()): x.obj = null; x.trig_down = false
	if x.obj is Item and (x.obj as Item).hand != x.i: x.obj = null; x.trig_down = false       # somebody took it from him
	if x.obj == null:
		x.shown = x.palm
		x.near = null
		return
	x.obj.held(x.i, x.palm, delta)
	if not is_instance_valid(x.obj): x.obj = null; return
	x.shown = _shown(x)
	var p = x.obj.get(&"pose"); x.pose = p if p != null else &"fist"
	var far = x.obj.get(&"break_distance")
	if far != null and x.palm.origin.distance_to(x.shown.origin) > float(far): let_go(x.i, x.vel); return
	if x.obj.has_method("trigger"): x.obj.trigger(x.i, x.trig)
	if not is_instance_valid(x.obj): x.obj = null; return
	var down := x.trig > (0.35 if x.trig_down else 0.55)
	if down != x.trig_down:
		x.trig_down = down
		var f := &"trigger_pressed" if down else &"trigger_released"
		if x.obj.has_method(f): x.obj.call(f, x.i)


func _shown(x: Hand) -> Transform3D:
	if x.obj.has_method("palm_pose"): return (x.obj.palm_pose(x.i) as Transform3D).orthonormalized()
	if x.obj is Item: return (x.obj.global_transform * (x.obj as Item).grip_for(x.i).affine_inverse()).orthonormalized()
	return x.palm


# ---------------------------------------------------------------- mouth
## Is what this hand holds at the mouth? The food itself counts, not only the palm behind it, and once he is eating
## the hand may wander a little.
func at_mouth(i: int, mouth: Vector3) -> bool:
	var x := h[i]; var it := item(i); var slack := 0.04 if x.fed else 0.0
	var near := x.palm.origin.distance_to(mouth) < 0.135 + slack
	if it and not near and (carry.use_of(it) == "food" or it.kind == &"twig"):
		near = it.global_position.distance_to(mouth) < 0.105 + slack
	return near


func _munch(x: Hand, delta: float) -> void:
	if x.munch > 1.0: return
	for t: float in MUNCH:
		if x.munch < t and x.munch + delta >= t: player.haptic(x.i, 0.14, 0.025)
	x.munch += delta


## Let go at the lips: the last of a small thing goes in whole. False when there is more than a mouthful or two left.
func pop_in(i: int) -> bool:
	var it := item(i)
	if it == null or carry.use_of(it) != "food" or not it.has_method("bite") or int(it.bites_left) > 2: return false
	while item(i) == it:
		h[i].bite_t = 0.0
		if not chew(i, 0.0): break
	return true


## Food held at the mouth is bitten off piece by piece. Returns true while chewing.
func chew(i: int, delta: float) -> bool:
	var it := item(i)
	if it == null or carry.use_of(it) != "food": return false
	var x := h[i]
	if not x.fed:
		x.fed = true
		x.bite_t = maxf(x.bite_t, FIRST_BITE) if delta > 0.0 else x.bite_t
		player.haptic(i, 0.12, 0.02)
	x.bite_t -= delta
	if x.bite_t > 0.0: return true
	x.bite_t = NEXT_BITE; x.munch = 0.0
	var kcal: float = Defs.item(it.kind).kcal
	# Loose food owns its remaining portions across drops, stowing and saves.
	var total := BITES
	var finished := false
	if it.has_method("bite"):
		total = maxi(1, int(it.bites_total))
		finished = it.bite()
		x.bites = total - int(it.bites_left)
	else:
		x.bites += 1
		finished = x.bites >= total
	player.body.eat(kcal / total)
	player.bitten(it.kind, x.bites, i)
	player.haptic(i, 0.65, 0.045)
	player.feel.crumbs(it.kind, it.global_position)
	Game.ask(Game.audio, &"play_chew", [it.kind, player.head_position()])
	if finished:
		let_go(i)
		Game.ask(Game.arms, &"remove_item", [it])
		if is_instance_valid(it) and not (Game.arms and Game.arms.has_method("remove_item")): it.queue_free()
		Events.ate.emit(it.kind, kcal)
		return false
	return true


func twig_in(i := -1) -> bool:
	if carry.mouth: return false
	var it: Item = null
	if i >= 0:
		it = item(i)
		if it == null or it.kind != &"twig": return false
		h[i].obj = null; h[i].free_t = 0.0; it.hand = -1
	else:
		it = carry.find(&"twig")
		if it == null: return false
		carry.take(it)
	carry.mouth = it
	it.stowed = true; it.freeze = true; it.collision_layer = 0; it.visible = false      # Veil draws it in the mouth
	_twig()
	return true


func twig_out(i := -1) -> void:
	var it: Item = carry.mouth
	if it == null: return
	carry.take(it)
	if i >= 0: grab(i, it)
	elif not carry.put(it): it.let_go(1, Vector3.ZERO, Vector3.ZERO)


func _twig() -> void:
	carry.mouth.global_transform = player.head() * Transform3D(Basis.IDENTITY, Vector3(0.012, -0.085, -0.13))


func drop_all() -> void:
	for x in h:
		if is_instance_valid(x.obj): let_go(x.i, x.vel)
